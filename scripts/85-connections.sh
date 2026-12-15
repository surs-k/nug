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

	# Ai - what the service does when its window is not open at all, before
	#      you log in for example: allow, so updates, the VPN and the clock
	#      work from the start; once you are logged in, the window's own
	#      answer counts instead (Window, below), and that one is deny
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
op_user()  { jq -nc --arg d "$1" '{type:"simple", operand:"user.id",             sensitive:false, data:$d}'; }
op_both()  { jq -nc --argjson a "$1" --argjson b "$2" '{type:"list", operand:"list", sensitive:false, data:"", list:[$a, $b]}'; }
op_all()   { jq -nc '{type:"list", operand:"list", sensitive:false, data:"", list:$ARGS.positional}' --jsonargs "$@"; }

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

	# Ai - the services you host run as selfhost (70-docker): Podman fetches
	#      their images, at install and in the daily update, and their own
	#      traffic, search asking the search engines, leaves through Podman's
	#      network helper, pasta, which runs as passt.avx2 on most machines
	#      nobody is there to answer for a nightly update, and a question left
	#      unanswered is a no: on 15 December every download in the VM's
	#      rebuild waited 30 s on one, then failed
	#      Podman's rule holds to the selfhost account and to https; Podman
	#      from your own account still asks; user.id is the account's number,
	#      as OpenSnitch's own window writes it
	#      the network helper's rule names the program only: held to selfhost
	#      too, one of its connections still came to a question in the VM
	#      (15 December, during the browser tool's download), so OpenSnitch
	#      does not always see the account behind it; and a question about it
	#      could never say which container is asking, all of them look like
	#      pasta from outside; only rootless Podman uses it, and the services
	#      here are its only containers
HOSTED_RULES=(rebuild-hosted-images rebuild-hosted-traffic)

if SH_UID="$(id -u selfhost 2> /dev/null)"; then
	os_allow rebuild-hosted-images "Hosted services: Podman fetches their images and updates, only as selfhost and only over https" \
		"$(op_all "$(op_path /usr/bin/podman)" "$(op_user "$SH_UID")" "$(op_port 443)")"
	os_allow rebuild-hosted-traffic "Hosted services: search and Odysseus go online through Podman's network helper, pasta" \
		"$(op_paths '^/usr/bin/pas(st|ta)(\.avx2)?$')"
	OSHELPERS+=("${HOSTED_RULES[@]}")
	note "the services you host go online without asking"
else
	for n in "${HOSTED_RULES[@]}"; do
		$SUDO rm -f "$OSRULES/$n.json"
	done
fi

os_helpers_ok() {
	local n
	for n in "${OSHELPERS[@]}"; do
		jq -e '.action == "allow" and .enabled' "$OSRULES/$n.json" > /dev/null || return 1
	done
}


## Quick stop

	# Ai - when OpenSnitch stops it first takes its firewall rules away, then
	#      closes its packet queue, and that close can hang: it did in 11 of
	#      19 stops in the VM (12 December), until OpenSnitch's own timer quit
	#      it after 5 s ("queue ... stuck, closing by timeout", destroy() in
	#      daemon/netfilter/queue.go, the same in 1.7.2 and 1.8.0), and that
	#      held every such shutdown 5 s
	#      a small stop helper sends the usual stop signal, waits up to 2 s for
	#      its rules to go, then ends it at once, as its own timer would, only
	#      sooner; with its rules still there it leaves it to OpenSnitch
	#      SuccessExitStatus=SIGKILL counts that end as a normal stop, so the
	#      log has no failure for it (systemd.service(5))
	#      in the VM 12 of 12 stops then took under 1 s, and a whole shutdown
	#      about 1.3 s instead of about 6 s
OSSTOP=/usr/local/libexec/rebuild-opensnitchd-stop
OSSTOP_DROPIN=/etc/systemd/system/opensnitchd.service.d/50-rebuild-stop.conf
# shellcheck disable=SC2016  # the helper's own text: its $ are for when it runs
OSSTOP_WANT='#!/usr/bin/env bash
# rebuild, 85-connections: stops OpenSnitch without its 5 s wait
# it takes its firewall rules away first, then closes its packet queue,
# which can hang until its own timer quits it after 5 s; once its rules
# are gone this ends it at once, with them still there it waits as before
pid=${1:-}
[[ "$pid" =~ ^[1-9][0-9]*$ ]] || exit 0
command -v nft > /dev/null || exit 0
queued() { nft list ruleset 2> /dev/null | grep -qE "queue( flags [a-z,]+)? (to|num) "; }
kill -TERM "$pid" 2> /dev/null || exit 0
for _ in {1..20}; do
	kill -0 "$pid" 2> /dev/null || exit 0
	queued || break
	sleep 0.1
