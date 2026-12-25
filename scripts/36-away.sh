#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

	# Ai - reaching the PC from away when it is off or has started again: a
	#      start stops at the disk's PIN, and nobody is home to type it
	#      on the PC this puts a small door in the start file, which asks your
	#      laptop for that PIN and does nothing else, and lets a PC that hangs
	#      start again by itself; on the laptop it brings the command pc
	#      the start file is what the PC starts from, so this is a stage of its
	#      own, off until you ask for it by name:  rebuild --only 36-away
	#      from then on every rebuild keeps it in step

sudo_keepalive

require_stage 50-bkp-net

if [[ "${WANT_AWAY:-no}" != yes ]]; then
	note "starting the PC from away is off"
	note "turn it on later with:  rebuild --only 36-away"
	stage_done
	exit 0
fi

DOOR=/etc/rebuild-door
DOOR_HOOK=/etc/initcpio/install/rebuild-door

	# Ai - whoever may log in here over SSH may be asked for the PIN too, so
	#      there is one list of keys, not two
	#      only the keys go into the start file, which lies unlocked on the
	#      disk: not the names behind them, and no line with options of its own
door_keys() {
	local type key _
	while read -r type key _ || [[ -n "$type" ]]; do
		[[ "$type" =~ ^(ssh-ed25519|ssh-rsa|ecdsa-sha2-nistp(256|384|521)|sk-(ssh-ed25519|ecdsa-sha2-nistp256)@openssh\.com)$ ]] || continue
		[[ "$key" =~ ^[A-Za-z0-9+/]+=*$ ]] || continue
		printf 'restrict,pty,command="%s/ask" %s %s\n' "$DOOR" "$type" "$key"
	done
}

	# Ai - the laptop's key comes on a stick, in the file that its own run of
	#      this stage made. You say yes to it here, at the PC: whoever has that
	#      laptop open can then do here what you can
