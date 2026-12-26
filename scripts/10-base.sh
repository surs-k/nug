#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

retry online

[[ "$HOSTNAME" != CHANGEME ]] || { printf 'No hostname in %s\n' "$CONFIG" >&2; exit 1; }
[[ "$USERNAME" != CHANGEME ]] || { printf 'No username in %s\n' "$CONFIG" >&2; exit 1; }



#    Pacman


section "Pacman"


## Display

	# Ai - colour and parallel downloads make the install bars readable
$SUDO sed -i 's/^#Color$/Color/'                          /etc/pacman.conf
$SUDO sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 5/' /etc/pacman.conf

grep -q '^Color'            /etc/pacman.conf || printf 'Color\n'            | $SUDO tee -a /etc/pacman.conf > /dev/null
grep -q '^ParallelDownloads' /etc/pacman.conf || printf 'ParallelDownloads = 5\n' | $SUDO tee -a /etc/pacman.conf > /dev/null


## Sync

pac archlinux-keyring

run "full system upgrade" $SUDO pacman -Syu --noconfirm



#    Host


section "Host"

	# Ai - this stage runs on the real booted system, where hostnamectl works
	#      properly, so it is also the place that can repair a bad hostname

CURRENT="$(capture hostnamectl --static)"

if [[ "$CURRENT" == "$HOSTNAME" ]]; then
	note "hostname already $HOSTNAME"
else
	run "set hostname" $SUDO hostnamectl --static set-hostname "$HOSTNAME"

	printf '%s\n' "$HOSTNAME" | $SUDO tee /etc/hostname > /dev/null

	$SUDO tee /etc/hosts > /dev/null << EOF
127.0.0.1   localhost
::1         localhost
127.0.1.1   $HOSTNAME.localdomain $HOSTNAME
EOF

	note "hostname set to $HOSTNAME"
fi



#    Locale


section "Locale"

$SUDO sed -i "s/^#\($LOCALE\)/\1/" /etc/locale.gen

run "generate locale" $SUDO locale-gen

	# Ai - capture then match, a pipeline into grep -q can take SIGPIPE
LOCALES="$(capture locale -a)"

contains "$LOCALES" "en_US.utf8" || { printf 'Locale not generated\n' >&2; exit 1; }

printf 'LANG=%s\n'   "$LOCALE" | $SUDO tee /etc/locale.conf   > /dev/null
printf 'KEYMAP=%s\n' "$KEYMAP" | $SUDO tee /etc/vconsole.conf > /dev/null



#    Time


section "Time"

run "set timezone" $SUDO ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime

run "sync hardware clock" $SUDO hwclock --systohc

run "enable ntp" $SUDO timedatectl set-ntp true



#    Boot


section "Boot"

	# Ai - limine reads the directory holding its own efi binary before /boot,
	#      so a stray limine.conf beside the binary silently wins
	#      limine-snapper-sync rewrites /boot/limine.conf on every snapshot, so
	#      the menu is re-checked by a hook after every save instead of by hand


## Stray

for c in /boot/EFI/limine/limine.conf /boot/EFI/BOOT/limine.conf /boot/limine/limine.conf; do
	if [[ -f "$c" ]]; then
		$SUDO mv "$c" "$c.disabled"
		flag "moved $c aside, it outranked /boot/limine.conf"
	fi
done


## Cmdline

	# Ai - installs made before v7.0 wrote subvol=@, the snapshot tool only
	#      recognises subvol=/@, both mount the same thing
if grep -Eq 'rootflags=subvol=@([[:space:]]|$)' /etc/kernel/cmdline; then
	$SUDO sed -i -E 's#rootflags=subvol=@([[:space:]]|$)#rootflags=subvol=/@\1#' /etc/kernel/cmdline
	note "root subvolume now written as /@ in /etc/kernel/cmdline"
fi


## Fstab

	# Ai - same repair as iso.sh makes on a fresh install, see Fstab in 00-lib
if ! fstab_root_named /etc/fstab; then
	$SUDO cp /etc/fstab /etc/fstab.pre-v7.0
	fstab_root_by_name /etc/fstab
	note "/ in fstab now mounts by name only, old copy at /etc/fstab.pre-v7.0"
fi


## Enforcer

	# Ai - the same file iso.sh used to write the menu, now installed for good
	#      the snapshot tool runs it after every save, and so does 20-desktop
	#      after it changes the cmdline
