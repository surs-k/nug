#!/usr/bin/env bash

	# Ai - VM test only: the blank third disk becomes a stand-in for your
	#      backup HDD, set up the way that drive was, long ago, by hand
	#      a first slot nobody types, then the key file's slot after it, both
	#      under the slow lock, a btrfs inside, and the lines stash.sh keeps
	#      so 50-bkp-net puts it back, lightens its key and makes it open on
	#      demand, as it does on your PC after a reinstall
	#      it never runs on a real PC, and never on a disk with anything on it
	#      vm-guest.sh runs it at every start, it does nothing once done

set -euo pipefail

say() { printf '\n=== REBUILD VM: %s ===\n' "$*"; }

systemd-detect-virt --quiet --vm || { say "stand-in backup drive: not a virtual machine, stopping"; exit 1; }

STASH="$HOME/.rebuild/stash"

sudo -n test -e "$STASH/backup/backup.key" && exit 0
sudo -n test -e /etc/cryptsetup-keys.d/backup.key && exit 0


#    Disk

	# Ai - a virtio disk with nothing on it: no partitions, no signature of
	#      any kind; the system and data disks always have both
DEV=""
while read -r name; do
	[[ "$name" == vd* ]] || continue
	(( $(lsblk -nro NAME "/dev/$name" | wc -l) == 1 )) || continue
	sudo -n blkid -p "/dev/$name" > /dev/null 2>&1 && continue
	DEV="/dev/$name"
	break
done < <(lsblk -dnro NAME)

if [[ -z "$DEV" ]]; then
	say "stand-in backup drive: no blank disk, skipped"
	exit 0
fi

say "stand-in backup drive: setting up $DEV like a drive made by hand"

	# Ai - one part named backup, as on your PC's HDD; the installer goes by
	#      that name to never erase it (since 21 December 2026)
printf 'label: gpt\ntype=L, name="backup"\n' | sudo -n sfdisk -q "$DEV"
sudo -n udevadm settle
DEV="${DEV}1"
for _ in $(seq 1 10); do [[ -b "$DEV" ]] && break; sleep 1; done


#    Drive

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

	# Ai - the first slot's key is thrown away; it stands for the passphrase
	#      slot, which comes first and is tried first
head -c 64 /dev/urandom > "$WORK/first"
dd if=/dev/urandom of="$WORK/backup.key" bs=1024 count=4 status=none

sudo -n cryptsetup luksFormat --type luks2 --batch-mode --key-file "$WORK/first" "$DEV"
sudo -n cryptsetup luksAddKey --batch-mode --key-file "$WORK/first" "$DEV" "$WORK/backup.key"

sudo -n cryptsetup open --key-file "$WORK/backup.key" "$DEV" standin-backup
sudo -n mkfs.btrfs -q -L backup /dev/mapper/standin-backup
sudo -n cryptsetup close standin-backup


sudo -n udevadm settle


#    Stash

	# Ai - the same three things stash.sh keeps from your PC, the same lines
mkdir -p "$HOME/.rebuild"
sudo -n install -d -m 700 "$STASH" "$STASH/backup"
sudo -n install -m 600 "$WORK/backup.key" "$STASH/backup/backup.key"

printf 'backup UUID=%s /etc/cryptsetup-keys.d/backup.key luks,nofail\n' \
	"$(sudo -n blkid -s UUID -o value "$DEV")" | sudo -n tee "$STASH/backup/crypttab" > /dev/null
printf '/dev/mapper/backup /mnt/backup btrfs noatime,compress=zstd:1,nofail 0 0\n' \
	| sudo -n tee "$STASH/backup/fstab" > /dev/null

say "stand-in backup drive ready, its key file's slot under the slow lock, second in line"
