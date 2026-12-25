#!/usr/bin/env bash
	# Ai - outside.sh: one whole copy of your files on a USB drive that you
	#      unplug and put away, for the day everything else goes wrong
	#
	#      outside.sh write   erases the drive you pick, copies, reads it all
	#                         back, and locks it again
	#      outside.sh drive   makes a drive that renews itself: from then on,
	#                         plug it in, wait for the message, unplug it
	#                         (type: backup drive)
	#
	#      in it: your home, AI, Docker, mods, and games that aren't Steam's;
	#      also today's system, when rebuild stash saved one
	#      not in it: Steam's games, which Steam downloads again (the saves of
	#      Windows games are in it, Steam need not have those), and every VM,
	#      your call, 24 December 2026: those in ~/vms lie apart from your
	#      home, so its snapshots never hold them; nor earlier versions of
	#      your files
	#      the drive that renews itself holds the nightly copies instead, with
	#      earlier versions: your home, AI, Docker, mods, services and win11;
	#      no games, no saves of Windows games, no copy of the old system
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
KEY=/etc/cryptsetup-keys.d/outside.key
AREAS=(home:@home ai:@ai docker:@docker modding:@games/modding games:@games)
	# Ai - in the games area, what Steam fetches again; compatdata, beside it,
	#      holds the saves of Windows games and is copied
STEAM_AGAIN=(--exclude=steamapps/common --exclude=steamapps/shadercache --exclude=steamapps/workshop
	--exclude=steamapps/downloading --exclude=steamapps/temp '--exclude=.Trash-*')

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


	# Ai - what is on a disk, a line for each part, before it is erased; a
	#      locked part shows nothing of what is in it, so that is said
describe() {
	local p size fs label name
	while read -r p; do
		size="$(lsblk -dno SIZE "$p" 2> /dev/null | tr -d ' ')"
		fs="$(lsblk -dno FSTYPE "$p" 2> /dev/null)"
		label="$(lsblk -dno LABEL "$p" 2> /dev/null)"
		name="$(lsblk -dno PARTLABEL "$p" 2> /dev/null)"
		printf '         holds: %s %s %s\n' "$size" "$fs" "${label:-$name}"
		if [[ "$name" == "$NAME" ]]; then
			printf '           an outside copy from before, with any older copies it keeps\n'
		elif [[ "$fs" == crypto_LUKS ]]; then
			printf '           locked, so what is in it does not show here; not sure? stop, and\n'
			printf '           open it in the file manager first\n'
		fi
	done < <(lsblk -nrpo NAME,TYPE "$1" | awk '$2 == "part" { print $1 }')
}

	# Ai - the USB drive to erase, after you typed YES to its name; in DEV
pick_drive() {
	local free=() found=() i=1 pick dev
	mapfile -t found < <(lsblk -dnbpo NAME,TRAN,SIZE,TYPE | outside_candidates "$1")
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
		describe "$dev"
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
	DEV="$dev"
}

	# Ai - in PASS, typed the same twice
