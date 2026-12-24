#!/usr/bin/env bash

	# Ai - stash
	#      run on the old install, right before a reinstall that keeps the
	#      data disk, it copies what lives on the system disk into your home,
	#      which is on the data disk and survives
	#      each stage puts its own part back when it finds it
	#      run it again any time, it replaces the last stash; the one before
	#      stays beside it as stash.old

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"

stage_banner "stash" "save what lives on the system disk" "before a reinstall   $(date +%H:%M)"

	# Ai - its own old lines, like "a VM is running", make way
roll_failures stash


#    Check


section "Check"

sudo_keepalive

	# Ai - the new stash is made beside the last one and takes its place only
	#      when it is whole: after a reinstall that stopped half way, the last
	#      one holds the only copy of the backup key and the service passwords
LAST="$STASH"
STASH="$LAST.new"
if ! $SUDO test -e "$LAST" && $SUDO test -d "$LAST.old"; then
	$SUDO mv -T "$LAST.old" "$LAST"
fi
$SUDO rm -rf "${LAST:?}.new"
$SUDO install -d -m 700 "$STASH"

	# Ai - a part this system doesn't have (yet) comes over from the last stash
from_last() {   # the part, what it is in plain words
	$SUDO test -e "$LAST/$1" || return 1
	$SUDO test -e "$STASH/$1" && return 1
	$SUDO cp -a "$LAST/$1" "$STASH/$1" \
		|| stop_with "could not carry over $2; the last stash is as it was, in $LAST"
	pass "$2, from the last stash"
}

	# Ai - a random name for this install, on its system disk, so a later
	#      stash can tell whose data an older one holds
INSTALL_ID=/var/lib/rebuild/install-id
if ! $SUDO test -s "$INSTALL_ID"; then
	$SUDO install -d -m 755 /var/lib/rebuild
	od -An -N16 -tx1 /dev/urandom | tr -d ' \n' | $SUDO tee "$INSTALL_ID" > /dev/null
fi

note "saving to $LAST"


#    Save


section "Save"


## Services

	# Ai - the service passwords, a fresh random one would lock the old
	#      databases on @docker out
