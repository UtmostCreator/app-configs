#!/usr/bin/env bash
# What ADR-0086 relies on in Kopia, checked against the packaged version.
# Dummy data only, in the folder given as $1. A failure after a Kopia update
# means the ADR and any backup command must be read again, not that this test
# should be loosened.
set -euo pipefail

W="${1:?usage: kopia-behaviour.sh EMPTY_FOLDER}"
cd "$W"
[[ -z "$(ls -A)" ]] || { echo "FAIL  the folder must be empty: $W" >&2; exit 2; }
export HOME="$W/home" XDG_CONFIG_HOME="$W/home/.config" XDG_CACHE_HOME="$W/home/.cache"
export KOPIA_CHECK_FOR_UPDATES=false KOPIA_PERSIST_CREDENTIALS_ON_CONNECT=false
unset DBUS_SESSION_BUS_ADDRESS KOPIA_CACHE_DIRECTORY
mkdir -p "$HOME" src/sub

k() { # k REPOSITORY_CONFIG ARGS...
  local config="$1"
  shift
  KOPIA_CONFIG_PATH="$W/$config.config" KOPIA_PASSWORD="${PW:-dummy-one}" timeout 120 kopia "$@"
}
quiet() { "$@" >>"$W/kopia.log" 2>&1; }
rc() { local s=0; quiet "$@" || s=$?; echo "$s"; }
failed=0
expect() { # expect WHAT ACTUAL EXPECTED
  if [[ "$2" == "$3" ]]; then
    printf 'OK    %s\n' "$1"
  else
    printf 'FAIL  %s: got "%s", expected "%s"\n' "$1" "$2" "$3"
    failed=1
  fi
}
# A check through a connection without a cache reads the disk every time.
uncached=(--content-cache-size-mb=0 --metadata-cache-size-mb=0)
full_check() { rc k "$1" snapshot verify --verify-files-percent=100; }
repo_id() { k "$1" repository status --json 2>>"$W/kopia.log" | jq -r .uniqueIDHex; }
hashes() { (cd "$1" && find . -type f -exec sha256sum {} + | sort -k2); }
nonzero() { if [[ "$2" == 0 ]]; then expect "$1" "exit 0" "a failure"; else expect "$1" ok ok; fi; }
# Size, change times and inode of every file. ctime also moves when a program
# puts the old modification time back.
state() { find "$1" -type f -printf '%P\t%s\t%T@\t%C@\t%i\n' | sort; }
damage() { # overwrite bytes inside every data blob; sync-to names folders p5f, not p/5f3
  local blob n=0
  while IFS= read -r blob; do
    chmod u+w "$blob"
    printf 'XXXXXXXX' | dd of="$blob" bs=1 seek=1000 conv=notrunc 2>/dev/null
    n=$((n + 1))
  done < <(find "$1" -type f -path "$1/p*" -size +100k)
  ((n > 0)) || { echo "FAIL  no data blob was damaged; the test proves nothing" >&2; exit 1; }
}

head -c 3000000 /dev/urandom >src/big.bin
cp src/big.bin src/sub/copy.bin
echo original >src/a.txt
quiet k a repository create filesystem --path="$W/r1"
k a snapshot create src --json >s1.json 2>>kopia.log
id="$(jq -r .id s1.json)"
root="$(jq -r .rootEntry.obj s1.json)"

echo "# Pins"
quiet k a snapshot pin "$id" --add approved-1
k a snapshot list src --json >list.json 2>>kopia.log
new_id="$(jq -r --arg r "$root" '.[] | select(.rootEntry.obj == $r) | .id' list.json)"
expect "a pin changes the snapshot ID" "$([[ "$new_id" != "$id" ]] && echo changed)" changed
nonzero "the old snapshot ID no longer works" "$(rc k a snapshot verify "$id")"
expect "the pin is on the new ID" "$(jq -r --arg i "$new_id" '.[] | select(.id == $i) | .pins | join(" ")' list.json)" approved-1
expect "the root ID finds the pinned snapshot" "$(rc k a snapshot verify --verify-files-percent=100 "$new_id")" 0

for n in 2 3 4 5 6; do
  echo "$n" >src/a.txt
  k a snapshot create src --json >s.json 2>>kopia.log
  ((n > 3)) || quiet k a snapshot pin "$(jq -r .id s.json)" --add "approved-$n"
done
quiet k a policy set src --keep-latest 1 --keep-hourly 0 --keep-daily 0 --keep-weekly 0 --keep-monthly 0 --keep-annual 0
quiet k a snapshot expire src --delete
k a snapshot list src --json >list.json 2>>kopia.log
expect "three approved snapshots survive expiry" "$(jq -r '[.[].pins // [] | .[]] | sort | join(" ")' list.json)" "approved-1 approved-2 approved-3"
expect "expiry removed the unpinned ones" "$(jq length list.json)" 4

echo "# Restore"
mkdir over new
echo mine >over/a.txt
quiet k a snapshot restore "$root" "$W/over" || true
expect "a restore overwrites existing files by default" "$(cat over/a.txt)" original
echo mine >over/a.txt
nonzero "--no-overwrite-files stops" "$(rc k a snapshot restore --no-overwrite-files "$root" "$W/over")"
expect "--no-overwrite-files keeps the file" "$(cat over/a.txt)" mine
expect "one file restores from a folder snapshot" "$(rc k a snapshot restore "$root/sub/copy.bin" "$W/new/copy.bin")" 0
expect "the restored file is identical" "$(cmp new/copy.bin src/big.bin && echo same)" same