LET_IN="$HOME/.ssh/authorized_keys"
bring_key() {
	local f line type key
	for f in /run/media/"$USERNAME"/*/laptop-key.pub "$HOME"/laptop-key.pub "$HOME"/Downloads/laptop-key.pub; do
		[[ -r "$f" ]] || continue
		line="$(door_keys < "$f")"
		[[ -n "$line" && "$line" != *$'\n'* ]] || continue
		read -r type key <<< "${line##*\" }"
		grep -qsF "$type $key" "$LET_IN" && continue
			# Ai - Enter alone is no yes, and the laptop shows the same six letters:
			#      a stick can carry anybody's key
		yesno "Let your laptop in? Its key, from $f, ends in  ${key: -6}" n || continue
		[[ -d "$HOME/.ssh" ]] || mkdir -m 700 "$HOME/.ssh"
			# Ai - a last line without an end would swallow the new one
		[[ ! -s "$LET_IN" || -z "$(tail -c 1 "$LET_IN")" ]] || printf '\n' >> "$LET_IN"
		printf '%s %s laptop\n' "$type" "$key" >> "$LET_IN"
		chmod 600 "$LET_IN"
		note "your laptop is let in"
	done
}

	# Ai - no laptop any more: the one that is gone must not stay in the start
	#      files, where nobody would look for it
shut_door() {
	[[ -d "$DOOR" ]] && $SUDO test -s "$DOOR/keys" || return 0
	$SUDO truncate -s 0 "$DOOR/keys"
	soft "take the door out of the start files" $SUDO mkinitcpio -P
}

if ! laptop; then
	bring_key
	KEYS="$({ cat "$LET_IN" 2> /dev/null || true; } | door_keys)"
	if [[ -z "$KEYS" ]]; then
		shut_door
		printf '\n  This PC knows no key of your laptop yet, so it can let nobody in.\n' >&2
		printf '  On the laptop:  rebuild --only 36-away\n' >&2
		printf '  It puts the file laptop-key.pub into your home folder there. Copy that onto\n' >&2
		printf '  a stick, plug it in here, open it once in Files, and run this again.\n\n' >&2
		[[ -d "$DOOR" ]] || exit 1
			# Ai - after "remote forget": the rest of a rebuild is not at fault
		flag "no laptop may start this PC from away"
		stage_done
		exit 0
	fi
	if [[ ! -e /dev/tpmrm0 ]]; then
		printf '\n  This PC has no chip that keeps the door'\''s key, so no door is made.\n\n' >&2
		exit 1
	fi
fi



#    Command


section "Command"

	# Ai - the laptop's half: one command, also in the launcher, that wakes the
	#      PC, hands over the PIN when it started from off, and shows its screen
if laptop; then
	$SUDO install -m 755 "$SCRIPTS/pc.sh" /usr/local/bin/pc
	mkdir -p "$HOME/.local/share/applications"
	cat > "$HOME/.local/share/applications/rebuild-pc.desktop" << 'EOF'
[Desktop Entry]
Type=Application
Name=PC at home
Comment=Turn the PC on from here and use it
Exec=pc
Terminal=true
Icon=computer
Categories=Network;RemoteAccess;
Keywords=remote;wake;stream;away;
EOF
	check "pc command" test -x /usr/local/bin/pc
	verify_done
	stage_done
	if [[ -s "$HOME/.config/rebuild/pc.ssh" ]]; then
		printf '\n  This laptop knows the PC already. To use it:  pc\n\n'
	else
		/usr/local/bin/pc key
		command -v tailscale > /dev/null || printf '  Before that, on both machines:  rebuild --only 35-tailnet\n\n'
	fi
	exit 0
fi

note "the command pc belongs on the laptop"



#    Door


section "Door"

	# Ai - what is in the start file, in one line each:
	#      the wired network with an address from your router, no way out of
	#      your home network; OpenSSH, keys only; one command, the question
	#      systemd asks at the PC's own screen, which still works too
	#      no shell, no files, no tunnel, whoever knocks
	#      no outside package: the ready-made ones replace the part that opens
	#      the disk, or offer a shell for root
	#      ("sealed" holds what the hook made, so it is no reason to run again)
door_print() { $SUDO sh -c 'cat "$1" "$2"/* 2> /dev/null | sha256sum' _ "$DOOR_HOOK" "$DOOR"; }
DOOR_WAS="$(door_print)"

$SUDO install -d -m 755 "$DOOR"

$SUDO tee "$DOOR/door.network" > /dev/null << 'EOF'
# rebuild, 36-away: the wired network while the PC waits for its PIN
# no gateway, so the door is reached from home only; the Pi carries you there
[Match]
Type=ether

[Network]
DHCP=ipv4
LinkLocalAddressing=no
IPv6AcceptRA=no
LLDP=no
KeepConfiguration=no

[DHCPv4]
ClientIdentifier=mac
SendHostname=no
UseGateway=no
UseRoutes=no
UseDNS=no
UseNTP=no
UseHostname=no
EOF

$SUDO tee "$DOOR/sshd.conf" > /dev/null << EOF
# rebuild, 36-away: the door in the start file, nothing to do with the PC's
# own SSH, which has its settings in /etc/ssh
AuthorizedKeysFile $DOOR/keys
AuthenticationMethods publickey
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM no
PermitRootLogin forced-commands-only
AllowUsers root
ForceCommand $DOOR/ask
DisableForwarding yes
PermitUserRC no
PrintMotd no
LoginGraceTime 30
MaxAuthTries 3
MaxSessions 1
ClientAliveInterval 15
ClientAliveCountMax 4
EOF

	# Ai - the mark tells the desktop that nobody sits at the PC, so it starts
	#      locked (dream/hypr/parts/start.lua); it is gone at the next start
$SUDO tee "$DOOR/ask" > /dev/null << 'EOF'
#!/bin/sh
# rebuild, 36-away: all that a visitor of the door gets, the disk's question
: > /run/rebuild-away
exec /usr/bin/systemd-tty-ask-password-agent --watch
EOF
$SUDO chmod 755 "$DOOR/ask"

$SUDO tee "$DOOR/rebuild-door.socket" > /dev/null << 'EOF'
[Unit]
Description=The door for the disk's PIN
DefaultDependencies=no
Conflicts=shutdown.target initrd-switch-root.target
Before=sockets.target shutdown.target initrd-switch-root.target

[Socket]
ListenStream=2222
Accept=yes
MaxConnections=8
MaxConnectionsPerSource=4
EOF

$SUDO tee "$DOOR/rebuild-door@.service" > /dev/null << EOF
[Unit]
Description=The door for the disk's PIN, one visitor
DefaultDependencies=no
After=systemd-networkd.service
Conflicts=shutdown.target initrd-switch-root.target
Before=shutdown.target initrd-switch-root.target

[Service]
ExecStart=-/usr/bin/sshd -i -f $DOOR/sshd.conf -h %d/hostkey
LoadCredentialEncrypted=hostkey:$DOOR/hostkey.cred
StandardInput=socket
StandardError=journal
TimeoutStopSec=2
EOF

	# Ai - too many wrong answers, or a disk that does not come up, end in a
	#      shell that wants a password nobody has; from away that is a dead
	#      end, so it starts again after a minute and asks again
$SUDO tee "$DOOR/emergency.conf" > /dev/null << 'EOF'
[Unit]
SuccessAction=reboot-force
FailureAction=reboot-force

[Service]
ExecStartPre=
ExecStart=
ExecStart=/usr/bin/sh -c 'echo; echo "The start got stuck. The PC starts again in a minute and asks again."; sleep 60'
EOF

printf '%s\n' "$KEYS" | $SUDO tee "$DOOR/keys" > /dev/null
$SUDO chmod 600 "$DOOR/keys"
note "keys that may be asked for the PIN: $(grep -c . <<< "$KEYS")"

if ! $SUDO test -f "$DOOR/hostkey"; then
	run "make the door's own key" $SUDO ssh-keygen -q -t ed25519 -N '' -C '' -f "$DOOR/hostkey"
fi

	# Ai - the door's key goes in locked by the chip: whoever copies the start
	#      file off the disk can't pose as this PC and ask you for the PIN
	#      it opens only on this PC and while Secure Boot is as it is now, like
	#      the disk; chip-check looks at every start whether it still does
	#      what that does not stop: somebody alone with this PC can change a
	#      start file that is not sealed, and that one may keep your PIN. The
	#      seal does (sudo seal on), and the last check here says so
	#      a hook that fails leaves the door out and says so, never a start
	#      file that is half done
$SUDO install -d -m 755 "${DOOR_HOOK%/*}"
$SUDO tee "$DOOR_HOOK" > /dev/null << 'EOF'
#!/bin/bash
# rebuild, 36-away: a door that asks for the disk's PIN while the PC starts
build() {
	local d=/etc/rebuild-door u=/usr/lib/systemd/system c m sealed

	# what chip-check asks: with no door in this file, there is no copy of its key
	rm -f "$d/sealed/$KERNELVERSION"
	if [[ ! -s "$d/keys" ]]; then
		echo "    no laptop is let in, so there is no door in this start file"
		return 0
	fi
	if ! /usr/local/bin/chip-check --known; then
		warning "No door in this start file: the PC started differently this time, and you have not said yet that this was you. The question at login does that."
		return 0
	fi
	if ! sealed="$(systemd-creds encrypt --with-key=tpm2 --tpm2-device=auto --tpm2-pcrs=7 --name=hostkey "$d/hostkey" - 2> /dev/null)" || [[ -z "$sealed" ]]; then
		warning "No door in this start file: the chip did not lock its key. From away the PC can't be started."
		return 0
	fi
	printf '%s\n' "$sealed" | add_file - "$d/hostkey.cred" 600
	mkdir -p "$d/sealed"
	printf '%s\n' "$sealed" > "$d/sealed/$KERNELVERSION"

	# the driver of each wired card here, and the rules that name the card
	for c in /sys/class/net/*; do
		[[ -e "$c/device/driver/module" && ! -e "$c/wireless" ]] || continue
		m="$(readlink -f "$c/device/driver/module")"
		add_module "${m##*/}"
	done
	map add_udev_rule 75-net-description.rules 80-net-setup-link.rules
	add_file /usr/lib/systemd/network/99-default.link

	add_systemd_unit systemd-networkd.service
	add_symlink "$u/sysinit.target.wants/systemd-networkd.service" ../systemd-networkd.service
	add_file "$d/door.network" /etc/systemd/network/10-door.network 644
	getent passwd systemd-network nobody >> "$BUILDROOT/etc/passwd"
	getent group systemd-network nobody >> "$BUILDROOT/etc/group"

	map add_binary /usr/bin/sshd /usr/lib/ssh/sshd-session /usr/lib/ssh/sshd-auth \
		/usr/bin/systemd-tty-ask-password-agent
	map add_dir /usr/share/empty.sshd /root
	add_file "$d/sshd.conf" "$d/sshd.conf" 600
	add_file "$d/keys" "$d/keys" 600
	add_file "$d/ask" "$d/ask" 755
	add_file "$d/rebuild-door.socket" "$u/rebuild-door.socket" 644
	add_file "$d/rebuild-door@.service" "$u/rebuild-door@.service" 644
	add_symlink "$u/sockets.target.wants/rebuild-door.socket" ../rebuild-door.socket
	add_file "$d/emergency.conf" "$u/emergency.service.d/rebuild-door.conf" 644
}
help() {
	echo "An SSH door that asks for the disk's PIN while the PC starts, and does nothing else"
}
EOF

	# Ai - the same chip-check as 30-security, here for the case that an older
	#      one is on this PC
