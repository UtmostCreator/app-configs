#!/usr/bin/env bats
# bats file_tags=component:update

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  FAKE="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$FAKE/ops" "$FAKE/nix/packages/brave" "$BATS_TEST_TMPDIR/bin"
  cp "$REPO_ROOT/ops/update-brave.sh" "$FAKE/ops/"
  LOCK="$FAKE/nix/packages/brave/release.json"
  cp "$REPO_ROOT/nix/packages/brave/release.json" "$LOCK"
  export RELEASE_FIXTURE="$BATS_TEST_TMPDIR/release.json"
  jq '{tag_name: ("v" + .version), draft: false, prerelease: false,
       assets: [.archives[] | {name: (.url | split("/") | last),
         browser_download_url: .url, digest: ("sha256:" + .hash)}]}' \
    "$LOCK" > "$RELEASE_FIXTURE"
  # The repository starts with an older lock, so an accepted release is written.
  jq '.version = "0.0.1"' "$LOCK" > "$LOCK.tmp" && mv "$LOCK.tmp" "$LOCK"
  cp "$LOCK" "$BATS_TEST_TMPDIR/old-lock"
  export ASKED="$BATS_TEST_TMPDIR/asked"
  cat > "$BATS_TEST_TMPDIR/bin/curl" <<'STUB'
#!/usr/bin/env bash
[[ "$*" == *" https://api.github.com/repos/brave/brave-browser/releases/latest" ]] || { echo "curl stub: unexpected call: $*" >&2; exit 64; }
touch "$ASKED"
[[ "${FAIL_CURL:-0}" == 1 ]] && { echo "curl: (22) The requested URL returned error: 503" >&2; exit 22; }
cat "$RELEASE_FIXTURE"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/curl"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

update() { run bash "$FAKE/ops/update-brave.sh"; }
# release FILTER: change the answer of GitHub.
release() { jq "$1" "$RELEASE_FIXTURE" > "$RELEASE_FIXTURE.tmp" && mv "$RELEASE_FIXTURE.tmp" "$RELEASE_FIXTURE"; }
# refused REASON: GitHub was asked, the update failed with REASON and only the old lock is there.
refused() {
  rm -f "$ASKED"
  update
  [ "$status" -ne 0 ]
  [ -e "$ASKED" ]
  [[ "$output" == *"$1"* ]] || { echo "no reason '$1' in: $output"; return 1; }
  cmp "$BATS_TEST_TMPDIR/old-lock" "$LOCK"
  [ "$(ls "$FAKE/nix/packages/brave")" = release.json ]
}

@test "update-brave: a newer stable release -> the lock is refreshed, and a second run changes nothing" {
  update
  [ "$status" -eq 0 ]
  cmp "$REPO_ROOT/nix/packages/brave/release.json" "$LOCK"
  [ "$(stat -c %a "$LOCK" 2>/dev/null || stat -f %Lp "$LOCK")" = 644 ]
  touch -t 202001010000 "$LOCK"; touch -t 202101010000 "$BATS_TEST_TMPDIR/later"
  update
  [ "$status" -eq 0 ]
  cmp "$REPO_ROOT/nix/packages/brave/release.json" "$LOCK"
  [ "$LOCK" -ot "$BATS_TEST_TMPDIR/later" ]
}

@test "missing checksum leaves the existing release lock untouched" {
  release 'del(.assets[0].digest)'
  refused "_amd64.deb"
}

@test "untrusted download URL leaves the release lock untouched" {
  release '.assets[0].browser_download_url = "https://example.invalid/browser.deb"'
  refused "_amd64.deb"
}

@test "network failure leaves the release lock untouched" {
  export FAIL_CURL=1
  refused "curl: (22)"
}

@test "update-brave: a prerelease or a draft -> refused, the lock is untouched" {
  release '.prerelease = true'
  refused "draft or a prerelease"
  release '.prerelease = false | .draft = true'
  refused "draft or a prerelease"
}

@test "update-brave: an answer without a version -> refused with the reason, the lock is untouched" {
  release '.tag_name = "nightly"'
  refused 'tag "nightly"'
  release 'del(.tag_name)'
  refused 'tag "none"'
  echo '<html>' >"$RELEASE_FIXTURE"
  refused "not a release description"
}
