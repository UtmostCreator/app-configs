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

usage() {
  echo "usage: vicinae-toggle-app <app_id> [wm_class] [-- command [argument...]]" >&2
  exit 2
}

app_id="${1:-}"
[ -n "$app_id" ] || usage
shift
wm_class="$app_id"
if [ "$#" -gt 0 ] && [ "$1" != "--" ]; then
  wm_class="${1:-$app_id}"
  shift
fi
# The command that starts the app. Only a backend that launches applications
# itself (wb_supports launch) uses it.
launch_cmd=()
if [ "$#" -gt 0 ]; then
  [ "$1" = "--" ] && [ "$#" -gt 1 ] || usage
  shift
  launch_cmd=("$@")
fi

launch() {
  # niri starts the command in a scope of its own, named after it. Through
  # Vicinae the app would run inside vicinae.service, and as a child of this
  # helper in the helper's scope, so here there is no fallback to either.
  if wb_supports launch; then
    if [ "${#launch_cmd[@]}" -eq 0 ]; then
      echo "vicinae-toggle-app: $app_id is not running and there is no command to start it; add it after the window class: -- <command>" >&2
      exit 1
    fi
    wb_launch "${launch_cmd[@]}" && exit 0
    echo "vicinae-toggle-app: could not start ${launch_cmd[0]}" >&2
    exit 1
  fi
  vicinae app launch "$app_id" && exit 0
  if [ "$app_id" = "com.mitchellh.ghostty" ]; then
    exec ghostty --gtk-single-instance=true
  fi
  if [ "$app_id" = "brave-browser" ]; then
    exec brave
  fi
  exit 1
}

# Remember one window ID per sanitized class under the runtime directory
# or /tmp. Files can outlive a session, so check against the current list.
state_dir="${XDG_RUNTIME_DIR:-/tmp}/vicinae-toggle-app"
mkdir -p "$state_dir" 2>/dev/null || true
mru_key="$(printf '%s' "$wm_class" | tr '[:upper:]' '[:lower:]' | sed 's#[^A-Za-z0-9._-]#_#g')"
mru_file="$state_dir/$mru_key"

mru_read() {
  [ -f "$mru_file" ] && cat "$mru_file" 2>/dev/null || true
}
mru_write() {
  printf '%s' "$1" > "$mru_file" 2>/dev/null || true
}

# wb_list returns 1 when the window service cannot be reached and 2 when its
# reply is not a window list; neither may look like "no windows".
json="$(wb_list)" || {
  if [ "$?" -eq 1 ]; then
    case "$wb_backend" in
      # TODO(niri-trial): pending test and removal, see T-0032.
      niri) echo "vicinae-toggle-app: cannot list windows (is niri running?)" >&2 ;;
      *) echo "vicinae-toggle-app: cannot list windows (is the Vicinae GNOME extension enabled?)" >&2 ;;
    esac
  else
    echo "vicinae-toggle-app: invalid window list" >&2
  fi
  exit 1
}

# Case-insensitive match on wm_class. jq emits one window id per query
# (or empty):
#   focused_id = the app's currently-foreground window, if any
#   any_id     = the first matching window (fallback target)
#   ids        = newline-separated list of ALL matching window ids, used
#                to validate a remembered MRU id is still alive
focused_id="$(printf '%s' "$json" | jq -r --arg c "$wm_class" '
  [ .[] | select((.wm_class // "" | ascii_downcase) == ($c | ascii_downcase)) ]
  | (map(select(.has_focus == true)) | .[0].id) // empty' 2>/dev/null)"

any_id="$(printf '%s' "$json" | jq -r --arg c "$wm_class" '
  [ .[] | select((.wm_class // "" | ascii_downcase) == ($c | ascii_downcase)) ]
  | (.[0].id) // empty' 2>/dev/null)"

ids="$(printf '%s' "$json" | jq -r --arg c "$wm_class" '
  .[] | select((.wm_class // "" | ascii_downcase) == ($c | ascii_downcase)) | .id' 2>/dev/null)"

# Record MRU: whenever a window of this app is focused (about to be
# hidden or already in front), remember it as the one to restore next.
if [ -n "$focused_id" ]; then
  mru_write "$focused_id"
fi

# TODO(niri-trial): pending test and removal, see T-0032.
# With a list in focus order (niri), a second window of the focused app is the
# one to go to: treat it as an app that is not focused. The focused window is
# left out by id, because niri notes the time of a new focus late.
if [ -n "$focused_id" ] && wb_supports recency_order; then
  other_id="$(printf '%s\n' "$ids" | grep -vxF "$focused_id" | head -n 1)"
  if [ -n "$other_id" ]; then
    any_id="$other_id"
    focused_id=""
  fi
fi

if [ -n "$focused_id" ]; then
  # App is in the foreground -> send it to the background. The MRU is
  # already recorded above, so re-pressing later returns to THIS window.
  # TODO(niri-trial): pending test and removal, see T-0032.
  # A backend that cannot hide (niri) goes back to the previous window.
  if wb_supports hide; then
    wb_hide "$focused_id" >/dev/null 2>&1 || true
  elif wb_supports focus_previous; then
    wb_focus_previous >/dev/null 2>&1 || true
  fi
  exit 0
elif [ -n "$any_id" ]; then
  # App is running but not focused -> bring forward the most-recently-used
  # window if it still exists, otherwise the first matching window. This
  # keeps multi-window apps (e.g. two VS Code projects) stable on the last
  # project you used instead of jumping to whichever is first in the list.
  # TODO(niri-trial): pending test and removal, see T-0032.
  # A backend whose list is already most-recently-focused first (niri) makes
  # any_id the answer. Ignore the saved ID on that backend.
  target_id="$any_id"
  mru_id=""
  wb_supports recency_order || mru_id="$(mru_read)"
  if [ -n "$mru_id" ] && printf '%s\n' "$ids" | grep -qxF "$mru_id"; then
    target_id="$mru_id"
  fi
  if wb_focus "$target_id" >/dev/null 2>&1; then
    mru_write "$target_id"
    exit 0
  fi
  # A failed activation does not mean the app needs another window.
  echo "vicinae-toggle-app: could not activate window $target_id" >&2
  exit 1
else
  # Not running -> launch a fresh instance.
  launch
fi
