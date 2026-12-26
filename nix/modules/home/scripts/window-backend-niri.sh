# TODO(niri-trial): pending test and removal, see T-0032.
# Niri backend for window-backend.sh (sourced, or inlined by
# niri-window-actions.nix on the Niri host). The Niri KDL binds keys to the
# helpers; nothing here is verified on hardware (T-0031).
#
# Talks to the compositor through `niri msg`. Field names follow niri-ipc
# v26.04 (Window, Timestamp); the argv was checked against niri 26.04 in the
# linux-niri test guest.
#
# Mapping to the shared window shape: app_id becomes wm_class, is_focused
# becomes has_focus, and a missing app id or title becomes "". wb_list prints
# the windows most recently focused first, by niri's own focus_timestamp to
# the nanosecond, so the first window of an application is the one to return
# to. Windows that were never focused come last, in niri's order.
#
# Niri has no minimise and no absolute window geometry, so hide and
# move-resize are unsupported: both fail without calling niri, and
# wb_supports says so. In place of hide it offers focus_previous, the window
# focused before the current one. In place of move-resize it offers
# resize_percent, a share of the output by window id. recency_order is
# supported: wb_list order is the recency order, so callers need no state of
# their own to find the last-used window.
#
# Tools come from PATH unless WB_NIRI or WB_JQ name them.
# Exit status of a read: 0 = printed, 1 = the niri call failed, 2 = the reply
# was not the expected JSON, 3 = no window is focused (wb_focused only).

wb_niri_msg() { "${WB_NIRI:-niri}" msg "$@" 2>/dev/null; }

# wb_niri_read <request> <jq-filter>: print the filtered reply of one request.
wb_niri_read() {
  local raw
  raw="$(wb_niri_msg --json "$1")" || return 1
  printf '%s' "$raw" | "${WB_JQ:-jq}" -ce "$2" 2>/dev/null || return 2
}

wb_niri_window='{
  id,
  wm_class: (.app_id // ""),
  title: (.title // ""),
  has_focus: (.is_focused == true),
  pid,
  workspace_id,
  focus_timestamp
}'

wb_niri_list() {
  wb_niri_read windows "
    if type == \"array\" and all(.[]; type == \"object\" and (.id | type) == \"number\") then
      map($wb_niri_window)
      | sort_by(
          if .focus_timestamp == null then [1, 0, 0]
          else [0, -(.focus_timestamp.secs // 0), -(.focus_timestamp.nanos // 0)]
          end)
    else empty end"
}

# niri answers `null` when no window is focused; that is status 3, not a
# broken reply.
wb_niri_focused() {
  local raw
  raw="$(wb_niri_msg --json focused-window)" || return 1
  [ "$raw" != null ] || return 3
  printf '%s' "$raw" | "${WB_JQ:-jq}" -ce "
    select(type == \"object\" and (.id | type) == \"number\")
    | (.layout.window_size // [null, null]) as \$size
    | $wb_niri_window + {width: \$size[0], height: \$size[1]}" 2>/dev/null || return 2
}

wb_niri_outputs() { wb_niri_msg --json outputs; }

# niri 26.04 exits 0 for focus-window on an id that does not exist, so a
# window that closed in the meantime would look focused. Check the list first.
wb_niri_focus() {
  case "${1:-}" in
    '' | *[!0-9]*) return 1 ;;
  esac
  local raw
  raw="$(wb_niri_msg --json windows)" || return 1
  printf '%s' "$raw" \
    | "${WB_JQ:-jq}" -e --argjson id "$1" "any(.[]; .id == \$id)" >/dev/null 2>&1 || return 1
  wb_niri_msg action focus-window --id "$1" >/dev/null
}

# niri starts the command in app-niri-<command>-<pid>.scope, a scope of its
# own under app.slice (measured in the graphical test guest). It exits 0 for a
# command that does not exist, so look the command up first. The lookup uses
# this shell's PATH; niri resolves the name with its own.
wb_niri_launch() {
  [ -n "${1:-}" ] || return 1
  type -P -- "$1" >/dev/null 2>&1 || {
    echo "window-backend: cannot launch '$1': command not found" >&2
    return 1
  }
  wb_niri_msg action spawn -- "$@" >/dev/null
}

# niri keeps the order itself and skips a window that was only passed
# through. With no earlier window the action changes nothing and exits 0; when
# the previous window has closed it goes to the one before (both measured in
# the graphical test guest).
wb_niri_focus_previous() { wb_niri_msg action focus-window-previous >/dev/null; }

wb_niri_hide() {
  echo "window-backend: niri cannot hide a window" >&2
  return 1
}

wb_niri_move_resize() {
  echo "window-backend: niri cannot move or resize a window to absolute coordinates" >&2
  return 1
}

# wb_niri_resize_percent <id> <width%> <height%>: size the window as a share
# of its output and centre it. Measured in the graphical test guest
# (1280x800, niri 26.04): 75% wide is 932 px tiled and 960 px floating, 100%
# high is the full working height; both work on a window that is not focused
# and after maximize-column. A floating window is centred on both axes; a
# tiled one has its column centred, which niri does not report back. In a
# column of several windows the width applies to the column and the height
# request changed nothing. A fullscreen window keeps its size until it leaves
# fullscreen. niri exits 0 for an id that does not exist.
wb_niri_resize_percent() {
  local value
  [ $# -eq 3 ] || return 1
  for value in "$@"; do
    case "$value" in
      '' | *[!0-9]*) return 1 ;;
    esac
  done
  wb_niri_msg action set-window-width --id "$1" "$2%" >/dev/null || return 1
  wb_niri_msg action set-window-height --id "$1" "$3%" >/dev/null || return 1
  wb_niri_msg action center-window --id "$1" >/dev/null
}

wb_niri_supports() {
  case "${1:-}" in
    list | focused | outputs | focus | focus_previous | resize_percent | launch | recency_order) return 0 ;;
    *) return 1 ;;
  esac
}
