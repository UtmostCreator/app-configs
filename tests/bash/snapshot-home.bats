#!/usr/bin/env bats
# bats file_tags=component:backup,risk:critical
#
# ops/snapshot-home.sh must fail closed: it is the only way back before an
# apply, so "success with nothing captured" is worse than an error.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  export HOME="$BATS_TEST_TMPDIR/home"
  export DOTFILES_SNAPSHOT_ROOT="$BATS_TEST_TMPDIR/snap root"
  mkdir -p "$HOME"
  STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS"
  export MANAGED_FILE="$BATS_TEST_TMPDIR/managed.txt"
  : > "$MANAGED_FILE"
  cat > "$STUBS/chezmoi" <<'STUB'
#!/usr/bin/env bash
# CHEZMOI_UNCONFIGURED=1 (sourceDir not persisted): every subcommand but a plain
# source-path fails without --source=<repo>; source-path answers like real
# chezmoi (the default path, rc 0, directory missing).
if [[ "${CHEZMOI_UNCONFIGURED:-0}" == 1 && "$*" != *--source=* ]]; then
  [[ "$*" == source-path ]] && { echo "$HOME/.local/share/chezmoi"; exit 0; }
  echo "chezmoi: stat $HOME/.local/share/chezmoi: no such file or directory" >&2; exit 1
fi
args=(); for a in "$@"; do [[ "$a" == --source=* ]] || args+=("$a"); done
case "${args[*]}" in
  source-path) echo "$HOME/.local/share/chezmoi" ;;
  "managed --include files,symlinks")
    [[ "${CHEZMOI_FAIL:-0}" == 1 ]] && { echo "chezmoi: boom" >&2; exit 1; }
    cat "$MANAGED_FILE" ;;
  *) echo "chezmoi stub: unexpected call: $*" >&2; exit 64 ;;
esac
STUB
  chmod +x "$STUBS/chezmoi"
}

snap() { run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/snapshot-home.sh" "$@"; }

@test "chezmoi managed failure makes the snapshot fail" {
  CHEZMOI_FAIL=1 snap
  [ "$status" -eq 1 ]
  [[ "$output" == *"chezmoi managed failed"* ]]
  [[ "$output" != *"Snapshot complete"* ]]
}

@test "snapshot-home: one file cannot be copied -> fails, names it and claims no snapshot" {
  [ "$(id -u)" -ne 0 ] || skip "root can read every file"
  mkdir -p "$HOME/.config/app"
  echo ok > "$HOME/.config/app/first"; echo locked > "$HOME/.config/app/second"
  chmod 000 "$HOME/.config/app/second"
  printf '.config/app/first\n.config/app/second\n' > "$MANAGED_FILE"
  snap --print-dir
  chmod 600 "$HOME/.config/app/second"
  [ "$status" -eq 1 ]
  [[ "$output" == *"copy failed: $HOME/.config/app/second"* ]]
  [[ "$output" != *"Snapshot complete"* ]]
  [[ "${lines[-1]}" == *"[ERROR]"* ]]
}

@test "snapshot-home: a folder that cannot be searched -> fails, does not call its files missing" {
  [ "$(id -u)" -ne 0 ] || skip "root can search every folder"
  mkdir -p "$HOME/.config/app/sub"
  echo mine > "$HOME/.config/app/sub/f"
  echo .config/app/sub/f > "$MANAGED_FILE"
  chmod 600 "$HOME/.config/app"
  snap --print-dir
  chmod 700 "$HOME/.config/app"
  [ "$status" -eq 1 ]
  [[ "$output" == *"copy failed: $HOME/.config/app/sub/f"* ]]
  [[ "$output" != *"Snapshot complete"* ]]
}

@test "T-0009: an unconfigured chezmoi is asked with --source=<repo>, so the snapshot succeeds" {
  echo dotfile > "$MANAGED_FILE"; echo hi > "$HOME/dotfile"
  CHEZMOI_UNCONFIGURED=1 snap --print-dir
  [ "$status" -eq 0 ]
  [ "$(cat "${lines[-1]}/dotfile")" = hi ]
}

@test "an empty managed list is a legitimate success" {
  snap --print-dir
  [ "$status" -eq 0 ]
  grep -qx 'copied: 0' "${lines[-1]}/MANIFEST.txt"
}

@test "dangling symlinks are captured" {
  ln -s /nonexistent/target "$HOME/dangling"
  echo dangling > "$MANAGED_FILE"
  out="$(env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/snapshot-home.sh" --print-dir 2>/dev/null)"
  [ -L "$out/dangling" ]
  grep -q -- '^- dangling$' "$out/MANIFEST.txt"
}

@test "a same-second collision never reuses an existing snapshot directory" {
  # Deterministic: pin the clock so every run computes the same stamp.
  cat > "$STUBS/date" <<'STUB'
#!/usr/bin/env bash
echo 20200101T000000Z
STUB
  chmod +x "$STUBS/date"
  echo f > "$HOME/f"
  echo f > "$MANAGED_FILE"
  mkdir -p "$DOTFILES_SNAPSHOT_ROOT/20200101T000000Z"
  echo precious > "$DOTFILES_SNAPSHOT_ROOT/20200101T000000Z/MANIFEST.txt"
  a="$(env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/snapshot-home.sh" --print-dir 2>/dev/null)"
  b="$(env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/snapshot-home.sh" --print-dir 2>/dev/null)"
  [ "$a" != "$b" ]
  [ "$a" != "$DOTFILES_SNAPSHOT_ROOT/20200101T000000Z" ]
  [ "$(cat "$DOTFILES_SNAPSHOT_ROOT/20200101T000000Z/MANIFEST.txt")" = precious ]
  [ -f "$a/MANIFEST.txt" ]
  [ -f "$b/MANIFEST.txt" ]
}

