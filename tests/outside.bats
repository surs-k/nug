#!/usr/bin/env bats
	# Ai - which drives outside.sh may offer to erase

setup() {
	source "$BATS_TEST_DIRNAME/../scripts/outside.sh"
	set +u
}

@test "only a USB disk that is big enough is offered" {
	run outside_candidates 1000 <<< "/dev/nvme0n1 nvme 5000 disk
/dev/sda sata 5000 disk
/dev/sdb usb 999 disk
/dev/sdc usb 1000 disk
/dev/sdc1 usb 1000 part"
	[ "$output" = /dev/sdc ]
}

@test "a drive named as one of this repo's disks is never erased" {
	local part
	for part in cryptsystem cryptdata backup; do
		# shellcheck disable=SC2329  # called by the function under test
		lsblk() { printf 'EFI\n%s\n' "$part"; }
		run ours /dev/sdx
		[ "$status" -eq 0 ]
	done
}

@test "a drive whose names can't be read is never erased" {
	# shellcheck disable=SC2329  # called by the function under test
	lsblk() { return 1; }
	run ours /dev/sdx
	[ "$status" -eq 0 ]
}

@test "someone else's drive can be offered, and one from an earlier copy" {
	# shellcheck disable=SC2329  # called by the function under test
	lsblk() { printf 'My Files\noutside\n'; }
	run ours /dev/sdx
	[ "$status" -ne 0 ]
}
