#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 30-security

for c in mullvad ufw snapper btrfs mountpoint yay; do
	command -v "$c" > /dev/null || { printf 'missing command: %s\n' "$c" >&2; exit 1; }
done



#    Resolver


section "Resolver"

	# Ai - this used to force resolv.conf at the systemd-resolved stub no matter
	#      what, but 30-security has already connected Mullvad by now, and
	#      Mullvad owns DNS inside its tunnel
	#      pointing resolv.conf somewhere else left resolved with an upstream the
	#      kill switch blocks, so name resolution died and the stage timed out
	#      when Mullvad is up it keeps DNS, and this only verifies it works

$SUDO mkdir -p /etc/NetworkManager/conf.d

$SUDO tee /etc/NetworkManager/conf.d/dns.conf > /dev/null << 'EOF'
[main]
dns=systemd-resolved
EOF

run "enable resolved" $SUDO systemctl enable --now systemd-resolved.service

MV="$(capture $SUDO mullvad status)"

if contains "$MV" "Connected"; then
	note "Mullvad is connected and owns DNS, leaving resolv.conf alone"
else
	note "Mullvad is not connected, pointing resolv.conf at resolved"
	$SUDO ln -sfn /run/systemd/resolve/stub-resolv.conf /etc/resolv.conf
	run "restart networkmanager" $SUDO systemctl restart NetworkManager.service
	run "restart resolved"       $SUDO systemctl restart systemd-resolved.service
fi

	# Ai - no names asked for or answered on the home network: LLMNR and
	#      multicast DNS tell every device there this machine's name, and an
	#      LLMNR answer can be faked to catch a login (found in the audit,
	#      20 December 2026); the tailnet has its own names, and nothing here
	#      looks up .local names
LANNAMES=/etc/systemd/resolved.conf.d/50-rebuild-no-lan-names.conf
LANWANT=$'[Resolve]\nLLMNR=no\nMulticastDNS=no'
if [[ "$($SUDO cat "$LANNAMES" 2> /dev/null)" != "$LANWANT" ]]; then
	$SUDO mkdir -p /etc/systemd/resolved.conf.d
	printf '%s\n' "$LANWANT" | $SUDO tee "$LANNAMES" > /dev/null
	run "restart resolved, home network names off" $SUDO systemctl restart systemd-resolved.service
fi
no_lan_names() {
	local st
	st="$(resolvectl status 2> /dev/null)" || return 1
	! grep -qE '\+LLMNR|\+mDNS' <<< "$st"
}


## Confirm

	# Ai - routing and name resolution are reported separately, because a stage
	#      that just says timeout tells you nothing about which half broke

if ! wait_for 60 resolves; then

	if routed; then
		flag "routing works but DNS does not"
		flag "Mullvad handles DNS in its tunnel, check: mullvad status"
		flag "then: resolvectl status"
	else
		flag "no route out at all, the VPN or the adapter is down"
		flag "check: mullvad status"
	fi

	printf '\n  DNS is required for the rest of this stage.\n' >&2
	printf '  Fix it, then run ./run.sh again.\n\n' >&2
	exit 1
fi

note "DNS working"


## Wake

	# Ai - lets the Pi wake this PC from sleep: its network card listens for
	#      the magic packet, a signal with the card's own address in it, and
	#      the PC opens no door for it
	#      NetworkManager leaves the card as its driver set it unless told, so
	#      it is told for every wired connection; 64 is its number for the
	#      magic packet, a file takes no names (NMSettingWiredWakeOnLan)
	#      the card takes it at the next start of the connection, so this
	#      never cuts the network off in the middle of a run
	#      not on the laptop: nothing wakes that from afar
WAKECONF=/etc/NetworkManager/conf.d/wake.conf
if laptop; then
	$SUDO rm -f "$WAKECONF"
else
	$SUDO tee "$WAKECONF" > /dev/null << 'EOF'
[connection-wake]
match-device=type:ethernet
ethernet.wake-on-lan=64
EOF
	run "wake over the network, from the next start" $SUDO nmcli general reload conf
fi



#    SSH


section "SSH"

$SUDO mkdir -p /etc/ssh/sshd_config.d

	# Ai - SSH takes keys only, from the start, your call 10 December
	#      your PIN is also your login password; over SSH it gets the same
	#      3 tries per 10 minutes as the login screen, which still lets
	#      someone on the tailnet guess a short PIN slowly, and each lockout
	#      shuts your own login screen too
	#      the login screen and sudo on this PC keep using the password
	#      the firewall only opens SSH on the tailnet, so with Tailscale off
	#      nothing can reach it at all
$SUDO tee /etc/ssh/sshd_config.d/10-harden.conf > /dev/null << 'EOF'
PermitRootLogin no
PasswordAuthentication no
KbdInteractiveAuthentication no
EOF

	# Ai - the laptop takes no SSH logins, it is the one that logs in to the
	#      PC; nothing is hosted on the laptop, your call 20 December 2026
if laptop; then
	if systemctl is-enabled --quiet sshd.service 2> /dev/null || systemctl is-active --quiet sshd.service; then
		run "turn off sshd" $SUDO systemctl disable --now sshd.service
	fi
	note "SSH takes no logins here; this laptop logs in to the PC"
	if [[ ! -f "$HOME/.ssh/id_ed25519.pub" ]]; then
		todo "Make this laptop's SSH key:  ssh-keygen -t ed25519
Then copy ~/.ssh/id_ed25519.pub to the PC and add it there:
cat FILE >> ~/.ssh/authorized_keys"
	fi
else
		# Ai - ssh-copy-id can't send the laptop's key without a password, so the
		#      key is added here, at the PC; a .pub file is safe to copy anywhere
	[[ -d "$HOME/.ssh" ]] || mkdir -m 700 "$HOME/.ssh"
	if [[ -s "$HOME/.ssh/authorized_keys" ]]; then
		note "SSH takes keys only, a laptop key is added"
	else
		note "SSH takes keys only, no laptop key added yet"
		note "copy the laptop's .pub file here, then: cat FILE >> ~/.ssh/authorized_keys"
	fi

	if ! ip link show tailscale0 &> /dev/null; then
		note "SSH is closed to the network until Tailscale is on"
	fi

		# Ai - the old host keys, so the laptop still recognises this PC
	if stashed ssh; then
			# Ai - the key files only: copying the folder itself would close
			#      /etc/ssh to everyone but root
			# shellcheck disable=SC2016  # expanded by root's shell
		run "put the SSH host keys back" $SUDO sh -c 'cp -a "$1"/ssh_host_* /etc/ssh/' _ "$STASH/ssh"
		note "SSH host keys put back from the stash"
	fi

	run "open the SSH settings folder" $SUDO chmod 755 /etc/ssh
	run "generate host keys" $SUDO ssh-keygen -A
	run "test sshd config"   $SUDO sshd -t
	run "enable sshd"        $SUDO systemctl enable --now sshd.service
		# Ai - an SSH that was already running keeps its old settings until it
		#      reloads; open SSH logins stay open
	run "reload sshd"        $SUDO systemctl reload-or-restart sshd.service
fi



#    Snapper


section "Snapper"


## Config

if [[ -f /etc/snapper/configs/root ]]; then
	note "root config already present"
else
	mountpoint -q /.snapshots && $SUDO umount /.snapshots
	$SUDO rm -rf /.snapshots
	run "create root config" $SUDO snapper -c root create-config /
		# Ai - snapper makes a nested .snapshots, we want the sibling instead
	soft "remove nested subvol" $SUDO btrfs subvolume delete /.snapshots
	$SUDO mkdir -p /.snapshots
fi


## Fstab