@test "a relative DOTFILES_SNAPSHOT_ROOT still yields an absolute printed dir" {
  echo f > "$HOME/f"
  echo f > "$MANAGED_FILE"
  cd "$BATS_TEST_TMPDIR"
  out="$(env PATH="$STUBS:$PATH" DOTFILES_SNAPSHOT_ROOT=rel/snaps bash "$REPO_ROOT/ops/snapshot-home.sh" --print-dir 2>/dev/null)"
  [[ "$out" == /* ]]
  [ -f "$out/MANIFEST.txt" ]
}

@test "--print-dir prints only the absolute dir on stdout, even with spaces" {
  echo f > "$HOME/f"
  echo f > "$MANAGED_FILE"
  out="$(env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/snapshot-home.sh" --print-dir 2>/dev/null)"
  [[ "$out" == "$DOTFILES_SNAPSHOT_ROOT"/* ]]
  [ "$(printf '%s\n' "$out" | wc -l)" -eq 1 ]
  [ -f "$out/f" ]
}

@test "without the flag the human output is unchanged" {
  echo f > "$HOME/f"
  echo f > "$MANAGED_FILE"
  snap
  [ "$status" -eq 0 ]
  [[ "$output" == *"Snapshot complete: 1 copied"* ]]
  [[ "$output" == *"Snapshot dir: "* ]]
}

@test "an unknown argument is rejected with exit 2" {
  snap --bogus
  [ "$status" -eq 2 ]
}

@test "extra arguments are rejected with exit 2" {
  snap --print-dir extra
  [ "$status" -eq 2 ]
}

@test "restoring a snapshot leaves private folders and the home folder private" {
  umask 022
  mkdir -p "$HOME/.config/my app"
  echo f > "$HOME/.config/my app/f"
  chmod 700 "$HOME/.config/my app" "$HOME"
  chmod 750 "$HOME/.config"
  echo '.config/my app/f' > "$MANAGED_FILE"
  snap --print-dir
  [ "$status" -eq 0 ]
  cp -a "${lines[-1]}/." "$HOME/"
  [ -n "$(find "$HOME" -prune -perm 700)" ]
  [ -n "$(find "$HOME/.config" -prune -perm 750)" ]
  [ -n "$(find "$HOME/.config/my app" -prune -perm 700)" ]
}

@test "a dangling link or a file where a managed folder belongs is captured" {
  mkdir -p "$HOME/.config"
  ln -s /nonexistent/nvim "$HOME/.config/nvim"
  echo mine > "$HOME/.tool"
  # Real chezmoi replaces both with a folder on apply.
  printf '%s\n' .config/nvim/init.lua .config/nvim/lua/a.lua .tool/conf .absent/conf > "$MANAGED_FILE"
  snap --print-dir
  [ "$status" -eq 0 ]
  dir="${lines[-1]}"
  [ "$(readlink "$dir/.config/nvim")" = /nonexistent/nvim ]
  [ "$(cat "$dir/.tool")" = mine ]
  grep -qx -- '- .config/nvim' "$dir/MANIFEST.txt"
  grep -qx 'copied: 2' "$dir/MANIFEST.txt"
  grep -qx 'missing on host (nothing to back up): 2' "$dir/MANIFEST.txt"
}

# After a power cut in a guest, every copy of the last snapshot was an empty file.
@test "the copies and the list are written to the disk before the snapshot is called complete" {
  echo mine >"$HOME/.a"; echo .a >"$MANAGED_FILE"
  printf '#!/usr/bin/env bash\nfor last; do :; done\ncat "$last/.a" >"%s"; exit "${SYNC_EXIT:-0}"\n' "$BATS_TEST_TMPDIR/written" >"$STUBS/sync"
  chmod +x "$STUBS/sync"
  snap
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/written")" = mine ]
  [[ "$output" != *"not yet on the disk"* ]]
  export SYNC_EXIT=1
  snap
  [ "$status" -eq 0 ]
  [[ "$output" == *"not yet on the disk"* ]]
}

@test "a folder of yours where the repository has a file -> refused before every apply, all are named, no snapshot is claimed" {
  mkdir -p "$HOME/.tool rc" "$HOME/.config/x" "$HOME/real"
  ln -s "$HOME/real" "$HOME/.linked"
  printf '%s\n' '.tool rc' .config/x .linked .missing > "$MANAGED_FILE"
  snap --print-dir
  [ "$status" -eq 1 ]
  [[ "$output" == *"~/.tool rc ~/.config/x."* ]]
  [[ "$output" != *".linked"* && "$output" != *"Snapshot complete"* ]]
  [ -z "$(ls -A "$DOTFILES_SNAPSHOT_ROOT")" ]
}
