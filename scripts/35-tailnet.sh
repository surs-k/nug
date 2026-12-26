#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

	# Ai - tailscale is the most fragile piece in the whole pipeline
	#      it has to leave outside the Mullvad tunnel, which means a cgroup
	#      exclusion, a daemon restart and a browser login all lining up, and
	#      when any of that misses you lose DNS and it looks like the internet died
	#      so it is its own stage, off unless you ask for it, and nothing else
	#      depends on it
	#      the PC is fully usable without it, you only need it for the laptop

sudo_keepalive

require_stage 30-security

if [[ "${WANT_TAILSCALE:-no}" != yes ]]; then
	note "tailnet remote access is off"
	note "turn it on later with:  rebuild --only 35-tailnet"
	stage_done
	exit 0
fi

	# Ai - OpenSnitch lets it out without asking, see 85-connections
if [[ -d "$OSRULES" ]] && command -v jq > /dev/null; then os_allow_tailnet; os_settle; fi

resolves_now() { getent ahostsv4 archlinux.org &> /dev/null; }

if ! resolves_now; then
	printf '\n  No working DNS, so Tailscale cannot reach its control server.\n' >&2
	printf '  Fix the network first, then:  rebuild --only 35-tailnet\n\n' >&2
	exit 1
fi



#    Tailnet


section "Tailnet"


## Install

pac tailscale inotify-tools


## Exclude

	# Ai - tailscale traffic has to leave outside the mullvad tunnel or the
	#      kill switch drops it, mullvad-exclude puts the daemon in a cgroup
	#      that is marked to bypass the tunnel

TS_UNIT=/usr/lib/systemd/system/tailscaled.service
TS_DROP=/etc/systemd/system/tailscaled.service.d/mullvad-exclude.conf
TS_NFT=/etc/rebuild-tailnet.nft

if command -v mullvad-exclude > /dev/null; then

	TS_EXEC="$(sed -n 's/^ExecStart=//p' "$TS_UNIT" | sed -n 1p)"
	[[ -n "$TS_EXEC" ]] || { printf 'No ExecStart in %s\n' "$TS_UNIT" >&2; exit 1; }

	$SUDO mkdir -p "$(dirname "$TS_DROP")"

		# Ai - the exclusion lets out only Tailscale's own packets; what your
		#      programs send to your devices still met Mullvad's firewall, so
		#      on the VPN nothing got through (seen in a VM, 23 December 2026)
		#      these rules put Mullvad's two marks on traffic to and from
		#      tailnet addresses, the way its split tunneling guide describes
		#      100.64.0.0/24 is left out: Mullvad's DNS blockers live there
		#      nothing for a tailnet address may leave by any other road, so
		#      with Tailscale stopped it is dropped, not sent out in the open
		#      source: mullvad.net/en/help/split-tunneling-with-linux-advanced
	$SUDO tee "$TS_NFT" > /dev/null << 'EOF'
# rebuild, 35-tailnet: lets your own devices past Mullvad, and only them
table inet rebuild_tailnet
delete table inet rebuild_tailnet
table inet rebuild_tailnet {
	chain out {
		type route hook output priority -100; policy accept;
		ip daddr 100.64.0.0/24 return
		ip daddr 100.64.0.0/10 ct mark set 0x00000f41 meta mark set 0x6d6f6c65
		ip6 daddr fd7a:115c:a1e0::/48 ct mark set 0x00000f41 meta mark set 0x6d6f6c65
	}
	chain in {
		type filter hook input priority -100; policy accept;
		iifname "tailscale0" ct mark set 0x00000f41
	}
	chain leave {
		type filter hook postrouting priority 0; policy accept;
		oifname { "lo", "tailscale0" } return
		ip daddr 100.64.0.0/24 return
		ip daddr 100.64.0.0/10 drop
		ip6 daddr fd7a:115c:a1e0::/48 drop
	}
}
EOF
	run "check the tailnet rules" $SUDO nft -c -f "$TS_NFT"

		# Ai - Mullvad's service counts as started before it has made its list of
		#      exceptions, and mullvad-exclude says nothing when there is no list
		#      yet: Tailscale then ran inside the block and stayed off the air, at
		#      4 of 5 starts of the real PC on 26 December 2026
		#      so it waits for the list, up to a minute, then looks that it is on
		#      it, and tries again for as long as it takes
		#      two places, because Mullvad moves from the old kind of group to the
		#      new one; source: mullvad-exclude/src/main.rs, 2026.6
	$SUDO tee "$TS_DROP" > /dev/null << EOF
[Unit]
After=mullvad-daemon.service
Wants=mullvad-daemon.service
StartLimitIntervalSec=0

[Service]
RestartSec=5
ExecStartPre=/usr/bin/nft -f $TS_NFT
ExecStartPre=/usr/bin/timeout 60 /bin/sh -c 'until ls -d /sys/fs/cgroup/net_cls/mullvad-exclusions /sys/fs/cgroup/mullvad-exclusions 2> /dev/null | grep -q .; do sleep 0.2; done'
ExecStart=
ExecStart=$(command -v mullvad-exclude) ${TS_EXEC}
ExecStartPost=/bin/sh -c 'grep -q mullvad-exclusions /proc/\$MAINPID/cgroup'
EOF

	run "reload systemd" $SUDO systemctl daemon-reload