$SUDO install -m 755 "$SCRIPTS/limine-header-fix.sh" /usr/local/bin/limine-header-fix
$SUDO install -m 755 "$SCRIPTS/seal.sh" /usr/local/bin/seal

	# Ai - only created when missing, a choice made later with --flat or
	#      --timeout is never overwritten by a rerun
if [[ ! -f /etc/rebuild-boot.conf ]]; then
	printf 'BOOT_MODE=nested\nBOOT_TIMEOUT=%s\n' "$LIMINE_TIMEOUT" \
		| $SUDO tee /etc/rebuild-boot.conf > /dev/null
fi


## Apply

	# Ai - also converts an older flat menu to the nested shape, and keeps
	#      any snapshot entries already in it
run "write boot menu" $SUDO /usr/local/bin/limine-header-fix


## Seal

	# Ai - the boot seal stays off until you turn it on by hand: sudo seal on
	#      on your PC that is a day you choose, after the USB rescue card is
	#      tested; the hands off VM test turns it on here, so every full test
	#      runs sealed from here on, through every update and the restart
	#      a VM on the plain firmware has no Secure Boot, and stays unsealed
if auto; then
	SETUP_MODE="$(od -An -tu1 -j4 -N1 /sys/firmware/efi/efivars/SetupMode-8be4df61-93ca-11d2-aa0d-00e098032b8c 2> /dev/null | tr -d ' ')"
	if [[ "$SETUP_MODE" == 1 ]]; then
		run "turn the seal on (test VM)" $SUDO /usr/local/bin/seal on --yes
	elif grep -qs '^BOOT_SEAL=on$' /etc/rebuild-boot.conf; then
		note "the seal is on"
	else
		note "this VM's firmware is not in setup mode, the seal stays off"
	fi
fi



#    Swap


section "Swap"

$SUDO tee /etc/systemd/zram-generator.conf > /dev/null << 'EOF'
[zram0]
zram-size = min(ram / 2, 8192)
compression-algorithm = zstd
EOF

	# Ai - swap in RAM behaves nothing like swap on a disk
	#      the defaults are tuned for a spinning disk and leave zram unused
	#      these are the values Pop_OS ships and the Arch wiki documents
$SUDO tee /etc/sysctl.d/99-zram.conf > /dev/null << 'EOF'
vm.swappiness = 180
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
vm.page-cluster = 0
EOF

run "apply swap tuning" $SUDO sysctl --system

	# Ai - Arch's kernel comes with zswap switched on, a second compressor in
	#      front of the swap. With zram behind it everything gets compressed
	#      twice once memory is tight, so the Arch wiki says to switch it off
	#      https://wiki.archlinux.org/title/Zram
printf 'w /sys/module/zswap/parameters/enabled - - - - N\n' | $SUDO tee /etc/tmpfiles.d/60-rebuild-zswap.conf > /dev/null
soft "one compressor for the swap" $SUDO systemd-tmpfiles --create /etc/tmpfiles.d/60-rebuild-zswap.conf

run "reload systemd" $SUDO systemctl daemon-reload



#    Unlock


section "Unlock"

	# Ai - enrolment already happened during the install, where the passphrase
	#      was in hand, so this only reports the outcome and never prompts

SB="$(capture bootctl status)"

if contains "$SB" "Secure Boot: enabled"; then
	note "Secure Boot is on, PCR 7 is meaningful"
else
	note "Secure Boot is off, TPM unlock is convenience only"
fi

ENROLLED="$(capture $SUDO cryptsetup luksDump /dev/disk/by-partlabel/cryptsystem)"
ENROLLED_JSON="$(capture $SUDO cryptsetup luksDump --dump-json-metadata /dev/disk/by-partlabel/cryptsystem)"

if grep -qE '"tpm2-pin": *true' <<< "$ENROLLED_JSON"; then
	note "the chip opens the disk with your PIN"
elif contains "$ENROLLED" "systemd-tpm2"; then
	flag "the chip opens the disk without a PIN, pair it again with one:"
	flag "sudo systemd-cryptenroll --wipe-slot=tpm2 --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes /dev/disk/by-partlabel/cryptsystem"
elif [[ ! -e /dev/tpmrm0 ]]; then
	flag "no TPM device on this machine, the passphrase is required at boot"
