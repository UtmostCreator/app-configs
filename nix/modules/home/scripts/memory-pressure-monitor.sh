# Packaged by memory-pressure-monitor.nix. Run beside the Python source for fixtures.
set -eu
monitor_program="${monitor_program:-$(dirname -- "${BASH_SOURCE[0]}")/memory-pressure-monitor.py}"
exec python3 -I "$monitor_program" "$@"
