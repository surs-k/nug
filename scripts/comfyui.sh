#!/usr/bin/env bash
# comfyui: open ComfyUI in LibreWolf; installed by 70-docker
#   comfyui            open it and stay; Ctrl+C here, or closing this window,
#                      stops it and empties the graphics card
#                      when its last update is over a week old it updates
#                      first, and goes back by itself if the new one won't start
#   comfyui previous   back to the version from before the last update, then
#                      open it; once more returns to the newer one
#   comfyui stop       stop it from any window
#   comfyui status     is it running, and which version
#   comfyui log        what ComfyUI itself wrote, the newest last
#   --no-browser       the same, without LibreWolf

set -euo pipefail

URL=http://127.0.0.1:8188
UNIT=comfyui.service
BASE=/var/lib/comfyui

prop()  { systemctl show -P "$1" "$UNIT"; }
state() { prop ActiveState; }

BROWSER=yes
CMD=open
for a in "$@"; do
	case "$a" in
		--no-browser) BROWSER=no ;;
		*)            CMD="$a" ;;
	esac
done

open_browser() {
	[[ "$BROWSER" == yes ]] || return 0
	# its own session, so Ctrl+C or closing this window leaves LibreWolf open
	setsid -f "$(command -v librewolf || echo xdg-open)" "$URL" > /dev/null 2>&1
}

on_close() {
	# a closed window has no screen left to write to, so nothing here may stop
	# the rest; the stop comes before any waiting, a window closes quickly
	set +e
	trap '' INT TERM HUP
	# the start that still waits would call this stop a failure
	[[ -z "$JOB" ]] || kill "$JOB" 2> /dev/null
	systemctl stop --no-block --no-ask-password "$UNIT"
	echo
	for _ in {1..40}; do
		case "$(state)" in inactive|failed) echo "ComfyUI     stopped"; break ;; esac
		sleep 0.5
	done
	exit 0
}

JOB=""
open_app() {
	local said="" now rc=0

	case "$(state)" in
		active)
			open_browser
			echo "ComfyUI     already running at $URL; stop it with: comfyui stop"
			return 0 ;;
		activating)
			echo "ComfyUI     already opening in another window"
			return 0 ;;
	esac

	echo "ComfyUI     opening; LibreWolf opens when it is ready"
	echo "            Ctrl+C here, or closing this window, stops it"
	trap on_close INT TERM HUP
	systemctl start --no-ask-password "$UNIT" &
	JOB=$!
	while kill -0 "$JOB" 2> /dev/null; do
		now="$(prop StatusText)"
		if [[ -n "$now" && "$now" != "$said" ]]; then
			echo "            $now"
			said="$now"
		fi
		sleep 0.5 &
		wait $! || true
	done
	wait "$JOB" 2> /dev/null || rc=$?
	JOB=""
	if (( rc )); then
		now="$(prop StatusText)"
		[[ -z "$now" || "$now" == "$said" ]] || echo "            $now"
		echo "ComfyUI     did not open; the reason is in: comfyui log" >&2
		return 1
	fi

	echo "ComfyUI     ready at $URL"
	echo "            $(prop StatusText)"
	open_browser

	while [[ "$(state)" == active ]]; do
		sleep 2 &
		wait $! || true
	done
	trap - INT TERM HUP
	if [[ "$(state)" == failed ]]; then
		echo "ComfyUI     stopped by itself; the reason is in: comfyui log" >&2
		return 1
	fi
	echo "ComfyUI     stopped"
}

case "$CMD" in
	open)
		open_app ;;
	previous)
		if [[ ! -d "$BASE/previous" ]]; then
			echo "ComfyUI     there is no earlier version yet; the first update keeps one" >&2
			exit 1
		fi
		# this stops ComfyUI first when it runs
		if ! systemctl start --no-ask-password comfyui-previous.service; then
			echo "ComfyUI     could not go back; the reason is in: comfyui log" >&2
			exit 1
		fi
		echo "ComfyUI     back to the version from before; the next update is in a week"
		open_app ;;
	stop)
		systemctl stop --no-ask-password "$UNIT"
		echo "ComfyUI     stopped" ;;
	status)
		case "$(state)" in
			active)     echo "ComfyUI     running at $URL, $(prop StatusText)" ;;
			activating) echo "ComfyUI     opening: $(prop StatusText)" ;;
			*)          echo "ComfyUI     not running, open it with: comfyui" ;;
		esac ;;
	log)
		journalctl -u comfyui.service -u comfyui-previous.service -n 200 -o cat --no-pager ;;
	*)
		echo "usage: comfyui [open | previous | stop | status | log] [--no-browser]" >&2
		exit 2 ;;
esac
