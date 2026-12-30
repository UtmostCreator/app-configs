#!/usr/bin/env bats
# bats file_tags=component:niri,niri-trial
# TODO(niri-trial): pending test and removal, see T-0032.

# `run` switches errexit off, while the service runs setup_login with it on.
strict() { (set -euo pipefail; "$@"); }

setup() {
  source "$BATS_TEST_DIRNAME/../../nix/hosts/linux-niri/scripts/first-login.sh"
  export HOME="$BATS_TEST_TMPDIR/home"
  kit="$BATS_TEST_TMPDIR/kit"
  source_repo="$BATS_TEST_TMPDIR/source"
  mkdir -p "$HOME/Projects" "$HOME/Documents" "$kit" "$source_repo" "$HOME/.nix-profile/bin"
  export PATH="$HOME/.nix-profile/bin:$PATH" GIT_CONFIG_GLOBAL=/dev/null
  git -C "$source_repo" init -q -b main
  git -C "$source_repo" -c user.name=test -c user.email=test@example.invalid commit -q --allow-empty -m fixture
  rev=$(git -C "$source_repo" rev-parse HEAD)
  printf '%s\n' "$rev" > "$kit/install-revision"
  git -C "$source_repo" bundle create "$kit/install.bundle" main
  runner=(setup_login "$kit")
  report="$HOME/Documents/app-configs-setup"
  checkout="$HOME/Projects/app-configs"
  # Production checks root ownership; the last test covers that check. The Git
  # contents here are real fixtures.
  trusted_receipt() { [[ -f $1 && ! -L $1 ]]; }
  app-configs-verify-first-boot() { [[ ${unsafe:-0} == 0 ]]; }
  app-configs-seed-shell() { [[ $1 == "$kit/install.bundle" && $2 == "$rev" ]]; }
  for tool in chezmoi mise lefthook; do
    ln -s "$(type -P true)" "$HOME/.nix-profile/bin/$tool"
  done
}

@test "restores a main bundle offline; a repeat login keeps edits and writes no second report" {
  run strict "${runner[@]}"
  [ "$status" -eq 0 ]
  [ "$(git -C "$checkout" rev-parse HEAD)" = "$rev" ]
  [ "$(git -C "$checkout" remote get-url origin)" = https://github.com/UtmostCreator/app-configs.git ]
  [ "$(git -C "$checkout" config branch.main.merge)" = refs/heads/main ]
  [ "$(stat -c %a "$report")" = 700 ]
  [ "$(stat -c %a "$report/Latest/Summary.txt")" = 600 ]
  [ "$(stat -c %a "$report/Latest/Details.log")" = 600 ]
  grep -Fq 'RESULT  Automatic steps passed' "$report/Latest/Summary.txt"
  first=$(readlink "$report/Latest")
  git -C "$checkout" switch -qc local
  echo work > "$checkout/progress"
  run strict "${runner[@]}"
  [ "$status" -eq 0 ]
  [ "$first" = "$(readlink "$report/Latest")" ]
  [ "$(find "$report" -maxdepth 1 -name 'run-*' | wc -l)" -eq 1 ]
  [ "$(git -C "$checkout" branch --show-current)" = local ]
  [ "$(cat "$checkout/progress")" = work ]
}

@test "after a passed report, a checkout that went missing is restored with a new report" {
  run strict "${runner[@]}"
  [ "$status" -eq 0 ]
  first=$(readlink "$report/Latest")
  mv "$checkout" "$BATS_TEST_TMPDIR/lost"
  run strict "${runner[@]}"
  [ "$status" -eq 0 ]
  [ "$(git -C "$checkout" rev-parse HEAD)" = "$rev" ]
  [ "$first" != "$(readlink "$report/Latest")" ]
  [ -s "$report/$first/Summary.txt" ]
}

@test "after a passed report, a checkout that broke is reported as failed and left alone" {
  run strict "${runner[@]}"
  [ "$status" -eq 0 ]
  mv "$checkout" "$BATS_TEST_TMPDIR/lost"
  for kind in empty-folder dangling-link; do
    if [ "$kind" = empty-folder ]; then mkdir "$checkout"; else rmdir "$checkout"; ln -s "$BATS_TEST_TMPDIR/nowhere" "$checkout"; fi
    run strict "${runner[@]}"
    [ "$status" -eq 1 ] || { echo "$kind: $status $output"; return 1; }
    grep -q '^FAIL  Restore missing checkout' "$report/Latest/Summary.txt" || { echo "$kind: no FAIL line"; return 1; }
    # The next kind starts from a passed report again.
    ln -sfnT "$(basename "$(dirname "$(grep -lFx 'RESULT  Automatic steps passed' "$report"/run-*/Summary.txt | head -n1)")")" "$report/Latest"
  done
  [ -L "$checkout" ]
}

@test "a report that failed is written again at the next login" {
  type() { if [[ $* == '-P mise' ]]; then return 1; fi; builtin type "$@"; }
  run strict "${runner[@]}"
  [ "$status" -ne 0 ]
  first=$(readlink "$report/Latest")
  grep -Fq 'RESULT  Review failed steps before updating' "$report/$first/Summary.txt"
  unset -f type
  run strict "${runner[@]}"
  [ "$status" -eq 0 ]
  [ "$first" != "$(readlink "$report/Latest")" ]
  grep -Fq 'RESULT  Automatic steps passed' "$report/Latest/Summary.txt"
}

@test "restores the HEAD-only offline bundle from the manual installation" {
  git -C "$source_repo" bundle create "$kit/legacy.bundle" HEAD
  mv "$kit/legacy.bundle" "$kit/install.bundle"
  run strict "${runner[@]}"
  [ "$status" -eq 0 ]
  [ "$(git -C "$checkout" rev-parse HEAD)" = "$rev" ]
}

@test "mismatched receipt yields a visible failure without publishing a checkout" {
  printf '%040d\n' 1 > "$kit/install-revision"
  run strict "${runner[@]}"
  [ "$status" -ne 0 ]
  [ ! -e "$checkout" ]
  grep -Fq 'FAIL  Restore the matching' "$report/Latest/Summary.txt"
}

@test "failed root health gate precedes report and checkout writes" {
  unsafe=1
  run strict "${runner[@]}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  Storage preflight"* ]]
  [ ! -e "$report" ]
  [ ! -e "$checkout" ]
}