expect "SHA-256 of the whole restored folder matches" "$(quiet k a snapshot restore "$root" "$W/all" && [[ "$(hashes src | grep -v ' ./a.txt$')" == "$(hashes all | grep -v ' ./a.txt$')" ]] && echo same)" same

echo "# Files that change or cannot be read"
mkdir live
head -c 200000000 /dev/zero >live/big
touch -r live/big stamp
state live >before
(
  while [[ ! -e stop ]]; do
    printf X | dd of=live/big bs=1 seek=$((RANDOM * 6000)) conv=notrunc 2>/dev/null
    touch -r stamp live/big
  done
) &
writer=$!
status=0
k a snapshot create live --json >live.json 2>live.log || status=$?
touch stop
wait "$writer"
expect "a file changing during the backup gives no error" "$status $(jq -r '.stats.errorCount // 0' live.json)" "0 0"
expect "the changed file kept its size and date" "$(stat -c %s live/big) $([[ live/big -nt stamp || live/big -ot stamp ]] || echo same-date)" "200000000 same-date"
expect "comparing file states before and after finds the change" "$(state live | cmp -s before - || echo changed)" changed

if [[ "$(id -u)" != 0 ]]; then
  mkdir bad
  echo x >bad/yes
  echo y >bad/no
  chmod 000 bad/no
  nonzero "an unreadable file fails the backup" "$(rc k a snapshot create bad)"
  k a snapshot list bad --json >bad.json 2>>kopia.log
  expect "the incomplete snapshot is still listed" "$(jq length bad.json)" 1
  chmod 600 bad/no
fi

echo "# Second copy and damage"
nonzero "sync-to stops when the destination folder is missing" "$(rc k a repository sync-to filesystem --path="$W/missing")"
mkdir r2
nonzero "--must-exist also stops at an empty folder" "$(rc k a repository sync-to filesystem --path="$W/r2" --must-exist)"
expect "the first copy works without --must-exist" "$(rc k a repository sync-to filesystem --path="$W/r2")" 0
expect "later copies work with --must-exist" "$(rc k a repository sync-to filesystem --path="$W/r2" --must-exist)" 0
quiet k b repository connect filesystem --path="$W/r2" "${uncached[@]}"
expect "the copy has the same repository ID" "$(repo_id b)" "$(repo_id a)"
expect "the copy passes a full check on its own" "$(full_check b)" 0

echo "# Read-only connection"
quiet k ro repository connect filesystem --readonly --path="$W/r1" "${uncached[@]}"
blobs="$(state r1; hashes r1)"
expect "a read-only connection can check every file" "$(full_check ro)" 0
expect "a read-only connection can restore" "$(rc k ro snapshot restore "$root" "$W/ro-restore")" 0
nonzero "a read-only connection cannot back up" "$(rc k ro snapshot create src)"
nonzero "a read-only connection cannot pin" "$(rc k ro snapshot pin "$new_id" --add no)"
expect "the repository files did not change" "$([[ "$(state r1; hashes r1)" == "$blobs" ]] && echo same)" same
expect "the saved settings have no cache and are read-only" "$(jq -c '[.caching, .readonly]' ro.config)" '[{},true]'
export KOPIA_CACHE_DIRECTORY="$W/env-cache"
nonzero "a cache folder from the environment breaks the check, so unset it" "$(full_check ro)"
unset KOPIA_CACHE_DIRECTORY

echo "# Wrong repository and damage"
mkdir other
quiet k o repository create filesystem --path="$W/other"
expect "another repository has another ID" "$([[ "$(repo_id o)" != "$(repo_id a)" ]] && echo differs)" differs
nonzero "sync-to refuses a different repository" "$(rc k a repository sync-to filesystem --path="$W/other")"

cp -a r1 r3
damage r3
quiet k c repository connect filesystem --path="$W/r3" "${uncached[@]}"
expect "the default check misses damaged data" "$(rc k c snapshot verify)" 0
nonzero "the full check finds damaged data" "$(full_check c)"
mkdir r4
expect "sync-to copies damaged data without an error" "$(rc k c repository sync-to filesystem --path="$W/r4")" 0
quiet k d repository connect filesystem --path="$W/r4" "${uncached[@]}"
nonzero "the full check finds the damage in that copy" "$(full_check d)"
expect "an earlier good copy is still good" "$(full_check b)" 0

echo "# Password"
quiet k a repository change-password --new-password=dummy-new
expect "an earlier copy still opens with the old password" "$(rc k e repository connect filesystem --path="$W/r2")" 0
PW=wrong
nonzero "a wrong password does not open it" "$(rc k f repository connect filesystem --path="$W/r2")"
PW=dummy-one

echo "# Damage after a good check"
quiet k g repository connect filesystem --path="$W/r2"
expect "a connection with a cache passes on good data" "$(full_check g)" 0
damage r2
expect "that connection still passes on damaged data" "$(full_check g)" 0
nonzero "a connection without a cache finds the damage" "$(full_check b)"
PW=dummy-new
expect "copying again reports success" "$(rc k a repository sync-to filesystem --path="$W/r2" --must-exist)" 0
PW=dummy-one
nonzero "copying again does not repair the damage" "$(full_check b)"

exit "$failed"