else
	flag "mullvad-exclude absent, tailscaled will run inside the tunnel"
fi


## Daemon

run "enable tailscaled"  $SUDO systemctl enable tailscaled.service
run "restart tailscaled" $SUDO systemctl restart tailscaled.service

wait_for 30 test -S /run/tailscale/tailscaled.sock


## Up

tailnet_up() {
	local s
	s="$(capture tailscale status)"
	! contains "$s" "Logged out" && ! contains "$s" "Tailscale is stopped"
}

	# Ai - accept-dns stays off, magicdns fights systemd-resolved and mullvad
	#      nodivert keeps Tailscale's own rules out of the firewall: by
	#      default it lets in everything on the tailnet before ufw is asked,
	#      so every listening program answered your devices, and it drops the
	#      answers of Mullvad's DNS blockers, so on the VPN no name resolved
	#      (both seen in a VM, 23 December 2026)
	#      source: tailscale.com/kb/1593/netfilter-modes
if tailnet_up; then
	note "already logged in"
	soft "keep dns local" $SUDO tailscale set --accept-dns=false
	run "keep Gufw in charge on the tailnet" $SUDO tailscale set --netfilter-mode=nodivert

else
		# Ai - tailscale up blocks silently while it reaches the control server,
		#      and if it cannot get there you stare at a cursor until it times
		#      out with nothing on screen to explain why
		#      this runs it in the background, watches for the link, and shows
		#      the link the moment it exists plus a count while it waits

	TS_OUT="$(mktemp)"

	$SUDO tailscale up --accept-dns=false --netfilter-mode=nodivert --timeout=300s > "$TS_OUT" 2>&1 &
	TS_PID=$!

	TS_URL=""
	TS_START=$SECONDS

	while kill -0 "$TS_PID" 2>/dev/null; do

		if [[ -z "$TS_URL" ]]; then
			TS_URL="$(grep -m1 -o 'https://login\.tailscale\.com[^[:space:]]*' "$TS_OUT" 2>/dev/null || true)"

			if [[ -n "$TS_URL" ]]; then
				printf '\r                                                  \r'
				action "Open this link and approve this machine:

  $TS_URL

Nothing else runs until you do."
			fi
		fi

		if [[ -n "$TS_URL" ]]; then
			printf '\r  waiting for you to approve it   %ss ' "$(( SECONDS - TS_START ))"
		else
			printf '\r  reaching the Tailscale control server   %ss ' "$(( SECONDS - TS_START ))"
		fi

		sleep 1
	done

	TS_RC=0
	wait "$TS_PID" || TS_RC=$?

	printf '\r                                                            \r'

	cat "$TS_OUT" >&3
	rm -f "$TS_OUT"

	if (( TS_RC != 0 )); then
		if [[ -z "$TS_URL" ]]; then
			flag "Tailscale never reached its control server, so no link was printed"
			flag "the exclusion that lets it out past Mullvad is the thing to check"
			flag "test it with: mullvad-exclude curl -I https://login.tailscale.com"
		else
			flag "the link was not approved in time, run rebuild again to get a new one"
		fi
	fi
fi


#    Firewall


section "Firewall"

	# Ai - the laptop takes no SSH logins, so it opens no door for them, and
	#      one left from before is closed
if laptop; then
	if contains "$(capture $SUDO ufw show added)" "ufw allow in on tailscale0 to any port 22 proto tcp"; then
		soft "close the ssh door" $SUDO ufw delete allow in on tailscale0 to any port 22 proto tcp
	fi
	note "no SSH door on the laptop"
elif ip link show tailscale0 &> /dev/null; then
	soft "allow ssh on tailnet" $SUDO ufw allow in on tailscale0 to any port 22 proto tcp
else
	flag "tailscale0 absent, ssh rule not added"
fi



#    Verify


section "Verify"

check "tailscaled active"  systemctl is-active --quiet tailscaled
check "tailnet up"         tailnet_up
check "gufw decides on the tailnet" says '"NetfilterMode": 1' $SUDO tailscale debug prefs
if command -v mullvad-exclude > /dev/null; then
	check "tailnet passes the VPN" $SUDO nft list table inet rebuild_tailnet
		# Ai - the running program is asked, not its settings: they were right
		#      at every start where it was caught in the block
	check "tailscale is on Mullvad's list" sh -c 'grep -q mullvad-exclusions "/proc/$(systemctl show tailscaled -p MainPID --value)/cgroup"'
fi

warn  "dns still working"  resolves_now

verify_done

stage_done



#    End


section "End"

if laptop; then
	printf '  Tailnet up. This laptop can reach your PC over it now.\n\n'
else
		# Ai - this stage runs last, so the services were set up before a
		#      tailnet address existed and are still bound to this PC only
	printf '  Tailnet up. SSH is reachable over it now.\n\n'
	printf '  To open your services to the tailnet as well, run both:\n\n'
	printf '    rebuild --only 70-docker\n'
	printf '    rebuild --only 80-remote\n\n'
fi
