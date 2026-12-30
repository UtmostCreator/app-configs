#!/usr/bin/env bats
# bats file_tags=component:backup
#
# T-0002: the Syncthing helper is REPORT ONLY for conflict files. It installs
# the .stignore block, lists conflict files with resolve-by-hand guidance, and
# never deletes them (directly or through sys-update).

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  export NO_COLOR=1
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  SCRIPT="$REPO_ROOT/ops/syncthing-obsidian-stignore.sh"

  FOLDER="$BATS_TEST_TMPDIR/vault"
  OTHER="$BATS_TEST_TMPDIR/other-folder"
  mkdir -p "$FOLDER/.stfolder" "$FOLDER/notes/sub" "$OTHER"
  printf 'mine\n'  > "$FOLDER/note.md"
  printf 'a\n'     > "$FOLDER/note.sync-conflict-20260101-000000-ABCDEFG.md"
  printf 'b\n'     > "$FOLDER/notes/sub/x.sync-conflict-20260102-000000-ABCDEFG.md"
  printf 'c\n'     > "$FOLDER/notes/prefixsync-conflict-thing.md"
  printf 'd\n'     > "$FOLDER/data-sync-conflict.db"
  printf 'e\n'     > "$OTHER/keep.sync-conflict-20260103-000000-ABCDEFG.md"
  CONFLICTS=(
    "$FOLDER/note.sync-conflict-20260101-000000-ABCDEFG.md"
    "$FOLDER/notes/sub/x.sync-conflict-20260102-000000-ABCDEFG.md"
    "$FOLDER/notes/prefixsync-conflict-thing.md"
    "$FOLDER/data-sync-conflict.db"
    "$OTHER/keep.sync-conflict-20260103-000000-ABCDEFG.md"
  )
}

all_survive() {
  local f
  for f in "${CONFLICTS[@]}" "$FOLDER/note.md"; do
    [ -f "$f" ] || { echo "missing: $f"; return 1; }
  done
}

@test "--apply installs .stignore but keeps every conflict file" {
  run bash "$SCRIPT" --apply --folder "$FOLDER"
  [ "$status" -eq 0 ]
  grep -q 'BEGIN app-configs syncthing obsidian ignore' "$FOLDER/.stignore"
  all_survive
}

@test "--apply lists conflict files with resolve-by-hand guidance and no removal claim" {
  run bash "$SCRIPT" --apply --folder "$FOLDER"
  [ "$status" -eq 0 ]
  [[ "$output" == *"note.sync-conflict-20260101-000000-ABCDEFG.md"* ]]
  [[ "$output" == *"data-sync-conflict.db"* ]]
  [[ "$output" == *"resolve by hand"* ]]
  [[ "$output" != *"Removed "* ]]
  [[ "$output" != *"removed "* ]]
}

@test "dry-run keeps conflict files and does not write .stignore" {
  run bash "$SCRIPT" --folder "$FOLDER"
  [ "$status" -eq 0 ]
  [ ! -e "$FOLDER/.stignore" ]
  all_survive
}

@test "there is no delete option" {
  run bash "$SCRIPT" --apply --delete-conflicts --folder "$FOLDER"
  [ "$status" -eq 1 ]
  [[ "$output" == *"unknown argument: --delete-conflicts"* ]]
  all_survive
}

@test "syncthing-stignore: --folder given -> other folders in the Syncthing config stay untouched" {
  mkdir -p "$HOME/.config/syncthing"
  printf '<configuration><folder id="o" path="%s"/></configuration>\n' "$OTHER" >"$HOME/.config/syncthing/config.xml"
  run bash "$SCRIPT" --apply --folder "$FOLDER"
  [ "$status" -eq 0 ]
  [ -f "$OTHER/keep.sync-conflict-20260103-000000-ABCDEFG.md" ]
  [ ! -e "$OTHER/.stignore" ]
}

