#!/usr/bin/env bash

	# Ai - remote
	#      Sunshine runs only when you ask for it, never at login
	#      on makes the virtual screen first (not in a VM, see Helpers), then
	#      starts Sunshine, because
	#      Sunshine reads the screen name once when it starts
	#      off stops Sunshine, then removes the virtual screen, so nothing is
	#      left for the mouse or a window to wander into
	#      installed by 80-remote as /usr/local/bin/remote

set -euo pipefail

SCREEN="SUNSHINE"


#    Usage


usage() {
	cat << 'USAGEEOF'

  remote on       start Sunshine on a screen of its own (in a VM: on the
                  VM's screen), and let your own devices on the tailnet
                  reach it
  remote game     the same, for a game: in a VM the screen goes to 1280x720,
                  which streams at 60 pictures a second instead of about 38
  remote off      undo it all
  remote status   say whether it is running

USAGEEOF
}


#    Helpers


	# Ai - over ssh there is no Hyprland variable, so the newest session is used
if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
	# shellcheck disable=SC2012  # Hyprland's own instance names, newest first
	SIG="$(ls -t "/run/user/$(id -u)/hypr" 2>/dev/null | head -n 1 || true)"
	[[ -n "$SIG" ]] && export HYPRLAND_INSTANCE_SIGNATURE="$SIG"
fi

	# Ai - upstream renamed the unit, whichever exists is used
unit() {
	local u
	for u in app-dev.lizardbyte.app.Sunshine.service sunshine.service; do
		if systemctl --user cat "$u" > /dev/null 2>&1; then
			printf '%s' "$u"
			return 0
		fi
	done
	return 1
}

screen_up() {
	local mons
	mons="$(hyprctl monitors all 2>/dev/null || true)"
	[[ "$mons" == *"$SCREEN"* ]]
}


	# Ai - 80-remote's service holds the two firewall rules, tailnet only
	# Ai - in a VM the laptop gets the screen you see in virt-manager, with what
	#      is open on it; on the PC it gets one of its own, so nobody at home sees
	#      what you do, and the PC's two screens stay as they are
in_vm() { systemd-detect-virt --quiet --vm; }

SUN_CONF="$HOME/.config/sunshine/sunshine.conf"

stream_screen() {   # name; true when that is a change
	grep -qsx "output_name = $1" "$SUN_CONF" && return 1
	mkdir -p "${SUN_CONF%/*}"
	touch "$SUN_CONF"
	sed -i '/^output_name *=/d' "$SUN_CONF"
	printf 'output_name = %s\n' "$1" >> "$SUN_CONF"
}


DOOR=rebuild-remote-door.service


#    Main


case "${1:-status}" in
	on|up|start|game)
		U="$(unit)" || { printf 'Sunshine is not installed, run: rebuild --only 80-remote\n' >&2; exit 1; }
		if in_vm; then
			show="$(hyprctl monitors -j | jq -r --arg s "$SCREEN" 'first(.[].name | select(. != $s and test("^[A-Za-z0-9-]+$"))) // $s')"
		else
			show="$SCREEN"
		fi
		if [[ "$show" == "$SCREEN" ]]; then
			screen_up || hyprctl output create headless "$SCREEN" > /dev/null
				# Ai - what you open from the laptop has to open where you look
			hyprctl dispatch "hl.dsp.focus({monitor=\"$SCREEN\"})" > /dev/null 2>&1 || true
		fi
			# Ai - a VM's processor copies and packs every picture; on 24 December
			#      2026 a 3D scene reached the laptop at 38 a second in 1080p and at
			#      59 in 720p. The PC's graphics card does this itself, so there
			#      nothing changes
		if [[ "$1" == game && "$show" != "$SCREEN" ]]; then
			hyprctl eval "hl.monitor({output=\"$show\", mode=\"1280x720@60\", position=\"0x0\", scale=1})" > /dev/null || true
		fi
		if stream_screen "$show"; then systemctl --user stop "$U" || true; fi
			# Ai - after a few quick starts systemd refuses the next one; asked for
			#      by you, it starts
		systemctl --user reset-failed "$U" 2> /dev/null || true
		systemctl --user start "$U"
		printf 'Sunshine is on, connect from the laptop with Moonlight\n'
		if ! systemctl start --no-ask-password "$DOOR"; then
			printf 'Its door could not be opened, look at: systemctl status %s\n' "$DOOR" >&2
		elif [[ -d /sys/class/net/tailscale0 ]]; then
			printf 'Your own devices on the tailnet can reach it until: remote off\n'
		fi
		printf 'At home without the tailnet, open it in Gufw: Rules, +, Preconfigured, Sunshine\n' ;;

	off|down|stop)
			# Ai - the door first, so it closes even when Sunshine won't stop
		systemctl stop --no-ask-password "$DOOR" 2> /dev/null || true
		U="$(unit)" || { printf 'Sunshine is not installed\n'; exit 0; }
		systemctl --user stop "$U" || true
		if screen_up; then
			hyprctl output remove "$SCREEN" > /dev/null || true
		fi
			# Ai - a VM's screen gets its own size back
		if in_vm; then hyprctl reload > /dev/null || true; fi
		printf 'Sunshine is off\n' ;;

	status)
		U="$(unit)" || { printf 'Sunshine is not installed\n'; exit 0; }
		if systemctl --user is-active --quiet "$U"; then
			printf 'Sunshine is on\n'
		else
			printf 'Sunshine is off, start it with: remote on\n'
		fi ;;

	-h|--help|help)
		usage ;;

	*)
		printf 'unknown command: %s\n' "$1" >&2
		usage >&2
		exit 2 ;;
esac
