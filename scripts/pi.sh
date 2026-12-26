#!/usr/bin/env bash
	# Ai - pi.sh: the SD card for the Raspberry Pi that wakes the PC
	#
	#      pi.sh write FOLDER   fills in the Pi's setup on a card that already
	#                           holds Raspberry Pi OS Lite; FOLDER is where the
	#                           card's bootfs part is open
	#
	#      pi.sh pc             on the PC: what the card needs to know about it
	#
	#      run it on the PC the Pi will wake, or on the laptop, which then asks
	#      the PC itself; the steps of the day are in pi/README.md
	#      it asks for the Wi-Fi, and on the PC for the two keys and its
	#      network card; the answers go onto the card and nowhere else, and
	#      neither the password nor the card's address is shown
	#      it erases nothing: it replaces three small files on that part
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
ZONES="${ZONES:-/usr/share/zoneinfo}"
NET="${NET:-/sys/class/net}"
CONF="$HOME/.config/rebuild"        # what "pc setup" keeps on the laptop
TAILNET="100.64.0.0/10,fd7a:115c:a1e0::/48"

say() { printf '\n  %s\n' "$*"; }
die() { printf '\n  %s\n\n' "$*" >&2; exit 1; }


#    Check


	# Ai - prints the address the one way the Pi expects it, or fails: six
	#      pairs, not all zero, and one card's address, not a group's
