#!/usr/bin/env bash

	# Ai - seal
	#      the boot seal: the firmware starts only a Limine signed with your
	#      own key, and Limine starts only the menu and the boot files whose
	#      fingerprints it carries; a boot file changed while the PC was off
	#      is refused before it can ask for your PIN, so the chip never opens
	#      the disk for it
	#      10-base installs it as /usr/local/bin/seal; limine-header-fix does
	#      the fingerprints and the signing, this turns the seal on and off
	#
	#      seal          where things stand, any user can ask
	#      seal on       turn it on, once, with the firmware in setup mode
	#      seal again    redo the fingerprints and the signature now; hooks do
	#                    this by themselves after every update, every new
	#                    rewind point and every new initramfs
	#      seal off      back to no seal, once the firmware's keys are cleared
	#
	#      on your PC it goes on by hand, on a day you choose, after the USB
	#      rescue card is tested; the hands off VM test turns it on itself
	#      at the next start the chip sees a new Secure Boot state (PCR 7),
	#      so the spare passphrase is asked once, then the re-pair question
	#      the keys stay in /var/lib/sbctl on the encrypted disk, never printed

set -uo pipefail

FIX=/usr/local/bin/limine-header-fix
SETTINGS=/etc/rebuild-boot.conf
SEAL_DIR=/var/lib/rebuild/seal
EFIVARS=/sys/firmware/efi/efivars
	# Ai - the UEFI standard's name for its own variables, the same on every PC
GLOBAL=8be4df61-93ca-11d2-aa0d-00e098032b8c
	# Ai - the snapshot tool's lock for the ESP, so a snapshot sync and a
	#      reseal never write at the same moment
ESP_LOCK=/run/lock/boot-partition.lock

PAC_HOOK=/etc/pacman.d/hooks/zzz-rebuild-seal.hook
DEPLOY_HOOK=/etc/pacman.d/hooks/99-limine-deploy.hook
POST_HOOK=/etc/initcpio/post/rebuild-seal
SBCTL_POST=/etc/initcpio/post/sbctl


#    Helpers


usage() {
	cat << 'EOF'

  seal          where things stand
  seal on       turn the boot seal on, with the firmware in setup mode
  seal again    redo the fingerprints and the signature now
  seal off      back to no seal, once the firmware's keys are cleared

EOF
}

die() { printf '\n  %s\n\n' "$*" >&2; exit 1; }

	# Ai - one byte of a firmware variable, 1 or 0, nothing when it is missing
efivar() {
	local f="$EFIVARS/$1-$GLOBAL"
	[[ -r "$f" ]] && od -An -tu1 -j4 -N1 "$f" | tr -d ' '
}

sealed() { grep -qs '^BOOT_SEAL=on$' "$SETTINGS"; }

	# Ai - only this script ever writes BOOT_SEAL
set_seal() {
	local tmp
	tmp="$(mktemp "$SETTINGS.XXXXXX")" || return 1
	grep -v '^BOOT_SEAL=' "$SETTINGS" > "$tmp"
	[[ "$1" == on ]] && printf 'BOOT_SEAL=on\n' >> "$tmp"
	chmod 644 "$tmp"
	mv -f "$tmp" "$SETTINGS"
}


#    Hooks


