#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"

stage_banner "iso" "partitions, encryption, base system, boot menu" "installer   $(date +%H:%M)"


#    Answers


section "Answers"

	# Ai - every question in the whole install lives in this one block
	#      after the last password nothing else is asked until the end
	#      subjects are split by an arrow line, with one extra blank line
	#      after a long subject, as laid out in the v7.0 review

act_text "Everything you type is in this section.

After the last password the install runs on its own."


## Firmware

if [[ "$(cat /sys/firmware/efi/fw_platform_size 2>/dev/null || true)" != "64" ]]; then
	printf 'Not booted in 64 bit UEFI mode. Aborting.\n' >&2
	exit 1
fi


## Leftovers

	# Ai - if an earlier attempt stopped partway it left mappers open and /mnt
	#      mounted, and the retry would then fail on device busy rather than
	#      simply starting over

mountpoint -q /mnt && umount -R /mnt

for m in cryptsystem cryptdata; do
	if [[ -e "/dev/mapper/$m" ]]; then
		cryptsetup close "$m" 2>/dev/null || true
		note "closed a leftover $m from an earlier attempt"
	fi
done


## Clock

	# Ai - no loadkeys here, you load your layout before starting because you
	#      type the commands in it, and every password after uses that same one

timedatectl set-ntp true


## Network

retry online


## Names

	# Ai - the VM test names itself, a real install asks
if auto; then
	[[ "$HOSTNAME" == CHANGEME ]] && HOSTNAME=dreamvm
	[[ "$USERNAME" == CHANGEME ]] && USERNAME=tester
	save_cfg HOSTNAME "$HOSTNAME"
	save_cfg USERNAME "$USERNAME"
	save_cfg AUTO 1
fi

if [[ "$HOSTNAME" == CHANGEME || "$USERNAME" == CHANGEME ]]; then
	act_next
	act_text "Name this machine and yourself."
	HOSTNAME="$(ask 'Hostname')"
	USERNAME="$(ask 'Username')"
	[[ -n "$HOSTNAME" && -n "$USERNAME" ]] || { printf 'Both required\n' >&2; exit 1; }
	save_cfg HOSTNAME "$HOSTNAME"
	save_cfg USERNAME "$USERNAME"
fi

export USERNAME


## Machine

	# Ai - pc or laptop, see MACHINE in 00-lib; the VM test names it in its
	#      answers, a real install asks, guessing laptop when there is a battery
if ! auto; then
	guess=n
	compgen -G '/sys/class/power_supply/BAT*' > /dev/null && guess=y
	act_next
	act_text "A laptop install puts everything on one disk, the external SSD
on yours, and leaves self hosting out."
	act_line ""
	if yesno "Is this the laptop" "$guess"; then
		MACHINE=laptop
	else
		MACHINE=pc
	fi
fi
save_cfg MACHINE "$MACHINE"


## Disks

	# Ai - the listing goes inside the block, so the thing you need and the
	#      thing you need it for are not separated by a border
	#      the wipe is confirmed right here, while the choice is still on screen
	#      it used to come after the passwords, so a wrong disk meant typing
	#      six passwords first and then starting the script over
	#      anything but YES asks for the disks again

	# Ai - keep leaves the data disk as it is, your home, services, VMs and
	#      games carry over, and only the system disk is rebuilt
	#      rebuild stash, run on the old install, saved what lives on the
	#      system disk into your home, and the stages put it back
	# Ai - Enter keeps the files when an earlier install's are here, so a
	#      tired Enter never erases them; your call, 21 December 2026
KEEP_DEFAULT=n
has_kept_files && KEEP_DEFAULT=y

act_next big
if laptop; then
	act_line "Keep your files from your last install on this SSD?"
	act_line "Yes erases only its system part. No erases the whole SSD."
else
	act_line "Keep the data disk from your last install?"
	act_line "Yes keeps your files and settings. No erases both disks."
fi
[[ "$KEEP_DEFAULT" == y ]] && act_line "Files from an earlier install are here, so Enter keeps them."
act_line ""
	# Ai - the VM test answers with AUTO_KEEP, so it can prove a reinstall
	#      that keeps your files too (vm-test.sh reinstall)
if auto; then
	KEEP_DATA="${AUTO_KEEP:-no}"
elif yesno "Keep the data disk" "$KEEP_DEFAULT"; then
	KEEP_DATA=yes
else
	KEEP_DATA=no
fi

our_ssd() {
	local name2
	cryptsetup isLuks "$(partname "$1" 3)" 2> /dev/null || return 1
	[[ "$(lsblk -dno PARTLABEL "$(partname "$1" 3)" 2> /dev/null)" == cryptdata ]] || return 1
	name2="$(lsblk -dno PARTLABEL "$(partname "$1" 2)" 2> /dev/null || true)"
	[[ -z "$name2" || "$name2" == cryptsystem ]]
}

	# Ai - the laptop's one SSD: its first part is the start area, the
	#      second the system, the third your files, see Split in 00-lib
while laptop; do
	act_next big
	if [[ "$KEEP_DATA" == yes ]]; then
		act_line "Pick the SSD. ONLY ITS SYSTEM PART IS ERASED."
	else
		act_line "Pick the SSD. IT IS COMPLETELY ERASED."
	fi
	act_line ""
	lsblk -o NAME,SIZE,MODEL,TRAN,PARTLABEL,TYPE,MOUNTPOINTS | act_feed
	act_line ""

	SYSTEM_DISK="$(pick_disk 'Disk: ')"
	DATA_DISK="$SYSTEM_DISK"

	if holds_backup "$SYSTEM_DISK"; then
		auto && stop_with "the test picked the backup drive"
		act_line ""
		act_line "$SYSTEM_DISK holds your backups (a part named backup). It is never erased here."
		continue
	fi
	DISK_GIB=$(( $(blockdev --getsize64 "$SYSTEM_DISK") / 1073741824 ))

	if (( DISK_GIB < LAPTOP_MIN_GIB )); then
		auto && stop_with "the test disk is too small for the laptop install"
		act_line ""
		act_line "$SYSTEM_DISK holds $DISK_GIB GiB; the laptop needs $LAPTOP_MIN_GIB GiB or more."
		continue
	fi

		# Ai - a kept SSD has to be one of ours already: the names this
		#      installer gives its parts, and files in part 3; many other
		#      Linux installs have a locked part 3 as well, and theirs would
		#      lose parts 1 and 2
		#      part 2 may be missing, after a reinstall that was cut short
	if [[ "$KEEP_DATA" == yes ]] && ! our_ssd "$SYSTEM_DISK"; then
		auto && stop_with "the test disk holds no earlier laptop install"
		act_line ""
		act_line "$SYSTEM_DISK was not made by this installer's laptop install, it is not your old SSD."
		continue
	fi

	SYS_GIB="$(sys_part_gib "$DISK_GIB")"

	act_next
	act_line "Check this, then type YES."
	act_line ""
	if [[ "$KEEP_DATA" == yes ]]; then
		act_line "SSD  $SYSTEM_DISK  $(lsblk -dno SIZE "$SYSTEM_DISK")  system part WILL BE WIPED, your files kept"
	else
		act_line "SSD  $SYSTEM_DISK  $(lsblk -dno SIZE "$SYSTEM_DISK")  WILL BE WIPED"
		act_line "     system $SYS_GIB GiB, your files the rest"
	fi
	act_line ""

	confirmed "Type YES to go ahead, anything else to pick again" && break

	act_line ""
	act_line "Nothing erased."
