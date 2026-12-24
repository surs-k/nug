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

	# Ai - op_ and os_allow live in 00-lib, 35-tailnet and run.sh use them too
os_allow rebuild-name-lookups "Name lookups: turns web names into addresses for every program" \
	"$(op_both "$(op_path /usr/lib/systemd/systemd-resolved)" "$(op_port 53)")"
os_allow rebuild-clock "Clock: keeps the time right" \
	"$(op_both "$(op_path /usr/lib/systemd/systemd-timesyncd)" "$(op_port 123)")"
os_allow rebuild-network "Network: NetworkManager checks the connection works" \
	"$(op_path /usr/bin/NetworkManager)"
os_allow rebuild-updates "System updates: pacman fetches packages" \
	"$(op_path /usr/bin/pacman)"
	# Ai - Arch refreshes pacman's keys once a week, by itself, with GnuPG's
	#      dirmngr; a question then has nobody to answer it, and with old keys
	#      updates get refused one day (found in the VM, 23 December 2026)
	#      only root's, the one pacman's keys belong to: yours still asks
os_allow rebuild-keys "Update keys: refreshes the keys pacman checks packages with" \
	"$(op_both "$(op_path /usr/bin/dirmngr)" "$(op_user 0)")"
os_allow rebuild-aur "AUR: yay looks up AUR packages" \
	"$(op_path /usr/bin/yay)"
os_allow rebuild-aur-downloads "AUR downloads: git and curl, only when yay started them" \
	"$(op_both "$(op_paths '^(/usr/bin/curl|/usr/lib/git-core/git-remote-https?)$')" "$(op_under /usr/bin/yay)")"
os_allow rebuild-flatpak "Flatpak: installs and updates Flatpak apps" \
	"$(op_path /usr/bin/flatpak)"
os_allow rebuild-vpn "VPN: Mullvad reaches its servers" \
	"$(op_path /usr/bin/mullvad-daemon)"

OSHELPERS=(rebuild-name-lookups rebuild-clock rebuild-network rebuild-updates rebuild-keys
	rebuild-aur rebuild-aur-downloads rebuild-flatpak rebuild-vpn)
note "the system's own helpers go online without asking: name lookups, clock, network, updates and their keys, AUR, Flatpak, VPN"

	# Ai - nobody is there to answer for Tailscale when you reach in from
	#      away, and a no lasts until the next restart, so it may always go
	#      out when it was chosen; 35-tailnet adds the same rule, for when it
	#      is chosen later
if [[ "${WANT_TAILSCALE:-no}" == yes ]]; then
	os_allow_tailnet
	OSHELPERS+=(rebuild-tailnet)
else
	$SUDO rm -f "$OSRULES/rebuild-tailnet.json"
fi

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
	#      a visit to search or Odysseus is handed on by systemd's own helper,
	#      socket-proxyd, from this machine to this machine; without a rule the
	#      first visit asked about a name nobody knows, and waited for a no
HOSTED_RULES=(rebuild-hosted-images rebuild-hosted-traffic rebuild-hosted-doorbell)

if SH_UID="$(id -u selfhost 2> /dev/null)"; then
	os_allow rebuild-hosted-images "Hosted services: Podman fetches their images and updates, only as selfhost and only over https" \
		"$(op_all "$(op_path /usr/bin/podman)" "$(op_user "$SH_UID")" "$(op_port 443)")"
	os_allow rebuild-hosted-traffic "Hosted services: search and Odysseus go online through Podman's network helper, pasta" \
		"$(op_paths '^/usr/bin/pas(st|ta)(\.avx2)?$')"
	os_allow rebuild-hosted-doorbell "Hosted services: systemd hands your visit on to search or Odysseus, on this machine only" \
		"$(op_both "$(op_path /usr/lib/systemd/systemd-socket-proxyd)" "$(op_ips '^(127\.[0-9.]+|::1)$')")"
	OSHELPERS+=("${HOSTED_RULES[@]}")
	note "the services you host go online without asking"
else
	for n in "${HOSTED_RULES[@]}"; do
		$SUDO rm -f "$OSRULES/$n.json"
	done
