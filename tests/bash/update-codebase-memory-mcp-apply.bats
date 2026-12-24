#!/usr/bin/env bats
# bats file_tags=component:update
#
# ops/update-codebase-memory-mcp.sh rewrites a tracked file from an unattended
# weekly timer. Cover the git commit and recovery paths with a scratch checkout.
# Everything runs against a scratch repo copy, a scratch HOME and PATH stubs.

# `! cmd` in the middle of a bats test does not fail it (set -e ignores a
# negated command), so assert absence explicitly.
refute_grep() { if grep -q "$@"; then echo "unexpected match: $*" >&2; return 1; fi; }

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/state"
  export HOST_PROFILE=linux-desktop
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export CALL_LOG="$BATS_TEST_TMPDIR/calls"; : > "$CALL_LOG"
  export MKTEMP_LOG="$BATS_TEST_TMPDIR/mktemp-calls"; : > "$MKTEMP_LOG"

  LOCK_REL=nix/packages/codebase-memory-mcp/release.json
  FAKE="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$FAKE/nix/packages/codebase-memory-mcp"
  cp -a "$REPO_ROOT/ops" "$FAKE/ops"
  cp "$REPO_ROOT/$LOCK_REL" "$FAKE/$LOCK_REL"
  export RELEASE_FIXTURE="$BATS_TEST_TMPDIR/release.json"
  jq '{tag_name: ("v" + .version), draft: false, prerelease: false,
       assets: [.archives[] | {name: (.url | split("/") | last),
         browser_download_url: .url, digest: ("sha256:" + .hash)}]}' \
    "$FAKE/$LOCK_REL" > "$RELEASE_FIXTURE"
  # The repo starts with an OLD lock, so the stable release is an update.
  jq '.version = "0.0.1"' "$FAKE/$LOCK_REL" > "$FAKE/$LOCK_REL.tmp" && mv "$FAKE/$LOCK_REL.tmp" "$FAKE/$LOCK_REL"
  git -C "$FAKE" init -q
  git -C "$FAKE" add -A
  git -C "$FAKE" -c user.email=t@t -c user.name=t commit -q -m init

  STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
  printf '#!/usr/bin/env bash\ncat "$RELEASE_FIXTURE"\n' > "$STUBS/curl"
  # The switch "installs" the release, so the post-switch version check passes.
  export INSTALLED_FILE="$BATS_TEST_TMPDIR/installed-version"; echo 0.0.1 > "$INSTALLED_FILE"
  printf '#!/usr/bin/env bash\necho "codebase-memory-mcp $(cat "$INSTALLED_FILE")"\n' > "$STUBS/codebase-memory-mcp"
  printf '#!/usr/bin/env bash\nprintf "home-manager %%s\\n" "$*" >> "$CALL_LOG"\n[ "${FAIL_SWITCH:-0}" = 0 ] || exit "$FAIL_SWITCH"\njq -r ".tag_name | ltrimstr(\\"v\\")" "$RELEASE_FIXTURE" > "$INSTALLED_FILE"\n' > "$STUBS/home-manager"
  printf '#!/usr/bin/env bash\nprintf "systemctl %%s\\n" "$*" >> "$CALL_LOG"\n' > "$STUBS/systemctl"
  real_mktemp="$(command -v mktemp)"
  printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "$MKTEMP_LOG"\nexec %s "$@"\n' "$real_mktemp" > "$STUBS/mktemp"
  chmod +x "$STUBS"/*
  PATH="$STUBS:$PATH"
}

update() { run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-codebase-memory-mcp.sh" "$@"; }
commits() { git -C "$FAKE" rev-list --count HEAD; }
lock_version() { jq -r .version "$FAKE/$LOCK_REL"; }

@test "extra arguments are refused" {
  update --apply --anything
  [ "$status" -eq 2 ]
  update --bogus
  [ "$status" -eq 2 ]
  update --apply extra
  [ "$status" -eq 2 ]
  [ ! -s "$CALL_LOG" ]
}

@test "an applied release commits the lock and leaves the worktree clean" {
  update --apply
  [ "$status" -eq 0 ]
  [ "$(lock_version)" = "$(jq -r '.tag_name | ltrimstr("v")' "$RELEASE_FIXTURE")" ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [ "$(commits)" -eq 2 ]
  [ "$(git -C "$FAKE" diff --name-only HEAD~1 HEAD)" = "$LOCK_REL" ]
  [[ "$(git -C "$FAKE" log -1 --format=%s)" == "chore(nix): update codebase-memory-mcp release to "* ]]
}

@test "a failed switch puts the old lock back and commits nothing" {
  export FAIL_SWITCH=1
  update --apply
  [ "$status" -ne 0 ]
  grep -q '^home-manager switch' "$CALL_LOG"
  [ "$(lock_version)" = 0.0.1 ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [ "$(commits)" -eq 1 ]
  refute_grep systemctl "$CALL_LOG"
}

@test "a switch that fails after activation reports potential pin and generation drift" {
  cat > "$STUBS/home-manager" <<'STUB'
#!/usr/bin/env bash
jq -r '.tag_name | ltrimstr("v")' "$RELEASE_FIXTURE" > "$INSTALLED_FILE"
exit 1
STUB
  update --apply
  [ "$status" -eq 1 ]
  [ "$(lock_version)" = 0.0.1 ]
  [ "$(cat "$INSTALLED_FILE")" = "$(jq -r '.tag_name | ltrimstr("v")' "$RELEASE_FIXTURE")" ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [[ "$output" == *"may have changed the active generation"*"home-manager generations"*"activate"* ]]
}

@test "unstaged release edits prevent apply and survive intact" {
  echo ' ' >> "$FAKE/$LOCK_REL"
  cp "$FAKE/$LOCK_REL" "$BATS_TEST_TMPDIR/edited"
  update --apply
  [ "$status" -eq 1 ]
  [[ "$output" == *"Refusing to update release.json with local edits"* ]]
  cmp "$BATS_TEST_TMPDIR/edited" "$FAKE/$LOCK_REL"
  [ "$(commits)" -eq 1 ]
  [ ! -s "$CALL_LOG" ]
}

@test "staged release edits prevent apply even if the worktree matches HEAD" {
  echo ' ' >> "$FAKE/$LOCK_REL"
  git -C "$FAKE" add -- "$LOCK_REL"
  git -C "$FAKE" show "HEAD:$LOCK_REL" > "$FAKE/$LOCK_REL"
  staged="$(git -C "$FAKE" ls-files -s -- "$LOCK_REL")"
  update --apply
  [ "$status" -eq 1 ]
  [[ "$output" == *"Refusing to update release.json with local edits"* ]]
  [ "$(git -C "$FAKE" ls-files -s -- "$LOCK_REL")" = "$staged" ]
  git -C "$FAKE" show "HEAD:$LOCK_REL" | cmp - "$FAKE/$LOCK_REL"
  [ ! -s "$CALL_LOG" ]
}

@test "a failed commit restores the pin and reports that the activated generation remains" {
  mkdir "$BATS_TEST_TMPDIR/hooks"
  git -C "$FAKE" config core.hooksPath "$BATS_TEST_TMPDIR/hooks"
  printf '#!/usr/bin/env bash\nexit 1\n' > "$BATS_TEST_TMPDIR/hooks/pre-commit"
  chmod +x "$BATS_TEST_TMPDIR/hooks/pre-commit"
  update --apply
  [ "$status" -eq 1 ]
  [ "$(lock_version)" = 0.0.1 ]
  [ "$(commits)" -eq 1 ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [ "$(cat "$INSTALLED_FILE")" = "$(jq -r '.tag_name | ltrimstr("v")' "$RELEASE_FIXTURE")" ]
  [[ "$output" == *"release.json and the active generation differ"* ]]
  [[ "$output" == *"home-manager generations"*"activate"*"--apply"* ]]
  refute_grep systemctl "$CALL_LOG"
}

@test "a mkdir lock prevents the MCP updater from taking a separate flock" {
  mkdir -p "$XDG_STATE_HOME/sys-update/lock.d"
  update --apply
  [ "$status" -eq 1 ]
  [[ "$output" == *"update is running. Nothing was changed."* ]]
  [ -d "$XDG_STATE_HOME/sys-update/lock.d" ]
  [ ! -s "$CALL_LOG" ]
}

@test "only the lock is committed, whatever else is staged" {
  printf 'x\n' > "$FAKE/other"
  git -C "$FAKE" add other
  update --apply
  [ "$status" -eq 0 ]
  [ "$(git -C "$FAKE" diff --name-only HEAD~1 HEAD)" = "$LOCK_REL" ]
  [ "$(git -C "$FAKE" status --porcelain)" = "A  other" ]
}

@test "scratch files are created outside the repository" {
  update --apply
  [ "$status" -eq 0 ]
  [ -s "$MKTEMP_LOG" ]
  refute_grep "$FAKE" "$MKTEMP_LOG"
  [ "$(ls "$FAKE/nix/packages/codebase-memory-mcp")" = release.json ]
}

@test "it stops while sys-update (or another run) holds the shared lock" {
  mkdir -p "$XDG_STATE_HOME/sys-update"
  exec 8>"$XDG_STATE_HOME/sys-update/lock"
  flock -n 8
  update --apply
  exec 8>&-
  [ "$status" -ne 0 ]
  [[ "$output" == *"Another"* ]]
  [ "$(lock_version)" = 0.0.1 ]
  [ ! -s "$CALL_LOG" ]
}

@test "an archive change at the installed version still switches before committing" {
  printf '#!/usr/bin/env bash\njq -r '"'"'"codebase-memory-mcp " + (.tag_name | ltrimstr("v"))'"'"' "$RELEASE_FIXTURE"\n' > "$STUBS/codebase-memory-mcp"
  update --apply
  [ "$status" -eq 0 ]
  grep -q '^home-manager switch' "$CALL_LOG"
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [ "$(commits)" -eq 2 ]
}

@test "sys-update refuses an active MCP update in flock and mkdir modes" {
  export OTHER_UPDATER="$FAKE/ops/update-all.sh" CONTENDER_OUTPUT="$BATS_TEST_TMPDIR/contender"
  cat > "$STUBS/curl" <<'STUB'
#!/usr/bin/env bash
if [[ "$*" == *api.github.com* ]]; then
  status=0
  bash "$OTHER_UPDATER" --apply --yes --no-pull > "$CONTENDER_OUTPUT" 2>&1 9>&- || status=$?
  [[ "$status" == 5 ]] || exit 90
  cat "$RELEASE_FIXTURE"
fi
STUB
  for mode in 0 1; do
    export SYS_UPDATE_FORCE_MKDIR_LOCK="$mode"
    update --apply
    [ "$status" -eq 0 ]
    grep -q 'another sys-update' "$CONTENDER_OUTPUT"
    [ ! -e "$XDG_STATE_HOME/sys-update/lock.d" ]
  done
}

@test "an interrupted MCP update releases its flock or mkdir lock" {
  export MCP_LOCK_OWNER="$XDG_STATE_HOME/sys-update/lock.d/owner"
  cat > "$STUBS/curl" <<'STUB'
#!/usr/bin/env bash
read -r updater _ < "$MCP_LOCK_OWNER"
kill -TERM "$updater"
STUB
  for mode in 0 1; do
    export SYS_UPDATE_FORCE_MKDIR_LOCK="$mode"
    update --apply
    [ "$status" -eq 143 ]
    [ ! -e "$MCP_LOCK_OWNER" ]
    [ ! -d "$XDG_STATE_HOME/sys-update/lock.d" ]
    if [[ "$mode" == 0 && -f "$XDG_STATE_HOME/sys-update/lock" ]]; then
      flock -n "$XDG_STATE_HOME/sys-update/lock" true
    fi
    [ "$(lock_version)" = 0.0.1 ]
  done
}

@test "codebase-memory-mcp update: interrupted during the switch -> old pin back, nothing committed, lock free" {
  cat > "$STUBS/home-manager" <<'STUB'
#!/usr/bin/env bash
jq -r .version "$LOCK_FILE" > "$SEEN"
read -r updater _ < "$XDG_STATE_HOME/sys-update/lock.d/owner"
kill -TERM "$updater"
STUB
  export LOCK_FILE="$FAKE/$LOCK_REL" SEEN="$BATS_TEST_TMPDIR/pin-during-switch"
  # Into a file: the progress ticker of the switch keeps its output open for up
  # to a second after the updater has gone, and `run` would wait for that.
  local rc=0 out="$BATS_TEST_TMPDIR/out"
  bash "$FAKE/ops/update-codebase-memory-mcp.sh" --apply >"$out" 2>&1 3>&- || rc=$?
  [ "$rc" -eq 143 ]
  [ "$(cat "$SEEN")" != 0.0.1 ]
  [ "$(lock_version)" = 0.0.1 ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [ "$(commits)" -eq 1 ]
  grep -q 'may have changed the active generation' "$out"
  [ ! -e "$XDG_STATE_HOME/sys-update/lock.d" ]
}

@test "unreadable checkout metadata stops apply before updating the pin" {
  real_git="$(command -v git)"
  cat > "$STUBS/git" <<STUB
#!/usr/bin/env bash
[[ "\$3" != rev-parse ]] || exit 128
exec "$real_git" "\$@"
STUB
  chmod +x "$STUBS/git"
  update --apply
  [ "$status" -eq 1 ]
  [[ "$output" == *"Cannot read Git metadata"* ]]
  [ "$(lock_version)" = 0.0.1 ]
  [ ! -s "$CALL_LOG" ]
}
