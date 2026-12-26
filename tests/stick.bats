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

	# Ai - this test once asked for hex here, and the menu then refused every
	#      right password; iwd's storage.c takes a space as it is
@test "a network name with a space keeps it, as iwd wants" {
	run psk_file "a b"
	[ "$output" = "a b.psk" ]
}

@test "a network name with any other sign is written in hex" {
	run psk_file "a.b"
	[ "$output" = "=612e62.psk" ]
	run psk_file "Café"
	[ "$output" = "=436166c3a9.psk" ]
}

@test "the password lands in a file only its owner can read" {
	write_psk "$BATS_TEST_TMPDIR/iwd" "a b" 'one two=3'
	f="$BATS_TEST_TMPDIR/iwd/a b.psk"
	[ "$(stat -c %a "$f")" = 600 ]
	[ "$(sed -n 1p "$f")" = '[Security]' ]
	[ "$(sed -n 2p "$f" | cut -d= -f1)" = Passphrase ]
	[ "$(sed -n '2s/^[^=]*=//p' "$f")" = 'one two=3' ]
}

@test "a password with a backslash or spaces in front is written as iwd reads it" {
	write_psk "$BATS_TEST_TMPDIR/iwd" net '  a\b c\d'
	[ "$(sed -n '2s/^[^=]*=//p' "$BATS_TEST_TMPDIR/iwd/net.psk")" = '\s\sa\\b c\\d' ]
}


#    Repair


@test "repair takes the one system disk, and never guesses between two" {
	# shellcheck source=../scripts/rescue.sh
	source "$HERE/scripts/rescue.sh"
	run part cryptsystem <<< $'/dev/sda1 EFI\n/dev/sda2 cryptsystem\n/dev/sdb1 cryptdata\n/dev/sdc '
	[ "$output" = /dev/sda2 ]
	run part cryptsystem <<< $'/dev/sda2 cryptsystem\n/dev/sdb2 cryptsystem'
	[ "$status" -ne 0 ]
	[ -z "$output" ]
	run part cryptsystem <<< $'/dev/sda1 other'
	[ "$status" -ne 0 ]
}

@test "repair brings back a missing kernel and knows when a start file is missing" {
	source "$HERE/scripts/rescue.sh"
	local r="$BATS_TEST_TMPDIR/sys" k
	mkdir -p "$r/boot"
	run complete "$r"
	[ "$status" -ne 0 ]
	for k in linux linux-lts; do
		mkdir -p "$r/usr/lib/modules/1-$k"
		echo "$k" > "$r/usr/lib/modules/1-$k/pkgbase"
		echo "kernel $k" > "$r/usr/lib/modules/1-$k/vmlinuz"
	done
	kernels "$r"
	[ "$(cat "$r/boot/vmlinuz-linux-lts")" = "kernel linux-lts" ]
	echo x > "$r/boot/initramfs-linux.img"
	run complete "$r"
	[ "$status" -ne 0 ]
	echo x > "$r/boot/initramfs-linux-lts.img"
	run complete "$r"
	[ "$status" -eq 0 ]
}

@test "repair writes a kernel's missing recipe, and takes the newest of two" {
	source "$HERE/scripts/rescue.sh"
	local r="$BATS_TEST_TMPDIR/sys" v
	mkdir -p "$r/boot" "$r/etc/mkinitcpio.d" "$r/usr/share/mkinitcpio"
	echo 'ALL_kver="/boot/vmlinuz-%PKGBASE%"' > "$r/usr/share/mkinitcpio/hook.preset"
	for v in 7.3.9-arch1-1 7.3.10-arch1-1; do
		mkdir -p "$r/usr/lib/modules/$v"
		echo linux > "$r/usr/lib/modules/$v/pkgbase"
		echo "kernel $v" > "$r/usr/lib/modules/$v/vmlinuz"
	done
	kernels "$r"
	[ "$(cat "$r/boot/vmlinuz-linux")" = "kernel 7.3.10-arch1-1" ]
	presets "$r"
	[ "$(cat "$r/etc/mkinitcpio.d/linux.preset")" = 'ALL_kver="/boot/vmlinuz-linux"' ]
}

@test "repair sees an everyday entry that is still refused, not an old rewind point" {
	source "$HERE/scripts/rescue.sh"
	local c="$BATS_TEST_TMPDIR/limine.conf"
	printf '/+Arch Linux\n    //Linux\n        path: boot():/vmlinuz-linux#ab\n    //Snapshots\n     ///1\n     path: boot():/old\n' > "$c"
	run everyday_ok "$c"
	[ "$status" -eq 0 ]
	sed -i 's/#ab//' "$c"
	run everyday_ok "$c"
	[ "$status" -ne 0 ]
}