@test "a Syncthing config.xml that cannot be read -> stopped with its name, no folder changed; --folder still works" {
  mkdir -p "$HOME/.config/syncthing" "$HOME/Documents/___sync/obsidian"
  local config="$HOME/.config/syncthing/config.xml"
  printf '<configuration><folder id="o" path="%s"/>\n' "$OTHER" >"$config"   # cut off
  run bash "$SCRIPT" --apply
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"$config"*"--folder"* ]]
  [ ! -e "$HOME/Documents/___sync/obsidian/.stignore" ]
  [ ! -e "$OTHER/.stignore" ]
  run bash "$SCRIPT" --apply --folder "$FOLDER"
  [ "$status" -eq 0 ]
  [ -f "$FOLDER/.stignore" ]
}

@test "a .stignore of yours -> without --folder it stays and is named; with --folder a link and its rights stay" {
  mkdir -p "$HOME/.config/syncthing"
  printf '<configuration><folder id="a" path="%s"/><folder id="b" path="%s"/></configuration>\n' "$FOLDER" "$OTHER" >"$HOME/.config/syncthing/config.xml"
  printf 'my-own-rule\n' >"$HOME/rules"; chmod 640 "$HOME/rules"
  ln -s "$HOME/rules" "$FOLDER/.stignore"
  run bash "$SCRIPT" --apply
  [ "$status" -eq 0 ]
  [ "$(cat "$HOME/rules")" = my-own-rule ]
  [[ "$output" == *"left as it is"*"$FOLDER/.stignore"*"--apply --folder $FOLDER"* ]] || { echo "$output"; return 1; }
  [ -f "$OTHER/.stignore" ]
  run bash "$SCRIPT" --apply --folder "$FOLDER"
  [ "$status" -eq 0 ]
  [ -L "$FOLDER/.stignore" ]
  [ "$(stat -c %a "$HOME/rules")" = 640 ]
  grep -qx my-own-rule "$HOME/rules"
  grep -q 'BEGIN app-configs' "$HOME/rules"
}

# Run the real sys-update apply path with Syncthing folders given as arguments.
run_sys_update() {
  export SYS_UPDATE_STATE_DIR="$HOME/.local/state/sys-update"
  export HOST_PROFILE=linux-desktop
  # PRECHECK needs a Home Manager profile directory (same rule as update-all-apply.bats).
  export XDG_STATE_HOME="$HOME/.local/state"
  mkdir -p "$XDG_STATE_HOME/nix/profiles"
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  mkdir -p "$HOME/.config/syncthing"
  {
    printf '<configuration>'
    local d
    for d in "$@"; do printf '<folder id="%s" path="%s"/>' "$(basename "$d")" "$d"; done
    printf '</configuration>\n'
  } > "$HOME/.config/syncthing/config.xml"

  FAKE="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$FAKE/nix" "$FAKE/reference"
  cp -a "$REPO_ROOT/ops" "$FAKE/ops"
  printf '#!/usr/bin/env bash\nexec nix flake check "$@"\n' >"$FAKE/ops/flake-check.sh" # has its own tests (flake-check.bats)
  cp -a "$REPO_ROOT/reference/syncthing" "$FAKE/reference/syncthing"
  printf '{"nodes":{}}\n' > "$FAKE/nix/flake.lock"
  printf '{ outputs = _: { }; }\n' > "$FAKE/nix/flake.nix"
  git -C "$FAKE" init -q
  git -C "$FAKE" add -A
  git -C "$FAKE" -c user.email=t@t -c user.name=t commit -q -m init

  STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS"
  # nix-store and nix-env are stubbed too: the suite must never reach the real ones.
  # sync too: a test does not wait for the disk of this computer.
  for tool in chezmoi home-manager mise lefthook nix-store nix-env sync; do
    printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBS/$tool"
    chmod +x "$STUBS/$tool"
  done
  # PREPARE fails closed unless `nix build --print-out-paths` names a directory,
  # and ACTIVATE fails unless the switch leaves the profile on that directory.
  mkdir -p "$BATS_TEST_TMPDIR/hm-out/home-files"
  printf '#!/usr/bin/env bash\nln -sfn "%s" "%s/nix/profiles/home-manager"\nexit 0\n' \
    "$BATS_TEST_TMPDIR/hm-out" "$XDG_STATE_HOME" > "$STUBS/home-manager"
  cat > "$STUBS/nix" <<NIX
#!/usr/bin/env bash
case "\$*" in *--print-out-paths*) printf '%s\\n' "$BATS_TEST_TMPDIR/hm-out" ;; esac
exit 0
NIX
  chmod +x "$STUBS/nix"

  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup --skip-verify
}