write_hooks() {
	mkdir -p /etc/pacman.d/hooks /etc/initcpio/post

		# Ai - sbctl would sign each kernel after mkinitcpio; here kernels
		#      carry fingerprints instead, and a signature changes their bytes
	ln -sfn /dev/null "$SBCTL_POST"

	cat > "$POST_HOOK" << 'EOF'
#!/usr/bin/env bash
# Written by seal on (rebuild, scripts/seal.sh). mkinitcpio runs this after
# each build: each new image is noted as vouched for, since it was just built
# from the encrypted disk. Then, unless pacman is still at work and its own
# hook does it at the end, the boot menu's fingerprints and Limine follow.
set -u
shift
exec 9> /run/lock/limine-header-fix.lock
flock -w 120 9 || exit 1
install -d -m 755 /var/lib/rebuild/seal
for img in "$@"; do
	if [[ -f "$img" ]]; then
		printf '%s %s\n' "$(b2sum < "$img" | cut -d' ' -f1)" "$img" >> /var/lib/rebuild/seal/trusted
	fi
done
exec 9>&-
[[ -e /var/lib/pacman/db.lck ]] && exit 0
exec /usr/bin/flock -w 300 /run/lock/boot-partition.lock /usr/local/bin/limine-header-fix --quiet
EOF
	chmod 755 "$POST_HOOK"

	cat > "$PAC_HOOK" << 'EOF'
# Written by seal on (rebuild, scripts/seal.sh). After every pacman run the
# boot menu's fingerprints and Limine's signature follow the boot files.
# Named to run last, after mkinitcpio, the Limine copy and the snapshots.
[Trigger]
Operation = Install
Operation = Upgrade
Operation = Remove
Type = Package
Target = *

[Action]
Description = Keeping the boot seal in step with the boot files...
When = PostTransaction
Exec = /usr/bin/flock -w 300 /run/lock/boot-partition.lock /usr/local/bin/limine-header-fix --quiet
EOF

		# Ai - the same hook iso.sh writes, for an install made before it
		#      learned this: with the seal on, Limine only reaches the ESP
		#      signed, through limine-header-fix
	cat > "$DEPLOY_HOOK" << 'EOF'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Package
Target = limine

[Action]
Description = Deploying Limine to the ESP...
When = PostTransaction
Exec = /bin/sh -c "grep -qs '^BOOT_SEAL=on' /etc/rebuild-boot.conf || { cp /usr/share/limine/BOOTX64.EFI /boot/EFI/limine/limine_x64.efi && cp /usr/share/limine/BOOTX64.EFI /boot/EFI/BOOT/BOOTX64.EFI; }"
EOF
}

	# Ai - back to the plain Limine and a menu with no fingerprints
	#      only safe while the firmware checks nothing, which on and off make sure of
undo() {
	set_seal off
	flock -w 300 "$ESP_LOCK" "$FIX" --quiet
	cp -f /usr/share/limine/BOOTX64.EFI /boot/EFI/limine/limine_x64.efi
	cp -f /usr/share/limine/BOOTX64.EFI /boot/EFI/BOOT/BOOTX64.EFI
	sync
	rm -f "$SEAL_DIR/limine.efi" "$SEAL_DIR/made-from" "$POST_HOOK" "$PAC_HOOK"
}


#    Commands


status() {
	local sb setup fw
	sb="$(efivar SecureBoot)"
	setup="$(efivar SetupMode)"
	if [[ ! -d "$EFIVARS" ]]; then
		fw="not started in UEFI mode"
	elif [[ -z "$setup" ]]; then
		fw="no Secure Boot in this firmware"
	elif [[ "$setup" == 1 ]]; then
		fw="setup mode: no keys yet, nothing is checked"
	elif [[ "$sb" == 1 ]]; then
		fw="Secure Boot on, with keys"
	else
		fw="keys in, but Secure Boot is switched off in the firmware"
	fi
	printf '\n  %-16s %s\n' "firmware" "$fw"
	if sealed; then
		"$FIX" --check
		return $?
	fi
	printf '  %-16s %s\n\n' "seal" "off; on your PC it goes on by hand: sudo seal on"
}

