#!/usr/bin/env bats

	# Ai - tests for vm-test.sh stream: reading QEMU's list of passed ports,
	#      and the lines it prints for this PC's own firewall; no VM is
	#      started, no firewall is touched
	#      the functions are taken out of vm-test.sh, which runs itself when
	#      loaded whole
	#      the addresses are from the ranges kept for examples (RFC 5737)
	#
	#      run them:  bats tests

bats_require_minimum_version 1.5.0

setup() {
	HERE="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	sed -n -e '/^fwd_addr() {/,/^}/p' -e '/^pc_door() {/,/^}/p' "$HERE/scripts/vm-test.sh" \
		> "$BATS_TEST_TMPDIR/stream.sh"
	# shellcheck source=/dev/null
	source "$BATS_TEST_TMPDIR/stream.sh"
		# Ai - QEMU's list as libslirp 4.9.8 prints it; virsh ends lines in \r\n
	FWDS=$'Hub -1 (n0):\n  Protocol[State]    FD  Source Address  Port   Dest. Address  Port RecvQ SendQ\n'
	FWDS+=$'  TCP[HOST_FORWARD]  16               * 47984       10.0.2.15 47984     0     0\r\n'
	FWDS+=$'  TCP[HOST_FORWARD]  17     192.0.2.10 47989       10.0.2.15 47989     0     0\n'
	FWDS+=$'  TCP[HOST_FORWARD]  18     192.0.2.10 58010       10.0.2.15 48010     0     0\n'
	FWDS+=$'  UDP[HOST_FORWARD]  21      127.0.0.1 47998       10.0.2.15 47998     0     0\n'
	BIN="$BATS_TEST_TMPDIR/bin"
	mkdir -p "$BIN"
}

	# Ai - a stand-in for a command, in a PATH of stand-ins only
stub() {   # name, exit status
	printf '#!/bin/sh\nexit %s\n' "$2" > "$BIN/$1"
	chmod +x "$BIN/$1"
}


#    Which ports lead into the VM


@test "a port passed on every address is found, with * for its address" {
	run fwd_addr TCP 47984
	[ "$status" -eq 0 ]
	[ "$output" = "*" ]
}

@test "a port passed on one address gives that address" {
	run fwd_addr TCP 47989
	[ "$output" = 192.0.2.10 ]
	run fwd_addr UDP 47998
	[ "$output" = 127.0.0.1 ]
}

@test "a port that only leads to the same port inside the VM does not count" {
	run fwd_addr TCP 48010
	[ "$status" -eq 1 ]
}

@test "the other protocol on the same port does not count" {
	run fwd_addr UDP 47984
	[ "$status" -eq 1 ]
	run fwd_addr TCP 47998
	[ "$status" -eq 1 ]
}

@test "a port not passed at all is not found" {
	run fwd_addr UDP 47999
	[ "$status" -eq 1 ]
	[ -z "$output" ]
}


#    This PC's own firewall


@test "with ufw on and no Gufw: two lines open the ports to the home network only" {
	stub systemctl 0
	PATH="$BIN" run pc_door open 192.0.2.0/24
	[[ "$output" == *"sudo ufw allow from 192.0.2.0/24 to any port 47984,47989,48010 proto tcp"* ]]
	[[ "$output" == *"sudo ufw allow from 192.0.2.0/24 to any port 47998:48000 proto udp"* ]]
}

@test "with ufw on and no Gufw: the same two lines close them again" {
	stub systemctl 0
	PATH="$BIN" run pc_door close 192.0.2.0/24
	[[ "$output" == *"sudo ufw delete allow from 192.0.2.0/24 to any port 47984,47989,48010 proto tcp"* ]]
	[[ "$output" == *"sudo ufw delete allow from 192.0.2.0/24 to any port 47998:48000 proto udp"* ]]
}

@test "with Gufw, its own door instead of ufw lines" {
	stub systemctl 0
	stub gufw 0
	PATH="$BIN" run pc_door open 192.0.2.0/24
	[[ "$output" == *"Gufw"* ]]
	[[ "$output" != *"sudo ufw"* ]]
}

@test "with the firewall off, or no home network, no firewall lines" {
	stub systemctl 3
	PATH="$BIN" run pc_door open 192.0.2.0/24
	[ -z "$output" ]
	stub systemctl 0
	PATH="$BIN" run pc_door open ""
	[ -z "$output" ]
}
