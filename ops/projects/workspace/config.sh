#!/usr/bin/env bash
# Shared backend development constants.

WS_SCRIPTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WS_PROJECTS_ROOT_DIR="$(cd "$WS_SCRIPTS_DIR/.." && pwd)"
WS_TMUX_SCRIPTS_DIR="$WS_PROJECTS_ROOT_DIR/tmux"
WS_LOGGING_SCRIPTS_DIR="$WS_PROJECTS_ROOT_DIR/logging"
WS_HEALTH_SCRIPTS_DIR="$WS_PROJECTS_ROOT_DIR/health"
# Laravel Herd (macOS-only) keeps the apps in ~/Herd. Override on other hosts.
WS_HERD_ROOT_DIR="${WS_HERD_ROOT_DIR:-$HOME/Herd}"

WS_TMUX_SESSION="ws-dev"
WS_PANE_LOG="app-logs"
WS_PANE_BACKEND="ws-backend"
WS_PANE_FRONTEND="ws-frontend"

WS_REDIS_CONTAINER_NAME="redis"
WS_REDIS_PORT="6379"

WS_FRONTEND_HOST="0.0.0.0"
WS_FRONTEND_PORT="3000"
WS_FRONTEND_TARGET_PORT="3001"
WS_FRONTEND_NETLIFY_CONTEXT="dev"
WS_NODE_RUNTIME="node@22"

WS_BACKEND_APP_DIR="$WS_HERD_ROOT_DIR/backend"
WS_FRONTEND_APP_DIR="$WS_HERD_ROOT_DIR/web-frontend"
WS_INTEGRATION_APP_DIR="$WS_HERD_ROOT_DIR/integration"
WS_UI_COMPONENTS_DIR="$WS_HERD_ROOT_DIR/ui-components"
WS_PAYMENTS_DIR="$WS_HERD_ROOT_DIR/payments"

WS_LOG_DIR="$HOME/logs"
WS_BACKEND_LOG_FILE="$WS_LOG_DIR/backend-npm.log"
WS_FRONTEND_LOG_FILE="$WS_LOG_DIR/web-frontend-npm.log"

WS_BACKEND_JUSTFILE="$WS_BACKEND_APP_DIR/justfile"

# macOS-only (Herd). verify-workspace treats a missing file as the default port.
WS_HERD_DNSMASQ_CONF="$HOME/Library/Application Support/Herd/config/dnsmasq/dnsmasq.conf"
WS_DNSMASQ_DEFAULT_PORT="53"

WS_SCRIPT_OPEN_WORKSPACE="$WS_TMUX_SCRIPTS_DIR/master.sh"
WS_SCRIPT_REPO_CHECKS="$WS_HEALTH_SCRIPTS_DIR/repo-checks.sh"
WS_SCRIPT_VERIFY_WORKSPACE="$WS_HEALTH_SCRIPTS_DIR/verify-workspace.sh"
WS_SCRIPT_WATCH_LOGS="$WS_LOGGING_SCRIPTS_DIR/watch/watch.sh"
WS_SCRIPT_START_STACK="$WS_SCRIPTS_DIR/stack/start.sh"
WS_SCRIPT_STOP_STACK="$WS_SCRIPTS_DIR/stack/stop.sh"
WS_SCRIPT_START_FRONTEND="$WS_SCRIPTS_DIR/frontend/start.sh"
WS_SCRIPT_STOP_FRONTEND="$WS_SCRIPTS_DIR/frontend/stop.sh"
WS_SCRIPT_FRONTEND_DEBUG="$WS_SCRIPTS_DIR/frontend/debug.sh"
WS_SCRIPT_LOG_CAPTURE="$WS_LOGGING_SCRIPTS_DIR/capture.sh"