$SUDO install -m 755 "$SCRIPTS/chip-check.sh" /usr/local/bin/chip-check
$SUDO tee /etc/systemd/system/rebuild-door-key.service > /dev/null << 'EOF'
[Unit]
Description=See that the chip still opens the key of the door for the disk's PIN
After=chip-check.service
ConditionPathExists=/etc/rebuild-door/hostkey

[Service]
Type=oneshot
ExecStart=/usr/local/bin/chip-check --door
Nice=19
IOSchedulingClass=idle

[Install]
WantedBy=multi-user.target
EOF
run "load it" $SUDO systemctl daemon-reload
run "look at every start" $SUDO systemctl enable rebuild-door-key.service

	# Ai - a new kernel makes the start file anew, a new OpenSSH alone does not
$SUDO mkdir -p /etc/pacman.d/hooks
$SUDO tee /etc/pacman.d/hooks/91-rebuild-door.hook > /dev/null << 'EOF'
# rebuild, 36-away: the door in the start file gets each new OpenSSH too
[Trigger]
Type = Package
Operation = Upgrade
Target = openssh

[Action]
Description = Putting the new OpenSSH into the start file's door...
When = PostTransaction
Exec = /usr/bin/mkinitcpio -P
Depends = mkinitcpio
EOF

door_in() {   # start file: true when the whole door is in it
	local list
	list="$($SUDO lsinitcpio "$1" 2> /dev/null)" || return 1
	contains "$list" etc/rebuild-door/hostkey.cred && contains "$list" usr/bin/sshd \
		&& contains "$list" sockets.target.wants/rebuild-door.socket
}
door_everywhere() {
	local f n=0
	for f in /boot/initramfs-*.img; do
		[[ "$f" == *-fallback.img ]] && continue
		door_in "$f" || return 1
		n=$(( n + 1 ))
	done
	(( n > 0 )) && $SUDO /usr/local/bin/chip-check --door-opens
}

