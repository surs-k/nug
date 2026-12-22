#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 10-base



#    Firewall


section "Firewall"

	# Ai - first, so a Mullvad problem that stops this stage never leaves the
	#      machine without its firewall
	#      mullvad already drops everything that is not in the tunnel, so ufw
	#      is here for inbound only, outbound filtering would be duplicate work

pac ufw

run "deny incoming"   $SUDO ufw default deny incoming
run "allow outgoing"  $SUDO ufw default allow outgoing
run "enable ufw"      $SUDO ufw --force enable
run "enable at boot"  $SUDO systemctl enable ufw

	# Ai - every door starts closed and is opened in Gufw when it's needed
	#      older installs opened sunshine's for good on the tailnet, those rules go
	#      here, not in 80-remote, so they go even when sunshine is turned off

old_door() {
	contains "$(capture $SUDO ufw show added)" "ufw allow in on tailscale0 to any port $1 proto $2"
}

for door in "47984,47989,48010 tcp" "47998:48000 udp" "47990 tcp"; do
	read -r port proto <<< "$door"
	if old_door "$port" "$proto"; then
		soft "close old door $port" $SUDO ufw delete allow in on tailscale0 to any port "$port" proto "$proto"
	fi
done



#    Mullvad


section "Mullvad"


## Install

pac mullvad-vpn

	# Ai - the stashed login and device go back before the daemon starts, so
	#      it is already logged in and no new device slot is used
if stashed mullvad && ! $SUDO test -f /etc/mullvad-vpn/device.json; then
	$SUDO systemctl stop mullvad-daemon 2>/dev/null || true
	$SUDO cp -a "$STASH/mullvad/." /etc/mullvad-vpn/
	note "Mullvad login and settings put back from the stash"
fi

run "enable daemon" $SUDO systemctl enable --now mullvad-daemon

wait_for 60 $SUDO mullvad status


## Login

	# Ai - the number goes in on the command's input, which it reads when no
	#      number is given ("Enter an account number:"), never as an argument:
	#      sudo writes every command line it runs into the system log, and
	#      any program on the machine can read a running command's arguments
	#      its answer names the full number, so only its errors are shown
mullvad_login() {
	printf '%s\n' "$1" | $SUDO mullvad account login > /dev/null
}

if mullvad_logged_in; then
	note "already logged in"
else
	if contains "$(capture $SUDO mullvad account get)" "has been revoked"; then
		note "this device was removed on Mullvad's website, logging in again"
		soft "forget the removed device" $SUDO mullvad account logout
	fi

		# Ai - run.sh asks up front and passes it in memory, used once here
	if [[ -n "${MULLVAD_ACCT:-}" ]]; then
		mullvad_login "$MULLVAD_ACCT" >&3 2>&1 \
			|| printf '  the number from the start was rejected, asking again\n' >&2
	fi
	unset MULLVAD_ACCT

		# Ai - the VM test has no account, so it carries on without a login
		#      and the verify report shows the VPN as not connected
	auto && ! mullvad_logged_in && { flag "VM test, Mullvad login skipped"; SKIP_LOGIN=1; }

	attempt=1
	until mullvad_logged_in || [[ "${SKIP_LOGIN:-0}" == 1 ]]; do
		if (( attempt > RETRY_LIMIT )); then
			printf 'Login failed %s times\n' "$RETRY_LIMIT" >&2
			exit 1
		fi
		action "Mullvad needs your account number."
		ACCT="$(secret 'Mullvad account number')"
		mullvad_login "$ACCT" || printf '  rejected, try again\n' >&2
		unset ACCT
		attempt=$(( attempt + 1 ))
	done
fi


## Settings

	# Ai - local network sharing has to be on or the vm bridge, docker bridge
	#      and tailscale all get cut off by the kill switch
run "allow local network" $SUDO mullvad lan set allow