done

while ! laptop; do
	act_next big
	if [[ "$KEEP_DATA" == yes ]]; then
		act_line "Pick the two disks. ONLY THE SYSTEM DISK IS ERASED."
	else
		act_line "Pick the two disks. BOTH ARE COMPLETELY ERASED."
	fi
	act_line ""
	lsblk -o NAME,SIZE,MODEL,TRAN,PARTLABEL,TYPE,MOUNTPOINTS | act_feed
	act_line ""

	SYSTEM_DISK="$(pick_disk 'System disk: ')"
	DATA_DISK="$(pick_disk 'Data disk: ')"

	if [[ "$SYSTEM_DISK" == "$DATA_DISK" ]]; then
		act_line ""
		act_line "That is the same disk twice, pick two different ones."
		continue
	fi

	if holds_backup "$SYSTEM_DISK" || holds_backup "$DATA_DISK"; then
		auto && stop_with "the test picked the backup drive"
		act_line ""
		holds_backup "$SYSTEM_DISK" && act_line "$SYSTEM_DISK holds your backups (a part named backup). It is never erased here."
		holds_backup "$DATA_DISK" && act_line "$DATA_DISK holds your backups (a part named backup). It is never erased here."
		continue
	fi

		# Ai - a kept disk has to already be one of ours, or it is the wrong disk:
		#      locked, and its part named cryptdata as this installer names it;
		#      the backup drive is locked too, so locked alone proves nothing
	if [[ "$KEEP_DATA" == yes ]] && { ! cryptsetup isLuks "$(partname "$DATA_DISK" 1)" 2>/dev/null \
		|| [[ "$(lsblk -dno PARTLABEL "$(partname "$DATA_DISK" 1)" 2>/dev/null)" != cryptdata ]]; }; then
		act_line ""
		auto && stop_with "the test's data disk holds no earlier install"
		act_line "$DATA_DISK has no part named cryptdata, it is not your old data disk."
		continue
	fi

		# Ai - each disk's part names beside its size: the PC's data disk and
		#      its backup drive are both 1.8 TB
	SYSLBL="$(disk_labels "$SYSTEM_DISK")"
	DATLBL="$(disk_labels "$DATA_DISK")"

	act_next
	act_line "Check this, then type YES."
	act_line ""
	act_line "system disk  $SYSTEM_DISK  $(lsblk -dno SIZE "$SYSTEM_DISK")  ${SYSLBL:-no parts}  WILL BE WIPED"
	if [[ "$KEEP_DATA" == yes ]]; then
		act_line "data disk    $DATA_DISK  $(lsblk -dno SIZE "$DATA_DISK")  ${DATLBL:-no parts}  kept as it is"
	else
		act_line "data disk    $DATA_DISK  $(lsblk -dno SIZE "$DATA_DISK")  ${DATLBL:-no parts}  WILL BE WIPED"
	fi
	act_line ""

	confirmed "Type YES to go ahead, anything else to pick again" && break

	act_line ""
	act_line "Nothing erased."
done

require_disk "$SYSTEM_DISK"
require_disk "$DATA_DISK"


## Passwords

	# Ai - three secrets, each with one job
	#      spare passphrase  long, on paper, opens the disks if the chip ever
	#                        refuses, a firmware update for example
	#      PIN               short, opens the disk with the chip at start,
	#                        and is your login and lock screen password
	#      admin password    long, asked for every system change, in the
	#                        terminal and in pop up windows, never the PIN
	#      none of them is ever written to a file, only into the disk
	#      header, the chip and the password database
	#      the VM test uses fixed test values from vm-answers.conf

	# Ai - the chip refuses after a few wrong PINs, so a short PIN is safe
	#      there, and a lock screen that only takes the PIN on this PC is the
	#      same trade the chip makes
