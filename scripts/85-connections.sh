#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 20-desktop

if [[ "${WANT_WATCH:-yes}" != yes ]]; then
	note "connection watcher is off"
	note "turn it on later: set WANT_WATCH=yes in $CONFIG, then rebuild --only 85-connections"
	stage_done
	exit 0
fi



#    Watcher


section "Watcher"

	# Ai - OpenSnitch sits between every program and the network
	#      its window lists each connection by program, and the first time a
	#      program reaches out it asks, so you learn what your own PC does
	#      it is in the official Arch repo, and the source is on GitHub under
	#      evilsocket/opensnitch
pac opensnitch


## Answer

	# Ai - what happens when nobody answers the question in time, or the
	#      window is not open at all
	#      allow, on purpose: this starts as something to watch and learn
	#      from, and a watcher that blocks by default breaks updates, the VPN
	#      and games the first evening
	#      once the rules look right, change it in the OpenSnitch window:
	#      Preferences, Pop-ups, Default action, deny
OSCONF=/etc/opensnitchd/default-config.json

if $SUDO test -f "$OSCONF"; then
	if $SUDO grep -q '"DefaultAction": *"allow"' "$OSCONF"; then
		note "unanswered connections are allowed, the learning setting"
	else
		$SUDO cp -n "$OSCONF" "$OSCONF.rebuild-bak"
		$SUDO sed -i 's/"DefaultAction": *"[a-z]*"/"DefaultAction": "allow"/' "$OSCONF"
		note "unanswered connections set to allow, the learning setting"
	fi
else
	flag "OpenSnitch settings file not found, its own defaults apply"
fi


## Known helpers

	# Ai - with no rules every program asks the first time it goes online,
	#      the system's own helpers too, so the questions that matter drown
	#      among ones that do not
	#      these rules let the system's own helpers through without asking,
	#      so a question means a program you started, or something new
	#      each rule names one program by its full path, and three are held to
	#      their job: name lookups only to port 53, the clock only to port 123,
	#      git and curl only when yay started them
	#      every rule name starts with rebuild-, so the Rules tab shows which
	#      came from the install and which are your own answers
	#      the watcher reads its rules folder by itself, no restart needed
	#      source: github.com/evilsocket/opensnitch/wiki/Rules
pac jq

OSRULES=/etc/opensnitchd/rules
OSRULES_DATE=2026-11-30T00:00:00Z

op_path()  { jq -nc --arg d "$1" '{type:"simple", operand:"process.path",        sensitive:false, data:$d}'; }
op_paths() { jq -nc --arg d "$1" '{type:"regexp", operand:"process.path",        sensitive:false, data:$d}'; }
op_under() { jq -nc --arg d "$1" '{type:"simple", operand:"process.parent.path", sensitive:false, data:$d}'; }
op_port()  { jq -nc --arg d "$1" '{type:"simple", operand:"dest.port",           sensitive:false, data:$d}'; }
op_both()  { jq -nc --argjson a "$1" --argjson b "$2" '{type:"list", operand:"list", sensitive:false, data:"", list:[$a, $b]}'; }

os_allow() {   # rule name, what it is in plain words, what it matches
	local name=$1 what=$2 op=$3 tmp
	tmp=$(mktemp)
	jq -n --arg name "$name" --arg what "$what" --arg date "$OSRULES_DATE" --argjson op "$op" '{
		created: $date, updated: $date, name: $name,
		description: ($what + ", allowed by the rebuild install"),
		enabled: true, precedence: false, nolog: false,
		action: "allow", duration: "always", operator: $op}' > "$tmp"
	if ! $SUDO cmp -s "$tmp" "$OSRULES/$name.json"; then
		$SUDO install -D -m 0644 -o root -g root "$tmp" "$OSRULES/$name.json"
	fi
	rm -f "$tmp"
}

os_allow rebuild-name-lookups "Name lookups: turns web names into addresses for every program" \
	"$(op_both "$(op_path /usr/lib/systemd/systemd-resolved)" "$(op_port 53)")"
os_allow rebuild-clock "Clock: keeps the time right" \
	"$(op_both "$(op_path /usr/lib/systemd/systemd-timesyncd)" "$(op_port 123)")"