# ws_is_frontend_process <pid>: it works in the web-frontend folder. A name, a
# PID or a port alone can belong to any other program or project.
ws_is_frontend_process() {
	local app cwd
	app="$(cd "$WS_FRONTEND_APP_DIR" 2>/dev/null && pwd -P)" || return 1
	if [[ -d /proc/$$ ]]; then
		cwd="$(readlink "/proc/$1/cwd" 2>/dev/null)" || return 1
	else
		cwd="$(lsof -a -p "$1" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p' | head -n 1)" || return 1
	fi
	[[ -n "$cwd" && ( "$cwd" == "$app" || "$cwd" == "$app"/* ) ]]
}

# ws_offer_fix <fix>: ask, then run a fix that ws-verify suggests. The ws-* names
# are aliases of the interactive shell, so they are defined here as functions.
# A fix that starts with "by hand:" is an instruction and is only shown.
ws_offer_fix() {
	local fix="$1" answer rc=0
	if [[ "$fix" == "by hand:"* ]]; then
		printf 'Do this yourself: %s\n' "${fix#by hand: }"
		return 0
	fi
	if command -v gum >/dev/null 2>&1; then
		gum confirm "Run: $fix?" || return 1
	else
		printf 'Run: %s? [y/N] ' "$fix"
		read -r answer
		[[ "$answer" =~ ^[Yy]$ ]] || return 1
	fi
	(
		ws() { bash "$WS_SCRIPT_OPEN_WORKSPACE" "$@"; }
		ws-verify() { bash "$WS_SCRIPT_VERIFY_WORKSPACE" "$@"; }
		ws-logs() { bash "$WS_SCRIPT_WATCH_LOGS" "$@"; }
		ws-stop-logs() { bash "$WS_LOGGING_SCRIPTS_DIR/watch/stop-watch.sh" "$@"; }
		ws-stack() { bash "$WS_SCRIPT_START_STACK" "$@"; }
		ws-stop-stack() { bash "$WS_SCRIPT_STOP_STACK" "$@"; }
		ws-frontend() { bash "$WS_SCRIPT_START_FRONTEND" "$@"; }
		ws-stop-frontend() { bash "$WS_SCRIPT_STOP_FRONTEND" "$@"; }
		eval "$fix"
	) || rc=$?
	((rc == 0)) || printf 'FAIL  fix  stopped with exit %s: %s\n' "$rc" "$fix" >&2
	return "$rc"
}

# ws_ensure_herd [--app]: make sure Herd's services (and, with --app, the Herd
# desktop app) are running. Herd is macOS-only, so on any other host the step
# is skipped with a single message instead of failing on `open`/`herd`.
ws_ensure_herd() {
	local os
	os="$(uname -s)"
	if [[ "$os" != Darwin ]]; then
		echo "Skipping Herd: Laravel Herd is macOS-only (this host is $os)."
		return 0
	fi
	if [[ "${1:-}" == --app ]]; then
		echo "Ensuring Herd app and services are running..."
		open -ga Herd >/dev/null 2>&1 || open -a Herd
	else
		echo "Ensuring Herd services are running..."
	fi
	herd start
}

# ws_ensure_docker: make sure a Docker daemon is reachable. macOS restarts
# the Colima VM (cpu=2, memory=2GiB, vm-type=vz) and logs to ~/logs/colima.
# Other hosts (WSL2, Linux) use the daemon that is already running; Colima
# there would be a VM inside a VM, and vz is macOS-only. The hint names the
# host-neutral start step first, then the NixOS/NixOS-WSL install path
# (sys-setup, ADR-0003; Docker Desktop is not recommended).
ws_ensure_docker() {
	if [[ "$(uname -s)" != Darwin ]]; then
		local problem
		if problem="$(LC_ALL=C docker info 2>&1 >/dev/null)"; then
			echo "Using the running Docker daemon (Colima is macOS-only here)."
			return 0
		fi
		if [[ "$problem" == *"permission denied"* ]]; then
			echo "[ERROR] Your user may not use Docker. If you were just added to the docker group," \
				"log out and in again. Your groups now: $(id -Gn)" >&2
			return 1
		fi
		echo "[ERROR] No Docker daemon reachable. Start Docker Engine:" \
			"sudo systemctl start docker. On NixOS or NixOS-WSL, install it with" \
			"'sudo ENABLE_DOCKER=1 DOCKER_GROUP=1 sys-setup --apply' (or DOCKER_ROOTLESS=1" \
			"for rootless), then open a new login session; see" \
			"docs/platforms/wsl/windows-and-wsl.md." >&2
		return 1
	fi
	local log_dir="$HOME/logs/colima"
	local log_file
	log_file="$log_dir/colima-$(date +%F).log"
	mkdir -p "$log_dir"
	echo "Restarting Colima (cpu=2, memory=2GiB, vm-type=vz)..."
	{
		printf '[%s] colima stop\n' "$(date '+%Y-%m-%d %H:%M:%S')"
		colima stop
	} >>"$log_file" 2>&1 || true
	{
		printf '[%s] colima start --cpu 2 --memory 2 --vm-type vz\n' "$(date '+%Y-%m-%d %H:%M:%S')"
		colima start --cpu 2 --memory 2 --vm-type vz
	} >>"$log_file" 2>&1 || { echo "[ERROR] Colima did not start. Log: $log_file" >&2; return 1; }
	echo "Colima logs: $log_file"
}

# ws_ensure_redis: create the Redis container if missing, start it if
# stopped, and confirm it runs. Shared by start.sh and stack/start.sh, which
# carried identical copies.
ws_ensure_redis() {
	local name="$WS_REDIS_CONTAINER_NAME" status id
	if ! docker container inspect "$name" >/dev/null 2>&1; then
		echo "Creating Redis container..."
		docker run -d --name "$name" -p "$WS_REDIS_PORT:$WS_REDIS_PORT" redis:alpine >/dev/null
	fi
	status="$(docker inspect -f '{{.State.Status}}' "$name")"
	if [[ "$status" != running ]]; then
		echo "Starting Redis container..."
		docker start "$name" >/dev/null
		status="$(docker inspect -f '{{.State.Status}}' "$name")"
	fi
	if [[ "$status" != running ]]; then
		echo "[ERROR] Redis container is not running (status: $status)" >&2
		return 1
	fi
	id="$(docker inspect -f '{{.Id}}' "$name" | cut -c1-12)"
	echo "Redis container is running. ID: $id"
}

web_frontend_export_netlify_env() {
	local app_dir="${1:-$WS_FRONTEND_APP_DIR}"
	local key=""
	local value=""

	command -v netlify >/dev/null 2>&1 || return 0
	[[ -d "$app_dir" ]] || return 0

	for key in \
		BASIC_AUTH_CREDS \
		${WS_NETLIFY_ENV_KEYS:-}
	do
		if [[ -n "${!key:-}" ]]; then
			export "$key"
			continue
		fi

		value="$(cd "$app_dir" && netlify env:get "$key" --context "$WS_FRONTEND_NETLIFY_CONTEXT" 2>/dev/null || true)"
		if [[ -n "$value" ]]; then
			export "$key=$value"
		fi
	done
}