@test "refuses linked report parent and preserves occupied checkout destination" {
  rmdir "$HOME/Documents"
  ln -s "$kit" "$HOME/Documents"
  run strict "${runner[@]}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Review the type and ownership of Documents"* ]]
  [ ! -e "$kit/app-configs-setup" ]
  unlink "$HOME/Documents"
  mkdir "$HOME/Documents" "$checkout"
  touch "$checkout/keep"
  run strict "${runner[@]}"
  [ "$status" -ne 0 ]
  [ -f "$checkout/keep" ]
  [ ! -e "$checkout/.git" ]
  grep -q '^FAIL  Restore missing checkout' "$report/Latest/Summary.txt"
}

@test "preserves an unrelated Latest link and its destination" {
  mkdir -m 700 "$report"
  ln -s "$kit" "$report/Latest"
  run strict "${runner[@]}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Latest points outside the report folder"* ]]
  [ "$(readlink "$report/Latest")" = "$kit" ]
  [ ! -e "$kit/Summary.txt" ]
}

@test "a tool the generation should supply is reported as missing and never installed" {
  unlink "$HOME/.nix-profile/bin/mise"
  # This computer may have mise elsewhere on PATH. Hide only that tool.
  type() { if [[ $* == '-P mise' ]]; then return 1; fi; builtin type "$@"; }
  nix() { echo called > "$BATS_TEST_TMPDIR/nix-called"; }
  run strict "${runner[@]}"
  [ "$status" -ne 0 ]
  [ ! -e "$BATS_TEST_TMPDIR/nix-called" ]
  grep -Fq 'FAIL  mise available to user' "$report/Latest/Summary.txt"
  grep -Fq 'RESULT  Review failed steps before updating' "$report/Latest/Summary.txt"
  grep -Fq 'PASS  chezmoi available to user' "$report/Latest/Summary.txt"
}

@test "includes only allowlisted stage timings in the ordinary user detail log" {
  printf '%s\n' '2026-11-24T20:00:00Z elapsed=120s stage=07/08 verified' \
    'unreviewed fixture output' > "$kit/install-stages"
  run strict "${runner[@]}"
  [ "$status" -eq 0 ]
  grep -Fq 'elapsed=120s stage=07/08 verified' "$report/Latest/Details.log"
  ! grep -Fq 'unreviewed fixture' "$report/Latest/Details.log"
}

@test "honours an existing linked Git worktree in the projects folder" {
  git -C "$source_repo" worktree add -q -b local "$checkout"
  run strict "${runner[@]}"
  [ "$status" -eq 0 ]
  [ -f "$checkout/.git" ]
  [ "$(git -C "$checkout" branch --show-current)" = local ]
  grep -Fq 'PASS  Restore missing checkout or preserve existing checkout' "$report/Latest/Summary.txt"
}

@test "every refusal of the report folder says why" {
  mkdir -m 755 "$report"
  run strict "${runner[@]}"
  [ "$status" -ne 0 ]
  [[ "$output" == *"FAIL  First-login setup"*"mode 700"* ]]
  rmdir "$report"; ln -s "$kit" "$report"
  run strict "${runner[@]}"
  [ "$status" -ne 0 ]
  [[ "$output" == *"FAIL  First-login setup"*"link"* ]]
}

@test "first login: an installation record that another user can change -> not trusted" {
  # A fresh shell: setup replaced the function under test.
  trusted() {
    # shellcheck disable=SC2016
    run env FOLDER="$1" FILE="$2" RECEIPT="${3:-$kit/install-revision}" bash -c '
      source "$1"
      stat() { if [[ ${!#} == "$RECEIPT" ]]; then echo "$FILE"; else echo "$FOLDER"; fi; }
      trusted_receipt "$RECEIPT"' _ \
      "$BATS_TEST_DIRNAME/../../nix/hosts/linux-niri/scripts/first-login.sh"
  }
  trusted '0 755' '0 444'
  [ "$status" -eq 0 ]
  trusted '0 755' '1000 444'
  [ "$status" -eq 1 ]
  trusted '0 755' '0 664'
  [ "$status" -eq 1 ]
  trusted '1000 755' '0 444'
  [ "$status" -eq 1 ]
  trusted '0 777' '0 444'
  [ "$status" -eq 1 ]
  ln -s "$kit/install-revision" "$kit/linked"
  trusted '0 755' '0 444' "$kit/linked"
  [ "$status" -eq 1 ]
}
