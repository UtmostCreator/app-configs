# Window backend: the one interface the window helpers (vicinae-toggle-app,
# vicinae-focus-tracker, vicinae-resize, vscode-recent-projects) use to reach
# the compositor. Sourced, never executed.
#
#   wb_list                        print the JSON array of windows
#                                  ({id, wm_class, title, has_focus, ...})
#   wb_focused                     print the focused window as a JSON object
#                                  ({id, x, y, width, height, ...})
#   wb_outputs                     print the backend's monitor layout
#   wb_focus <id>                  bring a window to the front
#   wb_hide <id>                   send a window to the background
#   wb_focus_previous              go back to the window focused before the
#                                  current one (for a backend that cannot hide)
#   wb_move_resize <id> <x> <y> <w> <h>
#   wb_resize_percent <id> <width%> <height%>
#                                  size a window as a share of its output and
#                                  centre it (for a backend with no absolute
#                                  geometry)
#   wb_launch <command> [arg...]   start an application as the compositor
#                                  starts its own (niri: in a scope named
#                                  after the command)
#   wb_supports <function>         succeed if the backend implements it:
#                                  list, focused, outputs, focus, hide,
#                                  focus_previous, move_resize,
#                                  resize_percent, launch,
#                                  recency_order (a capability,
#                                  not a function: wb_list prints the most
#                                  recently focused window first; without it
#                                  the list order says nothing about use)
#
# Reads print to stdout and return non-zero (printing nothing) on failure;
# actions return the backend's exit status and leave output handling to the
# caller.
#
# Backend: $WINDOW_BACKEND if set, else gnome. Known backends are gnome and
# niri; nothing is detected from the session. A backend is a
# window-backend-<name>.sh file defining wb_<name>_<function>.
#
# Loading. The installed helpers are single files: gui.nix inlines the backend
# file and this one ahead of the helper body, so nothing is sourced from a
# runtime path. Run straight from the repo (tests), a helper sources this file
# from its own directory, and this file sources its backend the same way. Each
# source is skipped when the functions already exist.

# TODO(gnome-removal): goes when the owner approves it, see T-0101 (then niri is the only backend).
wb_backend="${WINDOW_BACKEND:-gnome}"
case "$wb_backend" in
  # TODO(niri-trial): pending test and removal, see T-0032.
  gnome | niri) ;;
  *)
    echo "window-backend: unknown WINDOW_BACKEND '$wb_backend' (supported: gnome, niri)" >&2
    exit 2
    ;;
esac

if ! declare -F "wb_${wb_backend}_list" >/dev/null; then
  wb_dir="${BASH_SOURCE[0]%/*}"
  [ "$wb_dir" != "${BASH_SOURCE[0]}" ] || wb_dir=.
  # shellcheck source=/dev/null
  . "$wb_dir/window-backend-$wb_backend.sh"
fi

wb_list() { "wb_${wb_backend}_list"; }
wb_focused() { "wb_${wb_backend}_focused"; }
wb_outputs() { "wb_${wb_backend}_outputs"; }
wb_focus() { "wb_${wb_backend}_focus" "$@"; }
wb_hide() { "wb_${wb_backend}_hide" "$@"; }
wb_focus_previous() { "wb_${wb_backend}_focus_previous"; }
wb_move_resize() { "wb_${wb_backend}_move_resize" "$@"; }
wb_resize_percent() { "wb_${wb_backend}_resize_percent" "$@"; }
wb_launch() { "wb_${wb_backend}_launch" "$@"; }
wb_supports() { "wb_${wb_backend}_supports" "$@"; }