mac_clean() {
	local m
	m="$(tr 'A-F-' 'a-f:' <<< "${1//[[:space:]]/}")"
	[[ "$m" =~ ^[0-9a-f]{2}(:[0-9a-f]{2}){5}$ && "$m" =~ [1-9a-f] ]] || return 1
	(( (16#${m:0:2} & 1) == 0 )) || return 1
	printf '%s' "$m"
}

	# Ai - the key without its comment, which is often your name
	#      only a line that starts as a public key does is taken, so a private
	#      key picked by mistake never gets as far as the card
pub_clean() {
	local type='' key='' _
	[[ -r "$1" && "$(grep -c . "$1")" == 1 ]] || return 1
	read -r type key _ < "$1" || [[ -n "$key" ]] || return 1
	[[ "$type" =~ ^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)|sk-(ssh-ed25519|ecdsa-sha2-nistp256)@openssh\.com)$ ]] || return 1
	[[ "$key" =~ ^[A-Za-z0-9+/]+=*$ ]] || return 1
	ssh-keygen -l -f <(printf '%s %s\n' "$type" "$key") > /dev/null 2>&1 || return 1
	printf '%s %s' "$type" "$key"
}

wifi_name_ok()     { local LC_ALL=C; (( ${#1} >= 1 && ${#1} <= 32 )) && ! [[ "$1" =~ [[:cntrl:]] ]]; }
wifi_password_ok() { local LC_ALL=C; (( ${#1} >= 8 && ${#1} <= 63 )) && ! [[ "$1" =~ [^[:print:]] ]]; }
country_ok()       { [[ "$1" =~ ^[A-Z]{2}$ ]] && grep -q "^$1"$'\t' "$ZONES/iso3166.tab"; }
zone_ok()          { [[ "$1" =~ ^[A-Za-z0-9_+/-]+$ && -f "$ZONES/$1" ]]; }

	# Ai - the country the time zone lies in, a first guess for the Wi-Fi
zone_country() { awk -F'\t' -v z="$1" '$3 == z { print $1; exit }' "$ZONES/zone.tab"; }

	# Ai - the wired cards with a cable in: real ones only, no Wi-Fi, no VPN
wired_cards() {
	local d
	for d in "$NET"/*; do
		[[ -e "$d/device" && ! -e "$d/wireless" ]] || continue
		[[ "$(cat "$d/type")" == 1 && "$(cat "$d/carrier" 2> /dev/null)" == 1 ]] || continue
		printf '%s\n' "${d##*/}"
	done
}


#    Fill


	# Ai - any text as one quoted YAML value, so a password with quotes,
	#      colons or # in it stays a password
yaml_quote() {
	local t=${1//\\/\\\\}
	printf '"%s"' "${t//\"/\\\"}"
}

	# Ai - puts VALUES into a template, each name between @ signs in one pass,
	#      so a password that looks like such a name is left as it is
	#      a name without a value stops everything
declare -gA VALUES=()
fill() {
	local text out='' name
	text="$(< "$1")"
	while [[ "$text" =~ @([A-Z_]+)@ ]]; do
		name="${BASH_REMATCH[1]}"
		[[ -n "${VALUES[$name]:-}" ]] || { printf 'no value for %s\n' "$name" >&2; return 1; }
		out+="${text%%"@$name@"*}${VALUES[$name]}"
		text="${text#*"@$name@"}"
	done
	printf '%s%s\n' "$out" "$text"
}

	# Ai - every answer, ready for the templates; the wake command, the setup
	#      and the firewall travel inside user-data
	#      the laptop's key, when there is one, can only run wake, which wakes
	#      the PC and carries the laptop to it, and only from your own tailnet
	#      (those two ranges are Tailscale's), not from the Wi-Fi at home
	#      when the laptop is lost, "remote forget" on the PC takes it off here
set_values() {
	local wifi=$1 pass=$2 country=$3 zone=$4 mac=$5 key=$6 laptop=$7 keys
	keys="$(yaml_quote "$key")"
	[[ -z "$laptop" ]] || keys+=", $(yaml_quote "restrict,from=\"$TAILNET\",command=\"/usr/local/bin/wake\" $laptop")"
	VALUES=(
		[WIFI_NAME]="$(yaml_quote "$wifi")"
		[WIFI_PASSWORD]="$(yaml_quote "$pass")"
		[COUNTRY]="$(yaml_quote "$country")"
		[TIMEZONE]="$(yaml_quote "$zone")"
		[PC_CARD]="$(yaml_quote "$mac")"
		[KEYS]="[$keys]"
		[CARD_ID]="pi-$(date +%Y%m%d%H%M%S)"
		[WAKE]="$(base64 -w0 "$REPO/pi/wake")"
		[SETUP]="$(base64 -w0 "$REPO/pi/setup")"
		[FIREWALL]="$(base64 -w0 "$REPO/pi/nftables.conf")"
		[TAILSCALE_KEY]="$(tr -d '\n' < "$REPO/pi/tailscale-key.b64")"
	)
}


#    Write


	# Ai - only the boot part of a fresh Raspberry Pi OS card, 24 November
	#      2025 or later, which brings these files; Imager must not have set
	#      it up already, since its own name for the setup would win over ours
card_ok() {
	local f
	for f in cmdline.txt config.txt user-data network-config meta-data; do
		[[ -f "$1/$f" ]] || die "$1 is not the bootfs part of a Raspberry Pi OS card, or the image is older than 24 November 2025."
	done
		# Ai - the 64-bit system brings no kernel.img, the one the first Zero
		#      and Zero W start with: their light then flashes seven times
		#      a folder with only the five files has neither
	if [[ -f "$1/kernel8.img" && ! -f "$1/kernel.img" ]]; then
		die "This card holds the 64-bit system, which a Zero W without the 2 can't start. Write the card again with Raspberry Pi OS Lite (32-bit): it runs on every Raspberry Pi."
	fi
	if grep -q 'ds=nocloud' "$1/cmdline.txt"; then
		die "Raspberry Pi Imager has set this card up already. Write the card again, and skip its customisation."
	fi
	[[ -w "$1/user-data" ]] || die "The card can't be written to. Is its lock switch on?"
}

	# Ai - this PC's own key, the one that may do everything on the Pi; a PC
	#      without one gets one: with no answer to its question, ssh-keygen
	#      replaces nothing
own_key() {
	local own="$HOME/.ssh/id_ed25519"
	if [[ ! -e "$own.pub" ]]; then
		[[ -d "$HOME/.ssh" ]] || mkdir -m 700 "$HOME/.ssh"
		ssh-keygen -q -t ed25519 -N '' -C '' -f "$own" < /dev/null > /dev/null 2>&1 || return 1
	fi
	printf '%s' "$own.pub"
}

on_laptop() { grep -qsx 'MACHINE=laptop' "$HOME/.install-config"; }

	# Ai - for the laptop: this PC's network card, then its public key
cmd_pc() {
	local cards own mac
	! on_laptop || die "This is the laptop. That word is for the PC."
	mapfile -t cards < <(wired_cards)
	(( ${#cards[@]} == 1 )) || die "The PC has ${#cards[@]} network cables in, and it has to be one. On the PC itself you can choose: write the card there."
	mac="$(mac_clean "$(cat "$NET/${cards[0]}/address")")" || die "The PC's network card tells no address."
	own="$(own_key)" || die "The PC could not make its key."
	printf '%s\n%s\n' "$mac" "$(pub_clean "$own")"
}

	# Ai - on the laptop nothing about itself goes onto the card but its pc
	#      key, which can only wake: the Pi wakes the PC, and the PC's key is
	#      the one that may do everything there ("remote forget" needs it)
	#      asked over the road "pc setup" made, and only taken when both are
	#      what they should be; fills mac, key and laptop
ask_pc() {
	local got tmp
	[[ -f "$CONF/pc.ssh" && -f "$CONF/key.pub" ]] || die "This laptop does not know the PC yet. With the PC on, type here:  pc setup"
	got="$(ssh -F "$CONF/pc.ssh" pc 'bash ~/rebuild/scripts/pi.sh pc' < /dev/null)" \
		|| die "The PC did not answer as it should. Is it on, and did rebuild-update run there? Nothing written."
	mac="$(mac_clean "$(head -n 1 <<< "$got")")" || die "The PC told no network card. Nothing written."
	tmp="$(mktemp)"
	sed -n 2p <<< "$got" > "$tmp"
	key="$(pub_clean "$tmp")" || { rm -f "$tmp"; die "The PC told no key. Nothing written."; }
	rm -f "$tmp"
	laptop="$(pub_clean "$CONF/key.pub")" || die "This laptop's own key is broken. Type:  pc setup"
	[[ "$laptop" != "$key" ]] || die "The PC and the laptop have the same key. Nothing written."
}

read_key() {
	local f got
	while true; do
		read -rp "  $1" f || return 1
		f="${f:-$2}"
		[[ -n "$f" ]] || return 0
		if got="$(pub_clean "${f/#\~\//$HOME/}")"; then
			printf '%s' "$got"
			return 0
		fi
		printf '  That is not a public key file. Its name ends in .pub.\n' >&2
	done
}

read_card() {
	local cards got
	mapfile -t cards < <(wired_cards)
	if (( ${#cards[@]} == 1 )); then
		read -rp "  Is this the PC the Pi should wake? [Y/n] " got || return 1
		if [[ ! "$got" =~ ^[Nn] ]] && mac_clean "$(cat "$NET/${cards[0]}/address")"; then return 0; fi
	fi
	while true; do
		read -rp "  The PC's network card address, six pairs with : between: " got || return 1
		mac_clean "$got" && return 0
		printf '  That is not a network card address.\n' >&2
	done
}

cmd_write() {
	local at=${1:-} wifi pass again country guess zone mac='' key='' laptop='' own theirs='' f
	[[ -n "$at" && -d "$at" ]] || die "Give the folder where the card's bootfs part is open, for example: pi.sh write /run/media/$USER/bootfs"
	card_ok "$at"
	if on_laptop; then
		ask_pc
		say "The PC told its network card and its key."
	fi

	say "The Wi-Fi the Pi will use: 2.4 GHz, and not a guest network."
	while true; do
		read -rp "  Name: " wifi || die "Nothing written."
		wifi_name_ok "$wifi" && break
		printf '  A Wi-Fi name has 1 to 32 characters.\n'
	done
	while true; do
		read -rsp "  Password: " pass || die "Nothing written."
		printf '\n'
		read -rsp "  Once more: " again || die "Nothing written."
		printf '\n'
		[[ "$pass" == "$again" ]] && wifi_password_ok "$pass" && break
		printf '  A Wi-Fi password has 8 to 63 characters, the same twice.\n'
	done

	zone="$(timedatectl show -p Timezone --value)"
	zone_ok "$zone" || die "The time zone could not be read. Nothing written."
	guess="$(zone_country "$zone")"
	while true; do
		read -rp "  Country, two letters${guess:+, Enter for $guess}: " country || die "Nothing written."
		country="${country:-$guess}"
		country="${country^^}"
		country_ok "$country" && break
		printf '  Two letters, like GB.\n'
	done

	if [[ -z "$key" ]]; then
		own="$(own_key)" || own=''
			# Ai - the PC lets the laptop in already (36-away): the same key,
			#      when it is the only one there
		pub_clean "$HOME/.ssh/authorized_keys" > /dev/null 2>&1 && theirs="$HOME/.ssh/authorized_keys"
		say "Your public SSH key, the .pub file. It can do everything on the Pi."
		key="$(read_key "File${own:+, Enter for $own}: " "$own")" || die "Nothing written."
		[[ -n "$key" ]] || die "A key is needed, the Pi takes no password. Make one with: ssh-keygen -t ed25519"
		say "The laptop's public key. It will only be able to wake the PC."
		laptop="$(read_key "File, or Enter for ${theirs:-none}: " "$theirs")" || die "Nothing written."
		[[ "$laptop" != "$key" ]] || die "That is the same key twice. Give the laptop a key of its own, or press Enter."

		say "The PC"
		mac="$(read_card)" || die "Nothing written."
	fi

	set_values "$wifi" "$pass" "$country" "$zone" "$mac" "$key" "$laptop"
		# Ai - all three first in memory, so a mistake leaves the card as it was
	local -A made=()
	for f in user-data network-config meta-data; do
		made[$f]="$(fill "$REPO/pi/$f")" || die "Nothing written."
	done
	for f in user-data network-config meta-data; do
		printf '%s\n' "${made[$f]}" > "$at/$f"
	done
	sync -f "$at"

	say "The card is ready. Eject it in the file manager, then put it in the Pi."
	printf '  Your Wi-Fi password is on it, so keep it as you keep a key.\n\n'
}


if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	case "${1:-}" in
		write) cmd_write "${2:-}" ;;
		pc)    cmd_pc ;;
		*)     sed -n '2,8s/^\t# \(Ai - \)\?/  /p' "$0"; exit 1 ;;
	esac
fi
