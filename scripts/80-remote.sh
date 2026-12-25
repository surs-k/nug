#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 30-security

if [[ "${WANT_SUNSHINE:-yes}" != yes ]]; then
	note "remote access turned off in $CONFIG"
	stage_done
	exit 0
fi



#    Sunshine


section "Sunshine"


## Install

	# Ai - sunshine-bin packs LizardByte's own prebuilt release, already built
	#      with CUDA, so NVENC works here without the CUDA toolkit; its recipe
	#      is by an AUR user, and it is on the AUR list
	#      native, not the Flatpak, your call 10 December: the Flatpak may run
	#      commands outside its fence, and on Wayland it captures only through
	#      the share-the-screen prompt
	#      the AUR's sunshine builds from source, which stopped the v7.0 run on
	#      the PC; it is not on the AUR list
if installed sunshine-bin; then
	note "sunshine-bin already installed"
elif ! aur sunshine-bin; then
	flag "sunshine-bin would not install, nothing else in this stage can run"
	printf '\n  Sunshine did not install. The log has the build output:\n' >&2
	printf '    %s\n\n' "$LOG" >&2
	exit 1
fi


## Capture

	# Ai - sunshine captures the virtual screen made below, through wlr
	#      kms cannot see it, kms only knows real connectors, and with nothing
	#      set sunshine asked the desktop portal instead, which is the screen
	#      picker that popped up over whatever window was open at login
	#      wlr needs no extra privilege, so the cap_sys_admin kms needed is
	#      removed from the binary rather than left on for nothing
SUN_BIN="$(readlink -f "$(command -v sunshine)")"

SUN_CAPS="$(getcap "$SUN_BIN" 2>/dev/null || true)"

if contains "$SUN_CAPS" "cap_sys_admin"; then
	soft "drop unused kms capability" $SUDO setcap -r "$SUN_BIN"
fi

SUN_CONF="$HOME/.config/sunshine/sunshine.conf"
mkdir -p "$(dirname "$SUN_CONF")"
touch "$SUN_CONF"

	# Ai - only these lines are managed, anything set in the web page stays
sed -i '/^capture *=/d; /^output_name *=/d' "$SUN_CONF"
printf 'capture = wlr\noutput_name = SUNSHINE\n' >> "$SUN_CONF"

	# Ai - Sunshine takes the graphics card a monitor is plugged into, and with
	#      none, or none that has power, the first card in the PC: here the
	#      small Intel one (its src/platform/linux/misc.cpp, September 2026)
	#      the laptop's screen is drawn by the NVIDIA card, so that one is
	#      named, by its place, since the numbers behind renderD can swap
	#      the encoder is only the first it tries, the others stay a way out
nvidia_card() {
	local d
	for d in "${PCI:-/sys/bus/pci/devices}"/*; do
		[[ "$(cat "$d/vendor" "$d/class" 2> /dev/null | tr '\n' ' ')" == "0x10de 0x030"* ]] || continue
		printf '/dev/dri/by-path/pci-%s-render' "${d##*/}"
		return 0
	done
	return 1
}
if NV="$(nvidia_card)"; then
	sed -i '/^encoder *=/d; /^adapter_name *=/d' "$SUN_CONF"
	printf 'encoder = nvenc\nadapter_name = %s\n' "$NV" >> "$SUN_CONF"
fi


## Input

	# Ai - Sunshine makes a virtual keyboard, mouse and controller; its package
	#      brings the rule that hands them to whoever sits at the screen
	#      an earlier version wrote a shorter file of the same name in /etc,
	#      which hid the package's one and with it the controller's part
	#      only a package without the rule gets one written here
SUN_RULE=/usr/lib/udev/rules.d/60-sunshine.rules
SUN_RULE_OURS=/etc/udev/rules.d/60-sunshine.rules

if grep -q 'uinput.*uaccess' "$SUN_RULE" 2> /dev/null; then
	$SUDO rm -f "$SUN_RULE_OURS"
else
	SUN_RULE="$SUN_RULE_OURS"
	$SUDO tee "$SUN_RULE" > /dev/null << 'EOF'
