#!/usr/bin/env bats

	# Ai - tests for the install stick: which disks stick.sh write may erase,
	#      and the menu's Wi-Fi helpers; no disk is touched, no network used
	#
	#      run them:  bats tests

bats_require_minimum_version 1.5.0

setup() {
	HERE="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	# shellcheck source=../scripts/stick.sh
	source "$HERE/scripts/stick.sh"
	# shellcheck source=../scripts/stick-menu.sh
	source "$HERE/scripts/stick-menu.sh"
	GB=$(( 1024 * 1024 * 1024 ))
}


#    Which disk may be written


@test "a removable USB stick is offered" {
	run stick_candidates $(( 2 * GB )) <<< "/dev/sdb usb 1 $(( 16 * GB )) disk"
	[ "$output" = /dev/sdb ]
}

@test "the laptop's USB SSD, fixed, is never offered" {
	run stick_candidates $(( 2 * GB )) <<< "/dev/sdc usb 0 $(( 500 * GB )) disk"
	[ -z "$output" ]
}

@test "a removable USB disk too big to be a stick is never offered" {
	run stick_candidates $(( 2 * GB )) <<< "/dev/sdd usb 1 $(( 1000 * GB )) disk"
	[ -z "$output" ]
}

@test "disks inside the PC are never offered" {
	run stick_candidates $(( 2 * GB )) <<< "/dev/nvme0n1 nvme 0 $(( 500 * GB )) disk
/dev/sda sata 0 $(( 2000 * GB )) disk"
	[ -z "$output" ]
}

@test "a stick smaller than the image is not offered" {
	run stick_candidates $(( 2 * GB )) <<< "/dev/sdb usb 1 $(( 1 * GB )) disk"
	[ -z "$output" ]
}


#    Wi-Fi


@test "network names come out of iwctl's coloured table, spaces kept" {
	table=$'                               Available networks\n'
	table+=$'--------------------------------------------------------------------------------\n'
	table+=$'      Network name                      Security            Signal\n'
	table+=$'--------------------------------------------------------------------------------\n'
	table+=$'  \e[1;90m> \e[0m  Home Net 5G                       psk                 \e[1;90m****\e[0m\n'
	table+=$'      cafe                              open                ***\e[1;90m*\e[0m\n'
	table+=$'      Home Net 5G                       psk                 **\n'
	run wifi_names <<< "$table"
	[ "${lines[0]}" = "Home Net 5G" ]
	[ "${lines[1]}" = "cafe" ]
	[ "${#lines[@]}" -eq 2 ]
}

@test "a plain network name is its own file name" {
	run psk_file Home_Net-5
	[ "$output" = Home_Net-5.psk ]
}

@test "a network name with a space is written in hex, as iwd wants" {
	run psk_file "a b"
	[ "$output" = "=612062.psk" ]
}

@test "the password lands in a file only its owner can read" {
	write_psk "$BATS_TEST_TMPDIR/iwd" "a b" 'one two=3'
	f="$BATS_TEST_TMPDIR/iwd/=612062.psk"
	[ "$(stat -c %a "$f")" = 600 ]
	[ "$(sed -n 1p "$f")" = '[Security]' ]
	[ "$(sed -n 2p "$f" | cut -d= -f1)" = Passphrase ]
	[ "$(sed -n '2s/^[^=]*=//p' "$f")" = 'one two=3' ]
}

@test "a password with a backslash or spaces in front is written as iwd reads it" {
	write_psk "$BATS_TEST_TMPDIR/iwd" net '  a\b c\d'
	[ "$(sed -n '2s/^[^=]*=//p' "$BATS_TEST_TMPDIR/iwd/net.psk")" = '\s\sa\\b c\\d' ]
}
