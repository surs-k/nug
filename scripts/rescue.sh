#!/usr/bin/env bash

	# Ai - rescue: a machine that no longer starts, helped from the install stick
	#      it opens the system disk with the spare passphrase, makes the start
	#      files and the start menu again, and closes the disk
	#      it erases nothing and does not touch your files, the data disk stays
	#      shut; the stick's menu runs it, choice 5
	#
	#      rescue.sh          repair the start
	#      rescue.sh shell    open the system and leave you inside it

set -uo pipefail

AT="${RESCUE_AT:-/mnt}"
NAME=rescue

say() { printf '  %s\n' "$1"; }
stop() { printf '\n  %s\n' "$1" >&2; exit 1; }

	# Ai - the installer names its parts, so nothing has to be chosen; two
	#      systems in one machine are left alone rather than guessed at
part() {   # reads "path label" lines
	local want=$1 found
	found="$(awk -v w="$want" '$2 == w { print $1 }')"
	[[ -n "$found" && "$found" != *$'\n'* ]] && printf '%s' "$found"
}
parts() { lsblk -rno PATH,PARTLABEL; }

	# Ai - an update cut off halfway can leave the start area without a kernel;
	#      the system keeps its own copy of each, beside the kernel's modules
bases() {   # "kernel-name its-own-copy", one a line, the newest of each name
	local d
	for d in "$1"/usr/lib/modules/*/; do
		[[ -s "$d/pkgbase" && -s "$d/vmlinuz" ]] && printf '%s %s\n' "$(< "$d/pkgbase")" "${d}vmlinuz"
	done | sort -V | awk '{ at[$1] = $0 } END { for (n in at) print at[n] }' | sort
	return 0
}
	# Ai - pacman takes away a kernel's recipe first and puts it back last, and
	#      without it mkinitcpio skips that kernel
presets() {
	local base from
	while read -r base from; do
		[[ -s "$1/etc/mkinitcpio.d/$base.preset" ]] && continue
		if [[ -s "$1/etc/mkinitcpio.d/$base.preset.pacsave" ]]; then
			cp "$1/etc/mkinitcpio.d/$base.preset.pacsave" "$1/etc/mkinitcpio.d/$base.preset"
		else
			sed "s|%PKGBASE%|$base|g" "$1/usr/share/mkinitcpio/hook.preset" > "$1/etc/mkinitcpio.d/$base.preset"
		fi
	done < <(bases "$1")
}
	# Ai - the processor's own update, out of pacman's store when the one on
	#      the start area is not the one that was installed
microcode() {
	local u ver pkg
	for u in intel-ucode amd-ucode; do
		ver="$(cd "$1/var/lib/pacman/local" 2> /dev/null && compgen -G "$u-[0-9]*" | head -n1)"
		[[ -n "$ver" ]] || continue
		pkg="$(compgen -G "$1/var/cache/pacman/pkg/$ver-any.pkg.tar.*" | grep -v '\.sig$' | head -n1)"
		[[ -n "$pkg" ]] || continue
		bsdtar -xOf "$pkg" "boot/$u.img" > "$1/boot/.$u.new" 2> /dev/null \
			&& [[ -s "$1/boot/.$u.new" ]] && mv -f "$1/boot/.$u.new" "$1/boot/$u.img"
		rm -f "$1/boot/.$u.new"
	done
	return 0
}
	# Ai - with the seal on Limine refuses a line without a fingerprint, so the
	#      everyday entries, above the rewind points, must have one each
everyday_ok() {
	awk '/\/\/\+?Snapshots/ { exit } /boot\(\):\// && !/#/ { bad = 1 } END { exit bad }' "$1"
}
kernels() {
	local base from
	while read -r base from; do
		cmp -s "$from" "$1/boot/vmlinuz-$base" || install -m 644 "$from" "$1/boot/vmlinuz-$base"
	done < <(bases "$1")
}
complete() {
	local base from any=1
	while read -r base from; do
		[[ -s "$1/boot/vmlinuz-$base" && -s "$1/boot/initramfs-$base.img" ]] || return 1
		any=0
	done < <(bases "$1")
	return "$any"
}

shut() {
	umount -R "$AT" 2> /dev/null
	cryptsetup close "$NAME" 2> /dev/null
}

rescue() {
	local sys esp disk d f known seal=off
	[[ $EUID == 0 ]] || stop "Run this from the stick."
	sys="$(parts | part cryptsystem)" || stop "No Dream OS disk found, or more than one. Is the right disk plugged in?"
	disk="$(lsblk -rno PKNAME "$sys" | head -n1)"
	esp="$(lsblk -rno PATH,PARTLABEL "/dev/$disk" | part EFI)" || stop "Its start area is missing."
	mountpoint -q "$AT" && stop "$AT is in use. Restart the stick and try again."

	printf '\n  The spare passphrase, from your paper.\n\n'
	cryptsetup open "$sys" "$NAME" || stop "The disk did not open."
	trap shut EXIT
	mount -o compress=zstd:1,subvol=@ "/dev/mapper/$NAME" "$AT" || stop "The system could not be opened."
	mount -o subvol=@snapshots "/dev/mapper/$NAME" "$AT/.snapshots" 2> /dev/null
	mount "$esp" "$AT/boot" || stop "The start area could not be opened."

	if [[ "${1:-}" == shell ]]; then
		say "You are inside your system. Type exit to leave."
		arch-chroot "$AT"
		return 0
	fi

	say "Making the start files again. This takes a minute."
	kernels "$AT"
		# Ai - left behind by an update cut off halfway, and nobody runs pacman
		#      now; with it there, the seal's hook would wait for that update
	rm -f "$AT/var/lib/pacman/db.lck"
		# Ai - a helper that runs after each start file can complain here while
		#      the other one is still missing, so the files themselves decide
	presets "$AT"
	microcode "$AT"
	{
		for d in "$AT"/usr/lib/modules/*/; do
			[[ -s "$d/pkgbase" ]] || continue
			arch-chroot "$AT" depmod "$(basename "$d")"
			[[ ! -x "$AT/usr/bin/dkms" ]] || arch-chroot "$AT" dkms autoinstall -k "$(basename "$d")"
		done
		arch-chroot "$AT" mkinitcpio -P
	} > "$AT/var/log/rebuild-rescue.log" 2>&1 || true
	complete "$AT" || stop "A start file is still missing, see /var/log/rebuild-rescue.log. Your files are untouched."
	say "Writing the start menu again."
		# Ai - a menu made from nothing has no rewind points in it, and after a
		#      bad update those are what you came for
		# Ai - with the seal on the new menu gets signed, and nobody knows who
		#      wrote the one that is there, so it is made from nothing
		#      with the seal off Limine itself is put back too; with it on, the
		#      menu tool signs a fresh one below
	if grep -qs '^BOOT_SEAL=on' "$AT/etc/rebuild-boot.conf"; then
		seal=on
		[[ ! -f "$AT/boot/limine.conf" ]] || mv -f "$AT/boot/limine.conf" "$AT/boot/limine.conf.before-repair"
	else
		for f in limine/limine_x64.efi BOOT/BOOTX64.EFI; do
			mkdir -p "$AT/boot/EFI/${f%/*}"
			if ! { cp -f "$AT/usr/share/limine/BOOTX64.EFI" "$AT/boot/EFI/$f.new" && mv -f "$AT/boot/EFI/$f.new" "$AT/boot/EFI/$f"; }; then
				stop "Limine could not be put back on the start area."
			fi
		done
	fi
		# Ai - the list of files known to be yours, on the encrypted disk, only
		#      keeps what the last menu used, and the first menu written here has
		#      no rewind points; so it is put back before the last run
	known="$AT/var/lib/rebuild/seal/trusted"
	[[ ! -f "$known" ]] || cp "$known" "$known.before-repair"
	{
		arch-chroot "$AT" /usr/local/bin/limine-header-fix --quiet
		arch-chroot "$AT" limine-snapper-sync
	} >> "$AT/var/log/rebuild-rescue.log" 2>&1
	if [[ -f "$known.before-repair" ]]; then
		cat "$known.before-repair" >> "$known"
		rm -f "$known.before-repair"
	fi
		# Ai - 3: the menu is written and starts, but an old rewind point in it
		#      has lost its files; that is no reason to call the repair failed
	arch-chroot "$AT" /usr/local/bin/limine-header-fix --quiet 2>> "$AT/var/log/rebuild-rescue.log"
	case $? in
		0) ;;
		3) say "Some older rewind points in the menu will not start; the newer ones do." ;;
		*) stop "The start menu could not be written, see /var/log/rebuild-rescue.log" ;;
	esac
	[[ "$seal" == off ]] || everyday_ok "$AT/boot/limine.conf" \
		|| stop "The everyday entries are still refused, see /var/log/rebuild-rescue.log. Your files are untouched."
	sync
	shut
	trap - EXIT
	printf '\n  Done. Take the stick out and restart.\n'
	say "If it asks the spare passphrase once more, that is expected."
}


if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then rescue "$@"; fi