for d in /srv/rebuild/stacks/*/; do
	[[ -f "$d.env" ]] || continue
	$SUDO install -D -m 600 "$d.env" "$STASH/stacks/$(basename "$d").env"
done

if $SUDO test -d "$STASH/stacks"; then
	pass "service secrets"
else
	from_last stacks "service secrets" || info "no service secrets to save"
fi


## Vms

	# Ai - VMs in the last stash that a stage could not put back here yet come
	#      along too, one by one, or they would drop out of every later stash
not_back_yet() {
	local part x
	CARRIED=0
	$SUDO test -d "$LAST/libvirt" || return 0
	if $SUDO test -e "$LAST/.back-libvirt"; then return 0; fi
	for part in libvirt libvirt-swtpm libvirt-nvram; do
		$SUDO test -d "$LAST/$part" || continue
		while IFS= read -r x; do
			$SUDO test -e "$STASH/$part/$x" && continue
			$SUDO install -d -m 700 "$STASH/$part"
			$SUDO cp -a "$LAST/$part/$x" "$STASH/$part/$x" \
				|| stop_with "could not carry over $x; the last stash is as it was, in $LAST"
			[[ "$part" == libvirt ]] || continue
			CARRIED=1
			info "VM ${x%.xml}, from the last stash, not back on this system yet"
		done < <($SUDO ls "$LAST/$part")
	done
}

	# Ai - the disk images are on @vms, these are the machines that use them
	#      looked for as root, the folder is closed to you
if $SUDO sh -c 'ls /etc/libvirt/qemu/*.xml' > /dev/null 2>&1; then
	$SUDO install -d -m 700 "$STASH/libvirt"
		# shellcheck disable=SC2016  # expanded by root's shell
	$SUDO sh -c 'cp -a /etc/libvirt/qemu/*.xml "$1/"' _ "$STASH/libvirt"
	pass "VM definitions"

		# Ai - a VM's own chip and firmware settings live on the system disk
		#      too; without them a VM whose disk opens with chip and PIN gets
		#      an empty chip, and needs its spare passphrase
		#      asked of the processes, which also answers when libvirt is off
	if pgrep -f '^/usr/bin/qemu-system.* -name guest=' > /dev/null; then
		flag "a VM is running, shut your VMs down and run this again to save their chips"
	else
		for d in /var/lib/libvirt/swtpm /var/lib/libvirt/qemu/nvram; do
			$SUDO test -d "$d" || continue
			$SUDO cp -a "$d" "$STASH/libvirt-$(basename "$d")"
		done
		pass "VM chips and firmware settings"
	fi

	not_back_yet
		# Ai - all of them are on this system, so no stage here needs to put
		#      them back
	(( CARRIED )) || $SUDO touch "$STASH/.back-libvirt"
elif $SUDO test -e "$LAST/.back-libvirt"; then
	info "no VMs to save, the ones from the last stash were deleted here"
else
	from_last libvirt "VM definitions" || info "no VMs to save"
	from_last libvirt-swtpm "VM chips" || true
	from_last libvirt-nvram "VM firmware settings" || true
fi


## Ssh

	# Ai - this PC's identity, so the laptop does not warn it changed; the
	#      laptop itself takes no logins and has none
	#      looked for as root, the folder can be closed to you
if $SUDO sh -c 'ls /etc/ssh/ssh_host_*' > /dev/null 2>&1; then
	$SUDO install -d -m 700 "$STASH/ssh"
		# shellcheck disable=SC2016  # expanded by root's shell
	$SUDO sh -c 'cp -a /etc/ssh/ssh_host_* "$1/"' _ "$STASH/ssh"
	pass "SSH host keys"
elif ! from_last ssh "SSH host keys"; then
	if systemctl is-enabled --quiet sshd.service 2> /dev/null; then
		flag "SSH is on, but no host keys were found to save"
	else
		info "no SSH host keys to save"
	fi
fi


## Mullvad

	# Ai - the login and this device, so it does not use up a new device slot
if $SUDO test -d /etc/mullvad-vpn; then
	$SUDO cp -a /etc/mullvad-vpn "$STASH/mullvad"
	pass "Mullvad login and settings"
else
	from_last mullvad "Mullvad login and settings" || info "Mullvad not set up, nothing to save"
fi


## Backups

	# Ai - the backup drive's key and mount lines, so the nightly copies carry
	#      on after the reinstall; what is copied, rebuild writes fresh
if $SUDO test -f /etc/cryptsetup-keys.d/backup.key; then
	$SUDO install -d -m 700 "$STASH/backup"
	$SUDO cp -a /etc/cryptsetup-keys.d/backup.key "$STASH/backup/"
		# Ai - crypttab is root's alone
	$SUDO grep -E '^backup[[:space:]]' /etc/crypttab | $SUDO tee "$STASH/backup/crypttab" > /dev/null || true
	$SUDO grep -E '[[:space:]]/mnt/backup[[:space:]]' /etc/fstab | $SUDO tee "$STASH/backup/fstab" > /dev/null || true
	if $SUDO test -s "$STASH/backup/crypttab"; then
		pass "backup drive key"
	else
		flag "the backup drive's key is saved, but /etc/crypttab has no line for the drive; plug it in for the reinstall"
	fi
else
	from_last backup "backup drive key" || info "no backup drive set up"
fi

	# Ai - the key that opens the drive you unplug, so it still renews itself
if $SUDO test -f /etc/cryptsetup-keys.d/outside.key; then
	$SUDO install -d -m 700 "$STASH/backup"
	$SUDO cp -a /etc/cryptsetup-keys.d/outside.key "$STASH/backup/"
	pass "the unplugged drive's key"
fi


## Hosted

	# Ai - what your hosted services keep: Odysseus's chats and account,
	#      search's settings; it has its own area on the data disk, @services,
	#      which a reinstall that keeps your files keeps too
	#      a machine from before that has it on the system disk, so there it is
	#      copied and nothing is lost
SVC_HOME=/var/lib/selfhost
KEEP=()
if mountpoint -q "$SVC_HOME"; then
	info "hosted services' data is on the data disk, it stays there"
	SVC_HOME=/nonexistent
fi
for d in odysseus searxng; do
	if $SUDO test -d "$SVC_HOME/$d"; then KEEP+=("$d"); fi
done
if (( ${#KEEP[@]} )); then
	if $SUDO tar -C "$SVC_HOME" --numeric-owner --exclude='*/cache' --exclude='*/.cache' \
		--exclude='*/node_modules' -cf "$STASH/selfhost.tar" "${KEEP[@]}" 2>&3; then
		pass "hosted services' data: ${KEEP[*]}"
	else
		flag "not all of your hosted services' data could be copied, the log says which"
	fi
	$SUDO cp "$INSTALL_ID" "$STASH/selfhost.from"
	flag "that data is kept, but a reinstall does not put it back by itself yet: $LAST/selfhost.tar"

		# Ai - the last stash's copy, when another install made it, is the only
		#      one left of that data: after a reinstall the services start
		#      empty; it goes where no later stash touches it, and only you
		#      delete it
	if $SUDO test -s "$LAST/selfhost.tar" && ! $SUDO cmp -s "$LAST/selfhost.from" "$INSTALL_ID"; then
		OLD_DATA="$HOME/.rebuild/hosted-$(date +%F-%H%M%S).tar"
		$SUDO mv "$LAST/selfhost.tar" "$OLD_DATA"
		flag "your hosted data from before the last reinstall is kept in $OLD_DATA"
	fi
