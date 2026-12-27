#!/usr/bin/env bats
# bats file_tags=component:cleanup,risk:critical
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
[[ "$tool \$1" == "home-manager generations" ]] && exit 0
[[ "\${FAIL_$name:-0}" == 1 ]] && exit 1
exit 0
STUB
    chmod +x "$STUBS/$tool"
  done
  # No real versions: tests/bash/generation-retention.bats covers --gc.
  export NIX_STATE_DIR="$BATS_TEST_TMPDIR/nix" APP_CONFIGS_RUN_DIR="$BATS_TEST_TMPDIR/run"
  export APP_CONFIGS_BOOT_DIR="$BATS_TEST_TMPDIR/boot"
  unset KEEP_DAYS PROTECT_HM_GENERATIONS XDG_STATE_HOME XDG_CONFIG_HOME
  # The preview measures caches: never the developer's, and never real docker.
  export XDG_CACHE_HOME="$HOME/.cache"
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBS/docker"
  chmod +x "$STUBS/docker"
}

clean() { run env PATH="$STUBS:$PATH" bash "$REPO_ROOT/ops/cleanup.sh" "$@"; }
not_called() { run grep -q -- "$1" "$STUB_LOG"; [ "$status" -eq 1 ]; }

@test "cleanup: --apply --gc and every tool works -> each step runs once, exit 0" {
  clean --apply --yes --gc
  [ "$status" -eq 0 ]
  [[ "$output" == *"Cleanup completed successfully."* ]]
  [ "$(grep -v '^home-manager generations' "$STUB_LOG")" = "nix store optimise
mise cache prune
npm cache verify
nix-collect-garbage " ]
}

@test "remaining steps still run after a failure, and the summary names every failed step" {
  export FAIL_NIX=1 FAIL_MISE=1 FAIL_NPM=1
  clean --apply --yes
  [ "$status" -eq 1 ]
  grep -q '^npm cache verify' "$STUB_LOG"
  [[ "$output" == *"Cleanup failed — 3 steps failed."* ]]
  [[ "$output" == *"Changes may have been applied. No rollback was attempted."* ]]
  [[ "$output" == *"nix store optimise"* ]]
  [[ "$output" == *"mise cache prune"* ]]
  [[ "$output" == *"npm cache verify"* ]]
}

@test "cleanup: garbage collection failure may have removed store files" {
  export FAIL_NIX_COLLECT_GARBAGE=1
  clean --apply --yes --gc
  [ "$status" -eq 1 ]
  grep -qx 'nix-collect-garbage ' "$STUB_LOG"
  [[ "$output" == *"Garbage collection did not complete successfully. Some store files may have been removed."* ]]
  [[ "$output" == *"Changes may have been applied. No rollback was attempted."* ]]
  [[ "$output" != *"Garbage collection skipped"* ]]
}

@test "uses mise cache prune, never clear" {
  clean --apply --yes
  grep -qx 'mise cache prune' "$STUB_LOG"
  not_called 'mise cache clear'
}

@test "a missing, empty or non-numeric --protect-hm-generation value is rejected before anything runs" {
  clean --apply --yes --gc --protect-hm-generation abc
  [ "$status" -eq 1 ]
  [[ "$output" == *'must be digits only: "abc"'* ]]
  [ ! -s "$STUB_LOG" ]
  clean --apply --yes --protect-hm-generation
  [ "$status" -eq 1 ]
  [[ "$output" == *"needs a generation number"* ]]
  [ ! -s "$STUB_LOG" ]
  clean --apply --yes --gc --protect-hm-generation ""
  [ "$status" -eq 1 ]
  [[ "$output" == *'must be digits only: ""'* ]]
  [ ! -s "$STUB_LOG" ]
}

@test "PROTECT_HM_GENERATIONS set but with no valid id is rejected" {
  export PROTECT_HM_GENERATIONS="   "
  clean --apply --yes --gc
  [ "$status" -eq 1 ]
  [[ "$output" == *"contains no generation number"* ]]
  [ ! -s "$STUB_LOG" ]
}

@test "--help prints the full header and no code" {
  clean --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"Exit status"* ]]
  [[ "$output" == *"--dry-run"* ]]
  [[ "$output" != *"set -uo pipefail"* ]]
}

@test "cleanup: report mode -> runs nothing, says so, and claims no reclaimed space" {
  clean
  [ "$status" -eq 0 ]
  [[ "$output" != *"reclaimed"* ]]
  [[ "$output" == *"Report only."* ]]
  not_called '^nix \|^mise \|^npm '
}

@test "--dry-run wins over --apply and --gc in either order: nothing runs and nothing is asked" {
  # The version that the last line protects must exist.
  local profiles="$HOME/.local/state/nix/profiles"
  mkdir -p "$profiles" "$BATS_TEST_TMPDIR/version"
  ln -s "$BATS_TEST_TMPDIR/version" "$profiles/home-manager-8-link"
  ln -s home-manager-8-link "$profiles/home-manager"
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
  [ "$status" -eq 0 ]
  grep -qx 'nix store optimise' "$STUB_LOG"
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
  [[ "$output" == *"This will prune tool caches, link duplicate store files and delete unused store files. Continue? [y/N]"* ]]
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

@test "a failing generation list is 'not counted', never 0" {
  printf '#!/usr/bin/env bash\nexit 1\n' > "$STUBS/home-manager"
  clean
  [[ "$output" == *"Home Manager generations: not counted"* ]]
  [[ "$output" != *"generations: 0"* ]]
  printf '#!/usr/bin/env bash\nprintf "a\\nb\\n"\n' > "$STUBS/home-manager"
  clean
  [[ "$output" == *"Home Manager generations: 2"* ]]
}