else
	flag "the chip is not paired, the spare passphrase is asked at every start"
	flag "to pair it with your PIN: sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes /dev/disk/by-partlabel/cryptsystem"
fi



#    Update


section "Update"

	# Ai - one command that refreshes the repo without ever hitting the
	#      "local changes would be overwritten" wall
	#      the repo is the source of truth, so local edits make way; they are
	#      kept in git's stash, and commits that were never pushed on a branch
	#      of their own, and it says so

$SUDO tee /usr/local/bin/rebuild-update > /dev/null << 'EOF'
#!/usr/bin/env bash
set -euo pipefail

REPO="$HOME/rebuild"

cd "$REPO"

	# Ai - the executable bit counts as a change to git, so ignore modes
git config core.fileMode false

git fetch origin

BRANCH="$(git rev-parse --abbrev-ref HEAD)"
WAS="$(git rev-parse HEAD)"
NOW="$(date +%F-%H%M)"

if [[ -n "$(git log --oneline "origin/$BRANCH..HEAD")" ]]; then
	git branch "before-update-$NOW"
	printf '\nCommits that were never pushed are kept on the branch before-update-%s\n' "$NOW"
fi

if [[ -n "$(git status --porcelain)" ]]; then
	git -c user.name=rebuild -c user.email=rebuild@localhost \
		stash push --quiet --include-untracked --message "before rebuild-update $NOW"
	printf '\nYour own edits are kept, bring them back with:  git -C ~/rebuild stash pop\n'
fi

	# Ai - match the remote exactly
git reset --quiet --hard "origin/$BRANCH"

find . -name '*.sh' -exec chmod +x {} +

printf '\nUpdated to %s\n' "$(git rev-parse --short HEAD)"

	# Ai - a stage that is done is not run again by plain rebuild, so the ones
	#      that changed are named; a helper or a settings file belongs to the
	#      stage that puts it on the machine
	#      what this machine left out does nothing when it runs, so it is not
	#      named; asking for 36-away by name would even turn it on (run.sh)
has() { grep -qsx -- "$1" ~/.install-config; }
unused() {
	case "$1" in
		25-shell)       [[ ! -f /usr/share/wayland-sessions/dream.desktop ]] ;;
		35-tailnet)     has WANT_TAILSCALE=no ;;
		36-away)        ! has WANT_AWAY=yes ;;
		40-virt)        has MACHINE=laptop ;;
		70-docker)      has WANT_DOCKER=no ;;
		80-remote)      has WANT_SUNSHINE=no ;;
		85-connections) has WANT_WATCH=no ;;
		*)              return 1 ;;
	esac
}