if grep -Eq '^[^#]*[[:space:]]/\.snapshots[[:space:]]' /etc/fstab; then
	note "/.snapshots already in fstab"
else
	SYS_UUID="$($SUDO blkid -s UUID -o value /dev/mapper/cryptsystem)"
	[[ -n "$SYS_UUID" ]] || { printf 'no cryptsystem UUID\n' >&2; exit 1; }

	$SUDO cp /etc/fstab /etc/fstab.bak-snapshots

	printf 'UUID=%s /.snapshots btrfs subvol=@snapshots,compress=zstd:1,noatime 0 0\n' "$SYS_UUID" \
		| $SUDO tee -a /etc/fstab > /dev/null

	note "added /.snapshots, backup at /etc/fstab.bak-snapshots"
fi

run "reload systemd" $SUDO systemctl daemon-reload

mountpoint -q /.snapshots || $SUDO mount /.snapshots

SNAP_SRC="$(capture findmnt -no SOURCE /.snapshots)"

contains "$SNAP_SRC" "[/@snapshots]" \
	|| { printf '/.snapshots is not @snapshots, got: %s\n' "$SNAP_SRC" >&2; exit 1; }

$SUDO chmod 750 /.snapshots
$SUDO chown root:wheel /.snapshots


## Retention

run "set retention" $SUDO snapper -c root set-config \
	TIMELINE_CREATE=yes \
	TIMELINE_CLEANUP=yes \
	TIMELINE_LIMIT_HOURLY=5 \
	TIMELINE_LIMIT_DAILY=7 \
	TIMELINE_LIMIT_WEEKLY=4 \
	TIMELINE_LIMIT_MONTHLY=2 \
	TIMELINE_LIMIT_YEARLY=0 \
	NUMBER_LIMIT=10 \
	NUMBER_LIMIT_IMPORTANT=5 \
	ALLOW_GROUPS=wheel \
	SYNC_ACL=yes

run "enable timeline timer" $SUDO systemctl enable --now snapper-timeline.timer
run "enable cleanup timer"  $SUDO systemctl enable --now snapper-cleanup.timer


## Window

	# Ai - Btrfs Assistant is the window for rewind points: it lists them,
	#      shows what changed between two, brings back a file or the whole
	#      system, and makes a new one by hand
	#      it is in Arch's official repo, snapper-gui has not changed since 2022
	#      it asks for the admin password when it opens, it reads the disk as root
pac btrfs-assistant



#    Snapboot


section "Snapboot"

	# Ai - snapshots in the boot menu, beside the normal entry
	#      the menu keeps its nested shape: an open Arch Linux folder with
	#      Linux first inside it, which is what starts on its own, then a
	#      Snapshots folder that stays closed until you open it
	#      limine-snapper-sync fills that folder and runs limine-header-fix
	#      after every save, which re-checks the menu still starts on its own


## Install

SNAPBOOT=no

	# Ai - the one version Cam approved, never the -git one and never what
	#      yay happens to find today, a new version needs a new approval
	#      the recipe is fetched at this exact AUR commit and its fingerprint
	#      checked before anything builds, the recipe's own sha256sums then
	#      pin the source tag and the build tool download
LSS_VER=1.33.1-1
LSS_COMMIT=9bb3e76aef7315cf45d20176b74a6c43d2afd567
LSS_RECIPE_SHA=6c619f7be462e0e4542dc576682f980d7094fd5d6af04e3393a08941d496e4b8

lss_installed() {
	pacman -Q limine-snapper-sync 2> /dev/null | awk '{print $2}'
}

lss_build() {
	local dir
	dir="$(mktemp -d)"
	limited download limine-snapper-sync \
		git clone -q https://aur.archlinux.org/limine-snapper-sync.git "$dir" \
		&& git -C "$dir" -c advice.detachedHead=false checkout -q "$LSS_COMMIT" \
		&& printf '%s  %s\n' "$LSS_RECIPE_SHA" "$dir/PKGBUILD" | sha256sum -c --quiet \
		&& ( cd "$dir" && limited build limine-snapper-sync \
			makepkg -si --noconfirm --needed --rmdeps --cleanbuild )
	local rc=$?
	rm -rf "$dir"
	return "$rc"
}

if [[ "$(lss_installed)" == "$LSS_VER" ]]; then
	SNAPBOOT=yes
	note "approved version $LSS_VER already installed"
else
		# Ai - a -git build or any other version is swapped for the approved one
	if pacman -Q limine-snapper-sync-git &> /dev/null; then
		run "remove -git build" $SUDO pacman -Rdd --noconfirm limine-snapper-sync-git
	fi

	if try "build limine-snapper-sync $LSS_VER" lss_build \
		&& [[ "$(lss_installed)" == "$LSS_VER" ]]; then
		SNAPBOOT=yes
	else
		flag "limine-snapper-sync $LSS_VER would not build, snapshot boot entries skipped"
	fi
fi

	# Ai - keeps pacman and yay from updating it behind the approval
if [[ "$SNAPBOOT" == yes ]] && ! grep -Eq '^IgnorePkg.*\blimine-snapper-sync\b' /etc/pacman.conf; then
	if grep -Eq '^IgnorePkg' /etc/pacman.conf; then
		run "hold version" $SUDO sed -i -E '0,/^IgnorePkg/s/^(IgnorePkg.*)$/\1 limine-snapper-sync/' /etc/pacman.conf
	else
		run "hold version" $SUDO sed -i -E 's/^#?IgnorePkg[[:space:]]*=.*$/IgnorePkg = limine-snapper-sync/' /etc/pacman.conf
	fi
fi

	# Ai - the watcher that adds entries as snapshots appear is built on this,
	#      and it is only an optional dependency of the package
if [[ "$SNAPBOOT" == yes ]]; then
	pac inotify-tools
fi


## Defaults

	# Ai - read by limine-snapper-sync
	#      ROOT_SUBVOLUME_PATH has to match the cmdline spelling exactly, /@
	#      COMMANDS_BEFORE_SAVE is emptied, the packaged default can call a tool
	#      from limine-entry-tool, which is not installed here
	#      KERNEL_CMDLINE is copied from /etc/kernel/cmdline so the two cannot
	#      disagree, only limine-entry-tool reads it
	#      COMMANDS_AFTER_SAVE runs the boot menu tool through a helper
	#      the sync runs it while holding the boot partition lock (its wrapper,
	#      /usr/bin/limine-snapper-sync), so the menu tool runs at once and in
	#      turn with pacman's and mkinitcpio's seal hooks (seal.sh)
	#      mid pacman a snapshot can start a sync while the kernel files are
	#      half written: on 15 December in the VM, during an LTS kernel update,
	#      the menu tool found nothing vouching for the new kernel, a "Failed
	#      ... exit code: 3" notification, while pacman's own run at the end
	#      wrote the menu right; so mid pacman the helper leaves a background
	#      job that waits for pacman to finish, 30 minutes at most, then runs
	#      the menu tool in its turn
	#      a first helper that took the lock itself waited on the sync holding
	#      it for 5 minutes, then failed with exit code 1

MENU_AFTER=/usr/local/libexec/rebuild-menu-after-save

if [[ "$SNAPBOOT" == yes ]]; then

	$SUDO install -d -m 755 "${MENU_AFTER%/*}"
	$SUDO tee "$MENU_AFTER" > /dev/null << 'EOF'
