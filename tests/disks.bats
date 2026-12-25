#!/usr/bin/env bats

	# Ai - tests for what the installer may erase, what a laptop's Wi-Fi
	#      needs, which Flatpaks go on which machine, and the backup check; lsblk is a stand-in that prints the
	#      PC's own disk names, so no disk is read or touched
	#
	#      run them:  bats tests

bats_require_minimum_version 1.5.0

setup() {
	HERE="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
	for f in disk_labels stash_age holds_backup has_kept_files wifi_extra_pkgs flat_list; do
		eval "$(sed -n "/^$f() {/,/^}/p" "$HERE/scripts/00-lib.sh")"
	done
	mkdir -p "$BATS_TEST_TMPDIR/bin"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
		# Ai - the PC as lsblk shows it: system disk, data disk, backup drive
	cat > "$BATS_TEST_TMPDIR/bin/lsblk" << 'EOF'
#!/usr/bin/env bash
dev="${!#}"
if [[ "$*" == *TYPE* ]]; then
	printf 'disk\n'
	[[ "$dev" == /dev/vdz ]] || printf 'crypt\npart\n'
	exit
fi
case "$dev" in
	/dev/sdq)     printf '\n\n' ;;
	/dev/nvme0n1) printf '\nEFI\ncryptsystem\n' ;;
	/dev/nvme1n1) printf '\ncryptdata\n' ;;
	/dev/sda)     printf '\nbackup\n' ;;
	/dev/vdz)     printf '\n' ;;
	*)            printf '\nEFI\ncryptsystem\n\ncryptdata\n\nbackup\n' ;;
esac
EOF
	chmod +x "$BATS_TEST_TMPDIR/bin/lsblk"
}


#    Disks


@test "the backup drive is recognised by its part's name" {
	run holds_backup /dev/sda
	[ "$status" -eq 0 ]
}

@test "the data disk and the system disk are not the backup drive" {
	run holds_backup /dev/nvme1n1
	[ "$status" -ne 0 ]
	run holds_backup /dev/nvme0n1
	[ "$status" -ne 0 ]
}

@test "the confirmation names each disk's parts" {
	run disk_labels /dev/nvme0n1
	[ "$output" = "EFI,cryptsystem" ]
	run disk_labels /dev/vdz
	[ -z "$output" ]
		# Ai - a locked drive of yours has a part, only no name on it
	run disk_labels /dev/sdq
	[ "$output" = "parts without a name" ]
}

@test "a kept home says how old its stash is, by the list every stash writes fresh" {
	local h="$BATS_TEST_TMPDIR/kept"
	mkdir -p "$h/.rebuild"
	run stash_age "$h"
	[ "$output" = none ]
	mkdir "$h/.rebuild/stash"
	touch -d '-50 hours' "$h/.rebuild/stash/packages.txt"
		# Ai - a stage that puts a part back changes the folder, not the list
	touch "$h/.rebuild/stash/.back-libvirt"
	run stash_age "$h"
	[ "$output" = 50 ]
}

@test "files from an earlier install make keep the default" {
	run has_kept_files
	[ "$status" -eq 0 ]
}


#    Wi-Fi


@test "a Broadcom card on wl gets wl, built for both kernels" {
	run wifi_extra_pkgs wl
	[ "${lines[*]}" = "broadcom-wl-dkms linux-headers linux-lts-headers" ]
}

@test "other Wi-Fi drivers need nothing extra" {
	run wifi_extra_pkgs iwlwifi mwifiex_pcie ath11k_pci
	[ -z "$output" ]
}


#    Flatpak list


@test "the real list keeps Prism to the PC, Moonlight to the laptop, and Krita on both" {
	run flat_list "$HERE/configs/flatpaks.conf"
	[ "$status" -eq 0 ]
	grep -qx 'org.kde.krita|Krita|' <<< "$output"
	grep -qx 'org.prismlauncher.PrismLauncher|Prism Launcher|pc' <<< "$output"
	grep -qx 'com.moonlight_stream.Moonlight|Moonlight|laptop' <<< "$output"
	grep -qx 'io.freetubeapp.FreeTube|FreeTube|' <<< "$output"
	run ! grep -q -i obsidian <<< "$output"
}

@test "comments, blank lines and spaces are left out, and a last line without a newline still counts" {
	printf '# a comment | x | y\n\n  a.b.C  |  Two words  | why | laptop \nd.e.F|F|why' > "$BATS_TEST_TMPDIR/list.conf"
	run flat_list "$BATS_TEST_TMPDIR/list.conf"
	[ "$status" -eq 0 ]
	[ "$output" = "$(printf 'a.b.C|Two words|laptop\nd.e.F|F|')" ]
}


#    Backup check


	# Ai - a home with files and a copy of it named as btrbk names them; the
	#      copy's time is tomorrow, so every file counts as older than it
make_copy() {
	mkdir -p "$BATS_TEST_TMPDIR/home/cam" "$BATS_TEST_TMPDIR/backup"
	for i in 1 2 3 4 5 6; do printf 'file %s\n' "$i" > "$BATS_TEST_TMPDIR/home/cam/f$i"; done
	COPY="$BATS_TEST_TMPDIR/backup/@home.$(date -d tomorrow +%Y%m%dT%H%M)"
	cp -a "$BATS_TEST_TMPDIR/home" "$COPY"
	export BACKUP_DIR="$BATS_TEST_TMPDIR/backup" LIVE_HOME="$BATS_TEST_TMPDIR/home" CHECK_FILES=6
}

@test "a whole copy reads back the same" {
	make_copy
	run bash "$HERE/scripts/backup-check.sh"
	[ "$status" -eq 0 ]
	[[ "$output" == *"6 of 6 files read back the same"* ]]
}

@test "a changed copy is caught, and no file name is printed" {
	make_copy
	printf 'damaged\n' > "$COPY/cam/f3"
	rm "$COPY/cam/f5"
	run bash "$HERE/scripts/backup-check.sh"
	[ "$status" -ne 0 ]
	[[ "$output" == *"1 differ, 1 missing"* ]]
	[[ "$output" != *f3* && "$output" != *f5* ]]
}

@test "a file renamed since is not called lost, the same moment is compared" {
	make_copy
	mkdir "$BATS_TEST_TMPDIR/snaps"
	cp -a "$COPY" "$BATS_TEST_TMPDIR/snaps/"
	mv "$BATS_TEST_TMPDIR/home/cam/f1" "$BATS_TEST_TMPDIR/home/cam/new"
	SNAP_DIR="$BATS_TEST_TMPDIR/snaps" run bash "$HERE/scripts/backup-check.sh"
	[ "$status" -eq 0 ]
	rm "$COPY/cam/f2"
	SNAP_DIR="$BATS_TEST_TMPDIR/snaps" run bash "$HERE/scripts/backup-check.sh"
	[ "$status" -ne 0 ]
}

@test "no copy on the drive is a look" {
	mkdir -p "$BATS_TEST_TMPDIR/empty"
	BACKUP_DIR="$BATS_TEST_TMPDIR/empty" LIVE_HOME="$BATS_TEST_TMPDIR" run bash "$HERE/scripts/backup-check.sh"
	[ "$status" -ne 0 ]
	[[ "$output" == *"No home copy"* ]]
}