done
queued && exit 0
for _ in {1..5}; do
	kill -0 "$pid" 2> /dev/null || exit 0
	sleep 0.1
done
echo "its rules are gone, ending it rather than wait for its packet queue to close"
kill -KILL "$pid" 2> /dev/null
exit 0'
OSSTOP_DROPIN_WANT="# rebuild, 85-connections: stop OpenSnitch without its 5 s wait, see $OSSTOP
[Service]
ExecStop=$OSSTOP \$MAINPID
SuccessExitStatus=SIGKILL"
os_put() {   # file, content, mode: written when it differs, true if written
	[[ "$($SUDO cat "$1" 2> /dev/null)" == "$2" ]] && return 1
	$SUDO mkdir -p "${1%/*}"
	printf '%s\n' "$2" | $SUDO tee "$1" > /dev/null
	$SUDO chmod "$3" "$1"
}
OSSTOP_NEW=no
os_put "$OSSTOP" "$OSSTOP_WANT" 755 && OSSTOP_NEW=yes
os_put "$OSSTOP_DROPIN" "$OSSTOP_DROPIN_WANT" 644 && OSSTOP_NEW=yes
if [[ "$OSSTOP_NEW" == yes ]]; then
	soft "reload systemd for the quick stop" $SUDO systemctl daemon-reload
	note "OpenSnitch stops without its 5 s wait"
else
	note "quick stop already in place"
fi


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
	#      it wins over the service's: deny after 30 s (your call,
	#      12 December, after watching it allow); the system's helpers have
	#      rules (Known helpers) and never ask, so they are not caught by it
	#      to stop a program you trust from asking, answer its question with
	#      forever and from this executable
	#      in its settings 0 is deny and 1 is allow
OSUI="$HOME/.config/opensnitch/settings.conf"
mkdir -p "$(dirname "$OSUI")"

if [[ ! -f "$OSUI" ]]; then
	printf '[global]\ndefault_action=0\n' > "$OSUI"
elif grep -q '^default_action=' "$OSUI"; then
	sed -i 's/^default_action=.*/default_action=0/' "$OSUI"
elif grep -q '^\[global\]' "$OSUI"; then
	sed -i '/^\[global\]/a default_action=0' "$OSUI"
else
	printf '\n[global]\ndefault_action=0\n' >> "$OSUI"
fi
note "questions left unanswered in the window are denied"



#    Firewall


section "Firewall"

	# Ai - Gufw is a window onto the firewall 30-security already set up
	#      it shows whether it is on, what comes in, what goes out, and every
	#      rule, and it changes the same rules ufw does, not a second set
pac gufw

	# Ai - each door is opened from its list: Rules, +, Preconfigured
	#      the list already knows file sharing (syncthing, samba, kde connect)
	#      but not sunshine, so sunshine's door is added, closed like the rest
	#      only the streaming ports, its settings page (47990) stays on this pc
	#      the numbers come from sunshine's own settings page:
	#      base 47989, 5 below it, 21 above it, and 9 to 11 above it

os_put /etc/gufw/app_profiles/sunshine.gufw '[sunshine]
title=Sunshine
description=Stream this PC to Moonlight on your laptop or phone
ports=47984,47989,48010/tcp|47998:48000/udp
categories=Network;Remote Access;' 644 || true

	# Ai - Gufw's own launcher hands its window to root through pkexec, which
	#      keeps only the X11 screen address, and Hyprland's X11 bridge turns
	#      root away ("Authorization required"), so after the admin password
	#      no window came, seen in the VM 13 December
	#      root can draw on your Wayland screen if it is told where it is:
	#      /usr/local/bin/gufw comes before /usr/bin/gufw in PATH, so the app
	#      launcher's Firewall Configuration entry runs it; it passes the
	#      screen along, and the root helper only takes a screen of the user
	#      who typed the password
