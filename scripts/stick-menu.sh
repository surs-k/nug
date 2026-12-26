#!/usr/bin/env bash
	# Ai - the install stick's menu, on its first screen
	#      check looks at this machine and changes nothing, Wi-Fi connects
	#      without a cable, install runs iso.sh, shell is the plain Arch prompt,
	#      restart starts the machine again
	#      type menu at that prompt to come back here
	#
	#      a VM test hands its own script over QEMU's fw_cfg instead; a real
	#      machine has no fw_cfg, so it always gets the menu
set -uo pipefail

R=/root/rebuild
S="$R/scripts"


#    Wi-Fi


	# Ai - the first wireless card the kernel knows, empty if none
wifi_dev() {
	local d
	for d in /sys/class/net/*; do
		[[ -d "$d/wireless" ]] && { basename "$d"; return 0; }
	done
	return 0
}

	# Ai - iwctl's network list, names only: it pads columns with spaces and
	#      colours the lines, and a name can hold spaces itself
wifi_names() {
	sed 's/\x1b\[[0-9;]*m//g' \
		| sed -nE 's/^[[:space:]]*(>[[:space:]]+)?(.*[^[:space:]])[[:space:]]{2,}(psk|open|8021x|wep|owe|sae)[[:space:]]+\*+[[:space:]]*$/\2/p' \
		| awk '!seen[$0]++'
}

	# Ai - iwd's file name for a network: the name itself when it is plain
	#      letters, digits, spaces, - and _, otherwise = and the name in hex
	#      (iwd's storage.c). Before, a name with a space went in as hex, iwd
	#      never found the file, and no password was right
psk_file() {
	local ssid=$1 LC_ALL=C                    # else é counts as a letter too
	if [[ "$ssid" =~ ^[A-Za-z0-9\ _-]+$ ]]; then
		printf '%s.psk' "$ssid"
	else
		printf '=%s.psk' "$(printf '%s' "$ssid" | od -An -tx1 | tr -d ' \n')"
	fi
}

	# Ai - the password goes into iwd's own file, never onto a command line,
	#      where any program could read it
	#      iwd reads a backslash there as the start of a code, \s for a space,
	#      and drops spaces at the front, so both are written as codes
	#      (ell's settings.c, unescape_value); before, a password with a
	#      backslash was never accepted
write_psk() {
	local dir=$1 ssid=$2 pass=$3 f lead=""
	pass=${pass//\\/\\\\}
	while [[ "$pass" == " "* ]]; do
		lead+='\s'
		pass=${pass# }
	done
	pass=$lead$pass
	f="$dir/$(psk_file "$ssid")"
	install -d -m 700 "$dir"
	( umask 077; printf '[Security]\nPassphrase=%s\n' "$pass" > "$f" )
}

online() {
	curl -fsS --max-time 5 -o /dev/null https://archlinux.org 2> /dev/null
}

	# Ai - on the network itself, whether or not the internet answers
joined() { grep -Eq '^[[:space:]]*State[[:space:]]+connected' < <(iwctl station "$1" show 2> /dev/null); }

wifi() {
	local dev names pick ssid pass i
	dev="$(wifi_dev)"
	[[ -n "$dev" ]] || { printf '\n  No Wi-Fi card found. Plug in a cable.\n'; return 1; }
	printf '\n  Looking for networks...\n'
		# Ai - four seconds find most of them; with none yet it looks on
	for i in $(seq 1 14); do
		(( i == 1 || i == 7 )) && iwctl station "$dev" scan > /dev/null 2>&1
		sleep 1
		(( i < 4 )) && continue
		mapfile -t names < <(iwctl station "$dev" get-networks 2> /dev/null | wifi_names)
		(( ${#names[@]} )) && break
	done
	(( ${#names[@]} )) || { printf '\n  No networks found. Try again near the router.\n'; return 1; }
	printf '\n'
	for i in "${!names[@]}"; do printf '    %2s  %s\n' "$(( i + 1 ))" "${names[$i]}"; done
	read -rp "  Which network, 1-${#names[@]}: " pick
	[[ "$pick" =~ ^[0-9]+$ ]] && (( pick >= 1 && pick <= ${#names[@]} )) || return 1
	ssid="${names[$(( pick - 1 ))]}"
		# Ai - seen while you type, since the keyboard may be another than you
		#      think here (QWERTY or Colemak); Enter wipes the line
	printf '  Its password. You see it as you type, Enter wipes it. Empty for an open network.\n'
	read -rp "  > " pass
	[[ -t 0 ]] && printf '\e[1A\r\e[2K'
	if [[ -n "$pass" ]]; then
		(( ${#pass} >= 8 )) || { printf '  A Wi-Fi password has 8 characters or more. Pick Wi-Fi again.\n'; return 1; }
		write_psk /var/lib/iwd "$ssid" "$pass"
	fi
	pass=""
	printf '  Connecting...\n'
		# Ai - iwctl must not ask for a password itself: nobody would see it
	iwctl --dont-ask station "$dev" connect "$ssid" > /dev/null 2>&1 < /dev/null
	for i in $(seq 1 20); do
		online && { printf '  Online.\n'; return 0; }
		(( i < 8 )) || joined "$dev" || break
		sleep 1
	done
	if joined "$dev"; then
		printf '  On the Wi-Fi, but the internet does not answer yet. Give it a minute.\n'
	else
		rm -f "/var/lib/iwd/$(psk_file "$ssid")"
		printf '  The Wi-Fi did not let this machine in. Pick Wi-Fi again and look at each letter.\n'
	fi
	return 1
}


#    Menu


pause() {
	read -rp "  Enter for the menu " _
}

menu() {
	local c
	while true; do
		clear
		printf '\n  Dream OS stick\n\n'
		printf '    1  check     what this machine has; changes nothing\n'
		printf '    2  Wi-Fi     connect, when there is no cable\n'
		printf '    3  install\n'
		printf '    4  shell     the plain Arch prompt; type menu to come back\n'
		printf '    5  repair    a machine that no longer starts; erases nothing\n'
		printf '    6  restart   after the install; the stick can come out first\n\n'
		if online; then printf '  Online\n\n'; else printf '  Not online: pick 2, or plug in a cable\n\n'; fi
		read -rp "  Pick 1-6: " c
		case "$c" in
			1) bash "$S/stick-check.sh"; pause ;;
			2) wifi; pause ;;
			3) bash "$S/iso.sh"; pause ;;
			4) return 0 ;;
			5) bash "$S/rescue.sh"; pause ;;
			6) systemctl reboot ;;
		esac
	done
}


if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	modprobe qemu_fw_cfg 2> /dev/null || true
	FWCFG=/sys/firmware/qemu_fw_cfg/by_name/opt/rebuild/auto/raw
	if [[ -r "$FWCFG" ]]; then
		bash "$FWCFG"
		exit 0
	fi
	menu
fi