KERNEL=="uinput", SUBSYSTEM=="misc", OPTIONS+="static_node=uinput", TAG+="uaccess"
KERNEL=="uhid", TAG+="uaccess"
EOF
fi

run "reload udev rules" $SUDO udevadm control --reload-rules
run "trigger udev"      $SUDO udevadm trigger
soft "load uinput"      $SUDO modprobe uinput

	# Ai - not the input group, your call 21 December 2026: every program of
	#      yours could then read every key you type, the admin password too;
	#      the rule above gives Sunshine what it needs
if in_group input; then
	run "leave the input group" $SUDO gpasswd -d "$USERNAME" input
	note "programs can no longer read every key, from your next login"
fi



#    Headless


section "Headless"

	# Ai - the virtual screen gives the laptop its own resolution instead of
	#      mirroring the ultrawide, and it only exists while Sunshine runs
	#      remote on makes it and starts Sunshine, remote off undoes both
$SUDO install -m 755 "$SCRIPTS/remote.sh" /usr/local/bin/remote

	# Ai - remote on also opens Sunshine's door, remote off closes it, your
	#      call 21 December 2026: to your own devices on the tailnet only,
	#      never to the network at home; at home the switch in Gufw does that
	#      a small service holds the two rules, so they go at every shutdown
	#      too; you start and stop it without the admin password, also over
	#      ssh, and nothing else (polkit(8), org.freedesktop.systemd1)
	#      its settings page, 47990, stays closed
DOOR=/etc/systemd/system/rebuild-remote-door.service
DOOR_TCP="in on tailscale0 to any port 47984,47989,48010 proto tcp"
DOOR_UDP="in on tailscale0 to any port 47998:48000 proto udp"
$SUDO tee "$DOOR" > /dev/null << EOF
# rebuild, 80-remote: Sunshine's door for your own devices on the tailnet
# opened by: remote on      closed by: remote off, and at shutdown

[Unit]
Description=Sunshine's door on the tailnet
After=ufw.service

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/bin/ufw allow $DOOR_TCP
ExecStart=/usr/bin/ufw allow $DOOR_UDP
ExecStop=-/usr/bin/ufw delete allow $DOOR_TCP
ExecStop=-/usr/bin/ufw delete allow $DOOR_UDP
EOF
$SUDO tee /etc/polkit-1/rules.d/50-rebuild-remote.rules > /dev/null << EOF
// rebuild, 80-remote: $USERNAME opens and closes Sunshine's door, only that
polkit.addRule(function(action, subject) {
	if (action.id == "org.freedesktop.systemd1.manage-units" && subject.user == "$USERNAME"
		&& action.lookup("unit") == "rebuild-remote-door.service"
		&& (action.lookup("verb") == "start" || action.lookup("verb") == "stop"))
		return polkit.Result.YES;
	return polkit.Result.NOT_HANDLED;
});
EOF
$SUDO chmod 644 /etc/polkit-1/rules.d/50-rebuild-remote.rules
run "load the door's service" $SUDO systemctl daemon-reload

	# Ai - earlier versions made the screen at every login, so that goes
if [[ -f "$HOME/.config/systemd/user/rebuild-headless.service" ]]; then
	systemctl --user disable rebuild-headless.service 2>/dev/null || true
	rm -f "$HOME/.config/systemd/user/rebuild-headless.service"
	note "virtual screen no longer made at login"
fi

$SUDO rm -f /usr/local/bin/rebuild-headless

run "reload user systemd" systemctl --user daemon-reload



#    Service


section "Service"

	# Ai - the package does not always ship a user unit called sunshine.service,
	#      which is why enabling it failed outright
	#      whatever it ships gets used, and if it ships nothing we write one

	# Ai - upstream renamed the user unit for XDG portal compatibility
	#      plain sunshine.service is now an alias that does not always resolve
SUN_UNIT="app-dev.lizardbyte.app.Sunshine.service"

UNITS="$(capture systemctl --user list-unit-files --no-legend)"

if contains "$UNITS" "app-dev.lizardbyte.app.Sunshine"; then
	note "using the current upstream unit name"

