#!/usr/bin/env bats
# bats file_tags=component:cleanup,risk:critical
# sys-cleanup --gc keeps recovery points (ADR-0063). Everything here is made
# up: profiles, store, /run and /boot are folders of the test, nix is a stub.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  T="$BATS_TEST_TMPDIR"
  export NO_COLOR=1 HOME="$T/home" STUB_LOG="$T/calls.log"
  export NIX_STATE_DIR="$T/nix" APP_CONFIGS_RUN_DIR="$T/run" APP_CONFIGS_BOOT_DIR="$T/boot"
  export SYS_UPDATE_STATE_DIR="$HOME/.local/state/sys-update"
  export LOCK_LIB="$REPO_ROOT/ops/lib/state-lock.sh"
  export XDG_CACHE_HOME="$HOME/.cache"
  unset XDG_STATE_HOME XDG_CONFIG_HOME PROTECT_HM_GENERATIONS KEEP_DAYS
  HM="$HOME/.local/state/nix/profiles/home-manager"
  SYS="$NIX_STATE_DIR/profiles/system"
  KEEP="$HOME/.config/app-configs/keep-generations"
  STUBS="$T/bin"
  mkdir -p "${HM%/*}" "${SYS%/*}" "${KEEP%/*}" "$STUBS" "$T/store" "$APP_CONFIGS_RUN_DIR"
  : >"$STUB_LOG"
  for tool in nix mise npm home-manager docker nix-collect-garbage; do
    printf '#!/usr/bin/env bash\necho "%s $*" >>"$STUB_LOG"\n' "$tool" >"$STUBS/$tool"
  done
  # A change by another process, between the preview and the removal.
  echo '[[ -z "${CHANGE:-}" ]] || eval "$CHANGE"' >>"$STUBS/nix"
  cat >"$STUBS/nix-env" <<'STUB'
#!/usr/bin/env bash
echo "nix-env $*" >>"$STUB_LOG"
[[ "$1 $3" == "--profile --delete-generations" ]] || exit 9
if [[ "${VERIFY_LOCK:-0}" == 1 ]]; then
  # A separate updater must be refused while the removal command runs.
  bash -c 'source "$LOCK_LIB"; acquire_state_lock "$SYS_UPDATE_STATE_DIR" competing-update' 9>&-
  [[ $? == 5 ]] || exit 9