ask_passphrase() {
	local a b
	say "A passphrase for this drive. Your spare passphrase is a good one, it is on paper already."
	while true; do
		read -rsp "  Passphrase: " a || die "Nothing erased."
		printf '\n'
		read -rsp "  Once more: " b || die "Nothing erased."
		printf '\n'
		[[ "$a" == "$b" && ${#a} -ge 12 ]] && break
		printf '  Use 12 characters or more, the same twice.\n'
	done
	PASS="$a"
}

	# Ai - one locked part named outside, opened and mounted at $AT
format_drive() {
	local dev=$1 pass=$2 part
	say "Preparing the drive"
		# Ai - sfdisk, because the installed system has it and sgdisk not
	printf 'label: gpt\nname=%s\n' "$NAME" | sudo sfdisk -q --wipe always --wipe-partitions always "$dev"
	sudo udevadm settle
	part="$(part1 "$dev")"
	for _ in $(seq 1 20); do [[ -b "$part" ]] && break; sleep 0.5; done
	printf '%s' "$pass" | sudo cryptsetup luksFormat --type luks2 --batch-mode --key-file - "$part"
	printf '%s' "$pass" | sudo cryptsetup open --key-file - "$part" "$NAME"
	sudo mkfs.btrfs -q -L "$NAME" "/dev/mapper/$NAME"
	sudo mkdir -p "$AT"
	sudo mount -o noatime,compress=zstd:1 "/dev/mapper/$NAME" "$AT"
}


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

	# Ai - the newest copy of a system on the backup drive that is whole: one
	#      that was cut off is still writable, and can't be sent on
newest_system() {
	local d
	while read -r d; do
		grep -q 'ro=true' <<< "$(sudo btrfs property get -ts "$d" ro 2> /dev/null)" || continue
		printf '%s\n' "$d"
		return 0
	done < <(find "$HDD" -maxdepth 1 -name 'old-system-*' 2> /dev/null | sort -r)
}

	# Ai - hours of copying, and the PC may not go to sleep in the middle; the
	#      screen still locks
awake() {
	if systemd-inhibit --what=sleep --who=rebuild --why=test true 2> /dev/null; then
		exec systemd-inhibit --what=sleep --who=rebuild --why="writing the outside copy" bash "$0" "$@"
	fi
	say "This PC may go to sleep while it copies: touch the mouse now and then."
	exec bash "$0" "$@"
}

cmd_write() {
	local a b d need=0 old skip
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

	say "Measuring your files, a few minutes. VMs and Steam's games stay out."
	for a in "${AREAS[@]%%:*}"; do
		sudo test -d "$SNAPS/$a" || continue
		skip=()
		[[ "$a" == games ]] && skip=("${STEAM_AGAIN[@]}")
		b="$(sudo du -sB1 "${skip[@]}" "$SNAPS/$a" | cut -f1)"
		printf '    %-8s %5s GB\n' "$a" "$(( b / 1000000000 ))"
		need=$(( need + b ))
	done
	old="$(newest_system)"
	[[ -z "$old" ]] || need=$(( need + $(sudo du -sB1 "$old" | cut -f1) ))
		# Ai - a little over, for btrfs itself
	need=$(( need + need / 50 + 2000000000 ))
	say "It needs a drive of $(( need / 1000000000 )) GB or more."

	## Drive

	pick_drive "$need"
	ask_passphrase
	format_drive "$DEV" "$PASS"
	unset PASS

	## Copy

	for a in "${AREAS[@]%%:*}"; do
		sudo test -d "$SNAPS/$a" || continue
		say "Copying $a   $(date +%H:%M)"
		if [[ "$a" == games ]]; then
			sudo mkdir "$AT/games"
			sudo tar -C "$SNAPS/games" --xattrs --acls "${STEAM_AGAIN[@]}" -cf - . \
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
	udisksctl power-off -b "$DEV" > /dev/null 2>&1 || true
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



#    Drive that renews itself


	# Ai - the backup drive's copies, cloned by btrbk's archive command, so
	#      only what is new since the last time travels
	#      the key file on the locked system disk opens the drive by itself;
	#      your passphrase opens it anywhere else
cmd_drive() {
	local need part keep=no answer
	[[ -f /etc/btrbk/outside.conf ]] || die "Run this on the installed PC, after rebuild has set up its backups."
	ls "$HDD" > /dev/null 2>&1
	findmnt -n -t btrfs "$HDD" > /dev/null || die "The backup drive inside the PC does not open, so there is nothing to copy from."
	say "Your admin password:"
	sudo -v || die "No admin rights, nothing was done."
	trap cleanup EXIT

	part="$(outside_part)"
	if [[ -n "$part" ]]; then
		say "The drive that is plugged in was made for this before."
		read -rp "  Keep what is on it and renew it from now on? [Y/n] " answer || die "Nothing was done."
		[[ "$answer" == [nN]* ]] || keep=yes
	fi
	if [[ "$keep" == yes ]]; then
		if ! opens_by_key "$part"; then
			read -rsp "  Its passphrase: " PASS || die "Nothing was done."
			printf '\n'
			printf '%s' "$PASS" | sudo cryptsetup open --test-passphrase --key-file - "$part" 2> /dev/null \
				|| die "That does not open it. Nothing was changed."
			remember_drive "$part" "$PASS"
		fi
	else
		need="$(df -B1 --output=used "$HDD" | tail -n1 | tr -d ' ')"
		need=$(( need + need / 50 + 2000000000 ))
		say "It needs a USB drive of $(( need / 1000000000 )) GB or more. Everything on it is erased."
		pick_drive "$need"
		ask_passphrase
		format_drive "$DEV" "$PASS"
		part="$(part1 "$DEV")"
		printf 'Copies of the PC, renewed each time this drive is plugged in there.\nOn any other Linux computer: plug it in and type its passphrase.\nThe newest copy of your files is the last folder named @home in copies.\n' \
			| sudo tee "$AT/README.txt" > /dev/null
		remember_drive "$part" "$PASS"
		sudo umount "$AT"
		sudo cryptsetup close "$NAME"
	fi
	unset PASS
	sudo /usr/local/bin/backup record outside new
	sudo systemctl start --no-block rebuild-outside.service
	say "Copying now. Leave it plugged in; a message says when to unplug it."
	say "On it: your home, AI, Docker, mods, services and win11, with earlier versions. Not on it: games and the saves of Windows games."
	say "From now on: plug it in, wait for the message, unplug it."
	printf '\n'
}

	# Ai - the part named outside on a USB drive, if one is plugged in
outside_part() { lsblk -nrpo NAME,PARTLABEL,TYPE | awk -v n="$NAME" '$2 == n && $3 == "part" { print $1; exit }'; }

opens_by_key() {
	sudo test -s "$KEY" && sudo cryptsetup open --test-passphrase --key-file "$KEY" "$1" 2> /dev/null
}

	# Ai - a random key needs no slow lock, which is there to slow down
	#      guessing, and nobody guesses 64 random bytes
remember_drive() {
	if ! sudo test -s "$KEY"; then
		head -c 64 /dev/urandom | sudo install -D -m 600 -o root -g root /dev/stdin "$KEY"
	fi
	printf '%s' "$2" | sudo cryptsetup luksAddKey --batch-mode --pbkdf pbkdf2 --pbkdf-force-iterations 1000 \
		--key-file - "$1" "$KEY"
}

	# Ai - run as root by rebuild-outside.service, which udev starts when a
	#      part named outside appears; a drive this PC has no key for is not
	#      its business
	#      the night's copy and this one wait for each other, one may not
	#      clear away what the other is reading
cmd_plugged() {
	local part sv
	HOW=failed
	part="$(outside_part)"
	[[ -n "$part" ]] || exit 0
	opens_by_key "$part" || exit 0
	exec 8> /run/lock/rebuild-outside.lock
	flock 8
	while [[ "$(systemctl is-active btrbk.service)" == activating ]]; do sleep 5; done

	/usr/local/bin/backup record outside running
	trap 'plugged_end "$HOW"' EXIT
	[[ -e "/dev/mapper/$NAME" ]] || cryptsetup open --key-file "$KEY" "$part" "$NAME"
	mkdir -p "$AT"
	mountpoint -q "$AT" || mount -o noatime,compress=zstd:1 "/dev/mapper/$NAME" "$AT"
	mkdir -p "$AT/copies"

		# Ai - a drive pulled out half way leaves a copy that never got its
		#      received mark; btrbk will not write over it, so it goes first
	for sv in "$AT"/copies/*; do
		[[ -d "$sv" ]] || continue
		grep -qE '^\s*Received UUID:\s+-\s*$' < <(btrfs subvolume show "$sv" 2> /dev/null) || continue
		btrfs property set -f "$sv" ro false
		btrfs subvolume delete "$sv" > /dev/null
	done

	ls "$HDD" > /dev/null
	systemd-inhibit --what=sleep --why="copying to the unplugged drive" \
		btrbk -q -c /etc/btrbk/outside.conf archive "$HDD" "$AT/copies"
	sync -f "$AT"
	HOW=ok
}

plugged_end() {
	set +e
	trap - EXIT
	cd /
	umount "$AT" 2> /dev/null || umount -l "$AT" 2> /dev/null
	cryptsetup close "$NAME" 2> /dev/null || cryptsetup close --deferred "$NAME" 2> /dev/null
	/usr/local/bin/backup record outside "$1"
	[[ "$1" == ok ]]
	exit
}


if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	case "${1:-}" in
		write)   awake write-now ;;
		write-now) cmd_write ;;
		drive)   cmd_drive ;;
		plugged) cmd_plugged ;;
		*)     sed -n '5,10s/^\t# \(Ai - \)\?/  /p' "$0"; exit 1 ;;
	esac
fi