HOOKS_WAS="$(grep '^HOOKS=' /etc/mkinitcpio.conf)"
grep -Eq '^HOOKS=.*\brebuild-door\b' /etc/mkinitcpio.conf \
	|| $SUDO sed -i -E 's/^(HOOKS=\(.*[^ ]) *\)/\1 rebuild-door)/' /etc/mkinitcpio.conf
if [[ "$(door_print)" != "$DOOR_WAS" || "$(grep '^HOOKS=' /etc/mkinitcpio.conf)" != "$HOOKS_WAS" ]] || ! door_everywhere; then
		# Ai - soft, as in 50-bkp-net: the checks below look at what counts
	$SUDO rm -f "$DOOR/failed"
	soft "put the door into the start files" $SUDO mkinitcpio -P
else
	note "the door is in the start files already"
fi


## Way in

	# Ai - the road through the Pi also leads to the PC's own SSH, for the day
	#      Tailscale on the PC is what broke; keys only, on the network cable
	#      only, and only from addresses at home: not from a VM or a container,
	#      nor from the internet, should your router ever let that in
for c in /sys/class/net/*; do
	[[ -e "$c/device" && ! -e "$c/wireless" && "$(cat "$c/type")" == 1 ]] || continue
	for net in 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16; do
		if ! contains "$(capture $SUDO ufw show added)" "ufw allow in on ${c##*/} from $net to any port 22 proto tcp"; then
			soft "SSH at home, $net" $SUDO ufw allow in on "${c##*/}" from "$net" to any port 22 proto tcp
		fi
	done
done



#    Restart


section "Restart"

	# Ai - a PC that hangs is a PC you can't reach. Three things start it again:
	#      a kernel that gives up waits 10 seconds instead of forever
	#      a processor core that is stuck counts as giving up
	#      the board's own watchdog resets the PC when systemd, which taps it
	#      every minute and a half, has been silent for 3 minutes; some boards
	#      count twice, so that can take 6 (measured in the VM)
	#      then the door asks for the PIN again
	#      a kernel fault that it survives is left alone, or a bad USB stick
	#      could cost you unsaved work; only while Sunshine's door is open
	#      does that start the PC again too, since nobody could look at it
$SUDO tee /etc/sysctl.d/90-rebuild-away.conf > /dev/null << 'EOF'
# rebuild, 36-away: a PC that gives up starts again by itself
kernel.panic = 10
kernel.hardlockup_panic = 1
EOF
soft "restart after a crash" $SUDO sysctl -q -p /etc/sysctl.d/90-rebuild-away.conf

