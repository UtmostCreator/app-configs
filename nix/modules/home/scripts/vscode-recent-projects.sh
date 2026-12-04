set -euo pipefail

# Tools. The Nix wrapper (nix/modules/home/gui.nix) sets these to absolute
# store paths, so the installed script calls the same binaries as before and
# the PATH that VS Code inherits is left alone. Unset (as in the tests), they
# fall back to the command name on PATH.
python3_bin="${VRP_PYTHON3:-python3}"
code_bin="${VRP_CODE:-code}"
basename_bin="${VRP_BASENAME:-basename}"
busctl_bin="${VRP_BUSCTL:-busctl}"
jq_bin="${VRP_JQ:-jq}"
gdbus_bin="${VRP_GDBUS:-gdbus}"

# Window backend (wb_* functions, see window-backend.sh). The installed script
# has it inlined above this text by gui.nix; run from the repo, source it from
# this directory.
if ! declare -F wb_list >/dev/null; then
  wb_dir="${BASH_SOURCE[0]%/*}"
  [ "$wb_dir" != "${BASH_SOURCE[0]}" ] || wb_dir=.
  # shellcheck source=/dev/null
  . "$wb_dir/window-backend.sh"
fi
# The backend gets the same tools as this script, not whatever is on PATH.
# Not exported, so the environment VS Code inherits is left alone.
# shellcheck disable=SC2034  # read by the wb_* functions
WB_BUSCTL="$busctl_bin" WB_JQ="$jq_bin" WB_GDBUS="$gdbus_bin"

# Extract recent folders (newest first, de-duplicated) from VS Code's
# state DBs, then let the user pick one via Vicinae's dmenu popup.
selected="$(
  "$python3_bin" - <<'PY' | vicinae dmenu --navigation-title "VS Code" --placeholder "Open recent project…"
from pathlib import Path
import json
import sqlite3
import urllib.parse

home = Path.home()

# Read order = priority; first DB that yields an entry wins for ordering.
dbs = [
    home / ".config/Code/User/globalStorage/state.vscdb",
    home / ".config/Code - Insiders/User/globalStorage/state.vscdb",
    home / ".config/VSCodium/User/globalStorage/state.vscdb",
    home / ".vscode-shared/sharedStorage/state.vscdb",
    home / ".vscode-insiders-shared/sharedStorage/state.vscdb",
    home / ".vscodium-shared/sharedStorage/state.vscdb",
]

def file_uri_to_path(uri):
    if not uri or not uri.startswith("file://"):
        return None
    return urllib.parse.unquote(urllib.parse.urlparse(uri).path)

seen = set()

for db in dbs:
    if not db.exists():
        continue
    try:
        con = sqlite3.connect(f"file:{db}?mode=ro", uri=True)
        rows = con.execute(
            "SELECT value FROM ItemTable "
            "WHERE key = 'history.recentlyOpenedPathsList'"
        ).fetchall()
        con.close()
    except Exception:
        continue

    for (value,) in rows:
        try:
            data = json.loads(value)
        except Exception:
            continue
        for entry in data.get("entries", []):
            path = None
            if "folderUri" in entry:
                path = file_uri_to_path(entry.get("folderUri"))
            elif "workspace" in entry:
                path = file_uri_to_path(entry["workspace"].get("configPath"))
            if path and path not in seen and Path(path).exists():
                seen.add(path)
                print(path)
PY
)"

# No selection (popup dismissed) -> do nothing.
[ -n "${selected:-}" ] || exit 0

wm_class="code"
# What the project's window title carries: the folder name, or for a workspace
# file its name without the extension, followed by " (Workspace)".
proj_name="$("$basename_bin" "$selected")"
case "$proj_name" in
  *.code-workspace) proj_name="${proj_name%.code-workspace} (Workspace)" ;;
esac

# The ids of the VS Code windows that exist before the open. A VS Code window
# that is not among them afterwards was created by the open. When the list
# cannot be read, nothing is known and only a title can identify the project.
# shellcheck disable=SC2016  # $c is a jq variable, not a shell one
before="$(wb_list | "$jq_bin" -c --arg c "$wm_class" '
  [ .[] | select((.wm_class // "" | ascii_downcase) == ($c | ascii_downcase)) | .id ]' 2>/dev/null)" || before=""
[ -n "$before" ] || before=null

# Open the folder. `code` reuses the existing VS Code instance and opens
# the folder INTO it, but on GNOME Wayland it does NOT raise/focus the
# window when VS Code was already running in the background. So we open
# the folder, then explicitly focus the project's window through the same
# window backend as vicinae-toggle-app.
# Failures are surfaced (stderr + exit status), not swallowed: a failed
# open must not look like success. `code` output stays quiet on success.
#
# A backend that launches applications (niri) starts `code` itself, in a scope
# of its own; as a child of this script VS Code would share the script's scope.
# The backend only reports that it accepted the command, so on that path a
# failure of `code` itself is not seen here.
if wb_supports launch; then
  if ! wb_launch "$code_bin" "$selected"; then
    echo "vscode-recent-projects: could not start '$code_bin $selected'" >&2
    exit 1
  fi
elif ! code_out="$("$code_bin" "$selected" 2>&1)"; then
  echo "vscode-recent-projects: 'code $selected' failed: $code_out" >&2
  exit 1
fi

# `code` may need a moment to (re)attach the folder to a window before a
# window of class `code` is listable/activatable. Poll briefly.
for _ in 1 2 3 4 5 6 7 8 9 10; do
  json="$(wb_list)" || { sleep 0.3; continue; }
  # The project's window is the `code` window whose title names the project:
  # VS Code separates the title's parts with " - " (in its default format,
  # "file - app-configs - Visual Studio Code", and in this repo's window.title,
  # "file - app-configs"), so the name has to stand between two separators or
  # at an end. A substring is not enough: "app" is not "app-configs". The
  # title has the folder's name, not its path, so two open projects with the
  # same folder name cannot be told apart; the first listed wins.
  # Failing that, a `code` window that did not exist before the open: VS Code
  # shows "Visual Studio Code" for a while before the name appears.
  # Never any other VS Code window: that would raise an unrelated project.
  # shellcheck disable=SC2016  # $c, $n and $before are jq variables, not shell ones
  win_id="$(printf '%s' "$json" | "$jq_bin" -r --arg c "$wm_class" --arg n "$proj_name" --argjson before "$before" '
    [ .[] | select((.wm_class // "" | ascii_downcase) == ($c | ascii_downcase)) ]
    | ( (map(select((" - " + (.title // "") + " - ") | contains(" - " + $n + " - "))) | .[0].id)
        // (if $before == null then null
            else (map(select(.id as $id | $before | index($id) | not)) | .[0].id) end) ) // empty' 2>/dev/null)"
  if [ -n "$win_id" ]; then
    wb_focus "$win_id" >/dev/null 2>&1 || true
    exit 0
  fi
  sleep 0.3
done
# Window backend unavailable or no window of the project yet -> `code` already
# did the open; exit cleanly so the hotkey never wedges.
exit 0
