#!/usr/bin/env bats
#
# Stub nix, mise, npm, home-manager and nix-collect-garbage. Log calls and
# simulate failures with FAIL_<NAME>=1 except for the generations query.

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  export NO_COLOR=1
  export HOME="$BATS_TEST_TMPDIR/home"
  mkdir -p "$HOME"
  export STUB_LOG="$BATS_TEST_TMPDIR/calls.log"
  : > "$STUB_LOG"
  STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS"
  for tool in nix mise npm home-manager nix-collect-garbage; do
    name="$(printf '%s' "$tool" | tr 'a-z-' 'A-Z_')"
    cat > "$STUBS/$tool" <<STUB
#!/usr/bin/env bash
printf '%s %s\n' "$tool" "\$*" >> "\$STUB_LOG"
if [[ "$tool \$1" == "home-manager generations" ]]; then
  [[ -n "\${HM_GENS:-}" ]] && cat "\$HM_GENS"
  exit 0
fi
[[ "\${FAIL_$name:-0}" == 1 ]] && exit 1
exit 0
STUB
    chmod +x "$STUBS/$tool"
  done
  # Generations, newest first, as `home-manager generations` prints them.
  HM_GENS="$BATS_TEST_TMPDIR/gens"
  local now spec
  now="$(date +%s)"
  : > "$HM_GENS"
  for spec in "10:1" "9:20" "8:30" "7:40"; do
    printf '%s : id %s -> /nix/store/x-home-manager-generation\n' \
      "$(date -d "@$((now - ${spec#*:} * 86400))" '+%Y-%m-%d %H:%M')" "${spec%:*}" >> "$HM_GENS"
  done
  export HM_GENS
  # The preview measures caches: never the developer's, and never real docker.
  export XDG_CACHE_HOME="$HOME/.cache"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBS/docker"
  chmod +x "$STUBS/docker"
}

clean() { run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/cleanup.sh" "$@"; }
# Run with a PATH that has the stubs and the basic tools but no home-manager,
# so a system-installed home-manager cannot leak in.
clean_no_hm() {
  local iso="$BATS_TEST_TMPDIR/iso-bin" t p
  mkdir -p "$iso"
  for t in bash env awk sed df wc cat date grep tr mkdir; do
    p="$(command -v "$t")" && ln -sf "$p" "$iso/$t"
  done
  rm -f "$STUBS/home-manager"
  run env PATH="$STUBS:$iso" "$iso/bash" "$REPO_ROOT/ops/cleanup.sh" "$@"
}
not_called() { run grep -q -- "$1" "$STUB_LOG"; [ "$status" -ne 0 ]; }

@test "all steps succeed: exit 0" {
  clean --apply --yes --gc
  [ "$status" -eq 0 ]
}

@test "a failing tool makes the script exit non-zero" {
  export FAIL_NIX=1
  clean --apply --yes
  [ "$status" -ne 0 ]
}

@test "remaining steps still run after a failure, and the summary names every failed step" {
  export FAIL_NIX=1 FAIL_MISE=1 FAIL_NPM=1
  clean --apply --yes
  [ "$status" -ne 0 ]
  grep -q '^npm cache verify' "$STUB_LOG"
  [[ "$output" == *"3 step(s) failed"* ]]
  [[ "$output" == *"nix store optimise"* ]]
  [[ "$output" == *"mise cache prune"* ]]
  [[ "$output" == *"npm cache verify"* ]]
}

@test "report mode exits 0 and runs nothing" {
  clean
  [ "$status" -eq 0 ]
  not_called '^nix \|^mise \|^npm '
}

@test "uses mise cache prune, never clear" {
  clean --apply --yes
  grep -qx 'mise cache prune' "$STUB_LOG"
  not_called 'mise cache clear'
}

@test "KEEP_DAYS defaults to 14 and is overridable" {
  clean --apply --yes --gc
  grep -qx 'nix-collect-garbage --delete-older-than 14d' "$STUB_LOG"
  : > "$STUB_LOG"
  export KEEP_DAYS=30
  clean --apply --yes --gc
  grep -qx 'nix-collect-garbage --delete-older-than 30d' "$STUB_LOG"
}

@test "without protection, aged generations are expired as before" {
  clean --apply --yes --gc
  grep -qx 'home-manager expire-generations -14 days' "$STUB_LOG"
}

@test "--protect-hm-generation: protected aged generation is never removed" {
  clean --apply --yes --gc --protect-hm-generation 8
  [ "$status" -eq 0 ]
  not_called 'expire-generations'
  not_called 'delete-older-than'
  removed="$(grep '^home-manager remove-generations' "$STUB_LOG")"
  [[ " $removed " == *" 9 "* ]]
  [[ " $removed " == *" 7 "* ]]
  [[ " $removed " != *" 8 "* ]]
  [[ " $removed " != *" 10 "* ]]
}

@test "PROTECT_HM_GENERATIONS env (space-separated) and flag are merged" {
  export PROTECT_HM_GENERATIONS="9 7"
  clean --apply --yes --gc --protect-hm-generation 8
  [ "$status" -eq 0 ]
  not_called '^home-manager remove-generations'
  not_called 'expire-generations'
}

@test "protection never lets the global age-based GC run" {
  export PROTECT_HM_GENERATIONS="8"
  clean --apply --yes --gc
  not_called 'delete-older-than'
  grep -q '^nix-collect-garbage $' "$STUB_LOG"
}

@test "a missing, empty or non-numeric --protect-hm-generation value is rejected before anything runs" {
  clean --apply --yes --gc --protect-hm-generation abc
  [ "$status" -ne 0 ]
  [ ! -s "$STUB_LOG" ]
  clean --apply --yes --protect-hm-generation
  [ "$status" -ne 0 ]
  [ ! -s "$STUB_LOG" ]
  clean --apply --yes --gc --protect-hm-generation ""
  [ "$status" -ne 0 ]
  [ ! -s "$STUB_LOG" ]
}

@test "protected generation survives every GC path: no age-based or delete-all flags anywhere" {
  export PROTECT_HM_GENERATIONS="8"
  clean --apply --yes --gc
  [ "$status" -eq 0 ]
  not_called 'delete-older-than'
  not_called 'expire-generations'
  not_called ' -d\b'
  not_called 'delete-generations'
  not_called 'remove-generations.* 8\b'
  not_called '^nix-env'
}

@test "protection cannot be established: GC is skipped and exit is non-zero" {
  export PROTECT_HM_GENERATIONS="8"
  cat > "$STUBS/home-manager" <<'STUB'
#!/usr/bin/env bash
printf 'home-manager %s\n' "$*" >> "$STUB_LOG"
[[ "$1" == generations ]] && exit 1
exit 0
STUB
  clean --apply --yes --gc
  [ "$status" -ne 0 ]
  [[ "$output" == *"protection not established"* ]]
  not_called 'nix-collect-garbage'
  not_called 'remove-generations'
}

@test "PROTECT_HM_GENERATIONS set but with no valid id is rejected" {
  export PROTECT_HM_GENERATIONS="   "
  clean --apply --yes --gc
  [ "$status" -ne 0 ]
  [ ! -s "$STUB_LOG" ]
}

@test "tab and newline separated env ids are all protected" {
  export PROTECT_HM_GENERATIONS=$'9\t7\n8'
  clean --apply --yes --gc
  [ "$status" -eq 0 ]
  not_called '^home-manager remove-generations'
}

@test "leading-zero id is normalised and protects that generation" {
  clean --apply --yes --gc --protect-hm-generation 08
  [ "$status" -eq 0 ]
  removed="$(grep '^home-manager remove-generations' "$STUB_LOG")"
  [[ " $removed " == *" 9 "* ]]
  [[ " $removed " != *" 8 "* ]]
}

@test "protected GC runs nix profile wipe-history with KEEP_DAYS" {
  clean --apply --yes --gc --protect-hm-generation 8
  grep -qx 'nix profile wipe-history --older-than 14d' "$STUB_LOG"
}

@test "the newest generation is kept even when it is aged" {
  : > "$HM_GENS"
  printf '%s : id 5 -> /nix/store/x\n%s : id 4 -> /nix/store/x\n' \
    "$(date -d @$(( $(date +%s) - 40 * 86400 )) '+%Y-%m-%d %H:%M')" \
    "$(date -d @$(( $(date +%s) - 50 * 86400 )) '+%Y-%m-%d %H:%M')" >> "$HM_GENS"
  clean --apply --yes --gc --protect-hm-generation 1
  removed="$(grep '^home-manager remove-generations' "$STUB_LOG")"
  [[ " $removed " == *" 4 "* ]]
  [[ " $removed " != *" 5 "* ]]
}

@test "non-numeric KEEP_DAYS is rejected before anything runs" {
  export KEEP_DAYS="14; rm"
  clean --apply --yes --gc
  [ "$status" -ne 0 ]
  [ ! -s "$STUB_LOG" ]
}

@test "KEEP_DAYS=0 is rejected: it would drop every older generation" {
  export KEEP_DAYS=00
  clean --apply --yes --gc
  [ "$status" -ne 0 ]
  [ ! -s "$STUB_LOG" ]
}

@test "--help prints the full header and no code" {
  clean --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Exit status"* ]]
  [[ "$output" != *"set -uo pipefail"* ]]
}

@test "gc without home-manager warns that HM generations were not aged" {
  clean_no_hm --apply --yes --gc
  [[ "$output" == *"home-manager not on PATH"* ]]
}

@test "KEEP_DAYS with a leading zero is decimal: 031 means 31 days for the HM cutoff" {
  : > "$HM_GENS"
  local now; now="$(date +%s)"
  printf '%s : id 5 -> /nix/store/x\n%s : id 4 -> /nix/store/x\n%s : id 3 -> /nix/store/x\n' \
    "$(date -d "@$((now - 1 * 86400))" '+%Y-%m-%d %H:%M')" \
    "$(date -d "@$((now - 28 * 86400))" '+%Y-%m-%d %H:%M')" \
    "$(date -d "@$((now - 40 * 86400))" '+%Y-%m-%d %H:%M')" >> "$HM_GENS"
  export KEEP_DAYS=031
  clean --apply --yes --gc --protect-hm-generation 1
  [ "$status" -eq 0 ]
  removed="$(grep '^home-manager remove-generations' "$STUB_LOG")"
  [[ " $removed " == *" 3 "* ]]
  [[ " $removed " != *" 4 "* ]]
  grep -qx 'nix profile wipe-history --older-than 31d' "$STUB_LOG"
}

@test "KEEP_DAYS=08 is accepted as 8 days, not an octal error" {
  export KEEP_DAYS=08
  clean --apply --yes --gc
  [ "$status" -eq 0 ]
  grep -qx 'nix-collect-garbage --delete-older-than 8d' "$STUB_LOG"
}

@test "protected gc without home-manager warns and still runs the safe GC" {
  export PROTECT_HM_GENERATIONS=8
  clean_no_hm --apply --yes --gc
  [[ "$output" == *"home-manager not on PATH"* ]]
  grep -q '^nix-collect-garbage $' "$STUB_LOG"
}

@test "report mode says nothing about reclaimed space, because nothing ran" {
  clean
  [ "$status" -eq 0 ]
  [[ "$output" != *"reclaimed"* ]]
  [[ "$output" == *"Report only."* ]]
}

@test "--dry-run wins over --apply and --gc in either order: nothing runs and nothing is asked" {
  for args in '--apply --dry-run' '--dry-run --apply' '--apply --gc --dry-run' \
    '--apply --yes --gc --dry-run' '--dry-run --apply --gc --protect-hm-generation 8'; do
    : > "$STUB_LOG"
    clean $args
    [ "$status" -eq 0 ]
    [[ "$output" == *"Dry run: nothing was changed."* ]]
    [[ "$output" != *"[y/N]"* ]]
    [[ "$output" == *"would run: nix store optimise"* ]]
    run grep -v '^home-manager generations' "$STUB_LOG"
    [ -z "$output" ]
  done
}

@test "--help names --dry-run" {
  clean --help
  [[ "$output" == *"--dry-run"* ]]
}

# The preview names the largest caches. du is a stub: it answers from the
# each directory's "kb" file, and hangs when there is a "hang" file.
cache_fixture() {
  export XDG_CACHE_HOME="$HOME/.cache"
  cat > "$STUBS/du" <<'STUB'
#!/usr/bin/env bash
shift
for dir in "$@"; do
  [[ -e "$dir/hang" ]] && exec sleep 30
  printf '%s\t%s\n' "$(cat "$dir/kb")" "$dir"
done
STUB
  chmod +x "$STUBS/du"
}
cache() { mkdir -p "$HOME/$1"; echo "$2" > "$HOME/$1/kb"; }

# caches: only the cache part of the preview.
caches() { sed -n '/Largest caches/,/No files deleted/p' <<<"$output"; }

@test "a rebuildable cache is a candidate with the tool's own command, and nothing is deleted" {
  cache_fixture
  cache .npm/_cacache 5000000
  cache .cache/uv 4000000
  clean
  [ "$status" -eq 0 ]
  local list; list="$(caches)"
  [[ "$list" == *"INFO  REBUILDABLE"*"~/.npm/_cacache"*"4.8 GiB"*"Candidate for cleanup if dependencies remain obtainable."*"Manual command: npm cache clean --force"* ]]
  [[ "$list" == *"INFO  REBUILDABLE"*"~/.cache/uv"*"Manual command: uv cache clean"* ]]
  [[ "$list" == *"No files deleted."* ]]
  [ -f "$HOME/.npm/_cacache/kb" ]
  [ -f "$HOME/.cache/uv/kb" ]
  not_called '^nix \|^mise \|^npm \|^uv \|^go '
}

@test "a cache that may hold something unique is only shown, with a command to look" {
  cache_fixture
  cache .m2/repository 9000000
  cache .gradle/caches 8000000
  cache .cargo/registry 7000000
  clean
  local list; list="$(caches)"
  [[ "$list" == *"WARN  REVIEW"*"~/.m2/repository"*"8.6 GiB"*"built here"*"Inspect: ls ~/.m2/repository"* ]]
  [[ "$list" == *"WARN  REVIEW"*"~/.gradle/caches"* ]]
  [[ "$list" == *"WARN  REVIEW"*"~/.cargo/registry"* ]]
  [[ "$list" != *"Manual command"* ]]
  [[ "$list" != *"rm "* ]]
}

@test "an unclassified cache folder is never recommended for deletion, however large" {
  cache_fixture
  cache '.cache/some other' 90000000
  cache .cache/uv 10
  clean
  local list; list="$(caches)"
  [[ "$list" == *"WARN  UNKNOWN"*"~/.cache/some other"*"85.8 GiB"*"Contents not classified. Inspect before removal."* ]]
  [ "$(grep -c 'Manual command' <<<"$list")" -eq 1 ]
  [ "$(grep -c 'UNKNOWN' <<<"$list")" -eq 1 ]
}

@test "at most five known and three unknown caches are listed, largest first" {
  cache_fixture
  local n
  for n in .npm/_cacache .cache/uv .cache/go-build .cargo/registry .gradle/caches .m2/repository; do cache "$n" 2000; done
  cache .cache/pip 10
  cache .cache/a 100; cache .cache/b 400; cache .cache/c 300; cache .cache/d 200
  clean
  local list; list="$(caches)"
  [ "$(grep -c 'REBUILDABLE\|REVIEW' <<<"$list")" -eq 5 ]
  [[ "$list" != *"~/.cache/pip"* ]]
  [ "$(grep 'UNKNOWN' <<<"$list" | grep -o '~/.cache/.' | tr '\n' ' ')" = '~/.cache/b ~/.cache/c ~/.cache/d ' ]
}

@test "docker images are for review, its build cache is rebuildable, and its own estimate is separate" {
  cache_fixture
  cat > "$STUBS/docker" <<'STUB'
#!/usr/bin/env bash
printf 'docker %s\n' "$*" >> "$STUB_LOG"
printf 'Images\t12GB\t3GB (25%%)\nContainers\t1MB\t0B (0%%)\nLocal Volumes\t3GB\t3GB (100%%)\nBuild Cache\t2.5GB\t1GB\n'
STUB
  clean
  local list; list="$(caches)"
  [[ "$list" == *"WARN  REVIEW"*"Docker images"*"11.2 GiB"*"locally built or unavailable images"*"Docker estimates 3GB (25%) reclaimable."*"Inspect: docker image ls --all"* ]]
  [[ "$list" == *"INFO  REBUILDABLE"*"Docker build cache"*"2.3 GiB"*"Docker estimates 1GB reclaimable."*"Manual command: docker builder prune"* ]]
  [[ "$output" != *"olume"* ]]
  [[ "$output" != *"image prune"* ]]
  [[ "$output" != *"system prune"* ]]
  [ "$(grep -c '^docker ' "$STUB_LOG")" -eq 1 ]
  grep -q '^docker system df ' "$STUB_LOG"
}

@test "measuring stops at the time limit and says so" {
  cache_fixture
  cache .npm/_cacache 5000000
  cache .cache/uv 4000000
  cache .cargo/registry 100
  touch "$HOME/.cache/uv/hang"
  # 2, not 1: the limit counts clock seconds, so 1 can run out at once.
  export APP_CONFIGS_CACHE_MEASURE_SECONDS=2
  local start=$SECONDS
  clean
  [ "$status" -eq 0 ]
  [ $((SECONDS - start)) -lt 10 ]
  [[ "$output" == *"~/.npm/_cacache"* ]]
  [[ "$output" == *"stopped measuring after 2 s; not measured: ~/.cache/uv, ~/.cargo/registry"* ]]
}

@test "without timeout the limit still holds, through the hook's deadline runner" {
  cache_fixture
  cache .cache/uv 4000000
  touch "$HOME/.cache/uv/hang"
  export APP_CONFIGS_CACHE_MEASURE_SECONDS=1
  local iso="$BATS_TEST_TMPDIR/iso-bin" t p
  mkdir -p "$iso"
  for t in bash env awk sed df wc cat date grep tr mkdir sort head dirname sleep python3; do
    p="$(command -v "$t")" && ln -sf "$p" "$iso/$t"
  done
  run env PATH="$STUBS:$iso" "$iso/bash" "$REPO_ROOT/ops/cleanup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"stopped measuring after 1 s"* ]]
  rm "$iso/python3"
  run env PATH="$STUBS:$iso" "$iso/bash" "$REPO_ROOT/ops/cleanup.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"caches not measured: needs timeout or python3"* ]]
}

@test "an apply run does not measure caches" {
  cache_fixture
  cache .npm/_cacache 5000000
  clean --apply --yes
  [[ "$output" != *"Largest caches"* ]]
}

# The mise task that deleted without asking is gone, so the wrapper is the one
# way in. It puts --apply first and must still ask.
@test "sys-cleanup --gc still asks: no terminal and no yes runs nothing" {
  if [[ -e /etc/app-configs/linux-niri ]]; then skip "linux-niri uses the system wrapper"; fi
  command -v chezmoi >/dev/null || skip "chezmoi not installed"
  : >"$BATS_TEST_TMPDIR/chezmoi.toml"
  chezmoi --config "$BATS_TEST_TMPDIR/chezmoi.toml" --source "$REPO_ROOT/home" execute-template \
    --file "$REPO_ROOT/home/dot_local/bin/executable_sys-cleanup.tmpl" >"$BATS_TEST_TMPDIR/sys-cleanup"
  run env PATH="$STUBS:$PATH" bash "$BATS_TEST_TMPDIR/sys-cleanup" --gc </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"aged GC (delete generations older than 14d, keep recent)? [y/N]"* ]]
  [[ "$output" == *"Aborted: nothing was changed."* ]]
  if command -v fish >/dev/null; then
    chezmoi --config "$BATS_TEST_TMPDIR/chezmoi.toml" --source "$REPO_ROOT/home" execute-template \
      --file "$REPO_ROOT/home/dot_config/fish/conf.d/dotfiles.fish.tmpl" >"$BATS_TEST_TMPDIR/dotfiles.fish"
    chmod +x "$BATS_TEST_TMPDIR/sys-cleanup"
    run env PATH="$STUBS:$BATS_TEST_TMPDIR:$PATH" fish --no-config -c "source $BATS_TEST_TMPDIR/dotfiles.fish; sys-cleanup --gc" </dev/null
    [ "$status" -eq 1 ]
    [[ "$output" == *"Aborted: nothing was changed."* ]]
  fi
  run grep -vx 'home-manager generations' "$STUB_LOG"
  [ -z "$output" ]
}