os_allow rebuild-network "Network: NetworkManager checks the connection works" \
	"$(op_path /usr/bin/NetworkManager)"
os_allow rebuild-updates "System updates: pacman fetches packages" \
	"$(op_path /usr/bin/pacman)"
os_allow rebuild-aur "AUR: yay looks up AUR packages" \
	"$(op_path /usr/bin/yay)"
os_allow rebuild-aur-downloads "AUR downloads: git and curl, only when yay started them" \
	"$(op_both "$(op_paths '^(/usr/bin/curl|/usr/lib/git-core/git-remote-https?)$')" "$(op_under /usr/bin/yay)")"
os_allow rebuild-flatpak "Flatpak: installs and updates Flatpak apps" \
	"$(op_path /usr/bin/flatpak)"
os_allow rebuild-vpn "VPN: Mullvad reaches its servers" \
	"$(op_path /usr/bin/mullvad-daemon)"

OSHELPERS=(rebuild-name-lookups rebuild-clock rebuild-network rebuild-updates
	rebuild-aur rebuild-aur-downloads rebuild-flatpak rebuild-vpn)
note "the system's own helpers go online without asking: name lookups, clock, network, updates, AUR, Flatpak, VPN"

os_helpers_ok() {
	local n
	for n in "${OSHELPERS[@]}"; do
		jq -e '.action == "allow" and .enabled' "$OSRULES/$n.json" > /dev/null || return 1
	done
}


## Service

run "start the watcher" $SUDO systemctl enable --now opensnitchd


## Window

	# Ai - the window has to be running for the questions to appear, so it
	#      starts with the desktop and sits in the tray
mkdir -p "$HOME/.config/autostart"

if [[ -f /usr/share/applications/opensnitch_ui.desktop ]]; then
	cp /usr/share/applications/opensnitch_ui.desktop "$HOME/.config/autostart/opensnitch_ui.desktop"
	note "the OpenSnitch window starts with the desktop"
else
	flag "OpenSnitch launcher entry not found, start it by hand from the app launcher"
fi

	# Ai - the window has its own answer for a question left unanswered, and
	#      it wins over the service's, out of the box it is deny after 30 s
	#      that would deny name lookups and updates left waiting, so the window
	#      is set to allow too, the same learning setting as the service
	#      in its settings 0 is deny and 1 is allow
OSUI="$HOME/.config/opensnitch/settings.conf"
mkdir -p "$(dirname "$OSUI")"

if [[ ! -f "$OSUI" ]]; then
	printf '[global]\ndefault_action=1\n' > "$OSUI"
elif grep -q '^default_action=' "$OSUI"; then
	sed -i 's/^default_action=.*/default_action=1/' "$OSUI"
elif grep -q '^\[global\]' "$OSUI"; then
	sed -i '/^\[global\]/a default_action=1' "$OSUI"
else
	printf '\n[global]\ndefault_action=1\n' >> "$OSUI"
fi
note "unanswered questions in the window are allowed, the learning setting"



#    Firewall


section "Firewall"

	# Ai - Gufw is a window onto the firewall 30-security already set up
	#      it shows whether it is on, what comes in, what goes out, and every
	#      rule, and it changes the same rules ufw does, not a second set
pac gufw



#    Verify


section "Verify"

check "opensnitch installed"   pacman -Qq opensnitch
check "watcher running"        systemctl is-active --quiet opensnitchd
check "watcher starts at boot" systemctl is-enabled --quiet opensnitchd
check "firewall window"        pacman -Qq gufw

warn  "watcher window at login" test -f "$HOME/.config/autostart/opensnitch_ui.desktop"
check "unanswered allowed"     grep -qx 'default_action=1' "$HOME/.config/opensnitch/settings.conf"
check "helpers allowed"        os_helpers_ok

	# Ai - the watcher must not have cut the network it watches
warn  "network still works"    online

verify_done

stage_done



#    End


section "End"

printf '  Open OpenSnitch from the app launcher to see what connects where.\n'
printf '  Open Firewall Configuration (Gufw) to see what the firewall lets in.\n\n'
