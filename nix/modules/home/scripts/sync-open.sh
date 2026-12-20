# sync-open: ensure the Syncthing user service is running, wait for its Web UI,
# then open it. Tools come from PATH (pinned by the Nix wrapper in gui.nix).
#
# SYNC_OPEN_TIMEOUT (default 15 seconds) starts after service startup.
# Check the deadline after each failed probe. The final sleep and probe
# can run past it, and a late successful response still opens the UI.
set -euo pipefail

url="${SYNC_OPEN_URL:-http://127.0.0.1:8384/}"
timeout_s="${SYNC_OPEN_TIMEOUT:-15}"
case "$timeout_s" in
  '' | *[!0-9]*)
    echo "sync-open: SYNC_OPEN_TIMEOUT must be a whole number of seconds" >&2
    exit 2
    ;;
esac
# Force base 10 so a leading zero ("08") is not read as invalid octal.
timeout_s=$((10#$timeout_s))

# Start the service if it is not already active (idempotent).
if ! systemctl --user is-active --quiet syncthing.service; then
  systemctl --user start syncthing.service
fi

deadline=$((SECONDS + timeout_s))
while :; do
  # Limit each probe to one second. Any HTTP status, including an error
  # response, is enough to open the URL.
  code="$(curl -sS --max-time 1 -o /dev/null -w '%{http_code}' "$url" 2>/dev/null || true)"
  if [ -n "$code" ] && [ "$code" != "000" ]; then
    exec xdg-open "$url"
  fi
  [ "$SECONDS" -lt "$deadline" ] || break
  sleep 0.5
done

echo "sync-open: Web UI at $url not ready after ${timeout_s}s; not opening it" >&2
exit 1