#!/bin/sh
# rebuild, 50-bkp-net: limine-snapper-sync runs this after it saves the boot
# menu, holding the boot partition lock. Mid pacman the kernel files are half
# written, so the menu tool runs once more after pacman, in the background; the
# run now is for a power cut in between, when an unsealed menu would not start.
if [ -e /var/lib/pacman/db.lck ]; then
	/usr/local/bin/limine-header-fix --quiet > /dev/null 2>&1 || true
	/usr/bin/systemd-run --quiet --no-block --collect \
		--unit=rebuild-menu-after-pacman --description='Boot menu, after pacman' \
		/bin/sh -c 'n=0; while [ -e /var/lib/pacman/db.lck ] && [ $n -lt 900 ]; do sleep 2; n=$((n + 1)); done; exec /usr/bin/flock -w 300 /run/lock/boot-partition.lock /usr/local/bin/limine-header-fix --quiet' \
		2> /dev/null || true
	exit 0
fi
exec /usr/local/bin/limine-header-fix
EOF
	$SUDO chmod 755 "$MENU_AFTER"

	CMDLINE_NOW="$(tr -s '[:space:]' ' ' < /etc/kernel/cmdline)"
	CMDLINE_NOW="${CMDLINE_NOW% }"

	$SUDO tee /etc/default/limine > /dev/null << EOF
ESP_PATH="/boot"
TARGET_OS_NAME="Arch Linux"
ROOT_SUBVOLUME_PATH="/@"
ROOT_SNAPSHOTS_PATH="/@snapshots"
MAX_SNAPSHOT_ENTRIES=10
LIMIT_USAGE_PERCENT=80
KERNEL_CMDLINE[default]="$CMDLINE_NOW"
COMMANDS_BEFORE_SAVE=""
COMMANDS_AFTER_SAVE="$MENU_AFTER"
SNAPSHOT_KERNEL_PARAMETERS+=systemd.volatile=overlay
EOF

		# Ai - a rewind point is read-only, and the login screen, Mullvad and
		#      others stop when they cannot write: it started into a black
		#      screen. systemd can lay a thin layer in memory over it, gone at
		#      the next start, but Arch leaves that part out of the start files
		#      only the rewind entries ask for it, the everyday start does not
		#      a point from before an update holds pacman's lock, since pacman was
		#      at work just then: the menu helper above waited for it, the menu
		#      kept its old seal, and the restored system did not start at all
		#      a lock that is there at start is always a leftover
	printf '# rebuild, 50-bkp-net: no pacman runs yet when this is read\nr! /var/lib/pacman/db.lck\n' \
		| $SUDO tee /etc/tmpfiles.d/rebuild-pacman-lock.conf > /dev/null
	$SUDO install -d -m 755 /etc/systemd/system/systemd-remount-fs.service.d
	printf '# rebuild, 50-bkp-net: a rewind point has no disk options to set again\n[Unit]\nConditionKernelCommandLine=!systemd.volatile=overlay\n' \
		| $SUDO tee /etc/systemd/system/systemd-remount-fs.service.d/rewind.conf > /dev/null
		#      an update in there would fill memory and be gone at the next
		#      start, but its kernel would stay on the real start area
	$SUDO install -d -m 755 /etc/pacman.d/hooks
	$SUDO tee /etc/pacman.d/hooks/00-rebuild-rewind.hook > /dev/null << 'EOF'
# rebuild, 50-bkp-net
[Trigger]
Operation = Install
Operation = Upgrade
Operation = Remove
Type = Package
Target = *

[Action]
Description = Is this a rewind point? Then restore it first...
When = PreTransaction
Exec = /bin/sh -c '! grep -qw systemd.volatile=overlay /proc/cmdline || { echo "This is a rewind point, nothing installed here lasts. Press Restore now, or: sudo limine-snapper-restore"; exit 1; }'
AbortOnFail
EOF
	REWIND_HOOK=/etc/initcpio/install/rebuild-rewind
	HOOK_NEW="$(cat << 'EOF'
#!/bin/bash
# rebuild, 50-bkp-net: lets a rewind point start with a desktop
build() {
	add_module overlay
	add_binary /usr/lib/systemd/systemd-volatile-root
	add_systemd_unit systemd-volatile-root.service
}
help() {
	echo "A layer in memory over a read-only rewind point, for systemd.volatile=overlay"
}
EOF
)"
	if [[ "$(cat "$REWIND_HOOK" 2> /dev/null)" != "$HOOK_NEW" ]] \
		|| ! grep -Eq '^HOOKS=.*\brebuild-rewind\b' /etc/mkinitcpio.conf; then
		$SUDO install -d -m 755 "${REWIND_HOOK%/*}"
		printf '%s\n' "$HOOK_NEW" | $SUDO tee "$REWIND_HOOK" > /dev/null
		grep -Eq '^HOOKS=.*\brebuild-rewind\b' /etc/mkinitcpio.conf \
			|| $SUDO sed -i -E 's/^(HOOKS=\(.*[^ ]) *\)/\1 rebuild-rewind)/' /etc/mkinitcpio.conf
			# Ai - soft: the seal's hook also fails here when an old rewind point
			#      has lost its files; the checks below look at what counts
		soft "rebuild start files" $SUDO mkinitcpio -P
	fi
fi


## Sync

if [[ "$SNAPBOOT" == yes ]]; then

	for c in /boot/EFI/limine/limine.conf /boot/EFI/BOOT/limine.conf; do
		if [[ -f "$c" ]]; then
			$SUDO mv "$c" "$c.disabled"
			flag "moved $c aside, it outranked /boot/limine.conf"
		fi
	done

	[[ -f /boot/limine.conf ]] \
		|| { printf '/boot/limine.conf missing, do not reboot\n' >&2; exit 1; }

		# Ai - now that the sync tool is installed, the menu tool adds the empty
		#      Snapshots folder inside the Arch entry, after Linux, which is the
		#      one place the sync tool looks for it
	run "add snapshot folder" $SUDO /usr/local/bin/limine-header-fix

		# Ai - one is enough: only ten are kept, so one more at every rerun
		#      pushes out the older ones, from before the trouble began
	if says 'rebuild baseline' $SUDO snapper -c root list; then
		note "the baseline rewind point is already there"
	else
		soft "baseline snapshot" $SUDO snapper -c root create --description "rebuild baseline"
	fi

	soft "sync boot entries" $SUDO limine-snapper-sync

	soft "enable sync watcher" $SUDO systemctl enable --now limine-snapper-sync.service

		# Ai - the sync rewrote the file, so it is proven once more
		#      if this fails, do not reboot until limine-header-fix --check passes
	run "check boot menu" $SUDO /usr/local/bin/limine-header-fix
fi



#    Rewindcheck


section "Rewindcheck"

	# Ai - rewind points can go missing from the boot menu without a word,
	#      a full boot partition or a sync that failed, and you only find
	#      out on the day you need one
	#      so the newest is looked for after every update and once a day,
	#      silent when it is there, a notification only when it is not

if [[ "$SNAPBOOT" == yes ]]; then
	pac libnotify

	$SUDO install -m 755 "$SCRIPTS/rewind-check.sh" /usr/local/bin/rewind-check

	$SUDO tee /etc/systemd/system/rewind-check.service > /dev/null << 'EOF'
[Unit]
Description=Is the newest rewind point in the boot menu

[Service]
Type=oneshot
ExecStart=/usr/local/bin/rewind-check
EOF

		# Ai - 10 minutes after start too, so a warning from before a
		#      restart comes back once you are logged in
	$SUDO tee /etc/systemd/system/rewind-check.timer > /dev/null << 'EOF'
[Unit]
Description=Look for the newest rewind point once a day

[Timer]
OnBootSec=10min
OnCalendar=daily
Persistent=true

[Install]
WantedBy=timers.target
EOF

		# Ai - runs after snap-pac's post snapshot, which sorts before it,
		#      --no-block so pacman finishes while the check waits for the sync
	$SUDO mkdir -p /etc/pacman.d/hooks
	$SUDO tee /etc/pacman.d/hooks/zzz-rewind-check.hook > /dev/null << 'EOF'