fi

if id -u comfyui &> /dev/null; then
	os_allow_comfyui
	OSHELPERS+=(rebuild-comfyui)
	note "ComfyUI goes online without asking, under its own account"
else
	$SUDO rm -f "$OSRULES/rebuild-comfyui.json"
fi

	# Ai - what you host may use the internet, but not your home: a hosted
	#      container could reach the router, every other device at home and
	#      on the tailnet, and from selfhost your VMs and this PC's own SSH
	#      too, and pasta's rule above lets it out without a question (tried
	#      in a VM, 23 December 2026, Podman's and Docker's both)
	#      so the accounts that host, and Docker's containers, may not start
	#      a connection to a home, tailnet or link address; answers to your
	#      own devices still go out, 127.0.0.1, where search, Odysseus and the
	#      models meet, stays open, and so do Docker's own inner networks
	#      name lookups may go to the router: without the VPN it is the one
	#      that answers them, and Docker's plain network asks it directly
	#      its own small table beside ufw's rules, which it cannot loosen, only
	#      tighten; the unit puts it back at every start, before the network
HOSTFENCE=/etc/rebuild-hosted-fence.nft
HOSTFENCE_UNIT=/etc/systemd/system/rebuild-hosted-fence.service

	# Ai - numbers of the hosting accounts, comma separated, only those there
hosting_uids() {
	local a u out=""
	for a in selfhost comfyui; do
		u="$(id -u "$a" 2> /dev/null)" && out="${out:+$out, }$u"
	done
	printf '%s' "$out"
}

