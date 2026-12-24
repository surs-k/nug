#!/usr/bin/env bash
	# Ai - outside.sh: one whole copy of your files on a USB drive that you
	#      unplug and put away, for the day everything else goes wrong
	#
	#      outside.sh write   erases the drive you pick, copies, reads it all
	#                         back, and locks it again
	#
	#      in it: your home, AI, Docker, VMs, mods, and games that aren't
	#      Steam's; also today's system, when rebuild stash saved one
	#      not in it: Steam's games, which Steam downloads again
	#      the drive is locked with a passphrase, and opens on any Linux
	#      computer: plug it in and type that passphrase
	#      it reads from read-only snapshots, so nothing here can change the
	#      real files, and a file saved half way through is never half copied
set -euo pipefail

TOP="${OUTSIDE_TOP:-/mnt/data-root}"
HDD=/mnt/backup
SNAPS="$TOP/.outside"
NAME=outside
AT=/run/rebuild-outside
AREAS=(home:@home ai:@ai docker:@docker vms:@vms modding:@games/modding games:@games)

say() { printf '\n  %s\n' "$*"; }
die() { printf '\n  %s\n\n' "$*" >&2; exit 1; }


#    Pick


	# Ai - a USB disk big enough, never one of this repo's own: the laptop's
	#      SSD is on USB too, and the backup drive could be in a USB case
	#      input: lsblk -dnbpo NAME,TRAN,SIZE,TYPE lines, one disk each
outside_candidates() {
	local need=$1 name tran size type
	while read -r name tran size type; do
		[[ "$type" == disk && "$tran" == usb ]] || continue
		(( size >= need )) || continue
		printf '%s\n' "$name"
	done
}

	# Ai - a disk whose names can't be read counts as one of ours
ours() {
	local l
	l="$(lsblk -nro PARTLABEL "$1" 2> /dev/null)" || return 0
	grep -qxE 'cryptsystem|cryptdata|backup' <<< "$l"
}
busy() { [[ -n "$(lsblk -nro MOUNTPOINTS "$1" 2> /dev/null | tr -d '[:space:]')" ]]; }
part1() { if [[ "$1" =~ [0-9]$ ]]; then printf '%sp1' "$1"; else printf '%s1' "$1"; fi; }


#    Write


drop_snapshots() {
	local a
	sudo test -d "$SNAPS" || return 0
	for a in "${AREAS[@]%%:*}"; do
		sudo test -d "$SNAPS/$a" && sudo btrfs subvolume delete "$SNAPS/$a" > /dev/null
	done
	sudo rmdir "$SNAPS"
}

cleanup() {
	local rc=$?
	set +e
	trap - EXIT
	[[ -n "${BEAT:-}" ]] && kill "$BEAT" 2> /dev/null
	mountpoint -q "$AT" && sudo umount "$AT"
	[[ -e "/dev/mapper/$NAME" ]] && sudo cryptsetup close "$NAME"
	drop_snapshots
	exit "$rc"
}