[Trigger]
Operation = Upgrade
Operation = Install
Operation = Remove
Type = Package
Target = *

[Action]
Description = Checking the newest rewind point is in the boot menu...
When = PostTransaction
Exec = /usr/bin/systemctl start --no-block rewind-check.service
EOF

	$SUDO tee /etc/tmpfiles.d/rewind-check.conf > /dev/null << 'EOF'
d /run/rewind-check 0755 root root -
EOF
	run "make note folder" $SUDO systemd-tmpfiles --create /etc/tmpfiles.d/rewind-check.conf

		# Ai - your session watches the note, root cannot reach your desktop
		#      the note being removed also wakes it, so it looks first
	mkdir -p "$HOME/.config/systemd/user"
	cat > "$HOME/.config/systemd/user/rewind-notice.path" << 'EOF'
[Unit]
Description=Watch for a missing rewind point

[Path]
PathChanged=/run/rewind-check/missing

[Install]
WantedBy=default.target
EOF

	cat > "$HOME/.config/systemd/user/rewind-notice.service" << 'EOF'
[Unit]
Description=Tell you a rewind point is missing from the boot menu

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'test -f /run/rewind-check/missing || exit 0; notify-send -u critical -t 0 "Rewind point missing" "$(cat /run/rewind-check/missing)"'
EOF

	run "reload systemd"        $SUDO systemctl daemon-reload
	run "enable daily check"    $SUDO systemctl enable --now rewind-check.timer

		# Ai - enabling is only a link, made by hand so it works even when the
		#      install runs with no session of yours, starting needs one
	mkdir -p "$HOME/.config/systemd/user/default.target.wants"
	ln -sf ../rewind-notice.path "$HOME/.config/systemd/user/default.target.wants/rewind-notice.path"
	if systemctl --user is-system-running > /dev/null 2>&1 \
		|| [[ "$(systemctl --user is-system-running 2> /dev/null)" == degraded ]]; then
		soft "start notice"     sh -c 'systemctl --user daemon-reload && systemctl --user start rewind-notice.path'
	else
		note "notice starts at your next login"
	fi
	soft "first check"          $SUDO /usr/local/bin/rewind-check
fi



#    Homesnaps


section "Homesnaps"

	# Ai - root snapshots do not cover /home, it lives on the other disk
	#      btrbk snapshots @home and @ai in place, which costs almost nothing
	#      and is the difference between losing a file and losing an afternoon
	#      the laptop has no btrbk: it makes no copies, your files live on the
	#      PC (your call, 21 December 2026), and Snapper takes its home rewind
	#      point a day instead (Homerewind)

laptop || pac btrbk

$SUDO mkdir -p /etc/btrbk /mnt/data-root


## Mount

if grep -q '/mnt/data-root' /etc/fstab; then
	note "data root already in fstab"
else
	DATA_UUID="$($SUDO blkid -s UUID -o value /dev/mapper/cryptdata)"
	[[ -n "$DATA_UUID" ]] || { printf 'no cryptdata UUID\n' >&2; exit 1; }

	$SUDO cp /etc/fstab /etc/fstab.bak-btrbk

		# Ai - subvol=/ is the disk's top, id 5, by name; see Homerewind
	printf 'UUID=%s /mnt/data-root btrfs subvol=/,noatime,nofail 0 0\n' "$DATA_UUID" \
		| $SUDO tee -a /etc/fstab > /dev/null

	run "reload systemd" $SUDO systemctl daemon-reload
fi

mountpoint -q /mnt/data-root || $SUDO mount /mnt/data-root


## Drive

BKEY=/etc/cryptsetup-keys.d/backup.key
OKEY=/etc/cryptsetup-keys.d/outside.key
if stashed backup/outside.key && ! $SUDO test -f "$OKEY"; then
	$SUDO install -D -m 600 "$STASH/backup/outside.key" "$OKEY"
fi

	# Ai - the internal backup drive, unlocked by a key file on the system
	#      disk, which the reinstall wiped, so the stash puts it back
	#      nofail on both lines, a missing drive never stops the PC booting
	#      crypttab is root's alone, so it is read with sudo too
if stashed backup/backup.key && ! $SUDO test -f "$BKEY"; then
	$SUDO install -D -m 600 "$STASH/backup/backup.key" "$BKEY"
		# Ai - the stashed crypttab line first, and if it is empty the drive is
		#      found by asking each LUKS partition whether the key opens it
	if ! $SUDO grep -q '^backup[[:space:]]' /etc/crypttab 2>/dev/null; then
		$SUDO cat "$STASH/backup/crypttab" | $SUDO tee -a /etc/crypttab > /dev/null
	fi
	if ! $SUDO grep -q '^backup[[:space:]]' /etc/crypttab; then
		for dev in $($SUDO blkid -t TYPE=crypto_LUKS -o device); do
			$SUDO cryptsetup open --test-passphrase --key-file "$BKEY" "$dev" 2>/dev/null || continue
			printf 'backup UUID=%s %s luks,nofail\n' \
				"$($SUDO blkid -s UUID -o value "$dev")" "$BKEY" | $SUDO tee -a /etc/crypttab > /dev/null
			break
		done
	fi
	awk '$2 == "/mnt/backup" { found = 1 } END { exit !found }' /etc/fstab \
		|| $SUDO cat "$STASH/backup/fstab" | $SUDO tee -a /etc/fstab > /dev/null
	$SUDO mkdir -p /mnt/backup
fi


## Drive lock

	# Ai - the drive opens only when a backup reaches for it, and locks again
	#      once it has sat unused for 10 minutes; it used to open at every
	#      start, 7.9 s on your PC in December 2026, and stay open all day
	#      its key file's slot, made long ago under the slow lock, gets the
	#      light one in place, so opening it takes a moment, see Key slots in
	#      00-lib

	# Ai - the drive's partition, from its crypttab line, never printed,
	#      its name is built from the disk's id