fence_rules() {   # the accounts' numbers, may be empty
	local home4='10.0.0.0/8, 100.64.0.0/10, 169.254.0.0/16, 172.16.0.0/12, 192.168.0.0/16, 224.0.0.0/4, 255.255.255.255'
	local home6='fc00::/7, fe80::/10, ff00::/8'
	cat << EOF
# rebuild, 85-connections: what you host stays out of your home network
table inet rebuild_hosted
delete table inet rebuild_hosted
table inet rebuild_hosted {
	chain home {
		ct state established,related accept
		meta l4proto { tcp, udp } th dport 53 accept
		ip daddr { $home4 } counter reject with icmp admin-prohibited
		ip6 daddr { $home6 } counter reject with icmpv6 admin-prohibited
	}
	chain docker_out {
		oifname "docker0" accept
		oifname "br-*" accept
		jump home
	}
	chain docker {
		type filter hook forward priority 10; policy accept;
		iifname "docker0" jump docker_out
		iifname "br-*" jump docker_out
	}
EOF
	[[ -z "$1" ]] || cat << EOF
	chain accounts {
		type filter hook output priority 10; policy accept;
		meta skuid != { $1 } return
		ip daddr 127.0.0.0/8 accept
		ip6 daddr ::1 accept
		jump home
	}
EOF
	printf '}\n'
}

HOSTING="$(hosting_uids)"
FENCED=no
if [[ -n "$HOSTING" ]] || command -v dockerd > /dev/null; then
	FENCED=yes
	fence_rules "$HOSTING" | $SUDO tee "$HOSTFENCE" > /dev/null
	$SUDO tee "$HOSTFENCE_UNIT" > /dev/null << EOF
# rebuild, 85-connections: see $HOSTFENCE

[Unit]
Description=Keep the hosted services out of the home network
DefaultDependencies=no
After=local-fs.target
Before=network-pre.target
Wants=network-pre.target

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/bin/nft -f $HOSTFENCE
ExecStop=/usr/bin/nft delete table inet rebuild_hosted
NoNewPrivileges=yes
CapabilityBoundingSet=CAP_NET_ADMIN
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
RestrictAddressFamilies=AF_NETLINK

[Install]
WantedBy=multi-user.target
EOF
	run  "check the fence's rules" $SUDO nft -c -f "$HOSTFENCE"
	run  "reload systemd" $SUDO systemctl daemon-reload
	soft "fence at every start" $SUDO systemctl enable rebuild-hosted-fence.service
	soft "hosted services stay out of the home network" $SUDO systemctl restart rebuild-hosted-fence.service
elif [[ -f "$HOSTFENCE_UNIT" ]]; then
	soft "take the hosted fence down" $SUDO systemctl disable --now rebuild-hosted-fence.service
	$SUDO rm -f "$HOSTFENCE_UNIT" "$HOSTFENCE"
	run "reload systemd" $SUDO systemctl daemon-reload
fi

	# Ai - the laptop streams from the PC with Moonlight, and its first try
	#      would come to a question; left unanswered that is a no, and a no
	#      lasts until the next restart, so the laptop could not reach the PC
	#      the rule holds Moonlight to Sunshine's ports, and to addresses at
	#      home (10., 172.16 to 31., 192.168., and IPv6's own home ranges), on
	#      a tailnet (100.64 to 127.), and to the home network's own name
	#      lookups (the mDNS groups, port 5353) that find the PC by itself
	#      Moonlight is a Flatpak: OpenSnitch sees its path from inside the
	#      Flatpak, /app/bin/moonlight, so the Flatpak's name must match too,
	#      or any Flatpak could carry a program at that path
	#      first in line, before any no: OpenSnitch checks rules by name and
	#      stops at the first no, or at the first rule marked to go first
	#      (loader.go, FindFirstMatch)
	#      a second rule right behind it refuses anything else Moonlight
	#      tries, its look-up of the home's outside address (STUN) above all;
	#      that came to a question nobody answered, and the no it left
	#      covered the whole program until the next restart, the way to the
	#      PC too (seen in the VM, 21 December 2026)
MOON_IPS='^(10\.|192\.168\.|172\.(1[6-9]|2[0-9]|3[01])\.|100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.|224\.0\.0\.251$|ff02:|fe80:|fd)'
MOON_PORTS='^(5353|47984|47989|48010|4799[89]|48000)$'
MOON_RULE=000-rebuild-moonlight
MOON_REST=001-rebuild-moonlight-rest
MOON_APP=("$(op_paths '^(/app/bin/moonlight|/var/lib/flatpak/app/com\.moonlight_stream\.Moonlight/.*/moonlight)$')" \
	"$(op_env FLATPAK_ID com.moonlight_stream.Moonlight)")
$SUDO rm -f "$OSRULES/rebuild-moonlight.json"
if laptop; then
	os_allow "$MOON_RULE" "Moonlight: streams from your PC, only at home or on your tailnet, only Sunshine's ports" \
		"$(op_all "${MOON_APP[@]}" "$(op_ips "$MOON_IPS")" "$(op_ports "$MOON_PORTS")")" true
	os_deny "$MOON_REST" "Moonlight: anything else it tries, so no question waits unanswered" \
		"$(op_all "${MOON_APP[@]}")"
	OSHELPERS+=("$MOON_RULE")
	note "Moonlight reaches the PC at home without asking, and nothing else"
else
	$SUDO rm -f "$OSRULES/$MOON_RULE.json" "$OSRULES/$MOON_REST.json"
fi

	# Ai - the VPN tunnel itself: once connected, the kernel sends the
	#      tunnel's packets, not a program, and OpenSnitch drops a first
	#      packet it can place with no program while its window is open and
	#      set to deny (applyDefaultAction in daemon/main.go, 1.7.2), without
	#      asking and without a line in its window
	#      so Mullvad's plain connection never came up beside it, seen in a VM
	#      on 23 December 2026: 14 s of trying with OpenSnitch on, connected
	#      in under a second with it off, or with this
	#      no rule can name a packet without a program, so this goes in its
	#      firewall file: let through UDP that carries Mullvad's own mark
	#      (0x6d6f6c65); it is also on UDP from a program you start with
	#      mullvad-exclude, which TCP from such a program still asks about
	#      source: github.com/evilsocket/opensnitch/wiki/System-rules
OSFW=/etc/opensnitchd/system-fw.json
OSFW_ID=rebuild-vpn-tunnel
# shellcheck disable=SC2016  # jq's own $
OSFW_JQ='(.SystemRules[].Chains[] | select(.Name == "output" and .Table == "mangle").Rules) |=
	(map(select(.UUID != $id)) + [{UUID: $id, Enabled: true, Position: "0",
		Description: "VPN: the tunnel itself, let through by the rebuild install",
		Expressions: [
			{Statement: {Op: "", Name: "udp", Values: [{Key: "dport", Value: "1-65535"}]}},
			{Statement: {Op: "", Name: "meta", Values: [{Key: "mark", Value: "1836018789"}]}}],
		Target: "accept", TargetParameters: ""}])'
os_vpn_tunnel() {
	local new
	new="$(mktemp)"
		# Ai - an odd or empty file stays as it is, and the check below says so
	if $SUDO cat "$OSFW" 2> /dev/null | jq --arg id "$OSFW_ID" "$OSFW_JQ" > "$new" 2> /dev/null \
		&& grep -q "$OSFW_ID" "$new"; then
		if ! $SUDO cat "$OSFW" | jq . | cmp -s - "$new"; then
			$SUDO install -m 644 -o root -g root "$new" "$OSFW"
			soft "OpenSnitch reads the VPN's rule" $SUDO systemctl try-restart opensnitchd
		fi
	else
		flag "OpenSnitch's firewall file has another shape, the VPN may be slow to connect beside it"
	fi
	rm -f "$new"
}
os_vpn_tunnel

os_helpers_ok() {
	local n
	for n in "${OSHELPERS[@]}"; do
		$SUDO jq -e '.action == "allow" and .enabled' "$OSRULES/$n.json" > /dev/null || return 1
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

if [[ "${WANT_SUNSHINE:-yes}" == yes ]]; then
os_put /etc/gufw/app_profiles/sunshine.gufw '[sunshine]
title=Sunshine
description=Stream this PC to Moonlight on your laptop or phone
ports=47984,47989,48010/tcp|47998:48000/udp
categories=Network;Remote Access;' 644 || true
else
	$SUDO rm -f /etc/gufw/app_profiles/sunshine.gufw
fi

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

	# Ai - every rule above is read now, not at the next start
os_settle



#    Verify


section "Verify"

check "opensnitch installed"   pacman -Qq opensnitch
check "watcher running"        systemctl is-active --quiet opensnitchd
check "watcher starts at boot" systemctl is-enabled --quiet opensnitchd
check "firewall window"        pacman -Qq gufw
[[ "${WANT_SUNSHINE:-yes}" != yes ]] \
	|| check "sunshine door"      test -f /etc/gufw/app_profiles/sunshine.gufw
check "firewall window opener" says '^/usr/local/bin/gufw$' sh -c 'command -v gufw'
check "its admin prompt"       test -f /usr/share/polkit-1/actions/org.rebuild.gufw.policy
check "quick stop"            test -x /usr/local/libexec/rebuild-opensnitchd-stop
check "quick stop in use"     grep -q '^ExecStop=/usr/local/libexec/rebuild-opensnitchd-stop' /etc/systemd/system/opensnitchd.service.d/50-rebuild-stop.conf

warn  "watcher window at login" test -f "$HOME/.config/autostart/opensnitch_ui.desktop"
check "unanswered denied"      grep -qx 'default_action=0' "$HOME/.config/opensnitch/settings.conf"
check "helpers allowed"        os_helpers_ok
warn  "the VPN's own packets pass" $SUDO grep -q "$OSFW_ID" "$OSFW"
if [[ "$FENCED" == yes ]]; then
	check "hosted services fenced" $SUDO nft list table inet rebuild_hosted
	check "fenced at every start"  systemctl is-enabled --quiet rebuild-hosted-fence.service
fi
if laptop; then
	check "moonlight's other tries refused" $SUDO jq -e '.action == "deny" and .enabled' "$OSRULES/$MOON_REST.json"
fi

	# Ai - the watcher must not have cut the network it watches
warn  "network still works"    online

verify_done

stage_done



#    End


section "End"

printf '  Open OpenSnitch from the app launcher to see what connects where.\n'
printf '  Open Firewall Configuration (Gufw) to see what the firewall lets in.\n\n'