GUFW_OPEN=/usr/local/bin/gufw
GUFW_ROOT=/usr/local/libexec/rebuild-gufw
GUFW_ACTION=/usr/share/polkit-1/actions/org.rebuild.gufw.policy
# shellcheck disable=SC2016  # the launcher's own text: its $ are for when it runs
os_put "$GUFW_OPEN" '#!/usr/bin/env bash
# rebuild, 85-connections: opens Gufw on this Wayland screen
# Gufw'"'"'s own launcher (/usr/bin/gufw) can'"'"'t, see '"$GUFW_ROOT"'
exec pkexec '"$GUFW_ROOT"' "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/${WAYLAND_DISPLAY:-wayland-0}"' 755 || true
# shellcheck disable=SC2016  # the helper's own text: its $ are for when it runs
os_put "$GUFW_ROOT" '#!/usr/bin/env bash
# rebuild, 85-connections: runs Gufw as root on the Wayland screen it is given
# pkexec drops the screen address and Hyprland'"'"'s X11 bridge turns root away,
# so the screen comes as the one argument, and only a screen of the user who
# typed the admin password is taken
set -eu
uid=${PKEXEC_UID:-}
[[ "$uid" =~ ^[0-9]+$ ]] || { echo "run through pkexec" >&2; exit 1; }
user=$(id -nu "$uid")
screen=${1:-}
[[ "$screen" =~ ^/run/user/$uid/wayland-[0-9]+$ ]] || { echo "not a screen of $user: $screen" >&2; exit 1; }
[[ -S "$screen" && "$(stat -c %u "$screen")" == "$uid" ]] || { echo "no screen at $screen" >&2; exit 1; }
exec env -i WAYLAND_DISPLAY="$screen" GDK_BACKEND=wayland HOME=/root \
	PATH=/usr/local/sbin:/usr/local/bin:/usr/bin LANG="${LANG:-C.UTF-8}" \
	/usr/bin/gufw-pkexec "$user"' 755 || true
os_put "$GUFW_ACTION" '<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE policyconfig PUBLIC "-//freedesktop//DTD PolicyKit Policy Configuration 1.0//EN"
 "http://www.freedesktop.org/standards/PolicyKit/1/policyconfig.dtd">
<!-- rebuild, 85-connections: the admin password for the firewall window -->
<policyconfig>
  <action id="org.rebuild.gufw">
    <description>Open the firewall window</description>
    <message>The firewall window (Gufw) needs your admin password</message>
    <icon_name>gufw</icon_name>
    <defaults>
      <allow_any>no</allow_any>
      <allow_inactive>no</allow_inactive>
      <allow_active>auth_admin</allow_active>
    </defaults>
    <annotate key="org.freedesktop.policykit.exec.path">'"$GUFW_ROOT"'</annotate>
  </action>
</policyconfig>' 644 || true



#    Verify


section "Verify"

check "opensnitch installed"   pacman -Qq opensnitch
check "watcher running"        systemctl is-active --quiet opensnitchd
check "watcher starts at boot" systemctl is-enabled --quiet opensnitchd
check "firewall window"        pacman -Qq gufw
check "sunshine door"          test -f /etc/gufw/app_profiles/sunshine.gufw
check "firewall window opener" sh -c 'command -v gufw > /tmp/_gw; grep -qx /usr/local/bin/gufw /tmp/_gw'
check "its admin prompt"       test -f /usr/share/polkit-1/actions/org.rebuild.gufw.policy
check "quick stop"            test -x /usr/local/libexec/rebuild-opensnitchd-stop
check "quick stop in use"     grep -q '^ExecStop=/usr/local/libexec/rebuild-opensnitchd-stop' /etc/systemd/system/opensnitchd.service.d/50-rebuild-stop.conf

warn  "watcher window at login" test -f "$HOME/.config/autostart/opensnitch_ui.desktop"
check "unanswered denied"      grep -qx 'default_action=0' "$HOME/.config/opensnitch/settings.conf"
check "helpers allowed"        os_helpers_ok

	# Ai - the watcher must not have cut the network it watches
warn  "network still works"    online

verify_done

stage_done



#    End


section "End"

printf '  Open OpenSnitch from the app launcher to see what connects where.\n'
printf '  Open Firewall Configuration (Gufw) to see what the firewall lets in.\n\n'