SHARED=0
CHANGED=" "
while IFS= read -r f; do
	case "$f" in
		dream/*)                                      CHANGED+="25-shell " ;;
		scripts/00-lib.sh)                            SHARED=1 ;;
		scripts/limine-header-fix.sh|scripts/seal.sh) CHANGED+="10-base " ;;
		configs/versions.conf)                        CHANGED+="25-shell 40-virt 70-docker " ;;
		scripts/throwaway.sh)                         CHANGED+="40-virt " ;;
		scripts/chip-check.sh)                        CHANGED+="30-security " ;;
		scripts/rewind-check.sh|scripts/rewind-rules.sh) CHANGED+="50-bkp-net " ;;
		scripts/backup*.sh|scripts/outside.sh)        CHANGED+="50-bkp-net " ;;
			# Ai - given once, a later one never reaches the machine
		configs/zshrc)                                ;;
		configs/*)                                    CHANGED+="60-uprefs " ;;
		scripts/stack.sh|scripts/comfyui*.sh|stacks/*) CHANGED+="70-docker " ;;
		scripts/remote.sh)                            CHANGED+="80-remote " ;;
		scripts/pc.sh)                                CHANGED+="36-away " ;;
		scripts/[1-9][0-9]-*.sh)                      f="${f#scripts/}"; CHANGED+="${f%.sh} " ;;
	esac
done <<< "$(git diff --name-only "$WAS" HEAD)"

	# Ai - in the order they run, as one command
RERUN=""
while read -r st; do
	[[ -n "$st" && "$CHANGED" == *" $st "* ]] || continue
	unused "$st" || RERUN+=" $st"
done <<< "$(sed -n '/^STAGES=(/,/^)/p' scripts/run.sh | grep -oE '[1-9][0-9]-[a-z-]+')"

if [[ -n "$RERUN" ]]; then
	printf 'What changed gets onto this machine with:\n\n  rebuild --only%s\n\n' "$RERUN"
elif (( SHARED )); then
	printf 'Only the part all stages share changed, it counts from the next stage you run.\n\n'
else
	printf 'No stage changed. Stages not done yet:  rebuild\n\n'
fi
EOF

$SUDO chmod 755 /usr/local/bin/rebuild-update


## Command

	# Ai - one word from anywhere, no cd and no executable bit to care about
$SUDO tee /usr/local/bin/rebuild > /dev/null << 'EOF'
#!/usr/bin/env bash
exec bash "$HOME/rebuild/scripts/run.sh" "$@"
EOF

$SUDO chmod 755 /usr/local/bin/rebuild

if [[ -d "$HOME/rebuild/.git" ]]; then
	soft "let git ignore file modes" git -C "$HOME/rebuild" config core.fileMode false
fi



#    Yay


section "Yay"

	# Ai - yay builds every AUR package after it, so its own recipe is pinned
	#      the way limine-snapper-sync's is: the AUR commit, and the fingerprint
	#      of its PKGBUILD, which holds the fingerprint of yay's download, so a
	#      changed recipe or download stops here instead of being built
	#      13.1.0-1, the AUR's newest on 20 December 2026; move it on purpose
	#      once a VM run passes on the new one
YAY_VER=13.1.0-1
YAY_COMMIT=a2812a593d4017a657bbedf98761db78072b5e4c
YAY_RECIPE_SHA=62756f781697fae06bfa6edbc3b8b0b04b3bf3f579bd8d5d99512074009f1a26

if command -v yay > /dev/null; then
	note "yay already installed"
else
	pac git base-devel

	YAYDIR="$(mktemp -d)"

	run "clone yay-bin" limited download yay-bin \
		git clone -q https://aur.archlinux.org/yay-bin.git "$YAYDIR"

	run "pick yay-bin $YAY_VER" git -C "$YAYDIR" -c advice.detachedHead=false checkout -q "$YAY_COMMIT"

	run "check its recipe" sh -c "printf '%s  %s\n' '$YAY_RECIPE_SHA' '$YAYDIR/PKGBUILD' | sha256sum -c --quiet"

		# Ai - makepkg only builds here, it never calls sudo itself
		#      its own sudo call asked for the password again mid stage, so the
		#      install goes through the sudo this stage already unlocked
		#      package work is visible anyway, so the build stays in the foreground
	printf '\n  building yay-bin, this takes a minute\n\n'

	( cd "$YAYDIR" && limited build yay-bin makepkg --noconfirm )

	run "install yay-bin" bash -c "$SUDO pacman -U --noconfirm $YAYDIR/yay-bin-*.pkg.tar.zst"

	rm -rf "$YAYDIR"
fi



#    Verify


section "Verify"

check "hostname set"     sh -c "test \"\$(hostnamectl --static)\" = \"$HOSTNAME\""
check "locale built"     says 'en_US\.utf8' locale -a
check "zram config"      test -f /etc/systemd/zram-generator.conf
check "swap tuning"      test -f /etc/sysctl.d/99-zram.conf
warn  "one compressor"   sh -c '! grep -q Y /sys/module/zswap/parameters/enabled'
check "no stray conf"    sh -c '! test -f /boot/EFI/limine/limine.conf'
check "menu starts alone" menu_starts
check "cmdline names /@" grep -q 'rootflags=subvol=/@' /etc/kernel/cmdline
check "fstab / by name"  fstab_root_named /etc/fstab
check "deploy hook"      test -f /etc/pacman.d/hooks/99-limine-deploy.hook
check "menu tool"        test -x /usr/local/bin/limine-header-fix
check "seal command"     test -x /usr/local/bin/seal
check "yay present"      command -v yay
check "update helper"    test -x /usr/local/bin/rebuild-update
check "rebuild command"  test -x /usr/local/bin/rebuild

warn  "tpm2 enrolled"    says systemd-tpm2 $SUDO cryptsetup luksDump /dev/disk/by-partlabel/cryptsystem

verify_done

stage_done



#    End


section "End"

printf '  Base system configured.\n\n'
