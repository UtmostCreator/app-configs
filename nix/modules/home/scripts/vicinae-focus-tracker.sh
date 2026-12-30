# TODO(gnome-removal): goes when the owner approves it, see T-0101 (whole file).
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

last_class=""
while :; do
  if json="$(wb_list)"; then
    focused="$(printf '%s' "$json" | jq -r '
      first(.[] | select(.has_focus == true)) | (.id | tostring), (.wm_class // "")
    ' 2>/dev/null)"
    id="${focused%%$'\n'*}"
    wm_class="${focused#*$'\n'}"
    if [ -n "$id" ] && [ -n "$wm_class" ] && [ "$wm_class" != "$focused" ]; then
      # Same rule as mru_key in vicinae-toggle-app.sh, which reads the file. Only
      # for another window class than last time: this loop runs four times a second.
      if [ "$wm_class" != "$last_class" ]; then
        last_class="$wm_class"
        key="$(printf '%s' "$wm_class" | tr '[:upper:]' '[:lower:]' | sed 's#[^A-Za-z0-9._-]#_#g')"
      fi
      printf '%s' "$id" > "$state_dir/$key" 2>/dev/null || true
    fi
  fi
  sleep 0.25
done