fi
[[ "${FAIL_NIX_ENV:-0}" == 0 ]] || exit 1
for id in "${@:4}"; do rm "$2-$id-link"; done
STUB
  chmod +x "$STUBS"/*
}

# versions PROFILE CURRENT ID...
versions() {
  local profile="$1" current="$2" id; shift 2
  for id in "$@"; do
    mkdir -p "$T/store/${profile##*/}-$id"
    ln -sfn "$T/store/${profile##*/}-$id" "$profile-$id-link"
  done
  ln -sfn "${profile##*/}-$current-link" "$profile"
}
# record KIND ID WORD
record() { echo "$1 $2 $3 $T/store/$1-$2" >>"$KEEP"; }
gc() { run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/cleanup.sh" --gc "$@" </dev/null; }
left() { local l; for l in "$1"-*-link; do l="${l%-link}"; echo "${l##*-}"; done | sort -n | tr '\n' ' '; }
says() { [[ "$output" == *"$1"* ]] || { echo "missing: $1"; echo "$output"; return 1; }; }
nothing_removed() { run grep -q '^nix-env' "$STUB_LOG"; [ "$status" -eq 1 ]; }
no_gc() { run grep -q '^nix-collect-garbage' "$STUB_LOG"; [ "$status" -eq 1 ]; }
six() { versions "$HM" 122 117 118 119 120 121 122; record home-manager 121 verified; record home-manager 120 verified; record home-manager 117 protected; }

@test "only the versions without a reason to stay are removed, by exact number" {
  six
  gc --apply --yes
  [ "$status" -eq 0 ]
  [ "$(left "$HM")" = "117 120 121 122 " ]
  [ "$(grep '^nix-env' "$STUB_LOG")" = "nix-env --profile $HM --delete-generations 119 118" ]
  says "KEEP    122  current"
  says "KEEP    121  verified"
  says "KEEP    117  protected"
  says "REMOVE  119"
  says "Removed 2 Home Manager versions: 119 118"
}

@test "the preview shows the same decisions and changes nothing" {
  six
  for args in '' '--yes' '--apply --dry-run' '--dry-run --apply --yes'; do
    # shellcheck disable=SC2086
    gc $args
    [ "$status" -eq 0 ]
    says "REMOVE  118"
    says "nothing was changed"
    [ "$(left "$HM")" = "117 118 119 120 121 122 " ]
  done
  [ ! -s "$STUB_LOG" ] || { run grep -vx 'home-manager generations\|docker .*' "$STUB_LOG"; [ -z "$output" ]; }
}

@test "no rule uses age, and store clean-up runs separately without options" {
  six
  touch -h -t 202001010000 "$HM"-*-link
  gc --apply --yes
  grep -qx 'nix-collect-garbage ' "$STUB_LOG"
  run grep -E 'older-than|expire|--delete-old|wipe-history| -d' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

@test "one or two versions are all kept, and it says that protection is low" {
  versions "$HM" 122 122
  gc --apply --yes
  [ "$status" -eq 0 ]
  says "WARN  Too few recovery generations meet the protection requirements."
  says "REMOVE  none"
  versions "$HM" 122 121; record home-manager 121 verified
  gc --apply --yes
  [ "$(left "$HM")" = "121 122 " ]
  nothing_removed
}

@test "without two earlier verified versions nothing is removed, however many exist" {
  versions "$HM" 9 1 2 3 4 5 6 7 8 9
  record home-manager 9 verified; record home-manager 7 verified
  gc --apply --yes
  [ "$status" -eq 0 ]
  says "1 earlier verified"
  says "$KEEP"
  [ "$(left "$HM")" = "1 2 3 4 5 6 7 8 9 " ]
  nothing_removed
}

@test "the current version stays when it is not the newest, and so do the newer ones" {
  versions "$HM" 5 1 2 3 4 5 6 7 8 9
  record home-manager 3 verified; record home-manager 4 verified
  gc --apply --yes
  [ "$(left "$HM")" = "3 4 5 6 7 8 9 " ]
  says "KEEP    5  current"
}

@test "after going back, the two versions before the current one stay (ADR-0063)" {
  versions "$HM" 5 1 2 3 4 5 6 7 8 9
  record home-manager 1 protected; record home-manager 1 verified; record home-manager 2 verified
  gc --apply --yes
  [ "$status" -eq 0 ]
  says "KEEP    4  before the current one"
  says "KEEP    3  before the current one"
  [ "$(left "$HM")" = "1 2 3 4 5 6 7 8 9 " ]
}

@test "a verified version newer than the current one is not an earlier recovery point" {
  versions "$HM" 5 1 2 3 4 5 6 7 8 9
  record home-manager 4 verified; record home-manager 7 verified
  gc --apply --yes
  says "1 earlier verified"
  nothing_removed
}

@test "a versions folder that cannot be read is a failure, not an empty list" {
  [ "$(id -u)" -ne 0 ] || skip "root can read every folder"
  six
  chmod 000 "${HM%/*}"
  gc --apply --yes
  chmod 700 "${HM%/*}"
  [ "$status" -eq 1 ]
  says "cannot read"
  nothing_removed; no_gc
}

@test "an unverified newest version does not count as a recovery point" {
  versions "$HM" 9 1 2 3 4 5 6 7 8 9
  record home-manager 2 verified; record home-manager 3 verified
  gc --apply --yes
  [ "$(left "$HM")" = "2 3 7 8 9 " ]
  says "KEEP    8  before the current one"
}

@test "the last verified version and three more verified ones stay (ADR-0063)" {
  versions "$HM" 12 1 2 3 4 5 6 7 8 9 10 11 12
  for id in 1 2 3 4 5 6; do record home-manager $id verified; done
  gc --apply --yes
  [ "$(left "$HM")" = "3 4 5 6 10 11 12 " ]
  # The records of removed versions stay in the file and do no harm.
  gc --apply --yes
  [ "$status" -eq 0 ]
  [ "$(left "$HM")" = "3 4 5 6 10 11 12 " ]
}

@test "versions protected by a flag or the environment stay" {
  six
  PROTECT_HM_GENERATIONS=119 gc --apply --yes --protect-hm-generation 0118
  [ "$status" -eq 0 ]
  [ "$(left "$HM")" = "117 118 119 120 121 122 " ]
  PROTECT_HM_GENERATIONS=$'118\t119\n117' gc --apply --yes
  [ "$(left "$HM")" = "117 118 119 120 121 122 " ]
  gc --apply --yes --protect-hm-generation 99
  [ "$status" -eq 1 ]
  says "protected version 99 is missing"
  nothing_removed
}

@test "the running and the booted system stay, and system versions are never removed here" {
  six
  versions "$SYS" 20 11 12 13 14 15 16 17 18 19 20
  record system 16 verified; record system 17 verified
  ln -s "$T/store/system-12" "$APP_CONFIGS_RUN_DIR/booted-system"
  ln -s "$T/store/system-13" "$APP_CONFIGS_RUN_DIR/current-system"
  gc --apply --yes
  [ "$status" -eq 0 ]
  says "KEEP    20  current"
  says "KEEP    12  booted"
  says "KEEP    13  running"
  says "ELIGIBLE  15"
  says "This command never removes system versions."
  [ "$(left "$SYS")" = "11 12 13 14 15 16 17 18 19 20 " ]
  [ "$(left "$HM")" = "117 120 121 122 " ]
}

@test "system and Home Manager are judged apart: a weak system does not decide for the other" {
  six
  versions "$SYS" 17 17
  gc --apply --yes
  [ "$status" -eq 0 ]
  says "WARN  Too few recovery generations meet the protection requirements."
  [ "$(left "$HM")" = "117 120 121 122 " ]
}

# refuses CHANGE REASON NEXT: after CHANGE nothing is removed or collected, and
# the message gives the reason and what to do.
refuses() {
  six
  eval "$1"
  gc --apply --yes
  [ "$status" -eq 1 ] || { echo "accepted: $1"; echo "$output"; return 1; }
  says "FAIL  Home Manager — recovery protection requirements not met: "; says "$2"; says "$3"
  says "Home Manager generation removal blocked. Garbage collection skipped."
  nothing_removed; no_gc
}

@test "refused: no current version" {
  refuses 'rm "$HM"' 'cannot tell which version is current' 'home-manager generations'
}

@test "refused: a current link to somewhere else" {
  refuses 'ln -sfn elsewhere "$HM"' 'cannot tell which version is current' 'home-manager generations'
}

@test "refused: a version without a number" {
  refuses 'ln -s x "$HM-abc-link"' 'unexpected entry' 'look at it'
}

@test "refused: a current version that is not in the list" {
  refuses 'rm "$HM-122-link"' 'is not in the list' 'home-manager generations'
}

@test "refused: a record without a path" {
  refuses 'echo "home-manager 121" >>"$KEEP"' 'is not valid' 'correct that line'
}

@test "refused: a record without a number" {
  refuses 'echo "home-manager x verified /p" >>"$KEEP"' 'is not valid' 'correct that line'
}

@test "refused: a record of an unknown kind" {
  refuses 'echo "other 1 verified /p" >>"$KEEP"' 'is not valid' 'correct that line'
}

@test "refused: a record with an unknown word" {
  refuses 'echo "home-manager 121 maybe /p" >>"$KEEP"' 'is not valid' 'correct that line'
}

@test "refused: a missing protected version" {
  refuses 'rm "$HM-117-link"' 'protected version 117 is missing' 'keep-generations'
}

@test "refused: a protected version without files" {
  refuses 'rm -r "$T/store/home-manager-117"' 'the files of version 117 are gone' 'do not remove'
}

@test "refused: a number that now means another version" {
  refuses 'ln -sfn "$T/store/home-manager-118" "$HM-117-link"' 'is not the one recorded' 'correct that line'
}

@test "refused: a missing verified version" {
  refuses 'rm "$HM-121-link"' 'verified version 121 is missing' 'keep-generations'
}

@test "a verified version that vanished between others stops the removal" {
  versions "$HM" 9 1 2 3 4 5 6 7 8 9
  for id in 3 4 5; do record home-manager $id verified; done
  rm "$HM-4-link"
  gc --apply --yes
  [ "$status" -eq 1 ]
  says "verified version 4 is missing"
  nothing_removed; no_gc
}

@test "a verified version removed by this rule is no gap, also when an older one is protected" {
  versions "$HM" 12 1 2 3 4 5 6 7 8 9 10 11 12
  for id in 1 2 3 4 5 6; do record home-manager $id verified; done
  record home-manager 1 protected
  gc --apply --yes
  [ "$(left "$HM")" = "1 3 4 5 6 10 11 12 " ]
  gc --apply --yes
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "a protected system without a boot entry is reported, and store files stay" {
  six
  versions "$SYS" 20 17 18 19 20
  record system 17 protected; record system 18 verified; record system 19 verified
  mkdir -p "$APP_CONFIGS_BOOT_DIR/loader/entries"
  touch "$APP_CONFIGS_BOOT_DIR/loader/entries/nixos-generation-"{170,18,19+3,20}.conf
  gc --apply --yes
  [ "$status" -eq 1 ]
  says "FAIL  System — recovery protection requirements not met: version 17 has no boot entry"
  says "do not restart"
  no_gc
  # Home Manager is judged by its own list.
  [ "$(left "$HM")" = "117 120 121 122 " ]
}

@test "a protected system with a boot entry is fine" {
  versions "$SYS" 20 17 18 19 20
  record system 17 protected; record system 18 verified; record system 19 verified
  mkdir -p "$APP_CONFIGS_BOOT_DIR/loader/entries"
  touch "$APP_CONFIGS_BOOT_DIR/loader/entries/nixos-generation-"{17,18,19+3,20}.conf
  gc --apply --yes
  [ "$status" -eq 0 ]
  says "KEEP    17  protected"
}

@test "a running system that is only being tested keeps the store files" {
  six
  versions "$SYS" 20 18 19 20
  mkdir "$T/store/tested"; ln -s "$T/store/tested" "$APP_CONFIGS_RUN_DIR/current-system"
  gc --apply --yes
  [ "$status" -eq 1 ]
  says "the running system is not in the list of versions"
  says "nixos-rebuild test"
  no_gc
  [ "$(left "$HM")" = "117 120 121 122 " ]
}

@test "an unlisted booted system blocks both generation removal and collection" {
  six
  versions "$SYS" 20 18 19 20
  mkdir "$T/store/unlisted-boot"
  ln -s "$T/store/unlisted-boot" "$APP_CONFIGS_RUN_DIR/booted-system"
  gc --apply --yes
  [ "$status" -eq 1 ]
  says "the booted system is not in the list of versions"
  nothing_removed
  no_gc
}

@test "boot entries that cannot be read are reported, not assumed" {
  [ "$(id -u)" -ne 0 ] || skip "root can read every folder"
  six; versions "$SYS" 17 17
  # An entry for another version only: if it could be read, 17 would have none.
  mkdir -p "$APP_CONFIGS_BOOT_DIR/loader/entries"
  touch "$APP_CONFIGS_BOOT_DIR/loader/entries/nixos-generation-16.conf"
  chmod 000 "$APP_CONFIGS_BOOT_DIR"
  gc
  chmod 700 "$APP_CONFIGS_BOOT_DIR"
  [ "$status" -eq 0 ]
  says "WARN  Boot entries were not checked"
}

# changes CHANGE: CHANGE happens after the preview.
changes() {
  six
  export HM KEEP T CHANGE="$1"
  gc --apply --yes
  [ "$status" -eq 1 ] || { echo "accepted: $1"; echo "$output"; return 1; }
  says "changed after the preview"; says "Re-run cleanup"
  nothing_removed; no_gc
}

@test "refused, also with --yes: a version disappears after the preview" {
  changes 'rm "$HM-118-link"'
}

@test "refused, also with --yes: another version becomes current after the preview" {
  changes 'ln -sfn home-manager-118-link "$HM"'
}

@test "refused, also with --yes: a version becomes protected after the preview" {
  changes 'echo "home-manager 119 protected $T/store/home-manager-119" >>"$KEEP"'
}

@test "refused, also with --yes: an invalid system generation list blocks both operations" {
  six
  ln -s "$T/store/home-manager-117" "$SYS-malformed-link"
  gc --apply --yes
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  says "unexpected entry"
  says "Generation removal and garbage collection skipped."
  says "Nothing was changed."
  [[ "$output" != *"Continue?"* ]]
  nothing_removed
  no_gc
}

@test "refused: an invalid system protection record takes precedence over a boot exception" {
  six
  versions "$SYS" 20 17 18 19 20
  record system 99 protected
  mkdir "$T/store/tested"
  ln -s "$T/store/tested" "$APP_CONFIGS_RUN_DIR/current-system"
  gc --apply --yes
  [ "$status" -eq 1 ]
  says "protected version 99 is missing"
  nothing_removed
  no_gc
}

@test "refused: a missing GC executable blocks generation deletion before confirmation" {
  six
  local iso="$T/isolated-bin" tool
  mkdir "$iso"
  for tool in bash awk basename cat cut df dirname grep head id readlink sed sort tail uname wc; do
    ln -s "$(command -v "$tool")" "$iso/$tool"
  done
  rm "$STUBS/nix-collect-garbage"
  run env PATH="$STUBS:$iso" bash "$REPO_ROOT/ops/cleanup.sh" --apply --gc </dev/null
  [ "$status" -eq 1 ]
  says "Garbage collection could not run: nix-collect-garbage is unavailable."
  [[ "$output" != *"Continue?"* ]]
  nothing_removed
  no_gc
}

@test "a failed removal is reported and nothing is collected" {
  six
  FAIL_NIX_ENV=1 gc --apply --yes
  [ "$status" -eq 1 ]
  says "Cleanup failed — 1 step failed."
  says "nix-env --profile $HM --delete-generations 119 118"
  says "Garbage collection skipped because a prerequisite check or deletion failed."
  no_gc
}

@test "it asks with the exact numbers, and no answer changes nothing" {
  six
  gc --apply
  [ "$status" -eq 1 ]
  says "remove 2 old Home Manager versions for good: 119, 118. Continue? [y/N]"
  says "Aborted: nothing was changed."
  nothing_removed
}

@test "no Home Manager versions at all is not an error" {
  gc --apply --yes
  [ "$status" -eq 0 ]
  says "Home Manager: no versions found"
  grep -q '^nix-collect-garbage' "$STUB_LOG"
}

@test "KEEP_DAYS has no effect and says so" {
  six
  touch -h -t 202001010000 "$HM"-*-link
  KEEP_DAYS=1 gc --apply --yes
  [ "$status" -eq 0 ]
  says "KEEP_DAYS is not used"
  [ "$(left "$HM")" = "117 120 121 122 " ]
}

# Nix catches Ctrl-C itself and exits 1, so Bash alone would go on.
@test "Ctrl-C while the store is optimised stops the run: no version is removed" {
  six
  # bats -j starts tests with Ctrl-C ignored; Bash cannot trap an ignored signal.
  export CHANGE='kill -INT "$PPID"; exit 1'
  run env --default-signal=INT PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/cleanup.sh" --gc --apply --yes </dev/null
  [ "$status" -eq 130 ] || { echo "status $status"; echo "$output"; return 1; }
  grep -qx 'nix store optimise' "$STUB_LOG"
  [ "$(left "$HM")" = "117 118 119 120 121 122 " ]
  nothing_removed; no_gc
}

@test "a version protected for one run only does not block the next run" {
  versions "$HM" 12 1 2 3 4 5 6 7 8 9 10 11 12
  for id in 1 2 3 4 5 6; do record home-manager $id verified; done
  gc --apply --yes --protect-hm-generation 1
  [ "$(left "$HM")" = "1 3 4 5 6 10 11 12 " ]
  gc --apply --yes
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(left "$HM")" = "3 4 5 6 10 11 12 " ]
}

@test "refused: every version is gone, also the protected one" {
  refuses 'rm "$HM" "$HM"-*-link' 'protected version 117 is missing' 'keep-generations'
}

@test "the question names store files only when they will be deleted" {
  six
  gc --apply
  says "delete unused store files"
  rm "$HM-117-link"
  gc --apply
  [ "$status" -eq 1 ]
  says "Home Manager generation removal blocked. Garbage collection skipped."
  [[ "$output" != *"Continue?"* ]]
}

# A specialisation is a second system inside a version, with its own files.
@test "a computer started from a specialisation is running a listed version" {
  six
  versions "$SYS" 20 17 18 19 20
  mkdir -p "$T/store/nvidia" "$T/store/system-17/specialisation"
  ln -s "$T/store/nvidia" "$T/store/system-17/specialisation/nvidia-open"
  ln -s "$T/store/nvidia" "$APP_CONFIGS_RUN_DIR/booted-system"
  ln -s "$T/store/nvidia" "$APP_CONFIGS_RUN_DIR/current-system"
  gc --apply --yes
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  says "KEEP    17  booted"
  grep -qx 'nix-collect-garbage ' "$STUB_LOG"
}

# entry FILE ID INIT-FOLDER: a boot entry as the systemd-boot builder of the
# locked nixpkgs writes it. The number is only inside the file.
entry() {
  mkdir -p "$APP_CONFIGS_BOOT_DIR/loader/entries"
  printf 'title NixOS (Generation %s made up)\nversion %s\nlinux /EFI/nixos/k.efi\noptions init=%s/init quiet\nsort-key nixos\n' \
    "$2" "$2" "$3" >"$APP_CONFIGS_BOOT_DIR/loader/entries/$1"
}
three_systems() {
  versions "$SYS" 20 17 18 19 20
  record system 17 protected; record system 18 verified; record system 19 verified
  entry nixos-aa.conf 18 "$T/store/system-18"
  entry nixos-bb+3.conf 19 "$T/store/system-19"
  entry nixos-cc+2-1.conf 20 "$T/store/system-20"
}

@test "a boot entry named by a hash is found by the version inside it" {
  three_systems
  entry nixos-dd.conf 17 "$T/store/system-17"
  gc --apply --yes
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  says "KEEP    17  protected"
  grep -qx 'nix-collect-garbage ' "$STUB_LOG"
}

@test "a hash-named boot entry of another version, or of a specialisation only, is not enough" {
  three_systems
  entry nixos-dd.conf 170 "$T/store/system-170"
  entry nixos-ee.conf 17 "$T/store/other"
  gc --apply --yes
  [ "$status" -eq 1 ]
  says "FAIL  System — recovery protection requirements not met: version 17 has no boot entry"
  no_gc
}

@test "hash-named boot entries that can be listed but not read are not called missing" {
  [ "$(id -u)" -ne 0 ] || skip "root can read every file"
  three_systems
  entry nixos-dd.conf 17 "$T/store/system-17"
  chmod 000 "$APP_CONFIGS_BOOT_DIR"/loader/entries/*
  gc
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  says "WARN  Boot entries were not checked"
}

@test "refused: a version protected by a flag or the environment, while there are no versions" {
  gc --apply --yes --protect-hm-generation 117
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  says "protected version 117 is missing"
  no_gc
  PROTECT_HM_GENERATIONS=117 gc --apply --yes
  [ "$status" -eq 1 ]
  no_gc
}

@test "refused, also with --yes: a protected system version disappears after the preview" {
  six
  versions "$SYS" 20 17 18 19 20
  record system 17 protected
  export SYS CHANGE='rm "$SYS-17-link"'
  gc --apply --yes
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  says "System generation state changed after the preview"
  no_gc
  nothing_removed   # not the Home Manager versions either
}

@test "refused: a system version changes while the question waits -> nothing at all is run" {
  six
  versions "$SYS" 20 18 19 20
  answer_late() { until grep -q 'Continue?' "$T/out"; do sleep 0.02; done; rm "$SYS-18-link"; echo y; }
  : >"$T/out"
  run timeout 20 env PATH="$STUBS:$PATH" bash -c 'bash "$1" --gc --apply >"$2" 2>&1' _ "$REPO_ROOT/ops/cleanup.sh" "$T/out" < <(answer_late)
  [ "$status" -eq 1 ]
  output="$(<"$T/out")"
  says "System generation state changed after the preview"
  nothing_removed; no_gc
  run grep -E 'optimise|cache' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

# After going back to 8: the newest four verified ones are all newer than 8.
@test "after going back, the two newest verified versions before the current one stay as well" {
  versions "$HM" 8 1 2 3 4 5 6 7 8 9 10 11 12
  for id in 1 2 3 9 10 11 12; do record home-manager $id verified; done
  gc --apply --yes
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(left "$HM")" = "2 3 6 7 8 9 10 11 12 " ]
}

@test "refused: any recorded verified version is lost, also the oldest" {
  versions "$HM" 122 117 118 119 120 121 122
  record home-manager 121 verified; record home-manager 120 verified; record home-manager 118 verified
  rm "$HM-118-link"
  gc --apply --yes
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  says "verified version 118 is missing"
  nothing_removed; no_gc
}

# last_update GENERATION: the record that "sys-update rollback" would use.
last_update() {
  local dir="$HOME/.local/state/sys-update"
  mkdir -p "$dir/runs"
  echo "hm_gen_before=$1" >"$dir/runs/a.meta"
  echo "$dir/runs/a.meta" >"$dir/last-run"
}

@test "the version that sys-update rollback returns to stays" {
  six; last_update 118
  gc --apply --yes
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(left "$HM")" = "117 118 120 121 122 " ]
}

@test "refused, also with --yes: the last update points to a new rollback generation after preview" {
  six; last_update 118
  printf 'hm_gen_before=119\n' >"$SYS_UPDATE_STATE_DIR/runs/b.meta"
  export CHANGE='printf "%s\n" "$SYS_UPDATE_STATE_DIR/runs/b.meta" >"$SYS_UPDATE_STATE_DIR/last-run"'
  gc --apply --yes
  [ "$status" -eq 1 ]
  says "Rollback target changed or could not be verified after the preview."
  says "Changes may have been applied. No rollback was attempted."
  nothing_removed
  no_gc
}

@test "standalone cleanup holds the update lock through generation deletion and releases it" {
  six
  VERIFY_LOCK=1 gc --apply --yes
  [ "$status" -eq 0 ]
  [ "$(left "$HM")" = "117 120 121 122 " ]
  [ ! -d "$SYS_UPDATE_STATE_DIR/lock.d" ]
}

@test "cleanup uses the owning updater's lock without releasing it in mkdir and flock modes" {
  local mkdir_only
  export VERIFY_LOCK=1
  for mkdir_only in 0 1; do
    six
    run env PATH="$STUBS:$PATH" SYS_UPDATE_FORCE_MKDIR_LOCK="$mkdir_only" bash -c '
      source "$LOCK_LIB"
      acquire_state_lock "$SYS_UPDATE_STATE_DIR" parent-update || exit
      trap '\''release_state_lock "$SYS_UPDATE_STATE_DIR" parent-update'\'' EXIT
      APP_CONFIGS_CLEANUP_UPDATE_RUN_ID=parent-update bash "$1" --apply --gc --yes || exit
      state_lock_owned "$SYS_UPDATE_STATE_DIR" parent-update
    ' _ "$REPO_ROOT/ops/cleanup.sh"
    [ "$status" -eq 0 ]
    [ "$(left "$HM")" = "117 120 121 122 " ]
    [ ! -d "$SYS_UPDATE_STATE_DIR/lock.d" ]
  done
}

@test "dry-run does not acquire or create the update state lock" {
  six
  gc --apply --yes --dry-run
  [ "$status" -eq 0 ]
  [ ! -e "$SYS_UPDATE_STATE_DIR" ]
  nothing_removed
  no_gc
}

@test "refused: the record for sys-update rollback cannot be read" {
  six; last_update 118
  rm "$HOME/.local/state/sys-update/runs/a.meta"
  gc --apply --yes
  [ "$status" -eq 1 ]
  says "the record of the last sys-update cannot be read"
  nothing_removed; no_gc
}

@test "refused as root: the list of versions to keep is in the person's own home" {
  six
  printf '#!/usr/bin/env bash\n[ "$1" != -u ] || echo 0\n' >"$STUBS/id"; chmod +x "$STUBS/id"
  gc --apply --yes
  [ "$status" -eq 1 ]
  says "without sudo"
  [ ! -s "$STUB_LOG" ]
}

@test "without --gc no version and no store file is removed" {
  six
  run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/cleanup.sh" --apply --yes
  [ "$status" -eq 0 ]
  nothing_removed; no_gc
}

@test "an unknown option is refused, and nothing is run" {
  six
  run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/cleanup.sh" --apply --yes --cg
  [ "$status" -eq 1 ]
  says "unknown arg: --cg"
  [ ! -s "$STUB_LOG" ]
}

@test "a boot folder without any NixOS entry: the versions have none, and store files stay" {
  versions "$SYS" 20 17 18 19 20
  record system 17 protected; record system 18 verified; record system 19 verified
  mkdir -p "$APP_CONFIGS_BOOT_DIR/loader/entries"
  gc --apply --yes
  [ "$status" -eq 1 ]
  says "has no boot entry"
  no_gc
}