on() {
	local yes=${1:-} setup answer
	(( EUID == 0 )) || die "Run it with sudo:  sudo seal on"
	[[ -d "$EFIVARS" ]] || die "This PC did not start in UEFI mode, and the seal needs it."
	[[ -x "$FIX" && -f "$SETTINGS" ]] || die "The boot menu writer is not set up yet; 10-base does that."
	setup="$(efivar SetupMode)"
	[[ -n "$setup" ]] || die "This firmware has no Secure Boot, so there is nothing to seal with."
	if [[ "$setup" != 1 ]]; then
		die "The firmware already holds Secure Boot keys, so it takes no new ones.
  Restart into its settings:  sudo systemctl reboot --firmware-setup
  In its Secure Boot menu clear the keys, at least the Platform Key, and
  leave Secure Boot itself on. Then run  sudo seal on  again."
	fi
	if ! sealed && ! "$FIX" --check > /dev/null; then
		die "The boot menu fails its own check, fix that first:  sudo limine-header-fix --check"
	fi

	if [[ "$yes" != --yes ]]; then
		cat << 'EOF'

  The seal goes on now:
    sbctl makes your own Secure Boot keys, kept on the encrypted disk
    every boot file in the menu gets its fingerprint
    Limine is signed with your key and carries the menu's fingerprint
    last, the firmware takes your keys plus Microsoft's certificates

  At the next start the disk asks for the spare passphrase once, since
  the chip sees a new start; then the question at login re-pairs it.
  Go on only once the USB rescue card is tested.

EOF
		read -r -p '  Type yes to go on: ' answer
		[[ "$answer" == yes ]] || die "Nothing changed."
	fi

	pacman -S --needed --noconfirm sbctl
	command -v sbctl > /dev/null || die "sbctl did not install. Nothing changed."

	write_hooks

	if [[ ! -f /var/lib/sbctl/keys/db/db.key ]]; then
		sbctl create-keys || { rm -f "$POST_HOOK" "$PAC_HOOK"; die "sbctl could not make the keys. The firmware is untouched."; }
	fi

		# Ai - until the firmware takes the keys nothing is checked, so every
		#      step up to there can stop safely, and starts as before
	set_seal on || die "Could not write $SETTINGS. The firmware is untouched."
	if ! flock -w 300 "$ESP_LOCK" "$FIX" --trust-now; then
		undo
		die "The fingerprints or the signature failed, so the seal is off again. The firmware is untouched."
	fi

	if ! sbctl enroll-keys --microsoft; then
		die "The firmware did not take the keys. Nothing is checked yet, it starts as before.
  Try again with  sudo seal on, or go back with  sudo seal off."
	fi
	[[ "$(efivar SetupMode)" == 0 ]] || die "The keys went in, but the firmware still says setup mode."

	status
	cat << 'EOF'
  The seal is on. At the next start the firmware checks Limine's signature,
  and Limine checks the menu and every boot file before it starts one.
  Your disk asks for the spare passphrase once; then re-pair at login.
  If the firmware has its own Secure Boot switch and it is off, turn it on.

EOF
}

again() {
	(( EUID == 0 )) || die "Run it with sudo:  sudo seal again"
	sealed || die "The seal is off, so there is nothing to redo."
	exec flock -w 300 "$ESP_LOCK" "$FIX"
}

off() {
	local setup sb
	(( EUID == 0 )) || die "Run it with sudo:  sudo seal off"
	sealed || die "The seal is already off."
	setup="$(efivar SetupMode)"
	sb="$(efivar SecureBoot)"
	if [[ "$setup" != 1 && "$sb" == 1 ]]; then
		die "Secure Boot is on with your keys, so a Limine without your signature would not start.
  First clear the keys in the firmware's Secure Boot menu
  (sudo systemctl reboot --firmware-setup), then run  sudo seal off  again."
	fi
	undo
	printf '\n  The seal is off: no fingerprints in the menu, the plain Limine on the ESP.\n'
	printf '  Your keys stay in /var/lib/sbctl, for the next  sudo seal on.\n\n'
}


case "${1:-}" in
	""|status) status ;;
	on)        on "${2:-}" ;;
	again)     again ;;
	off)       off ;;
	-h|--help) usage ;;
	*)         usage >&2; exit 2 ;;
esac
