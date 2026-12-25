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

@test "no VMs go on the outside drive" {
	[[ " ${AREAS[*]} " == *" home:@home "* ]]
	[[ " ${AREAS[*]} " != *vms* ]]
}

@test "Steam's games stay out, the saves of Windows games come along" {
	local g="$BATS_TEST_TMPDIR/games" d
	for d in common shadercache workshop downloading temp compatdata/1/saves; do
		mkdir -p "$g/SteamLibrary/steamapps/$d"
		head -c 100000 /dev/zero > "$g/SteamLibrary/steamapps/$d/f"
	done
	mkdir -p "$g/Other/common" "$g/.Trash-1000" "$BATS_TEST_TMPDIR/to"
	touch "$g/Other/common/f" "$g/.Trash-1000/f"
	tar -C "$g" "${STEAM_AGAIN[@]}" -cf - . | tar -C "$BATS_TEST_TMPDIR/to" -xf -
	run bash -c 'cd "$1" && find . -type f | sort' _ "$BATS_TEST_TMPDIR/to"
	[ "$output" = "./Other/common/f
./SteamLibrary/steamapps/compatdata/1/saves/f" ]
		# Ai - the size is measured the same way
	[ "$(du -sb --apparent-size "${STEAM_AGAIN[@]}" "$g" | cut -f1)" -lt 200000 ]
}

@test "a locked part says that what is in it can't be seen, an older copy says what it is" {
	# shellcheck disable=SC2329  # called by the function under test
	lsblk() {
		case "$*" in
			"-nrpo NAME,TYPE /dev/sdx") printf '/dev/sdx disk\n/dev/sdx1 part\n/dev/sdx2 part\n/dev/mapper/a crypt\n' ;;
			"-dno SIZE"*)       printf ' 1.8T\n' ;;
			"-dno FSTYPE"*)     printf 'crypto_LUKS\n' ;;
			"-dno PARTLABEL /dev/sdx2") printf 'outside\n' ;;
			*) printf '\n' ;;
		esac
	}
	run describe /dev/sdx
	[ "$status" -eq 0 ]
	[ "$(grep -c 'holds: 1.8T crypto_LUKS' <<< "$output")" -eq 2 ]
	[ "$(grep -c 'locked, so what is in it does not show' <<< "$output")" -eq 1 ]
	[ "$(grep -c 'an outside copy from before' <<< "$output")" -eq 1 ]
}

@test "the newest whole copy of a system is taken, never one that was cut off" {
	mkdir -p "$BATS_TEST_TMPDIR"/hdd/old-system-2026-12-{24,25-2010,26-0900}
	HDD="$BATS_TEST_TMPDIR/hdd"
	# shellcheck disable=SC2329  # called by the function under test
	sudo() { [[ "$*" == *26-0900* ]] && echo ro=false || echo ro=true; }
	run newest_system
	[ "$output" = "$HDD/old-system-2026-12-25-2010" ]
	HDD="$BATS_TEST_TMPDIR/none" run newest_system
	[ "$status" -eq 0 ]
	[ -z "$output" ]
}