elif contains "$UNITS" "sunshine.service"; then
	SUN_UNIT="sunshine.service"
	note "using the older unit name shipped with this build"

else
	SUN_UNIT="sunshine.service"
	flag "package shipped no user unit, writing one"

	mkdir -p "$HOME/.config/systemd/user"

	cat > "$HOME/.config/systemd/user/$SUN_UNIT" << EOF
[Unit]
Description=Sunshine game stream host
After=graphical-session.target
PartOf=graphical-session.target

[Service]
Type=simple
ExecStart=$(command -v sunshine)
Restart=on-failure
RestartSec=5

[Install]
WantedBy=graphical-session.target
EOF

	run "reload user systemd" systemctl --user daemon-reload
fi

	# Ai - never at login, only when you ask: remote on
	#      an install made before v7.4 enabled it, so both names are turned off
for u in "$SUN_UNIT" app-dev.lizardbyte.app.Sunshine.service sunshine.service; do
	if systemctl --user is-enabled --quiet "$u" 2>/dev/null; then
		soft "sunshine off at login" systemctl --user disable --now "$u"
	fi
done



#    Firewall


section "Firewall"

	# Ai - sunshine's door stays closed until you open it in gufw
	#      85-connections puts the door in gufw's list

note "sunshine's door is closed; to stream, open it in Gufw: Rules, +, Preconfigured, Sunshine"


## In a VM

	# Ai - a VM that streams (dream-vm.sh stream on) gets the laptop's packets
	#      from QEMU with the laptop's own address on them, and Mullvad sends
	#      every answer without a nearer route into its tunnel, so Sunshine
	#      listened and the laptop heard nothing (22 December)
	#      this route sends answers to home networks numbered 192.168, as most
	#      are, back through QEMU; everything else stays in the tunnel
	#      10.0.2.2 is QEMU's own gateway, so a real PC never gets this; it
	#      sits on the home network itself and needs no route
vm_home_route() {
	local dev con net=192.168.0.0/16 gw=10.0.2.2
	systemd-detect-virt --quiet --vm || return 0
	dev="$(ip -4 route show default via "$gw" 2> /dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -n 1)"
	[[ -n "$dev" ]] || return 0
	con="$(nmcli -g GENERAL.CONNECTION device show "$dev" 2> /dev/null || true)"
	[[ -n "$con" ]] || { flag "no network connection found to add the home route to, a laptop can't stream this VM"; return 0; }
	if contains "$(capture nmcli -g ipv4.routes connection show "$con")" "$net"; then
		note "answers to the home network already stay out of the VPN"
	else
		run "home network answers stay out of the VPN" \
			$SUDO nmcli connection modify "$con" +ipv4.routes "$net $gw"
		soft "use the route now" $SUDO nmcli device reapply "$dev"
	fi
		# Ai - the connection was tied to one network card; started another way
		#      a VM has another card, got a new connection without the route,
		#      and the laptop heard nothing again (24 December)
	run "the same on any network card" \
		$SUDO nmcli connection modify "$con" connection.interface-name "" 802-3-ethernet.mac-address ""
}
vm_home_route



#    Verify


section "Verify"

check "sunshine present"  command -v sunshine
check "unit exists"       says '[Ss]unshine' systemctl --user list-unit-files
check "capture pinned"    grep -q '^capture = wlr' "$SUN_CONF"
check "uinput rule"       grep -q 'uinput.*uaccess' "$SUN_RULE"
check "keys stay private" not_in_group input
check "remote command"    test -x /usr/local/bin/remote
check "remote opens the tailnet only" sh -c "! grep 'ufw allow' $DOOR | grep -qv 'in on tailscale0'"

sun_off_at_login() {
	! systemctl --user is-enabled --quiet "$SUN_UNIT" 2>/dev/null
}

check "off at login"       sun_off_at_login


verify_done

stage_done



#    End


section "End"

printf '  Sunshine installed. It does not start with the PC.\n\n'
printf '  Start it before you stream, stop it after:\n\n'
printf '    remote on\n'
printf '    remote off\n\n'

todo "Run:  remote on
Then open https://localhost:47990 and set a username and password.
Then pair the laptop in Moonlight."