run "auto connect on"     $SUDO mullvad auto-connect set on

	# Ai - lockdown mode is never turned on by the install
	#      you turn it on in the Mullvad app once your settings are done


## Blocking

	# Ai - every content blocker, this is the biggest privacy win for daily use
	#      each one is soft on its own, so a flag that gets renamed upstream
	#      shows up in the failure list instead of ending the stage
	#      one call, not one per blocker
	#      each dns set replaces the whole config, so chaining them was six
	#      rewrites of the resolver settings for no benefit
if $SUDO mullvad dns set default \
	--block-ads --block-trackers --block-malware \
	--block-adult-content --block-gambling --block-social-media >&3 2>&1; then
	pass "all dns content blockers"
else
	flag "some blocker flags were rejected, falling back to the core three"
	soft "core dns blockers" $SUDO mullvad dns set default \
		--block-ads --block-trackers --block-malware
fi


## Multihop

	# Ai - not set here, the switch and the entry location are both yours to
	#      set in the Mullvad app, once, and the app keeps them from then on
	#      earlier versions set the entry and tried the switch, and every check
	#      on it failed on a fresh install before the app had been opened


## Ipv6

	# Ai - in tunnel IPv6 with no IPv6 route is what killed DNS
	#      the resolver tries v6 first and sits there until it times out, which
	#      is the 10 second per mirror stall that looked like the internet dying
have_ipv6() {
	local addr route
	addr="$(capture ip -6 addr show scope global)"
	route="$(capture ip -6 route show default)"
	[[ -n "${addr//[[:space:]]/}" && -n "${route//[[:space:]]/}" ]]
}

if have_ipv6; then
	soft "in tunnel ipv6" $SUDO mullvad tunnel set ipv6 on
else
	note "no IPv6 route on this machine, leaving in tunnel IPv6 off"
	note "turning it on without one makes every DNS lookup time out"
	soft "ensure ipv6 off" $SUDO mullvad tunnel set ipv6 off
fi


## Autostart

	# Ai - auto-connect is the daemon, this is the app window itself
GUI=""
for d in mullvad-vpn.desktop mullvad-gui.desktop; do
	[[ -f "/usr/share/applications/$d" ]] && { GUI="$d"; break; }
done

if [[ -n "$GUI" ]]; then
	mkdir -p "$HOME/.config/autostart"
	cp "/usr/share/applications/$GUI" "$HOME/.config/autostart/$GUI"
	note "app will launch at login"
else
	flag "no Mullvad desktop file found, set launch on startup in the app"
fi


## Connect

connected() {
	local s
	s="$(capture $SUDO mullvad status)"
	contains "$s" "Connected"
}

if [[ "${SKIP_LOGIN:-0}" == 1 ]]; then
		# Ai - with no account an auto connecting tunnel blocks all traffic,
		#      and every later stage would fail on downloads
	soft "auto connect off for the test" $SUDO mullvad auto-connect set off
	soft "stay disconnected"             $SUDO mullvad disconnect
elif connected; then
	note "already connected"
else
	run "connect" $SUDO mullvad connect
	wait_for 120 connected || flag "did not report Connected within 120s"
fi


## Dns

	# Ai - everything after this point downloads something
	#      a tunnel that is up but cannot resolve names looks exactly like a dead
	#      internet three stages later, so it gets caught here instead

if wait_for 45 resolves; then
	note "DNS working through the tunnel"
else
	info "DNS stopped working after connecting, backing IPv6 out"

	soft "disable in tunnel ipv6" $SUDO mullvad tunnel set ipv6 off
	soft "reconnect"              $SUDO mullvad reconnect

	if wait_for 60 resolves; then
		aside "IPv6 in the tunnel is off, DNS stopped working with it on"
	else
		printf '\n  DNS is not working through the VPN.\n' >&2
		printf '  Nothing after this can download anything.\n\n' >&2
		printf '  Check:  mullvad status\n' >&2
		printf '          resolvectl status\n' >&2
		printf '          mullvad dns get\n\n' >&2
		exit 1
	fi
