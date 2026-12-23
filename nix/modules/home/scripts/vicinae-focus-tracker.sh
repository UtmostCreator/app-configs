set -u

# Window backend (wb_* functions, see window-backend.sh). The installed script
# has it inlined above this text by gui.nix; run from the repo, source it from
# this directory.
if ! declare -F wb_list >/dev/null; then
  wb_dir="${BASH_SOURCE[0]%/*}"
  [ "$wb_dir" != "${BASH_SOURCE[0]}" ] || wb_dir=.
  # shellcheck source=/dev/null
  . "$wb_dir/window-backend.sh"
fi

state_dir="${XDG_RUNTIME_DIR:-/tmp}/vicinae-toggle-app"
mkdir -p "$state_dir" 2>/dev/null || true

while :; do
  if json="$(wb_list)"; then
    # One jq gives the file name (the window class) and the id: this loop runs
    # four times a second.
    focused="$(printf '%s' "$json" | jq -r '
      first(.[] | select(.has_focus == true))
      | [((.wm_class // "") | ascii_downcase | gsub("[^a-z0-9._-]"; "_")), (.id | tostring)] | @tsv
    ' 2>/dev/null)"
    key="${focused%%$'\t'*}"
    id="${focused#*$'\t'}"
    if [ -n "$key" ] && [ -n "$id" ]; then
      printf '%s' "$id" > "$state_dir/$key" 2>/dev/null || true
    fi
  fi
  sleep 0.25
done