backup_dev() {
	local src
	src="$($SUDO cat /etc/crypttab | awk '$1 == "backup" { print $2; exit }')"
	case "$src" in
		UUID=*)     printf '/dev/disk/by-uuid/%s' "${src#UUID=}" ;;
		PARTUUID=*) printf '/dev/disk/by-partuuid/%s' "${src#PARTUUID=}" ;;
		/dev/*)     printf '%s' "$src" ;;
	esac
}

	# Ai - cryptsetup writes the new slot before it wipes the old one, see
	#      cryptsetup-luksConvertKey(8), and a copy of the header is kept until
	#      the key is seen to open the drive again; if it does not, the copy
	#      stays where the message says, with the command that puts it back
lighten_backup_key() {
	local slot copy
	slot="$(key_slot "$BDEV" "$BKEY")"
	[[ -n "$slot" ]] || { printf 'the key file does not open the backup drive\n' >&2; return 1; }

	if [[ "$(slot_lock "$BDEV" "$slot")" != pbkdf2\ * ]]; then
		copy="/root/backup-drive-header-$(date +%Y%m%d-%H%M%S).img"
		$SUDO cryptsetup luksHeaderBackup "$BDEV" --header-backup-file "$copy" || return 1

		if ! $SUDO cryptsetup luksConvertKey --batch-mode "${LIGHT_LOCK[@]}" --key-file "$BKEY" "$BDEV"; then
			[[ -n "$(key_slot "$BDEV" "$BKEY")" ]] && $SUDO rm -f "$copy"
			printf 'cryptsetup would not put the light lock on, the drive opens as before\n' >&2
			return 1
		fi

		slot="$(key_slot "$BDEV" "$BKEY")"
		if [[ -z "$slot" ]]; then
			printf 'the key file no longer opens the backup drive\n' >&2
			printf 'the old header is kept in %s; to put it back:\n' "$copy" >&2
			printf '  sudo cryptsetup luksHeaderRestore <backup partition> --header-backup-file %s\n' "$copy" >&2
			return 1
		fi
		$SUDO rm -f "$copy"
	fi

	prefer_slot "$BDEV" "$slot"
}

	# Ai - a file of root's, rewritten through a copy, and only when the copy
	#      has every line the old one had
rewrite_root_file() {
	local file=$1 mode=$2 prog=$3 tmp
	tmp="$(mktemp)"
	if ! $SUDO cat "$file" | awk "$prog" > "$tmp" \
		|| [[ "$(wc -l < "$tmp")" != "$($SUDO cat "$file" | wc -l)" ]]; then
		rm -f "$tmp"
		return 1
	fi
	$SUDO install -m "$mode" -o root -g root "$tmp" "$file"
	rm -f "$tmp"
}

	# Ai - noauto keeps it out of the start; the mount still opens it when a
	#      backup reaches for it, crypttab(5) says so
backup_noauto() {
	# shellcheck disable=SC2016  # an awk program, its $ are awk's
	rewrite_root_file /etc/crypttab 600 '
		$1 == "backup" && NF >= 3 && $4 !~ /(^|,)noauto(,|$)/ {
			$4 = ($4 == "" ? "noauto" : $4 ",noauto")
		}
		{ print }'
}

	# Ai - with automount, fstab's noauto changes nothing, systemd.mount(5);
	#      the automount waits for the first touch, the idle timeout unmounts
backup_automount() {
	$SUDO test -f /etc/fstab.bak-automount || $SUDO cp /etc/fstab /etc/fstab.bak-automount
	# shellcheck disable=SC2016  # an awk program, its $ are awk's
	rewrite_root_file /etc/fstab 644 '
		$1 !~ /^#/ && $2 == "/mnt/backup" && NF >= 4 {
			if ($4 !~ /(^|,)x-systemd\.automount(,|$)/)  $4 = $4 ",x-systemd.automount"
			if ($4 !~ /(^|,)x-systemd\.idle-timeout=/)    $4 = $4 ",x-systemd.idle-timeout=10min"
		}
		{ print }'
}

LOCK_DROPIN=/etc/systemd/system/systemd-cryptsetup@backup.service.d/lock-after-use.conf

if $SUDO test -f "$BKEY" && $SUDO grep -q '^backup[[:space:]]' /etc/crypttab; then
	BDEV="$(backup_dev)"

	if [[ -b "$BDEV" ]]; then
		if key_is_light "$BDEV" "$BKEY"; then
			note "backup drive key already light, and tried first"
		else
			soft "light lock on the backup drive's key" lighten_backup_key
		fi
	else
		flag "backup drive not attached, its key gets the light lock when this stage runs with it in"
	fi

	soft "drive stays shut at start"        backup_noauto
	soft "drive opens when a backup needs it" backup_automount

		# Ai - unmounting, by the idle timeout or by hand, passes a stop on to
		#      the unlock, so the drive is locked too, systemd.unit(5)
	$SUDO install -d "${LOCK_DROPIN%/*}"
	$SUDO tee "$LOCK_DROPIN" > /dev/null << 'EOF'
# rebuild: the drive locks again when it is unmounted, after 10 idle minutes
[Unit]
StopPropagatedFrom=mnt-backup.mount
EOF

	run "reload systemd" $SUDO systemctl daemon-reload

		# Ai - a mount made the old way comes off first, an automount cannot
		#      go on top of it; if a backup is using it, the switch happens at
		#      the next start instead
	if [[ "$(findmnt -n -o FSTYPE /mnt/backup 2>/dev/null | head -n1)" == btrfs ]]; then
		soft "take off the drive's old mount" $SUDO umount /mnt/backup
	fi
	if [[ -z "$(findmnt -n /mnt/backup 2>/dev/null)" ]] \
		&& systemctl is-active --quiet systemd-cryptsetup@backup.service; then
		soft "lock the drive until a backup needs it" $SUDO systemctl stop systemd-cryptsetup@backup.service
	fi

		# Ai - with nothing mounted, btrbk would copy 250 GB onto the system
		#      disk, an immutable folder refuses that, and the drive mounts
		#      over it as normal; only the bare folder, the automount would
		#      open the drive on the first touch
	if [[ -z "$(findmnt -n /mnt/backup 2>/dev/null)" ]]; then
		$SUDO chattr +i /mnt/backup
	fi

	soft "watch for a backup" $SUDO systemctl start mnt-backup.automount
fi


## Laptop

	# Ai - a laptop installed before 21 December 2026 had btrbk; it goes, with
	#      its timer and the config the install wrote; the home snapshots it
	#      made stay where they are until you delete them, they are your files
	#      as they were
if laptop; then
	if systemctl is-enabled --quiet btrbk.timer 2> /dev/null; then
		soft "stop btrbk's timer" $SUDO systemctl disable --now btrbk.timer
	fi
	if pacman -Qq btrbk &> /dev/null; then
		soft "remove btrbk" $SUDO pacman -Rns --noconfirm btrbk
	fi
	if grep -q 'rebuild managed' /etc/btrbk/btrbk.conf 2> /dev/null; then
		$SUDO rm -f /etc/btrbk/btrbk.conf
		note "btrbk's config removed"
	fi
	OLD_SNAPS=0
	if $SUDO test -d /mnt/data-root/.btrbk; then
		OLD_SNAPS="$($SUDO find /mnt/data-root/.btrbk -mindepth 1 -maxdepth 1 | wc -l)"
	fi
	if (( OLD_SNAPS > 0 )); then
		note "btrbk's $OLD_SNAPS old home snapshots are left in /mnt/data-root/.btrbk; to delete them: sudo btrfs subvolume delete /mnt/data-root/.btrbk/*"
	fi
fi


## Config

	# Ai - the PC only, from here to the end of Timer; left unindented, so the
	#      config below is written exactly as it reads
if ! laptop; then

	# Ai - the system disk's top, so the system itself is copied too; it is
	#      mounted only while a copy is made, by root alone, and nothing in
	#      it can run or act as another user: old points hold old programs
if ! grep -q '[[:space:]]/mnt/system-root[[:space:]]' /etc/fstab; then
	SYS_UUID="$($SUDO blkid -s UUID -o value /dev/mapper/cryptsystem)"
	[[ -n "$SYS_UUID" ]] || { printf 'no cryptsystem UUID\n' >&2; exit 1; }
	printf 'UUID=%s /mnt/system-root btrfs subvol=/,noatime,nosuid,nodev,noexec,noauto,nofail,x-systemd.automount,x-systemd.idle-timeout=2min 0 0\n' "$SYS_UUID" \
		| $SUDO tee -a /etc/fstab > /dev/null
	$SUDO install -d -m 700 /mnt/system-root
	run "reload systemd" $SUDO systemctl daemon-reload
fi
run "system disk opens for a copy" $SUDO systemctl start mnt-system\\x2droot.automount
$SUDO mkdir -p /mnt/system-root/.btrbk
$SUDO chmod 700 /mnt/system-root /mnt/system-root/.btrbk

	# Ai - is a copy being made right now
copying() { [[ "$(systemctl show -P ActiveState btrbk.service 2> /dev/null)" == activating ]]; }

	# Ai - the drive opens when it is touched, so touch it and look
drive_answers() {
	$SUDO ls /mnt/backup > /dev/null 2>&1 || return 1
	[[ "$(findmnt -n -o FSTYPE /mnt/backup | tail -n1)" == btrfs ]]
}

	# Ai - btrbk goes through its list without copying anything
	#      half of a copy counts as a fault there, exit 10: after a first copy
	#      that was cut off, or while one is being made, this stage stopped on
	#      every run (24 December 2026); what is left of a cut-off copy goes
	#      first, as before every nightly copy, and while one is being made
	#      only the snapshots are gone through
btrbk_reads() {
	if copying; then
		$SUDO btrbk -q -n snapshot
		return
	fi
	$SUDO btrbk -q clean || true
	$SUDO btrbk -q -n run
}

run "what btrbk copies" write_btrbk_conf
DRIVE=none
if grep -q '^  target ' /etc/btrbk/btrbk.conf; then
	note "copies go to the backup drive, the system too"
	DRIVE=there
	if ! drive_answers; then
		DRIVE=silent
		flag "the backup drive does not answer, so nothing is copied to it; connect it, then type: rebuild --only 50-bkp-net"
	fi
else
	note "no backup drive, snapshots stay on the data disk only"
fi

$SUDO mkdir -p /mnt/data-root/.btrbk

	# Ai - one command proves the newest home copy on the drive reads back
	#      the same as your files: sudo backup-check
run "backup check command" $SUDO install -m 755 "$REPO/scripts/backup-check.sh" /usr/local/bin/backup-check


	# Ai - one command for the copies, see scripts/backup.sh
run "backup command" $SUDO install -m 755 "$REPO/scripts/backup.sh" /usr/local/bin/backup
$SUDO install -D -m 755 "$REPO/scripts/outside.sh" /usr/local/lib/rebuild/outside.sh


## Alarm

	# Ai - however a copy ends, a note of it is written, and your session says
	#      so when it went wrong; in October 2026 21 nights in a row ended half
	#      done and nothing told you
	#      a half made copy goes first, and it waits for the unplugged drive
	#      it only uses the disk and processor when nothing else wants them
$SUDO install -d /etc/systemd/system/btrbk.service.d
$SUDO tee /etc/systemd/system/btrbk.service.d/rebuild.conf > /dev/null << 'EOF'
# rebuild: say how it ended, and stay out of the way
[Service]
ExecStartPre=/usr/bin/flock /run/lock/rebuild-outside.lock true
ExecStartPre=-/usr/bin/btrbk -q clean
ExecStopPost=/usr/local/bin/backup record last
Nice=19
IOSchedulingClass=idle
EOF

	# Ai - Back up now without the admin password: starting this one service,
	#      from your own seat, and nothing else
$SUDO install -d -m 750 -o root -g polkitd /etc/polkit-1/rules.d
$SUDO tee /etc/polkit-1/rules.d/50-rebuild-backup.rules > /dev/null << EOF
// rebuild: $USERNAME may start a backup without the admin password
polkit.addRule(function(action, subject) {
	if (action.id == "org.freedesktop.systemd1.manage-units"
		&& action.lookup("unit") == "btrbk.service"
		&& action.lookup("verb") == "start"
		&& subject.user == "$USERNAME" && subject.local) {
		return polkit.Result.YES;
	}
});
EOF
$SUDO chmod 644 /etc/polkit-1/rules.d/50-rebuild-backup.rules

mkdir -p "$HOME/.config/systemd/user"
cat > "$HOME/.config/systemd/user/rebuild-backup-tell.path" << 'EOF'
[Unit]
Description=Watch how the backups end

[Path]
PathChanged=/var/lib/rebuild-backup

[Install]
WantedBy=default.target
EOF
cat > "$HOME/.config/systemd/user/rebuild-backup-tell.service" << 'EOF'
[Unit]
Description=Say when a backup went wrong
After=graphical-session.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/backup tell

[Install]
WantedBy=graphical-session.target
EOF
$SUDO install -d -m 755 /var/lib/rebuild-backup
run "reload user systemd" systemctl --user daemon-reload
run "watch the backups" systemctl --user enable --now rebuild-backup-tell.path
run "look once at login" systemctl --user enable rebuild-backup-tell.service


## Unplugged drive

	# Ai - a USB drive that backup drive set up copies by itself when it is
	#      plugged in, from the backup drive's copies; the newest is always
	#      kept, with 4 weeks and 6 months behind it
$SUDO tee /etc/btrbk/outside.conf > /dev/null << 'EOF'
# rebuild managed: the copies on the drive you unplug
transaction_log            /var/log/btrbk-outside.log
timestamp_format           long
archive_preserve_min       latest
archive_preserve           4w 6m
EOF
$SUDO tee /etc/systemd/system/rebuild-outside.service > /dev/null << 'EOF'
[Unit]
Description=Renew the copy on the unplugged drive

[Service]
Type=oneshot
ExecStart=/usr/local/bin/backup plugged
Nice=19
IOSchedulingClass=idle
EOF
$SUDO tee /etc/udev/rules.d/70-rebuild-outside.rules > /dev/null << 'EOF'
# rebuild: a drive named outside was plugged in
ACTION=="add", SUBSYSTEM=="block", ENV{ID_PART_ENTRY_NAME}=="outside", TAG+="systemd", ENV{SYSTEMD_WANTS}+="rebuild-outside.service"
EOF
run "reload systemd" $SUDO systemctl daemon-reload
run "notice the unplugged drive" $SUDO udevadm control --reload


## Timer

	# Ai - without its drive btrbk cannot go through the list; that is said
	#      above, and the rest of this stage is still worth having
if [[ "$DRIVE" == silent ]]; then
	note "btrbk's list is not tried out, its drive is not there"
else
	run "dry run btrbk" btrbk_reads
fi

	# Ai - off at midnight, the copy is caught up at the next start; a few minutes
	#      later then, so it does not run in the middle of your login
$SUDO mkdir -p /etc/systemd/system/btrbk.timer.d
$SUDO tee /etc/systemd/system/btrbk.timer.d/50-rebuild.conf > /dev/null << 'EOF'
# rebuild: not in the middle of a login
[Timer]
RandomizedDelaySec=8min
AccuracySec=1min
EOF
$SUDO systemctl daemon-reload
run "enable daily snapshots" $SUDO systemctl enable --now btrbk.timer

	# Ai - a copy nobody ever read back is a hope, so once a month the computer
	#      reads 200 of your files back from it and compares them. A test that
	#      fails is said like a failed copy; you can run it yourself:
	#      backup check, which then also writes down how it went
$SUDO tee /etc/systemd/system/rebuild-backup-check.service > /dev/null << 'EOF'
[Unit]
Description=Read files back from the backup and compare them
After=btrbk.service

[Service]
Type=oneshot
Environment=CHECK_FILES=200
ExecStart=/usr/local/bin/backup-check
Nice=19
IOSchedulingClass=idle
EOF
$SUDO tee /etc/systemd/system/rebuild-backup-check.timer > /dev/null << 'EOF'
[Unit]
Description=The monthly backup test

[Timer]
OnCalendar=monthly
RandomizedDelaySec=6h
Persistent=true

[Install]
WantedBy=timers.target
EOF
run "reload systemd" $SUDO systemctl daemon-reload
run "enable the monthly backup test" $SUDO systemctl enable --now rebuild-backup-check.timer

	# Ai - one real run now, so the first undo point for /home exists today
	#      and the health report does not call backups broken on day one
	#      only until this system made one that ended well, the timer makes
	#      the rest; on a kept data disk the old ones are there, but not this
	#      system's, and its own log is what the health check reads
if $SUDO test -s /var/lib/rebuild-backup/last-ok; then
	note "the copies are already being made"
else
	if [[ "$DRIVE" == there ]]; then
		note "everything that is not on the backup drive yet is copied now, with a lot of"
		note "files that can take an hour; leave it running, later copies are quick"
	fi
		# Ai - a drive that does not answer is waited for 90 s at each area,
		#      twice; the undo points on the data disk need no drive, and with
		#      --preserve btrbk never asks for it
	if [[ "$DRIVE" == silent ]]; then
		soft "first undo points" $SUDO btrbk -q snapshot --preserve
	else
		soft "first copy" $SUDO systemctl start btrbk.service
	fi
fi

fi	# the PC only, from Config



#    Homerewind


section "Homerewind"

	# Ai - your home folder gets rewind points too, for modding (Cam, 8
	#      December 2026): Btrfs Assistant makes one with a click, and brings
	#      back one folder or the whole of home
	#      they sit in @home-snapshots, beside @home at the data disk's top, as
	#      the system's sit in @snapshots: bringing back all of home swaps @home
	#      for a copy, and they stay where they are
	#      no hourly ones, btrbk already takes one a day (Homesnaps); the
	#      laptop has no btrbk, so Snapper keeps one a day itself, 14 days and
	#      8 weeks, as btrbk kept them (Retention)


## Config

if [[ -f /etc/snapper/configs/home ]]; then
	note "home config already present"
else
	mountpoint -q /home/.snapshots && $SUDO umount /home/.snapshots
		# Ai - only an empty folder is cleared for snapper, rewind points
		#      already there are never deleted here
	if [[ -e /home/.snapshots ]] && ! $SUDO rmdir /home/.snapshots 2> /dev/null; then
		printf '/home/.snapshots is not empty, look at it before running this again\n' >&2
		exit 1
	fi
	run "create home config" $SUDO snapper -c home create-config /home
		# Ai - snapper makes a nested .snapshots, we want the sibling instead
	soft "remove nested subvol" $SUDO btrfs subvolume delete /home/.snapshots
	$SUDO mkdir -p /home/.snapshots
fi

[[ -d /mnt/data-root/@home-snapshots ]] \
	|| run "create @home-snapshots" $SUDO btrfs subvolume create /mnt/data-root/@home-snapshots


## Fstab

if grep -Eq '^[^#]*[[:space:]]/home/\.snapshots[[:space:]]' /etc/fstab; then
	note "/home/.snapshots already in fstab"
else
	DATA_UUID="$($SUDO blkid -s UUID -o value /dev/mapper/cryptdata)"
	[[ -n "$DATA_UUID" ]] || { printf 'no cryptdata UUID\n' >&2; exit 1; }

	$SUDO cp /etc/fstab /etc/fstab.bak-homerewind

	printf 'UUID=%s /home/.snapshots btrfs subvol=@home-snapshots,compress=zstd:1,noatime 0 0\n' "$DATA_UUID" \
		| $SUDO tee -a /etc/fstab > /dev/null

	note "added /home/.snapshots, backup at /etc/fstab.bak-homerewind"
fi

	# Ai - every btrfs mount by name, so bringing back all of home lands and
	#      Btrfs Assistant's warning about mounting by id goes, see fstab_by_name
if ! fstab_all_named /etc/fstab; then
	$SUDO cp /etc/fstab /etc/fstab.bak-byname
	fstab_by_name /etc/fstab
	note "btrfs mounts by name now, backup at /etc/fstab.bak-byname"
fi

run "reload systemd" $SUDO systemctl daemon-reload

mountpoint -q /home/.snapshots || $SUDO mount /home/.snapshots

contains "$(capture findmnt -no SOURCE /home/.snapshots)" "[/@home-snapshots]" \
	|| { printf '/home/.snapshots is not @home-snapshots\n' >&2; exit 1; }

$SUDO chmod 750 /home/.snapshots
$SUDO chown root:wheel /home/.snapshots


## Retention

	# Ai - 40 kept, 20 while the data disk is under 20% free (Cam): above 40
	#      the oldest go; under 20% free the oldest go, down to 20, until the
	#      disk is 20% free again (FREE_LIMIT);
	#      snapper's cleanup.cc runs that pass with or without quota, and
	#      only its other pass, the snapshots' own space, needs quota, so the
	#      daily cleanup says "quota not working", which is harmless
	#      in the everyday VM on 8 December 2026, 17 system rewind points held
	#      0.84 GB beyond the live system; one holds only what changes after it
	#      the laptop's rewind point a day: the timer makes one each hour, and
	#      Snapper's cleanup, also hourly, keeps the day's first for 14 days
	#      and the week's first for 8 weeks, as btrbk kept them on the PC
HOME_TIMELINE=(TIMELINE_CREATE=no)
if laptop; then
	HOME_TIMELINE=(TIMELINE_CREATE=yes TIMELINE_CLEANUP=yes
		TIMELINE_LIMIT_HOURLY=0 TIMELINE_LIMIT_DAILY=14 TIMELINE_LIMIT_WEEKLY=8
		TIMELINE_LIMIT_MONTHLY=0 TIMELINE_LIMIT_QUARTERLY=0 TIMELINE_LIMIT_YEARLY=0)
fi
run "set home retention" $SUDO snapper -c home set-config \
	"${HOME_TIMELINE[@]}" \
	NUMBER_CLEANUP=yes \
	NUMBER_LIMIT=20-40 \
	NUMBER_LIMIT_IMPORTANT=10 \
	FREE_LIMIT=0.2 \
	ALLOW_GROUPS=wheel \
	SYNC_ACL=yes

	# Ai - on the laptop the hourly timer catches up after a start, as btrbk's
	#      did: off for days, it has today's rewind point a moment after it
	#      starts, before the health check looks 10 minutes in
TL_CATCH=/etc/systemd/system/snapper-timeline.timer.d/50-rebuild-catch-up.conf
if laptop && ! grep -qx 'Persistent=true' "$TL_CATCH" 2> /dev/null; then
	$SUDO install -d "${TL_CATCH%/*}"
	printf '[Timer]\nPersistent=true\n' | $SUDO tee "$TL_CATCH" > /dev/null
	run "reload systemd" $SUDO systemctl daemon-reload
fi

	# Ai - the laptop's first home rewind point now, so there is one today and
	#      the health check does not call it missing before the hour comes
if laptop && ! grep -q timeline <<< "$(capture $SUDO snapper -c home list --columns cleanup)"; then
	soft "first home rewind point" $SUDO snapper -c home create -c timeline -d "first, from the install"
fi


## Window

	# Ai - Btrfs Assistant finds a sibling snapshot folder by itself only for
	#      the system's /.snapshots; home's needs a line in its Subvol-Mapping,
	#      in the form its own file shows, or Browse/Restore leaves home out
	#      (Cam, 8 December 2026); pacman keeps the file through updates, it is
	#      one of the package's backup files, a new default lands as .pacnew
BA_CONF=/etc/btrfs-assistant.conf
DATA_FS="$(capture findmnt -no UUID /home)"
BA_LINE="home = \"@home-snapshots,@home,$DATA_FS\""
[[ -n "$DATA_FS" && -f "$BA_CONF" ]] \
	|| { printf 'no data disk UUID or no %s\n' "$BA_CONF" >&2; exit 1; }
if grep -Fqx "$BA_LINE" "$BA_CONF"; then
	note "home already mapped in Btrfs Assistant"
else
	$SUDO sed -i '/^[[:space:]]*home[[:space:]]*=/d' "$BA_CONF"
	if grep -q '^\[Subvol-Mapping\]' "$BA_CONF"; then
		$SUDO sed -i "/^\[Subvol-Mapping\]/a $BA_LINE" "$BA_CONF"
	else
		printf '\n[Subvol-Mapping]\n%s\n' "$BA_LINE" | $SUDO tee -a "$BA_CONF" > /dev/null
	fi
	note "home's rewind points shown in Btrfs Assistant"
fi

## Rules

	# Ai - a rewind point made with Btrfs Assistant's New has no cleanup rule
	#      and would never go; rewind-rules gives each new one the number rule,
	#      a moment after it appears and again before snapper's daily cleanup
$SUDO install -m 755 "$SCRIPTS/rewind-rules.sh" /usr/local/bin/rewind-rules

$SUDO tee /etc/systemd/system/rewind-rules.service > /dev/null << 'EOF'
[Unit]
Description=Give new rewind points their cleanup rule

[Service]
Type=oneshot
ExecStartPre=/usr/bin/sleep 2
ExecStart=/usr/local/bin/rewind-rules
EOF

$SUDO tee /etc/systemd/system/rewind-rules.path > /dev/null << 'EOF'
[Unit]
Description=Watch for new rewind points

[Path]
PathChanged=/.snapshots
PathChanged=/home/.snapshots

[Install]
WantedBy=multi-user.target
EOF

$SUDO mkdir -p /etc/systemd/system/snapper-cleanup.service.d
$SUDO tee /etc/systemd/system/snapper-cleanup.service.d/rewind-rules.conf > /dev/null << 'EOF'
[Service]
ExecStartPre=/usr/local/bin/rewind-rules
EOF

run "reload systemd"       $SUDO systemctl daemon-reload
run "enable rules watcher" $SUDO systemctl enable --now rewind-rules.path
soft "rules now"           $SUDO /usr/local/bin/rewind-rules



#    Verify


section "Verify"

check "resolved active"    systemctl is-active --quiet systemd-resolved
check "dns resolves"       resolves
check "no home network names" no_lan_names
laptop || check "can be woken from afar" sh -c "NetworkManager --print-config | grep -qx 'ethernet.wake-on-lan=64'"
	# Ai - sshd checks its settings only with host keys, which the laptop,
	#      taking no logins, never makes
if laptop; then
	check "sshd off"           sh -c '! systemctl is-active --quiet sshd'
	check "ssh keys only, set" test -f /etc/ssh/sshd_config.d/10-harden.conf
else
	check "sshd config valid"  $SUDO sshd -t
	check "sshd active"        systemctl is-active --quiet sshd
	check "ssh keys only"      sh -c "$SUDO sshd -T | grep -qix 'passwordauthentication no'"
	check "ssh no pam typing"  sh -c "$SUDO sshd -T | grep -qix 'kbdinteractiveauthentication no'"
fi
check "snapper config"     test -f /etc/snapper/configs/root
check "snapshots mounted"  mountpoint -q /.snapshots
check "snapshots sibling"  sh -c 'findmnt -no SOURCE /.snapshots | grep -q "@snapshots"'
check "snapshots listable" sh -c 'snapper -c root list > /dev/null'
check "timeline timer"     systemctl is-enabled --quiet snapper-timeline.timer
check "rewind window"      test -f /usr/share/applications/btrfs-assistant.desktop
check "data root mounted"  mountpoint -q /mnt/data-root
if laptop; then
	check "no btrbk"           sh -c '! pacman -Qq btrbk > /dev/null 2>&1'
	check "home rewind daily"  sh -c "$SUDO grep -qx 'TIMELINE_CREATE=\"yes\"' /etc/snapper/configs/home"
	check "it catches up"      sh -c '[ "$(systemctl show -p Persistent --value snapper-timeline.timer)" = yes ]'
else
	check "btrbk timer"        systemctl is-enabled --quiet btrbk.timer
	[[ "$DRIVE" == silent ]] || check "btrbk's list reads" btrbk_reads
	check "backup command"     test -x /usr/local/bin/backup
	check "monthly backup test" systemctl is-enabled --quiet rebuild-backup-check.timer
	check "backup alarm"       systemctl --user is-enabled --quiet rebuild-backup-tell.path
fi
check "menu starts alone"  menu_starts
if [[ "$SNAPBOOT" == yes ]]; then
	check "rewind points can write" sh -c "$SUDO lsinitcpio /boot/initramfs-linux.img | grep -c systemd-volatile-root > /dev/null"
	check "no updates in there" test -f /etc/pacman.d/hooks/00-rebuild-rewind.hook
	check "no leftover lock"   grep -qs '^r! /var/lib/pacman/db.lck' /etc/tmpfiles.d/rebuild-pacman-lock.conf
	check "menu waits its turn" grep -qx "COMMANDS_AFTER_SAVE=\"$MENU_AFTER\"" /etc/default/limine
fi
check "no stray conf"      sh -c '! test -f /boot/EFI/limine/limine.conf'
check "fstab / by name"    fstab_root_named /etc/fstab
check "fstab all by name"  fstab_all_named /etc/fstab
check "home rewind config" test -f /etc/snapper/configs/home
check "home rewind sibling" sh -c 'findmnt -no SOURCE /home/.snapshots | grep -q "@home-snapshots"'
check "home rewind listable" sh -c 'snapper -c home list > /dev/null'
check "home in rewind window" grep -q '^home = "@home-snapshots,@home,' /etc/btrfs-assistant.conf
check "rules watcher"      systemctl is-enabled --quiet rewind-rules.path
check "rules before cleanup" test -f /etc/systemd/system/snapper-cleanup.service.d/rewind-rules.conf

if $SUDO test -f "$BKEY"; then
	BDEV="$(backup_dev)"
	backup_shut_at_start() {
		$SUDO cat /etc/crypttab | awk '$1 == "backup" && $4 ~ /(^|,)noauto(,|$)/ { f = 1 } END { exit !f }'
	}
	if [[ -b "$BDEV" ]]; then
		check "backup key light"   key_is_light "$BDEV" "$BKEY"
	else
		warn  "backup key light"   false
	fi
	check "backup shut at start" backup_shut_at_start
	check "backup on demand"     systemctl is-active --quiet mnt-backup.automount
	check "backup locks after"   test -f "$LOCK_DROPIN"
fi

	# Ai - entries three slashes deep are the snapshot entries themselves
snapshot_entries() {
	local n
	n="$(grep -Ec '^[[:space:]]*///' /boot/limine.conf || true)"
	(( ${n:-0} > 0 ))
}