$SUDO mkdir -p /etc/systemd/system.conf.d
$SUDO tee /etc/systemd/system.conf.d/90-rebuild-away.conf > /dev/null << 'EOF'
# rebuild, 36-away: the board's watchdog resets a PC that hangs
[Manager]
RuntimeWatchdogSec=3min
CrashAction=reboot
EOF

	# Ai - this board has two watchdogs and the overclocking one comes first,
	#      a watchdog that is not made for this; without it systemd takes the
	#      chipset's
$SUDO tee /etc/modprobe.d/rebuild-watchdog.conf > /dev/null << 'EOF'
# rebuild, 36-away: leaves the chipset's own watchdog, iTCO_wdt, to systemd
blacklist intel_oc_wdt
EOF

	# Ai - sleep stops the chipset's watchdog and its driver leaves it so
	#      (iTCO_wdt.c, need_suspend), so after each wake systemd lets go of it
	#      and takes it again
$SUDO tee /etc/systemd/system/rebuild-watchdog.service > /dev/null << 'EOF'
[Unit]
Description=Set the board's watchdog again after sleep
After=suspend.target

[Service]
Type=oneshot
ExecStart=/usr/bin/busctl set-property org.freedesktop.systemd1 /org/freedesktop/systemd1 org.freedesktop.systemd1.Manager RuntimeWatchdogUSec t 0
ExecStart=/usr/bin/busctl set-property org.freedesktop.systemd1 /org/freedesktop/systemd1 org.freedesktop.systemd1.Manager RuntimeWatchdogUSec t 180000000

[Install]
WantedBy=suspend.target
EOF
$SUDO mkdir -p /etc/systemd/system/rebuild-remote-door.service.d
$SUDO tee /etc/systemd/system/rebuild-remote-door.service.d/away.conf > /dev/null << 'EOF'
# rebuild, 36-away
[Service]
ExecStartPost=-/usr/bin/sysctl -q kernel.panic_on_oops=1
ExecStopPost=-/usr/bin/sysctl -q kernel.panic_on_oops=0
EOF
run "load the rest" $SUDO systemctl daemon-reload
run "after each sleep" $SUDO systemctl enable rebuild-watchdog.service



#    Power


section "Power"

	# Ai - at the PC you may put it to sleep, start it again and shut it down
	#      without the admin password; over SSH that would ask, so the laptop
	#      gets the same three, for you only
	#      the fourth lets "remote away" hear the power button (remote.sh)
	#      (org.freedesktop.login1.policy, polkit(8))
$SUDO tee /etc/polkit-1/rules.d/50-rebuild-away.rules > /dev/null << EOF
// rebuild, 36-away: $USERNAME may do from the laptop what the power menu does
polkit.addRule(function(action, subject) {
	if (subject.user == "$USERNAME"
		&& /^org\.freedesktop\.login1\.((suspend|reboot|power-off)(-multiple-sessions)?|inhibit-handle-power-key)\$/.test(action.id))
		return polkit.Result.YES;
	return polkit.Result.NOT_HANDLED;
});
EOF
$SUDO chmod 644 /etc/polkit-1/rules.d/50-rebuild-away.rules

	# Ai - 80-remote installs it; an older one there knows no "remote away"
if [[ -x /usr/local/bin/remote ]]; then
	$SUDO install -m 755 "$SCRIPTS/remote.sh" /usr/local/bin/remote
else
	note "Sunshine is not on this PC, so there is a terminal from away but no picture"
fi



#    Verify


section "Verify"

check "door in the start files"  door_everywhere
check "door's key is locked in"  sh -c "! $SUDO lsinitcpio /boot/initramfs-linux.img | grep -qx 'etc/rebuild-door/hostkey'"
check "door's settings are good" $SUDO sshd -t -f "$DOOR/sshd.conf" -h "$DOOR/hostkey"
check "restarts after a crash"   grep -qx 10 /proc/sys/kernel/panic
check "door's key is looked at"  systemctl is-enabled --quiet rebuild-door-key.service
check "watchdog after sleep"     systemctl is-enabled --quiet rebuild-watchdog.service
if grep -qs '^BOOT_SEAL=on' /etc/rebuild-boot.conf; then
	warn "the seal knows the start files" $SUDO limine-header-fix --check
else
	aside "the start is not sealed: somebody alone with this PC and a stick could make it keep the PIN you type from away. Before a longer trip: sudo seal on"
fi

verify_done

stage_done



#    End


section "End"

printf '  The door is in. From the next start this PC can be started from away.\n\n'

todo "Restart this PC once, now, while you are at it. On the way press Del:
the board needs a few settings, or the Pi can't start it when it is off.
They are in  $REPO/pi/README.md
Then on the laptop, with this PC on:  pc setup"
