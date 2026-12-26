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
  remote away     the same as on, with nobody at home: the PC locks first, so
                  your PIN is asked in the stream; its own screens go dark and
                  its own keyboards do nothing. It locks again a minute after
                  the laptop is gone, and undoes all of it after 12
  remote off      undo it all
  remote status   say whether it is running
  remote pair     let a new laptop in, once: "pc setup" on the laptop does it
  remote forget   a laptop is lost: no laptop's key opens anything here,
                  nor the start of this PC, until you let one in again

USAGEEOF
}


#    Helpers


	# Ai - over ssh there is no Hyprland variable, so the newest session is used
GIVEN="${HYPRLAND_INSTANCE_SIGNATURE:-}"
find_session() {
	[[ -n "$GIVEN" ]] && return 0
	# shellcheck disable=SC2012  # Hyprland's own instance names, newest first
	SIG="$(ls -t "/run/user/$(id -u)/hypr" 2>/dev/null | head -n 1 || true)"
	[[ -n "$SIG" ]] && export HYPRLAND_INSTANCE_SIGNATURE="$SIG"
}
find_session || true

	# Ai - a PC that was just started answers ssh before its desktop is there
desktop_there() { find_session && hyprctl locked -j 2> /dev/null | jq -e 'has("locked")' > /dev/null 2>&1; }
wait_for_desktop() {
	local _
	for _ in {1..90}; do
		if desktop_there; then return 0; fi
		sleep 1
	done
	return 1
}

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


	# Ai - away: nobody is at the PC, so it locks before anything is streamed
	#      Dream reads the mark (hypr/parts/away.lua) and leaves only the
	#      streamed screen on and only the laptop's keys heard; without the
	#      mark it all comes back
AWAY_MARK="/run/user/$UID/rebuild-away"
AWAY_UNIT=rebuild-remote-watch.service

is_away() { [[ -e "$AWAY_MARK" ]]; }

	# Ai - one at a time, or the watcher closes an old stream in the very moment
	#      a new one opens, and leaves a PC without a screen
alone() {
	exec 9> "${AWAY_MARK%/*}/rebuild-remote.lock"
	flock -w 60 9 || true
}

is_locked() { [[ "$(hyprctl locked -j 2> /dev/null | jq -r '.locked' 2> /dev/null)" == true ]]; }

	# Ai - the first way asks hypridle for the lock; when that is not there to
	#      hear it, the desktop itself starts the lock
lock_up() {
	local way _
	is_locked && return 0
	for way in idle desktop; do
		if [[ "$way" == idle ]]; then
			loginctl lock-session "$(loginctl show-user "$UID" -P Display 2> /dev/null)" || continue
		else
			hyprctl dispatch "hl.dsp.exec_cmd([[$HOME/.local/bin/dream lock now]])" > /dev/null || continue
		fi
		for _ in {1..50}; do
			is_locked && return 0
			sleep 0.1
		done
	done
	return 1
}

	# Ai - for "remote pair": how many laptops Sunshine knows, and its port
PAIR_UNIT=rebuild-remote-pair.service
KNOWN="${XDG_CONFIG_HOME:-$HOME/.config}/sunshine/sunshine_state.json"
known_laptops() { jq '.root.named_devices | length' "$KNOWN" 2> /dev/null || printf 0; }
	# Ai - only while Sunshine is off, it writes this file itself
change_known() {
	local new
	new="$(jq "$1" "$KNOWN" 2> /dev/null)" && [[ -n "$new" ]] || return 0
	printf '%s\n' "$new" > "$KNOWN"
}
listening() {
	local _
	for _ in {1..75}; do
		if [[ -n "$(ss -Hltn "sport = :$1")" ]]; then return 0; fi
		sleep 0.2
	done
	return 1
}

	# Ai - Sunshine opens this port when a laptop starts to look, and closes it
	#      with the last one
streaming() { [[ -n "$(ss -Huan 'sport = :47998')" ]]; }

	# Ai - runs beside an away stream, see usage; without it you would come home
	#      to a PC with dark screens and a dead keyboard
	#      a stream that shows nothing but the lock counts as gone: a laptop
	#      whose lid was closed keeps it open for days
	#      it goes on until the PC is locked and open again, and leaves its
	#      screens dark, as they are when nobody has touched it for a while
watch() {
	local gone=0
	while (( gone < 24 )); do
		sleep 30
		if streaming && ! is_locked; then gone=0; continue; fi
		gone=$(( gone + 1 ))
		if (( gone >= 2 )); then lock_up || true; fi
	done
	until "$0" off dark; do sleep 60; done
}
	# Ai - the power button would shut the PC down with your work open; whoever
	#      sits down at a dark PC presses it. While you are away it gives the PC
	#      back, locked, so systemd must leave it to the desktop (away.lua)
	#      without leave for that, the watcher still runs