else
	from_last selfhost.tar "hosted services' data" || info "no hosted services to save"
	from_last selfhost.from "whose data that is" || true
fi


## Packages

	# Ai - everything installed on purpose, compared after the reinstall so
	#      the ones added by hand show up as a list
	#      a system that is not finished lacks some, so there the last list
	#      counts too
{
	pacman -Qqe
	if ! stage_is_done 90-health && $SUDO test -f "$LAST/packages.txt"; then
		$SUDO cat "$LAST/packages.txt"
	fi
} | sort -u | $SUDO tee "$STASH/packages.txt" > /dev/null
pass "package list, $(wc -l < <($SUDO cat "$STASH/packages.txt")) packages"


## Hypr

	# Ai - a spare copy: these files are in your home, which is kept, and
	#      20-desktop guards them itself while HyDE's installer runs
	#      when that was cut off half way, its own copy of yours is the one
if [[ -n "$(ls -A "$HYPR_BEFORE" 2> /dev/null)" ]]; then
	$SUDO cp -a "$HYPR_BEFORE" "$STASH/hypr"
	pass "Hyprland config, from before HyDE's installer was cut off"
elif [[ -d "$HYPR" && ! -d "$HYPR_BEFORE" ]]; then
	$SUDO cp -a "$HYPR" "$STASH/hypr"
	pass "Hyprland config"
else
	from_last hypr "Hyprland config" || true
fi


#    System copy


section "System copy"

	# Ai - today's whole system, read-only, onto the backup drive, so what
	#      the stash leaves out can still be found after the reinstall: a
	#      setting under /etc, a program's own data under /var
	#      btrfs sends the system as it is this minute, a few minutes for
	#      tens of GB; only one copy is kept, the next stash replaces it
	#      the PC only: the laptop has no backup drive
	#      look in it after the reinstall:  ls /mnt/backup/old-system-*
	#      the snapshot is made beside the system, not inside it, so Snapper
	#      and the stages never see it
if laptop; then
	note "no backup drive on the laptop, no system copy"
elif ! { ls /mnt/backup > /dev/null 2>&1; findmnt -n /mnt/backup > /dev/null; }; then
	warn "system copy" false
	note "no backup drive at /mnt/backup, so no copy of today's system"
else
	OLDSYS="old-system-$(date +%F)"
	ROOTDEV="$(findmnt -no SOURCE / | sed 's/\[.*\]$//')"
	TOP="$(mktemp -d)"
	$SUDO mount -o subvolid=5 "$ROOTDEV" "$TOP"
	$SUDO btrfs subvolume delete "$TOP/$OLDSYS" > /dev/null 2>&1 || true
	if run "snapshot today's system" $SUDO btrfs subvolume snapshot -r / "$TOP/$OLDSYS"; then
		$SUDO btrfs subvolume delete "/mnt/backup/$OLDSYS" > /dev/null 2>&1 || true
		if run "copy it to the backup drive" bash -o pipefail -c "$SUDO btrfs send -q '$TOP/$OLDSYS' | $SUDO btrfs receive -q /mnt/backup"; then
			pass "today's system on the backup drive: /mnt/backup/$OLDSYS"
				# Ai - the older copy goes only once the new one is whole
			while read -r old; do
				[[ -n "$old" && "$old" != "$OLDSYS" ]] && $SUDO btrfs subvolume delete "/mnt/backup/$old" > /dev/null
			done < <($SUDO find /mnt/backup -maxdepth 1 -name 'old-system-*' -printf '%f\n')
		fi
		$SUDO btrfs subvolume delete "$TOP/$OLDSYS" > /dev/null || true
	fi
	$SUDO umount "$TOP"
	rmdir "$TOP"
fi


#    End


section "End"

	# Ai - whole now, so it takes the last one's place, which stays as .old
	#      the two change names in one step, so there is a stash at every
	#      moment, a power cut included
if $SUDO test -d "$LAST"; then
	$SUDO mv --exchange -T "$STASH" "$LAST"
	$SUDO rm -rf "${LAST:?}.old"
	$SUDO mv -T "$STASH" "$LAST.old"
else
	$SUDO mv -T "$STASH" "$LAST"
fi
STASH="$LAST"

$SUDO du -sh "$STASH" | sed 's/^/  size   /'
printf '\n'
printf '  Stash saved. Reinstall now, and answer yes to keep the data disk.\n\n'