if [[ "$SNAPBOOT" == yes ]]; then
	check "approved version" sh -c "pacman -Q limine-snapper-sync | grep -qx 'limine-snapper-sync $LSS_VER'"
	check "version held"     grep -Eq '^IgnorePkg.*\blimine-snapper-sync\b' /etc/pacman.conf
	check "snapshot folder"  grep -Eq '^[[:space:]]*//[+]?Snapshots' /boot/limine.conf
	warn  "snapshot entries" snapshot_entries
	warn  "sync watcher"     systemctl is-active --quiet limine-snapper-sync.service
	warn  "restore tool"     command -v limine-snapper-restore
	check "rewind check"     test -x /usr/local/bin/rewind-check
	check "check after update" test -f /etc/pacman.d/hooks/zzz-rewind-check.hook
	check "daily check"      systemctl is-enabled --quiet rewind-check.timer
	check "notice watching"  test -L "$HOME/.config/systemd/user/default.target.wants/rewind-notice.path"
	check "newest in menu"   $SUDO /usr/local/bin/rewind-check
fi

verify_done

stage_done



#    End


section "End"

printf '  Backups and networking configured.\n'
if laptop; then
	printf '  To bring back a file:  Btrfs Assistant, home\n\n'
else
	printf '  To bring back a file:  Btrfs Assistant, or copy it out of /mnt/data-root/.btrbk\n\n'
fi