watcher() {
	local me
	me="$(readlink -f "$0")"
	systemd-run --user --quiet --collect --unit="$AWAY_UNIT" -- bash -c \
		'systemd-inhibit --what=handle-power-key --mode=block --who="remote away" --why="The PC is used from away" "$1" watch || exec "$1" watch' _ "$me"
}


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


	# Ai - 80-remote's service holds the two firewall rules, tailnet only
DOOR=rebuild-remote-door.service


#    Main


case "${1:-status}" in
	on|up|start|game|away)
		U="$(unit)" || { printf 'Sunshine is not installed, run: rebuild --only 80-remote\n' >&2; exit 1; }
		alone
		if [[ "$1" == away ]]; then
				# Ai - an older watcher goes first: it may be about to close
				#      whatever goes wrong from here on, the PC is not left dark, or
				#      somebody keeps trying
			systemctl --user stop "$AWAY_UNIT" 2> /dev/null || true
			trap '(( $? == 0 )) || { flock -u 9; "$0" off > /dev/null 2>&1 || watcher; }' EXIT
			if ! wait_for_desktop; then
				printf 'No desktop is open on the PC\n' >&2
				exit 1
			fi
			if ! lock_up; then
				printf 'The PC would not lock, so its screen stays closed\n' >&2
				exit 1
			fi
		fi
		if in_vm && [[ "$1" != away ]]; then
			show="$(hyprctl monitors -j | jq -r --arg s "$SCREEN" 'first(.[].name | select(. != $s and test("^[A-Za-z0-9-]+$"))) // $s')"
		else
			show="$SCREEN"
		fi
		if [[ "$show" == "$SCREEN" ]]; then
			screen_up || hyprctl output create headless "$SCREEN" > /dev/null || true
				# Ai - hyprctl says ok either way, and without this screen Sunshine
				#      shows a real one and says nothing (its log, 7 December 2026)
			for _ in {1..20}; do
				if screen_up; then break; fi
				sleep 0.1
			done
			if ! screen_up; then
				printf 'The screen for the laptop could not be made\n' >&2
				exit 1
			fi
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
		if [[ "$1" == away ]]; then
				# Ai - coming back to a session that still runs changes no screen:
				#      Sunshine is looking at it
			if ! is_away; then
				: > "$AWAY_MARK"
				hyprctl reload > /dev/null || true
			fi
			watcher
		fi
		if stream_screen "$show"; then systemctl --user stop "$U" || true; fi
			# Ai - after a few quick starts systemd refuses the next one; asked for
			#      by you, it starts
		systemctl --user reset-failed "$U" 2> /dev/null || true
		systemctl --user start "$U"
		printf 'Sunshine is on, connect from the laptop with Moonlight\n'
		if ! systemctl start --no-ask-password "$DOOR"; then
			printf 'Its door could not be opened, look at: systemctl status %s\n' "$DOOR" >&2
			[[ "$1" != away ]] || exit 1
		elif [[ -d /sys/class/net/tailscale0 ]]; then
			printf 'Your own devices on the tailnet can reach it until: remote off\n'
		fi
		[[ "$1" == away ]] || printf 'At home without the tailnet, open it in Gufw: Rules, +, Preconfigured, Sunshine\n' ;;

	off|down|stop)
		alone
			# Ai - the door first, so it closes even when Sunshine won't stop
		systemctl stop --no-ask-password "$DOOR" 2> /dev/null || true
		U="$(unit)" || { printf 'Sunshine is not installed\n'; exit 0; }
		systemctl --user stop "$U" || true
			# Ai - locked before the PC's own screens light up again; without the
			#      lock they stay dark and its keys dead, since whoever is at home
			#      would have your desktop; with no desktop there is nothing to lock
		if is_away; then
			if desktop_there && ! lock_up; then
				printf 'The PC would not lock, so its own screens and keys stay off until it starts again\n' >&2
				exit 1
			fi
			rm -f "$AWAY_MARK"
			hyprctl reload > /dev/null || true
			sleep 1
				# Ai - screens that were dark before you came stayed marked as dark
				#      while they were off, and a touch would not light them
			hyprctl dispatch 'hl.dsp.dpms({ action = "enable" })' > /dev/null || true
		fi
		if screen_up; then
			hyprctl output remove "$SCREEN" > /dev/null || true
		fi
			# Ai - a VM's screen gets its own size back
		if in_vm; then hyprctl reload > /dev/null || true; fi
		if [[ "${2:-}" == dark ]]; then
			hyprctl dispatch 'hl.dsp.dpms({ action = "disable" })' > /dev/null || true
		fi
		printf 'Sunshine is off\n'
			# Ai - last, because the watcher itself may be the one that asks
		systemctl --user stop "$AWAY_UNIT" 2> /dev/null || true ;;

	watch)
		watch ;;

		# Ai - a new laptop: "pc setup" there calls this over ssh, first alone, to
		#      see whether Moonlight knows this PC already, then with four digits
		#      it made up, and gives Moonlight the same four
		#      Sunshine reads them itself (its -0), so its page, the browser's
		#      warning about it and a password for it are not needed
	pair)
		U="$(unit)" || { printf 'Sunshine is not installed, run: rebuild --only 80-remote\n' >&2; exit 1; }
		alone
		systemctl start --no-ask-password "$DOOR" || { printf 'Its door could not be opened, look at: systemctl status %s\n' "$DOOR" >&2; exit 1; }
		if [[ "${2:-}" =~ ^[0-9]{4}$ ]]; then
			BEFORE="$(known_laptops)"
			systemctl --user stop "$U" 2> /dev/null || true
			systemctl --user reset-failed "$PAIR_UNIT" 2> /dev/null || true
			systemd-run --user --quiet --collect --pipe --unit="$PAIR_UNIT" sunshine -0 <<< "$2" > /dev/null 2>&1 9>&- &
			listening 47989 || true
			printf 'ready\n'
			for _ in {1..50}; do
				if [[ "$(known_laptops)" != "$BEFORE" ]]; then break; fi
				sleep 1
			done
			sleep 1
			systemctl --user stop "$PAIR_UNIT" 2> /dev/null || true
			[[ "$(known_laptops)" != "$BEFORE" ]] || { printf 'No laptop came with these digits\n' >&2; exit 1; }
			change_known '.root.named_devices[-1].name = "laptop"'
		fi
		systemctl --user reset-failed "$U" 2> /dev/null || true
		systemctl --user start "$U"
		listening 47989 || true
		printf 'Sunshine waits for the laptop. When that is done: remote off\n' ;;

		# Ai - the laptop's key is the one 36-away let in, a line that ends in
		#      "laptop"; it is in your list of SSH keys, in the door for the
		#      disk's PIN, and on the Pi; its Moonlight is known to Sunshine
		#      your admin password comes first, so this does all of it or nothing,
		#      and the door keeps only keys that may still log in here: a run that
		#      was cut off is put right by the next one
	forget)
		LET_IN="$HOME/.ssh/authorized_keys"
		if [[ -d /etc/rebuild-door ]] && ! sudo -v; then
			printf 'Nothing changed\n' >&2
			exit 1
		fi
		if [[ -f "$LET_IN" ]]; then sed -i '/ laptop$/d' "$LET_IN"; fi
		U="$(unit)" && { systemctl --user stop "$U" 2> /dev/null || true; }
		change_known '.root.named_devices = []'
		printf 'No laptop can log in here any more\n'
		if [[ -d /etc/rebuild-door ]]; then
			printf 'Now the start files, which takes a minute\n'
			sudo cat /etc/rebuild-door/keys | while read -r line; do
				if grep -qsF -- " ${line##* }" "$LET_IN"; then printf '%s\n' "$line"; fi
			done | sudo sh -c 'cat > "$1.new" && chmod 600 "$1.new" && mv "$1.new" "$1"' _ /etc/rebuild-door/keys
			if sudo mkinitcpio -P > /dev/null 2>&1; then
				printf 'No laptop is asked for the PIN any more\n'
			else
				printf 'The start files could not be made again. Try once more:  remote forget\n' >&2
			fi
		fi
			# Ai - a Pi whose card was written again may be called pi-1
		pi="$(tailscale status 2> /dev/null | awk '$2 ~ /^pi(-[0-9]+)?$/ && !/offline/ { at = $1 } END { print at }')" || true
		if [[ -n "$pi" ]] && ssh -o BatchMode=yes -o ConnectTimeout=20 -o StrictHostKeyChecking=accept-new "pi@$pi" \
			"sed -i '/^restrict,/d' ~/.ssh/authorized_keys" < /dev/null 2> /dev/null; then
			printf 'The Pi takes no laptop any more\n'
		else
			printf 'The Pi was not reached. Write its card again when you are home: pi/README.md\n'
		fi
		printf 'Take the laptop off your tailnet too: https://login.tailscale.com/admin/machines\n' ;;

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
