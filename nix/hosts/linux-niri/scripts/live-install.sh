#!/usr/bin/env bash
# TODO(niri-trial): pending test and removal, see T-0032.
# niri-install: the one command on the live USB. It takes this repository from
# the stick, lists the internal disks, asks which one to erase and starts the
# installer with --internal. The installer does every check and asks for the
# erase confirmation, the disk passphrase and the login password itself.
#
#   niri-install
#
# Changes nothing itself except a checkout in the live home, which is in memory.
set -euo pipefail
case "${1:-}" in
  '') ;;
  -h | --help) sed -n '3,/^set /{/^set /!p;}' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
  *) printf 'niri-install: unknown argument: %s (try --help)\n' "$1" >&2; exit 2 ;;
esac
[[ -t 0 && $EUID != 0 ]] || { echo 'Run niri-install at the console as the ordinary live user, without sudo.' >&2; exit 2; }
checkout="$HOME/app-configs"
if [[ ! -d "$checkout/.git" ]]; then
  git clone -q -b main /iso/app-configs.bundle "$checkout" \
    || { echo 'FAIL  The repository on the stick could not be read. Nothing was changed.' >&2; exit 1; }
fi
live="$(findmnt -rn -M /iso -o SOURCE || true)"
live="$(lsblk -snrpo NAME,TYPE "${live:-/dev/null}" 2>/dev/null | awk '$2 == "disk" { print $1 }')"

links=()
while read -r node tran type; do
  [[ "$type" == disk && "$node" != "$live" && "$tran" =~ ^(nvme|sata)$ ]] || continue
  for link in /dev/disk/by-id/nvme-* /dev/disk/by-id/ata-*; do
    [[ -L "$link" && "$link" != *-part[0-9]* && "$link" != */nvme-eui.* && "$link" != */nvme-nvme.* ]] || continue
    if [[ "$(readlink -e "$link")" == "$node" ]]; then links+=("$link"); break; fi
  done
done < <(lsblk -dnpro NAME,TRAN,TYPE)
((${#links[@]})) || { echo 'FAIL  No internal NVMe or SATA disk was found. Nothing was changed.' >&2; exit 1; }

printf 'Internal disks. The one you choose is ERASED; the others are not touched.\n'
for i in "${!links[@]}"; do
  node="$(readlink -e "${links[i]}")"
  printf '\n  %s) %s\n' "$((i + 1))" "$(lsblk -dno NAME,SIZE,MODEL,SERIAL "$node")"
  lsblk -nro NAME,SIZE,FSTYPE,LABEL "$node" | sed '1d; s/^/       /'
done
printf '\n'
read -r -p 'Number of the disk to install Niri on (Enter cancels): ' pick || pick=""
if ! [[ "$pick" =~ ^[0-9]+$ ]] || ((pick < 1 || pick > ${#links[@]})); then
  echo 'Cancelled. Nothing was changed.'
  exit 1
fi
exec bash "$checkout/ops/niri/install.sh" --install --internal --target "${links[pick - 1]}"