pin_ok() { (( ${#1} >= 8 )); }

	# Ai - 15 characters, or 4 words, whichever you find easier to remember
admin_ok() {
	local words
	words="$(wc -w <<< "$1")"
	(( ${#1} >= 15 || words >= 4 ))
}

act_next big
if [[ "$KEEP_DATA" == yes ]] && laptop; then
	act_text "Set three secrets, each typed twice.

First the spare passphrase. It must be the one your files' part
of the SSD already has. Keep it on paper."
elif [[ "$KEEP_DATA" == yes ]]; then
	act_text "Set three secrets, each typed twice.

First the spare passphrase. It must be the one your data disk
already has. Keep it on paper."
elif laptop; then
	act_text "Set three secrets, each typed twice.

First the spare passphrase. It opens both locked parts of the SSD
if the chip ever refuses. Six random words is a good one. Keep it
on paper."
else
	act_text "Set three secrets, each typed twice.

First the spare passphrase. It opens both disks if the chip ever
refuses. Six random words is a good one. Keep it on paper."
fi
act_line ""

if laptop; then
	LUKS_PASS="$(secret_twice 'Spare passphrase, both parts')"
else
	LUKS_PASS="$(secret_twice 'Spare passphrase, both disks')"
fi

	# Ai - a kept disk's passphrase is proven here, before anything is erased:
	#      the system part about to go holds the only other key to your files
	#      a slip, or another keyboard layout than last time, only asks again
if [[ "$KEEP_DATA" == yes ]]; then
	if laptop; then
		KEPT_PART="$(partname "$SYSTEM_DISK" 3)"
	else
		KEPT_PART="$(partname "$DATA_DISK" 1)"
	fi
	until printf '%s' "$LUKS_PASS" | cryptsetup open --test-passphrase --key-file - "$KEPT_PART" 2> /dev/null; do
		auto && stop_with "the passphrase does not open the kept files, nothing was erased"
		act_line ""
		act_line "That does not open your files. Nothing is erased yet."
		act_line "Type the old spare passphrase again, or press Ctrl+C to stop."
		act_line ""
		LUKS_PASS="$(secret_twice 'Spare passphrase, the old one')"
	done
	note "the passphrase opens your files"

		# Ai - a mistyped name would give you a new, empty home, and without
		#      a stash the VMs' chips, the services' passwords and the backup
		#      drive's key go with the old system; both showed only after the
		#      erase, so your files are looked at first, read only
	LOOK=/run/kept-look
	mkdir -p "$LOOK"
	if printf '%s' "$LUKS_PASS" | cryptsetup open --readonly --key-file - "$KEPT_PART" keptlook 2> /dev/null \
		&& mount -o ro,rescue=nologreplay,subvol=@home /dev/mapper/keptlook "$LOOK" 2> /dev/null; then
		until [[ -n "$USERNAME" && -d "$LOOK/$USERNAME" ]]; do
			act_next
			act_line "Your kept files have no home folder named ${USERNAME:-(empty)}."
			act_line "There is:  $(find "$LOOK" -mindepth 1 -maxdepth 1 -type d -printf '%f ')"
			act_line ""
			confirmed "Type YES for a new, empty home, anything else to type the name again" && break
			USERNAME="$(ask 'Username')"
			save_cfg USERNAME "$USERNAME"
		done
		STASH_AGE="$(stash_age "$LOOK/$USERNAME")"
		umount "$LOOK"
	else
		STASH_AGE=unseen
	fi
	if [[ -e /dev/mapper/keptlook ]]; then
		cryptsetup close keptlook || stop_with "your files could not be closed again; restart the stick, nothing was erased"
	fi
	[[ -n "$USERNAME" ]] || stop_with "no user name, nothing was erased"

	case "$STASH_AGE" in
		unseen) WHY="Your files could not be looked at, so whether a stash is there is not known." ;;
		none)   WHY="There is no stash in your kept home." ;;
		*)      WHY="Your stash is $STASH_AGE hours old."
			(( STASH_AGE > 24 )) || WHY="" ;;
	esac
	if [[ -n "$WHY" ]]; then
		act_next
		act_line "$WHY"
		act_line "What only the old system disk holds is gone after this: the VMs' settings,"
		act_line "service passwords, the backup drive's key. To save it, stop here, start the"
		act_line "old system and type:  rebuild stash"
		act_line ""
		confirmed "Type YES to go on as it is, anything else to stop" \
			|| stop_with "stopped before the stash was renewed, nothing was erased"
	else
		note "your stash is there, $STASH_AGE hours old"
	fi
fi

act_next
act_text "Your PIN, 8 characters or more.

It opens the disk at start and is your login and lock screen password."
act_line ""

if auto; then
	PIN="$AUTO_PIN"
else
	while true; do
		PIN="$(secret_twice 'PIN')"
		pin_ok "$PIN" && [[ "$PIN" != "$LUKS_PASS" ]] && break
		act_line "Use 8 characters or more, and not the spare passphrase."
	done
fi

act_next
act_text "Your admin password, 15 characters or 4 words or more.

Asked for every change to the system. Not the same as the PIN."
act_line ""

if auto; then
	ADMIN_PASS="$AUTO_ADMIN"
else
	while true; do
		ADMIN_PASS="$(secret_twice 'Admin password')"
		admin_ok "$ADMIN_PASS" && [[ "$ADMIN_PASS" != "$PIN" ]] && break
		act_line "Use 15 characters or 4 words or more, and not the PIN."
	done
fi

act_close

note "Hands off from here."



#    Partitions


section "Partitions"


## Laptop

	# Ai - one SSD, three parts; a kept SSD loses only parts 1 and 2, which
	#      are made again in the space before part 3, sector for sector
	#      empty for a part that is not there
part_sector() { sgdisk -i "$2" "$1" 2> /dev/null | sed -n "s/^$3 sector: \([0-9]*\).*/\1/p" || true; }

	# Ai - one sgdisk call, so it is all saved or nothing is: cut short half
	#      way, or when it does not fit, the old table stays as it was
	#      the starts are fixed, sgdisk's own choice is the largest free space,
	#      which can lie after your files
if laptop && [[ "$KEEP_DATA" == yes ]]; then
	DATA_START="$(part_sector "$SYSTEM_DISK" 3 First)"
	[[ "$DATA_START" =~ ^[0-9]+$ ]] || stop_with "could not read where your files start on the SSD"
	SECT="$(blockdev --getss "$SYSTEM_DISK")"
	ESP_FIRST=$(( 1048576 / SECT ))
	SYS_FIRST=$(( ESP_FIRST + 4294967296 / SECT ))
	ROOM_GIB=$(( (DATA_START - SYS_FIRST) * SECT / 1073741824 ))
	(( ROOM_GIB >= 32 )) || stop_with "only $ROOM_GIB GiB before your files on the SSD, too little for the system; nothing was erased"
	OLD=()
	for n in 1 2; do
		[[ -z "$(part_sector "$SYSTEM_DISK" "$n" First)" ]] || OLD+=(-d "$n")
	done
	run "remake the system parts" sgdisk "${OLD[@]}" \
		-n1:"$ESP_FIRST":$(( SYS_FIRST - 1 )) -t1:EF00 -c1:"EFI" \
		-n2:"$SYS_FIRST":$(( DATA_START - 1 )) -t2:8300 -c2:"cryptsystem" "$SYSTEM_DISK"
elif laptop; then
	run "wipe ssd"          sgdisk --zap-all "$SYSTEM_DISK"
	run "efi partition"     sgdisk -n1:0:+4G -t1:EF00 -c1:"EFI"         "$SYSTEM_DISK"
	run "root partition"    sgdisk -n2:0:+"${SYS_GIB}"G -t2:8300 -c2:"cryptsystem" "$SYSTEM_DISK"
	run "data partition"    sgdisk -n3:0:0   -t3:8300 -c3:"cryptdata"   "$SYSTEM_DISK"
fi


## System

if ! laptop; then
	run "wipe system disk"  sgdisk --zap-all "$SYSTEM_DISK"
	run "efi partition"     sgdisk -n1:0:+4G -t1:EF00 -c1:"EFI"         "$SYSTEM_DISK"
	run "root partition"    sgdisk -n2:0:0   -t2:8300 -c2:"cryptsystem" "$SYSTEM_DISK"
fi


## Data

if ! laptop && [[ "$KEEP_DATA" == no ]]; then
	run "wipe data disk"    sgdisk --zap-all "$DATA_DISK"
	run "data partition"    sgdisk -n1:0:0   -t1:8300 -c1:"cryptdata"   "$DATA_DISK"
fi

run "reread tables"     partprobe "$SYSTEM_DISK" "$DATA_DISK"


## Names

SYS_ESP="$(partname "$SYSTEM_DISK" 1)"
SYS_ROOT="$(partname "$SYSTEM_DISK" 2)"
if laptop; then
	DATA_PART="$(partname "$SYSTEM_DISK" 3)"
else
	DATA_PART="$(partname "$DATA_DISK" 1)"
fi

udevadm settle

wait_for 10 test -b "$SYS_ESP"
wait_for 10 test -b "$SYS_ROOT"
wait_for 10 test -b "$DATA_PART"



#    Encrypt


section "Encrypt"

	# Ai - one passphrase unlocks both disks
	#      it goes to a file on /run, which is a tmpfs and never touches a disk
	#      not on stdin, because a backgrounded job cannot reliably inherit a pipe
	#      not as an argument, because arguments are visible in the process table

KEYTMP=/run/rebuild.key

( umask 077; printf '%s' "$LUKS_PASS" > "$KEYTMP" )

KEYSUM="$(sha256sum "$KEYTMP" | cut -d' ' -f1)"


## Cost

	# Ai - the argon2 memory cost is pinned rather than benchmarked
	#      left to benchmark, luksFormat sizes the cost against whatever RAM is
	#      free at that instant, and every later unlock has to allocate that same
	#      amount again
	#      the second disk is formatted after the first one is already open, so it
	#      can be handed a cost the machine can no longer satisfy, and a keyslot
	#      that cannot be derived reads as a wrong passphrase
	#      256 MiB is strong for a disk passphrase and fits any machine you will
	#      run this on, including a small test VM

LUKSFMT=(
	--type luks2
	--batch-mode
	--pbkdf argon2id
	--pbkdf-memory 262144
	--iter-time 2000
)


## Trim

	# Ai - trim tells the SSD which blocks are free, so it stays fast and wears
	#      less, but it only gets through if the disk's encryption lets it
	#      --persistent keeps that choice in the disk's own LUKS2 header, so
	#      every later open, at start too, lets it through with no crypttab or
	#      boot line, cryptsetup(8) says as much; btrfs then trims freed space
	#      by itself, btrfs(5)
	#      what it shows someone holding the disk: how full it is, never what
	#      is on it, cryptsetup-open(8); your call, 7 December 2026
TRIM=(--allow-discards --persistent)


## Guard

	# Ai - confirm the key file is byte for byte what we wrote, before each use
keyguard() {
	local now
	now="$(sha256sum "$KEYTMP" | cut -d' ' -f1)"
	[[ "$now" == "$KEYSUM" ]] \
		|| { printf 'The key file changed underneath us, stopping\n' >&2; exit 1; }
}


## Disks

encrypt_disk() {
	local part=$1 name=$2

	keyguard

	run "format $name"  cryptsetup luksFormat "${LUKSFMT[@]}" --key-file "$KEYTMP" "$part"

		# Ai - prove the passphrase actually opens it before going further, so a
		#      mismatch surfaces at the step that caused it rather than later
	run "verify $name"  cryptsetup open --test-passphrase --key-file "$KEYTMP" "$part"

	run "open $name"    cryptsetup open --batch-mode "${TRIM[@]}" --key-file "$KEYTMP" "$part" "$name"
}

encrypt_disk "$SYS_ROOT"  cryptsystem

if [[ "$KEEP_DATA" == yes ]]; then
		# Ai - the passphrase was proven under Passwords, before the erase
		#      only a LUKS2 header can keep the trim choice, an older LUKS1
		#      disk opens without it rather than stopping the install
	keyguard
	keep_trim=()
	cryptsetup isLuks --type luks2 "$DATA_PART" 2> /dev/null && keep_trim=("${TRIM[@]}")
	run "open kept data disk" cryptsetup open --batch-mode "${keep_trim[@]}" --key-file "$KEYTMP" "$DATA_PART" cryptdata \
		|| stop_with "your files' part did not open, though the passphrase was right a moment ago"
else
	encrypt_disk "$DATA_PART" cryptdata
fi



#    Filesystems


section "Filesystems"


## Format

run "format esp"         mkfs.fat -F32 "$SYS_ESP"
run "format system"      mkfs.btrfs -f -L system /dev/mapper/cryptsystem
[[ "$KEEP_DATA" == no ]] && run "format data" mkfs.btrfs -f -L data /dev/mapper/cryptdata


## System subvols

	# Ai - @snapshots is a sibling of @, never nested inside it
	#      nested snapshots are destroyed by their own rollback
run "mount system top"   mount /dev/mapper/cryptsystem /mnt
run "create @"           btrfs subvolume create /mnt/@
run "create @snapshots"  btrfs subvolume create /mnt/@snapshots
run "unmount system top" umount /mnt


## Data subvols

	# Ai - on a kept disk the subvolumes are already there, only a missing one
	#      is made, so nothing that exists is touched
	#      modding is its own subvolume inside @games, so btrbk backs up the
	#      mods while the games themselves are left to Steam
run "mount data top"     mount /dev/mapper/cryptdata /mnt
	#      the laptop plays no games, runs no VMs and hosts nothing (your calls,
	#      20 and 21 December 2026), so there your home is the only area
AREAS=(@home @games @vms @docker @ai)
laptop && AREAS=(@home)
for sv in "${AREAS[@]}"; do
	if [[ -d "/mnt/$sv" ]]; then
		note "$sv kept"
	else
		run "create $sv" btrfs subvolume create "/mnt/$sv"
	fi
done
laptop || [[ -d /mnt/@games/modding ]] || run "create modding" btrfs subvolume create /mnt/@games/modding
run "unmount data top"   umount /mnt


## Mount

OPTS="compress=zstd:1,noatime"

mount -o "$OPTS,subvol=@" /dev/mapper/cryptsystem /mnt

mount --mkdir -o "$OPTS,subvol=@snapshots" /dev/mapper/cryptsystem /mnt/.snapshots

mount --mkdir "$SYS_ESP" /mnt/boot

mount --mkdir -o "$OPTS,subvol=@home"  /dev/mapper/cryptdata /mnt/home

if ! laptop; then
	mount --mkdir -o "$OPTS,subvol=@games" /dev/mapper/cryptdata /mnt/games

		# Ai - vm images get no copy on write and no compression
	mkdir -p /mnt/var/lib/libvirt/images
	mount -o noatime,subvol=@vms /dev/mapper/cryptdata /mnt/var/lib/libvirt/images
	chattr +C /mnt/var/lib/libvirt/images

	mkdir -p /mnt/var/lib/docker
	mount -o "$OPTS,subvol=@docker" /dev/mapper/cryptdata /mnt/var/lib/docker

	mkdir -p /mnt/home/ai
	mount -o "$OPTS,subvol=@ai" /dev/mapper/cryptdata /mnt/home/ai
fi

	# Ai - the whole data disk gets an fstab entry in 50-bkp-net so btrbk can
	#      snapshot @home, it is deliberately not mounted here because genfstab
	#      would record it without nofail and a missing data disk would then
	#      stop the machine booting at all

findmnt -R /mnt >&3



#    Install


section "Install"


## Mirrors

run "rank mirrors" reflector --latest 10 --protocol https --age 12 \
	--sort rate --save /etc/pacman.d/mirrorlist


## Pacman

sed -i 's/^#Color$/Color/'                       /etc/pacman.conf
sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 5/' /etc/pacman.conf


## Keyring

	# Ai - an ISO older than a package signature reads as a bad signature
	#      refreshing the live keyring first removes that whole class of failure
run "refresh package db"  pacman -Sy --noconfirm

soft "update keyring"     pacman -S --noconfirm --needed archlinux-keyring


## Base

	# Ai - a corrupt download is cached, so a plain retry reuses the same bad
	#      file forever and fails identically every time
	#      the cache is purged and the mirrors re-ranked between attempts, so a
	#      single bad mirror cannot end the run

pacstrap_retry() {
	local attempt=1

	until pacstrap -K /mnt "$@"; do

		if (( attempt >= 3 )); then
			printf '\n  pacstrap failed %s times for: %s\n' "$attempt" "$*" >&2
			printf '  the mirror may be broken, try again later\n\n' >&2
			return 1
		fi

			# Ai - announced, not listed, a retry that works leaves nothing to fix
		info "download was corrupt, purging the cache and switching mirrors"

		rm -f /mnt/var/cache/pacman/pkg/*.pkg.tar.zst 2>/dev/null || true
		rm -f /var/cache/pacman/pkg/*.pkg.tar.zst     2>/dev/null || true

		reflector --latest 20 --protocol https --sort rate \
			--save /etc/pacman.d/mirrorlist 2>/dev/null || true

		attempt=$(( attempt + 1 ))
		sleep 3
	done
}

	# Ai - linux-lts is the spare kernel, its own entry in the start menu
	#      an update that breaks the standard kernel rarely breaks both
	# Ai - the processor's own fixes, loaded before the kernel; the maker's
	#      package, read from the processor; the laptop's SSD gets both, as
	#      the Arch Wiki advises for an install on a removable disk
UCODE=()
grep -q GenuineIntel /proc/cpuinfo && UCODE+=(intel-ucode)
grep -q AuthenticAMD /proc/cpuinfo && UCODE+=(amd-ucode)
if laptop || (( ${#UCODE[@]} == 0 )); then
	UCODE=(intel-ucode amd-ucode)
fi

pacstrap_retry base linux linux-lts linux-firmware "${UCODE[@]}"

	# Ai - the laptop is any laptop: many Intel ones since about 2019 need
	#      Sound Open Firmware for any sound, Marvell's Wi-Fi firmware is not
	#      in Arch's linux-firmware set, and a Broadcom card the live system
	#      runs on wl gets wl, built for both kernels
if laptop; then
	pacstrap_retry sof-firmware linux-firmware-marvell
	mapfile -t WIFI_MODS < <(live_wifi_modules)
	mapfile -t WIFI_PKGS < <(wifi_extra_pkgs "${WIFI_MODS[@]}")
	if (( ${#WIFI_PKGS[@]} )); then
		pacstrap_retry "${WIFI_PKGS[@]}"
		note "Wi-Fi: added ${WIFI_PKGS[*]}"
	fi
fi

pacstrap_retry btrfs-progs cryptsetup networkmanager sudo polkit base-devel git

pacstrap_retry zram-generator snapper snap-pac tpm2-tools

pacstrap_retry limine efibootmgr dosfstools mtools

pacstrap_retry nano vim bash-completion openssh gobject-introspection reflector


## Fstab

genfstab -U /mnt > /mnt/etc/fstab

	# Ai - / is mounted by name only, see Fstab in 00-lib for why
	#      without this a snapshot restore would boot the old broken system
fstab_root_by_name /mnt/etc/fstab



#    System


section "System"


## Console

arch-chroot /mnt sh -c "printf 'KEYMAP=%s\n' '$KEYMAP' > /etc/vconsole.conf"

arch-chroot /mnt sh -c "printf 'LANG=%s\n' '$LOCALE' > /etc/locale.conf"

arch-chroot /mnt sed -i "s/^#\($LOCALE\)/\1/" /etc/locale.gen

run "generate locale" arch-chroot /mnt locale-gen


## Time

arch-chroot /mnt ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime

run "sync clock" arch-chroot /mnt hwclock --systohc


## Host

	# Ai - written directly, never through hostnamectl
	#      arch-chroot bind mounts /run, so hostnamectl in the chroot reaches the
	#      live ISO's systemd over dbus, renames the ISO instead of the install,
	#      and exits 0, so the fallback that writes this file never ran
printf '%s\n' "$HOSTNAME" > /mnt/etc/hostname

cat > /mnt/etc/hosts << EOF
127.0.0.1   localhost
::1         localhost
127.0.1.1   $HOSTNAME.localdomain $HOSTNAME
EOF


## Hooks

	# Ai - autodetect keeps only the drivers this machine uses at that moment
	#      the laptop's SSD is on USB, and another port, hub or dock may need
	#      another driver to reach it, so on the laptop the disk and keyboard
	#      drivers go in whole, before autodetect, as the Arch Wiki advises
	#      for an install on a removable disk
HOOKS="base systemd autodetect microcode modconf kms keyboard sd-vconsole block sd-encrypt filesystems fsck"
laptop && HOOKS="base systemd keyboard block autodetect microcode modconf kms sd-vconsole sd-encrypt filesystems fsck"

arch-chroot /mnt sed -i "s/^HOOKS=.*/HOOKS=($HOOKS)/" /etc/mkinitcpio.conf

run "build initramfs" arch-chroot /mnt mkinitcpio -P


## Network

run "enable networkmanager" arch-chroot /mnt systemctl enable NetworkManager



#    Users


section "Users"


## Root

	# Ai - root's password is the admin password, because sudo and the pop
	#      up windows both ask for root's password, see Sudo and Polkit below
printf 'root:%s\n' "$ADMIN_PASS" | arch-chroot /mnt chpasswd


## User

if ! arch-chroot /mnt id -u "$USERNAME" &>/dev/null; then
	arch-chroot /mnt useradd -m -G wheel "$USERNAME"
fi

	# Ai - the PIN is the login and lock screen password
printf '%s:%s\n' "$USERNAME" "$PIN" | arch-chroot /mnt chpasswd

unset ADMIN_PASS


## Sudo

	# Ai - lecture never, the first sudo of the run otherwise prints a paragraph
	#      of advice in the middle of the question block
	#      rootpw makes sudo ask the admin password, never the PIN, so knowing
	#      the PIN is not enough to change the system
	#      timestamp_timeout 5 remembers it five minutes, per terminal
	#      proven with visudo before it counts, a broken file here disables sudo
printf '%%wheel ALL=(ALL:ALL) ALL\nDefaults lecture = never\nDefaults rootpw\nDefaults timestamp_timeout = 5\n' > /mnt/etc/sudoers.d/10-wheel
chmod 440 /mnt/etc/sudoers.d/10-wheel

run "check sudo rules" arch-chroot /mnt visudo -c -f /etc/sudoers.d/10-wheel


## Polkit

	# Ai - the pop up windows that ask for admin rights ask for root too, so
	#      they also want the admin password
	#      49 is read before Arch's own 50-default, which would ask the PIN
cat > /mnt/etc/polkit-1/rules.d/49-admin-is-root.rules << 'POLKITEOF'
// Admin rights ask for root's password, the admin password, never the PIN.
polkit.addAdminRule(function(action, subject) {
	return ["unix-user:root"];
});
POLKITEOF
chmod 644 /mnt/etc/polkit-1/rules.d/49-admin-is-root.rules


## Handsoff

	# Ai - VM test only
	#      the stages after the reboot need sudo with nobody there to type, and
	#      something has to start them, so the test VM gets a no password rule
	#      and a service that carries the run on at every boot until it is done
	#      the rule waits in /etc/rebuild-vm-test.sudoers and is in force only
	#      while that service runs, so after the boot step sudo asks for the
	#      password, the same as on the real PC
	#      both are refused outside a VM, and the verify report calls them out
if auto; then
	printf '%s ALL=(ALL:ALL) NOPASSWD: ALL\n' "$USERNAME" > /mnt/etc/rebuild-vm-test.sudoers
	chmod 440 /mnt/etc/rebuild-vm-test.sudoers

	run "check test sudo rule" arch-chroot /mnt visudo -c -f /etc/rebuild-vm-test.sudoers

	cat > /mnt/etc/systemd/system/rebuild-vm-test.service << UNITEOF
[Unit]
Description=Rebuild VM test, carries the install on after each boot
After=network-online.target systemd-user-sessions.service
Wants=network-online.target
ConditionVirtualization=vm

[Service]
Type=oneshot
User=$USERNAME
WorkingDirectory=/home/$USERNAME
Environment=HOME=/home/$USERNAME
Environment=TERM=dumb
ExecStartPre=+/usr/bin/install -m 440 -o root -g root /etc/rebuild-vm-test.sudoers /etc/sudoers.d/99-vm-test
ExecStart=/usr/bin/bash /home/$USERNAME/rebuild/scripts/vm-guest.sh
ExecStopPost=+/usr/bin/rm -f /etc/sudoers.d/99-vm-test
StandardInput=null
StandardOutput=tty
StandardError=tty
TTYPath=/dev/ttyS0
TimeoutStartSec=infinity

[Install]
WantedBy=multi-user.target
UNITEOF

	run "enable test runner" arch-chroot /mnt systemctl enable rebuild-vm-test.service

		# Ai - the serial line is the test runner's, a login prompt there would
		#      hang it up mid report, the screen keeps its own login
	run "keep serial for the test" arch-chroot /mnt systemctl mask serial-getty@ttyS0.service

		# Ai - the guest agent lets the host run a command in the VM and read
		#      what it said, over a private port, with no network and no login
		#      dream-vm.sh inside uses it; the test still runs without it
	soft "add guest agent" pacstrap_retry qemu-guest-agent

		# Ai - the VM's sound stuttered: PipeWire wakes on a timer to refill the
		#      sound card, and the emulated card drains in bursts, so the timer
		#      came late and the card ran dry, 93 times in 3 minutes in the
		#      everyday VM on 8 December 2026; woken by the card's own
		#      interrupts instead, 5 times, with WirePlumber's usual buffer
		#      a bigger buffer only hid it, and still ran dry at 6144, 128 ms
		#      the rule only matches inside a VM
	install -d /mnt/etc/wireplumber/wireplumber.conf.d
	cat > /mnt/etc/wireplumber/wireplumber.conf.d/vm-sound.conf << 'WPEOF'
# The VM's sound card wakes PipeWire itself, so its sound doesn't stutter
monitor.alsa.rules = [
  {
    matches = [
      { node.name = "~alsa_output.pci.*", cpu.vm.name = "~.*" }
    ]
    actions = { update-props = { api.alsa.disable-tsched = true } }
  }
]
WPEOF
fi



#    Bootloader


section "Bootloader"


## Keyfile

	# Ai - the data disk gets a second key, a random file on the encrypted
	#      system disk, so it unlocks at boot without a second passphrase
	#      added from the ISO rather than inside the chroot, so it uses the
	#      same cryptsetup and the same key file that formatted the disk
install -d -m 700 /mnt/etc/cryptsetup-keys.d

dd if=/dev/urandom of=/mnt/etc/cryptsetup-keys.d/data.key bs=1024 count=4 status=none

chmod 600 /mnt/etc/cryptsetup-keys.d/data.key

keyguard

	# Ai - the key file's slot gets the light lock, see Key slots in 00-lib
run "add data disk key" cryptsetup luksAddKey "${LIGHT_LOCK[@]}" --key-file "$KEYTMP" \
	"$DATA_PART" /mnt/etc/cryptsetup-keys.d/data.key

NEW_SLOT="$(key_slot "$DATA_PART" /mnt/etc/cryptsetup-keys.d/data.key)"

	# Ai - a kept disk still holds the key file of the install being replaced,
	#      which no longer exists anywhere, and every reinstall would add one
	#      more, so only the passphrase slot and the new key file are kept
if [[ "$KEEP_DATA" == yes ]]; then
	PASS_SLOT="$(key_slot "$DATA_PART" "$KEYTMP")"

	if [[ -n "$PASS_SLOT" && -n "$NEW_SLOT" ]]; then
		for slot in $(cryptsetup luksDump "$DATA_PART" | sed -n 's/^  \([0-9]*\): luks2$/\1/p'); do
			[[ "$slot" == "$PASS_SLOT" || "$slot" == "$NEW_SLOT" ]] && continue
			soft "remove old key slot $slot" cryptsetup luksKillSlot --batch-mode --key-file "$KEYTMP" "$DATA_PART" "$slot"
		done
	else
		flag "could not tell the key slots apart, old data disk keys were left in place"
	fi
fi

	# Ai - tried before the passphrase's slow slot, so the start never waits on it
if [[ -n "$NEW_SLOT" ]]; then
	run "data disk key tried first" prefer_slot "$DATA_PART" "$NEW_SLOT"
else
	flag "could not tell which slot the data disk key is in; it opens, only slower"
fi


## Setup

	# Ai - VM test only, the start screen is also sent down the serial line,
	#      so vm-test.sh can see the PIN question and type the test PIN
	#      the screen stays the main console, the question shows on both
VM_CONSOLE=""
auto && VM_CONSOLE=" console=ttyS0,115200 console=tty0"

cat > /mnt/root/_setup.sh << CHROOTEOF
set -euo pipefail

DATA_UUID=\$(blkid -s UUID -o value $DATA_PART)

printf 'cryptdata UUID=%s /etc/cryptsetup-keys.d/data.key luks\n' "\$DATA_UUID" >> /etc/crypttab


	# Ai - limine ships no deploy hook of its own, both copies are ours to keep current

mkdir -p /boot/EFI/limine /boot/EFI/BOOT

cp /usr/share/limine/BOOTX64.EFI /boot/EFI/limine/limine_x64.efi
cp /usr/share/limine/BOOTX64.EFI /boot/EFI/BOOT/BOOTX64.EFI

mkdir -p /etc/pacman.d/hooks

	# Ai - with the boot seal on, a plain copy would not start: Limine then
	#      only reaches the ESP signed, through limine-header-fix
cat > /etc/pacman.d/hooks/99-limine-deploy.hook << 'HOOKEOF'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = limine

[Action]
Description = Deploying Limine to the ESP...
When = PostTransaction
Exec = /bin/sh -c "grep -qs '^BOOT_SEAL=on' /etc/rebuild-boot.conf || { cp /usr/share/limine/BOOTX64.EFI /boot/EFI/limine/limine_x64.efi && cp /usr/share/limine/BOOTX64.EFI /boot/EFI/BOOT/BOOTX64.EFI; }"
HOOKEOF


	# Ai - limine reads the directory holding its own efi binary first
	#      any limine.conf there silently outranks /boot/limine.conf
rm -f /boot/EFI/limine/limine.conf /boot/EFI/BOOT/limine.conf


	# Ai - a reinstall made one more start entry each time; the ones whose
	#      start area is gone are removed, and another disk's stays, such as
	#      the PC's own when the laptop's SSD is installed while plugged in there
efibootmgr | sed -n 's/^Boot\([0-9A-Fa-f]\{4\}\)\*\{0,1\} Arch Linux Limine Boot Loader.*HD(1,GPT,\([0-9A-Fa-f-]*\).*/\1 \2/p' \
	| while read -r b id; do
		[[ -e "/dev/disk/by-partuuid/\${id,,}" ]] || efibootmgr -q -b "\$b" -B || true
	done

	# Ai - some laptops refuse new start entries; then the fallback copy in
	#      EFI/BOOT starts it, and the install goes on
efibootmgr --create --disk $SYSTEM_DISK --part 1 \\
	--label "Arch Linux Limine Boot Loader" \\
	--loader '\\EFI\\limine\\limine_x64.efi' --unicode \\
	|| echo "no start entry made: the firmware refused it; the fallback copy starts this disk"

LUKS_UUID=\$(blkid -s UUID -o value $SYS_ROOT)

systemd-machine-id-setup


	# Ai - /@ with the slash, the snapshot tool only recognises that spelling
	#      subvol=@ and subvol=/@ mount the same thing
printf 'rd.luks.name=%s=cryptsystem root=/dev/mapper/cryptsystem rootflags=subvol=/@ rw%s\n' \\
	"\$LUKS_UUID" "$VM_CONSOLE" > /etc/kernel/cmdline

	# Ai - the boot menu is not written here any more
	#      the Menu block below writes it with the same tool 10-base installs
CHROOTEOF


## Run

arch-chroot /mnt bash /root/_setup.sh

rm -f /mnt/root/_setup.sh


## Chip

	# Ai - the chip is paired here, while the passphrase is already in hand
	#      the chip only gives the key out for the right PIN, and only while
	#      the start area measures the same (PCR 7, the Secure Boot state)
	#      too many wrong PINs and the chip locks for a while, that is what
	#      makes a short PIN safe
	#      if this fails the passphrase still opens the disk at start, a safe
	#      failure, and the verify report says the chip is not paired
	#      the PIN goes in through the environment, never on the command line,
	#      which anyone on the machine can read
if [[ -e /dev/tpmrm0 ]]; then
	keyguard
		# Ai - run inside the new system, the live ISO may lack the chip's
		#      libraries, and arch-chroot shares /run, where the key file is
		#      a failure prints what the tool said, it never echoes the PIN
	export NEWPIN="$PIN"
	if ENROLL_OUT="$(arch-chroot /mnt systemd-cryptenroll \
		--unlock-key-file="$KEYTMP" \
		--tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes \
		"$SYS_ROOT" 2>&1)"; then
		note "chip paired with your PIN"
	else
		flag "the chip did not pair, the spare passphrase still opens the disk"
		while IFS= read -r l; do flag "  cryptenroll: $l"; done <<< "$(head -n 6 <<< "$ENROLL_OUT")"
	fi
	unset NEWPIN ENROLL_OUT
else
	flag "no TPM chip found, the disk will ask for the spare passphrase at every start"
fi

unset PIN

	# Ai - shred overwrites disk blocks, and tmpfs has none
	#      what actually protects the key is that it only ever lived in RAM
rm -f "$KEYTMP"

unset LUKS_PASS


## Menu

	# Ai - one tool writes the boot menu, here and on every later change
	#      it builds the menu from the real kernel files and the cmdline above,
	#      checks the result would start on its own, and only then saves it
	#      nested shape: /+Arch Linux is an open folder, Linux is the first
	#      thing in it, default_entry 2 points at Linux, quiet stays off
	#      the old black screen was default_entry pointing at the folder with
	#      quiet hiding why, the check refuses exactly that
install -Dm755 "$SCRIPTS/limine-header-fix.sh" /mnt/usr/local/bin/limine-header-fix

printf 'BOOT_MODE=nested\nBOOT_TIMEOUT=%s\n' "$LIMINE_TIMEOUT" > /mnt/etc/rebuild-boot.conf

run "write boot menu" bash "$SCRIPTS/limine-header-fix.sh" --root /mnt

bash "$SCRIPTS/limine-header-fix.sh" --root /mnt --check || true



#    Handover


section "Handover"


## Repo

	# Ai - the whole repo travels with the install so the next stages are local
install -d -o 1000 -g 1000 "/mnt/home/$USERNAME/rebuild"

	# Ai - a kept home has the old copy, replaced whole so no stale file stays
	#      it is moved aside, not deleted: it can hold edits and commits that
	#      never left this machine, and files git leaves out
if [[ "$KEEP_DATA" == yes && -n "$(ls -A "/mnt/home/$USERNAME/rebuild")" ]]; then
	OLD_REPO="rebuild.before-$(date +%F-%H%M)"
	mv "/mnt/home/$USERNAME/rebuild" "/mnt/home/$USERNAME/$OLD_REPO"
	install -d -o 1000 -g 1000 "/mnt/home/$USERNAME/rebuild"
	note "your old copy of the scripts is kept in ~/$OLD_REPO"
fi

cp -R "$REPO/." "/mnt/home/$USERNAME/rebuild/"

chown -R 1000:1000 "/mnt/home/$USERNAME/rebuild"

find "/mnt/home/$USERNAME/rebuild" -name '*.sh' -exec chmod +x {} +

	# Ai - git records the executable bit, so the chmod above shows up as a local
	#      change to every script, and git pull then refuses to overwrite them
	#      telling git to ignore modes makes pulls clean from here on
if [[ -d "/mnt/home/$USERNAME/rebuild/.git" ]]; then
	arch-chroot /mnt sudo -u "$USERNAME" \
		git -C "/home/$USERNAME/rebuild" config core.fileMode false || true
fi


## Config

	# Ai - a kept home already holds every answer from last time, so only the
	#      three asked here are written into it, and the progress markers are
	#      cleared, or every stage would say it was already done
KEPT_CFG="/mnt/home/$USERNAME/.install-config"

	# Ai - this system disk is new and has no VMs yet, so the stash's go back
	#      again, also when an earlier reinstall already took them
if [[ "$KEEP_DATA" == yes ]]; then
	rm -f "/mnt/home/$USERNAME/.rebuild/stash/.back-libvirt"
fi

if [[ "$KEEP_DATA" == yes && -f "$KEPT_CFG" ]]; then
	sed -i '/^HOSTNAME=/d; /^USERNAME=/d; /^MACHINE=/d' "$KEPT_CFG"
	printf 'HOSTNAME=%q\nUSERNAME=%q\nMACHINE=%q\n' "$HOSTNAME" "$USERNAME" "$MACHINE" >> "$KEPT_CFG"
	chown 1000:1000 "$KEPT_CFG"
	rm -rf "/mnt/home/$USERNAME/.install-state"
		# Ai - the old system's problems are not this one's
	OLD_FAILS="/mnt/home/$USERNAME/.rebuild/logs/failures.txt"
	[[ -f "$OLD_FAILS" ]] && mv "$OLD_FAILS" "${OLD_FAILS%.txt}-before-$(date +%F-%H%M).txt"
	note "kept your answers, cleared the progress markers"
else
	install -o 1000 -g 1000 -m 600 "$CONFIG" "$KEPT_CFG"
fi


## Logs

install -d /mnt/var/log/install

cp "$LOG" /mnt/var/log/install/ 2>/dev/null || true



#    Verify


section "Verify"

check "esp mounted"      mountpoint -q /mnt/boot
check "root mounted"     mountpoint -q /mnt
check "snapshots sib"    sh -c 'findmnt -no SOURCE /mnt/.snapshots | grep -q "@snapshots"'
check "menu starts alone" bash "$SCRIPTS/limine-header-fix.sh" --root /mnt --check
check "menu tool copied"  test -x /mnt/usr/local/bin/limine-header-fix
check "menu settings"     test -f /mnt/etc/rebuild-boot.conf
check "kernel present"   test -f /mnt/boot/vmlinuz-linux
check "initramfs present" test -f /mnt/boot/initramfs-linux.img
check "spare kernel"      test -f /mnt/boot/vmlinuz-linux-lts
check "spare initramfs"   test -f /mnt/boot/initramfs-linux-lts.img
check "spare in menu"     grep -q 'vmlinuz-linux-lts' /mnt/boot/limine.conf
for u in "${UCODE[@]}"; do
	check "microcode $u" test -f "/mnt/boot/$u.img"
done
check "machine saved"     grep -q "^MACHINE=$MACHINE\$" "/mnt/home/$USERNAME/.install-config"
laptop && check "disk drivers kept" grep -q '^HOOKS=(base systemd keyboard block autodetect' /mnt/etc/mkinitcpio.conf
check "cmdline has luks"  grep -q 'rd.luks.name=' /mnt/boot/limine.conf
check "cmdline names /@"  grep -q 'rootflags=subvol=/@' /mnt/etc/kernel/cmdline
check "fstab / by name"   fstab_root_named /mnt/etc/fstab
if laptop; then
	warn "efi entry made"     sh -c 'efibootmgr | grep -q Limine'
	check "sound firmware"   sh -c 'ls -d /mnt/var/lib/pacman/local/sof-firmware-* > /dev/null'
else
	check "efi entry made"    sh -c 'efibootmgr | grep -q Limine'
fi
check "no efi conf"      sh -c '! test -f /mnt/boot/EFI/limine/limine.conf'
check "deploy hook"      test -f /mnt/etc/pacman.d/hooks/99-limine-deploy.hook
check "efi binary"       test -f /mnt/boot/EFI/limine/limine_x64.efi
check "fallback binary"  test -f /mnt/boot/EFI/BOOT/BOOTX64.EFI
check "crypttab"         grep -q cryptdata /mnt/etc/crypttab
check "data key light"   key_is_light "$DATA_PART" /mnt/etc/cryptsetup-keys.d/data.key
check "sudo asks admin"  grep -q '^Defaults rootpw' /mnt/etc/sudoers.d/10-wheel
check "popups ask admin" test -f /mnt/etc/polkit-1/rules.d/49-admin-is-root.rules
chip_has_pin() {
	local dump
		# Ai - the header's own data, the printed dump does not always spell
		#      out the PIN setting
	dump="$(cryptsetup luksDump --dump-json-metadata "$SYS_ROOT" 2>&1)"
	grep -qE '"tpm2-pin": *true' <<< "$dump"
}
[[ -e /dev/tpmrm0 ]] && check "chip wants the PIN" chip_has_pin

	# Ai - the disk's own header keeps the choice to let trim through
trim_kept() {
	local dump
	dump="$(cryptsetup luksDump --dump-json-metadata "$1" 2>&1)"
	grep -q '"allow-discards"' <<< "$dump"
}
check "system trim kept"  trim_kept "$SYS_ROOT"
warn  "data trim kept"    trim_kept "$DATA_PART"
check "repo copied"      test -f "/mnt/home/$USERNAME/rebuild/scripts/run.sh"

verify_done

stage_done iso



#    End


section "End"

umount -R /mnt

lsblk

printf '\n'
printf '  Remove the USB and reboot.\n'
printf '\n'
printf '  Then log in and run:\n'
printf '\n'
if laptop; then
	printf '    nmtui            to join Wi-Fi first, if there is no cable\n'
fi
printf '    bash ~/rebuild/scripts/run.sh\n'
printf '\n'
printf '  After that first run it is just:\n'
printf '\n'
printf '    rebuild\n'
printf '\n'