fi



#    Chip


section "Chip"

	# Ai - the chip opens the disk at start only while the PC starts the same
	#      way it did when they were paired (PCR 7, the Secure Boot state)
	#      after a BIOS update, or turning the seal on, it stays shut and start
	#      asks for the spare passphrase, with nothing saying why
	#      so each start is looked at once, and after one where the chip stayed
	#      shut a question waits at login: re-pair it, or see what changed
	#      the question is a zenity window, two plain buttons

pac zenity
	# Ai - chip-check reads the disk's pairing with jq; HyDE brings jq too,
	#      but without it chip-check sees no pairing and never notices a thing
pac jq

$SUDO install -m 755 "$SCRIPTS/chip-check.sh" /usr/local/bin/chip-check

	# Ai - after the journal is on disk, so the early start step's lines are in
	#      it; it stays active once done, which the question waits for
$SUDO tee /etc/systemd/system/chip-check.service > /dev/null << 'EOF'
[Unit]
Description=Notice a start where the chip stayed shut
After=systemd-journal-flush.service
ConditionPathExists=/sys/class/tpm/tpm0

[Service]
Type=oneshot
RemainAfterExit=yes
ExecStart=/usr/local/bin/chip-check

[Install]
WantedBy=multi-user.target
EOF

	# Ai - your desktop starts it at login, root cannot open a window for you
mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/chip-question.desktop" << 'EOF'
[Desktop Entry]
Type=Application
Name=Chip question
Comment=After a start where the chip stayed shut, asks one question
Exec=/usr/local/bin/chip-check --ask
NoDisplay=true
EOF

run  "reload systemd"   $SUDO systemctl daemon-reload
run  "check each start" $SUDO systemctl enable chip-check.service
soft "first look"       $SUDO systemctl restart chip-check.service

	# Ai - the hands off VM test answers the question itself, with its test
	#      answers, the way you would at login after the seal goes on
	#      they go in through a pipe, never as arguments
repair_with_test_answers() {
	printf '%s\n%s\n' "$AUTO_PASS" "$AUTO_PIN" | $SUDO /usr/local/bin/chip-check --repair
}

if auto && [[ -f /run/chip-check/shut ]]; then
	run "pair the chip again (test VM)" repair_with_test_answers
fi



#    Verify


section "Verify"

check "mullvad daemon"    systemctl is-active --quiet mullvad-daemon
if [[ "${SKIP_LOGIN:-0}" == 1 ]]; then
	warn  "mullvad logged in" mullvad_logged_in
	warn  "mullvad connected" connected
else
	check "mullvad logged in" mullvad_logged_in
	check "mullvad connected" connected
fi
check "lan sharing on"    says '[Aa]llow' $SUDO mullvad lan get
check "ufw active"        says 'Status: active' $SUDO ufw status
check "no door open for good" lacks 'tailscale0 to any port 47984' $SUDO ufw show added
check "chip check"        test -x /usr/local/bin/chip-check
check "chip check at start" systemctl is-enabled --quiet chip-check.service
check "chip question"     test -f "$HOME/.config/autostart/chip-question.desktop"
check "question window"   command -v zenity
warn  "chip opened this start" test ! -f /run/chip-check/shut

warn  "dns blocking"      says '[Bb]lock' $SUDO mullvad dns get
warn  "auto connect"      says '(^|[^a-zA-Z])on[[:space:]]*$' $SUDO mullvad auto-connect get
warn  "app autostart"     sh -c 'ls ~/.config/autostart/mullvad* >/dev/null 2>&1'

verify_done

stage_done



#    End


section "End"

printf '  VPN and firewall up.\n'
printf '  Check yourself any time at https://mullvad.net/check\n\n'
printf '  Multihop is yours to set in the Mullvad app, once.\n\n'