@test "sys-update: two Syncthing folders with conflict files -> every file kept, the total of both reported" {
  mkdir -p "$OTHER/.stfolder"
  printf 'x\n' > "$OTHER/two.sync-conflict-20260104-000000-ABCDEFG.md"
  # FOLDER holds 4 conflict files, OTHER holds 2: total 6, first folder 4.
  run_sys_update "$FOLDER" "$OTHER"
  # The syncthing step must have actually run, or this proves nothing.
  [ -f "$FOLDER/.stignore" ]
  [ -f "$OTHER/.stignore" ]
  [[ "$output" == *"6 conflict file(s) kept"* ]]
  [[ "$output" != *"4 conflict file(s) kept"* ]]
  all_survive
}

@test "an old installed block with (?d) conflict rules is replaced, user rules kept" {
  cat > "$FOLDER/.stignore" <<'OLD'
# BEGIN app-configs syncthing obsidian ignore
(?d).obsidian
(?d)**.sync-conflict-*
(?d)**sync-conflict-*
(?d)**data-sync-conflict.*
# END app-configs syncthing obsidian ignore

my-own-rule
OLD
  run bash "$SCRIPT" --apply --folder "$FOLDER"
  [ "$status" -eq 0 ]
  run grep -E '^\(\?d\).*sync-conflict' "$FOLDER/.stignore"
  [ "$status" -eq 1 ]
  grep -qxF '**.sync-conflict-*' "$FOLDER/.stignore"
  grep -qxF 'my-own-rule' "$FOLDER/.stignore"
  all_survive
}

# First match wins in Syncthing, so a (?d) rule above a conflict rule would let it delete the file.
@test "an installed block with the old rule order is replaced by the new order" {
  cat > "$FOLDER/.stignore" <<'OLD'
# BEGIN app-configs syncthing obsidian ignore
(?d).obsidian
(?d).obsidian/**
**.sync-conflict-*
# END app-configs syncthing obsidian ignore
OLD
  run bash "$SCRIPT" --apply --folder "$FOLDER"
  [ "$status" -eq 0 ]
  local c d
  c="$(grep -nE '^[^#]*sync-conflict' "$FOLDER/.stignore" | tail -1 | cut -d: -f1)"
  d="$(grep -nE '^\(\?d\)' "$FOLDER/.stignore" | head -1 | cut -d: -f1)"
  [ -n "$c" ]
  [ -n "$d" ]
  [ "$c" -lt "$d" ]
}

@test "syncthing-stignore: the managed block has no END line -> the rules below it are kept" {
  printf '%s\n' '# BEGIN app-configs syncthing obsidian ignore' '(?d).obsidian' '' '/private-folder' >"$FOLDER/.stignore"
  run bash "$SCRIPT" --apply --folder "$FOLDER"
  [ "$status" -eq 0 ]
  grep -qxF '/private-folder' "$FOLDER/.stignore"
  cp "$FOLDER/.stignore" "$BATS_TEST_TMPDIR/first"
  run bash "$SCRIPT" --apply --folder "$FOLDER"
  cmp "$BATS_TEST_TMPDIR/first" "$FOLDER/.stignore"
}