cmd_write() {
	local a b d dev need=0 pick part i=1 old skip
	[[ -d "$TOP/@home" ]] || die "$TOP does not show the data disk. Run this on the PC."
	for a in cryptsetup sfdisk mkfs.btrfs tar; do command -v "$a" > /dev/null || die "Missing: $a"; done
	[[ ! -e "/dev/mapper/$NAME" ]] || die "A drive named $NAME is open already. Eject it in the file manager first."

	say "Your admin password, to read every file:"
	sudo -v || die "No admin rights, nothing was done."
	trap cleanup EXIT
	drop_snapshots
	sudo mkdir -m 700 "$SNAPS"
	for a in "${AREAS[@]}"; do
		[[ -d "$TOP/${a#*:}" ]] || continue
		sudo btrfs subvolume snapshot -r "$TOP/${a#*:}" "$SNAPS/${a%%:*}" > /dev/null
	done
	( while sleep 60; do sudo -n -v 2> /dev/null || exit; done ) &
	BEAT=$!

	## Size

	say "Measuring your files, a few minutes"
	for a in "${AREAS[@]%%:*}"; do
		sudo test -d "$SNAPS/$a" || continue
		skip=()
		[[ "$a" == games ]] && skip=(--exclude=steamapps '--exclude=.Trash-*')
		b="$(sudo du -sB1 "${skip[@]}" "$SNAPS/$a" | cut -f1)"
		printf '    %-8s %5s GB\n' "$a" "$(( b / 1000000000 ))"
		need=$(( need + b ))
	done
	old="$(find "$HDD" -maxdepth 1 -name 'old-system-*' 2> /dev/null | sort | tail -n1 || true)"
	[[ -z "$old" ]] || need=$(( need + $(sudo du -sB1 "$old" | cut -f1) ))
		# Ai - a little over, for btrfs itself
	need=$(( need + need / 50 + 2000000000 ))
	say "It needs a drive of $(( need / 1000000000 )) GB or more."

	## Drive

	mapfile -t found < <(lsblk -dnbpo NAME,TRAN,SIZE,TYPE | outside_candidates "$need")
	local free=()
	for dev in "${found[@]}"; do
		if ours "$dev"; then
			printf '    %s is one of your Dream OS disks, never erased here\n' "$dev"
		elif busy "$dev"; then
			printf '    %s is open in the file manager, eject it there and leave it plugged in\n' "$dev"
		else
			free+=("$dev")
		fi
	done
	(( ${#free[@]} )) || die "No USB drive big enough was found. Nothing was erased."
	for dev in "${free[@]}"; do
		printf '\n    %s  %s  %s  %s\n' "$i" "$dev" "$(lsblk -dno SIZE "$dev" | tr -d ' ')" "$(lsblk -dno MODEL "$dev")"
		lsblk -nro TYPE,SIZE,FSTYPE,LABEL "$dev" | sed -n 's/^part /         holds: /p'
		i=$(( i + 1 ))
	done
	dev="${free[0]}"
	if (( ${#free[@]} > 1 )); then
		read -rp "  Which one, 1-${#free[@]}: " pick
		if ! [[ "$pick" =~ ^[0-9]+$ ]] || (( pick < 1 || pick > ${#free[@]} )); then
			die "Nothing erased."
		fi
		dev="${free[$(( pick - 1 ))]}"
	fi
	printf '\n  %s  %s  %s  WILL BE ERASED\n' "$dev" "$(lsblk -dno SIZE "$dev" | tr -d ' ')" "$(lsblk -dno MODEL "$dev")"
	read -rp "  Type YES to erase it and copy: " pick
	[[ "$pick" == YES ]] || die "Nothing erased."

	say "A passphrase for this drive. Your spare passphrase is a good one, it is on paper already."
	while true; do
		read -rsp "  Passphrase: " a || die "Nothing erased."
		printf '\n'
		read -rsp "  Once more: " b || die "Nothing erased."
		printf '\n'
		[[ "$a" == "$b" && ${#a} -ge 12 ]] && break
		printf '  Use 12 characters or more, the same twice.\n'
	done

	## Lock

	say "Preparing the drive"
		# Ai - sfdisk, because the installed system has it and sgdisk not
	printf 'label: gpt\nname=%s\n' "$NAME" | sudo sfdisk -q --wipe always --wipe-partitions always "$dev"
	sudo udevadm settle
	part="$(part1 "$dev")"
	for _ in $(seq 1 20); do [[ -b "$part" ]] && break; sleep 0.5; done
	printf '%s' "$a" | sudo cryptsetup luksFormat --type luks2 --batch-mode --key-file - "$part"
	printf '%s' "$a" | sudo cryptsetup open --key-file - "$part" "$NAME"
	unset a b
	sudo mkfs.btrfs -q -L "$NAME" "/dev/mapper/$NAME"
	sudo mkdir -p "$AT"
	sudo mount -o noatime,compress=zstd:1 "/dev/mapper/$NAME" "$AT"

	## Copy

	for a in "${AREAS[@]%%:*}"; do
		sudo test -d "$SNAPS/$a" || continue
		say "Copying $a   $(date +%H:%M)"
		if [[ "$a" == games ]]; then
			sudo mkdir "$AT/games"
			sudo tar -C "$SNAPS/games" --xattrs --acls --exclude=steamapps --exclude='.Trash-*' -cf - . \
				| sudo tar -C "$AT/games" --xattrs --acls -xpf -
		else
			send "$SNAPS/$a"
		fi
	done
	if [[ -n "$old" ]]; then
		say "Copying $(basename "$old")   $(date +%H:%M)"
		send "$old"
	fi
	printf 'A copy of the PC, made %s by rebuild/scripts/outside.sh.\nPlug this drive into any Linux computer and type its passphrase. Your files are in home.\n' \
		"$(date +%F)" | sudo tee "$AT/README.txt" > /dev/null

	## Read back

		# Ai - scrub reads every block on the drive and compares it with the
		#      checksum written beside it, so a bad drive shows today
	say "Reading everything back to check it   $(date +%H:%M)"
	sudo sync -f "$AT"
	d="$(sudo btrfs scrub start -B "$AT" 2>&1)" || die "The drive does not read back right. Do not rely on it: try another drive."
	grep -qE 'no errors found' <<< "$d" || die "The drive does not read back right. Do not rely on it: try another drive."
	for a in "${AREAS[@]%%:*}"; do
		sudo test -d "$SNAPS/$a" || continue
		sudo test -d "$AT/$a" || die "$a is missing on the drive."
	done
	printf '    %s used, no errors\n' "$(df -h --output=used "$AT" | tail -n1 | tr -d ' ')"

	sudo umount "$AT"
	sudo cryptsetup close "$NAME"
	udisksctl power-off -b "$dev" > /dev/null 2>&1 || true
	say "Outside copy written and checked. Unplug the drive and put it away."
	printf '\n'
}

	# Ai - a line a minute, so a long copy never looks stuck
send() {
	local beat rc=0
	( while sleep 60; do printf '    %s on the drive\n' "$(df -h --output=used "$AT" | tail -n1 | tr -d ' ')"; done ) &
	beat=$!
	sudo btrfs send -q "$1" | sudo btrfs receive -q "$AT" || rc=$?
	kill "$beat" 2> /dev/null || true
	(( rc == 0 )) || die "The copy stopped. The drive is not complete; your files on the PC are untouched."
}


if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	case "${1:-}" in
		write) cmd_write ;;
		*)     sed -n '2,7s/^\t# \(Ai - \)\?/  /p' "$0"; exit 1 ;;
	esac
fi
