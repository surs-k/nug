#!/usr/bin/env bash

	# Ai - chip-check
	#      notices a start where the chip stayed shut, so the spare passphrase
	#      opened the disk, and asks you one question at login
	#      30-security installs it as /usr/local/bin/chip-check, with a check
	#      at every start and the question in your desktop's autostart
	#
	#      chip-check                 at start, as root: look once, leave a note
	#      chip-check --ask           at login, as you: the question, if noted
	#      chip-check --what-changed  how this start differs from the last one
	#                                 the chip opened
	#      chip-check --repair        as root: pair the chip again, reading the
	#                                 spare passphrase, then the PIN, from input
	#      chip-check --door          at start, as root: when the chip no longer
	#                                 opens the key of the door for your PIN
	#                                 (36-away), make the start files anew
	#      chip-check --door-opens    as root: 0 when it does
	#      chip-check --known         0 unless this start differs from the last
	#                                 one the chip opened, and you have not said
	#                                 yet that this was you
	#
	#      the sign: when the chip refuses, the disk's own start step logs one
	#      of three lines and asks the spare passphrase: "Failed to unseal
	#      secret using TPM2" or "TPM key integrity check failed" for a chip that
	#      was emptied or is another one, "TPM policy does not match current
	#      system state" for a changed start fingerprint (BIOS update, seal on)
	#      one mistyped PIN logs "Bad password" instead, so a typo never asks
	#      the first and the typo seen in the test VM on 2026-12-02, the third
	#      on 2026-12-07 with systemd 262, after the seal went on, the second on
	#      2026-12-25 with another chip
	#
	#      nothing secret is kept: the firmware version, the Secure Boot state,
	#      and PCR 7, a public measurement of how the PC started

set -uo pipefail

NOTE_DIR=/run/chip-check
NOTE="$NOTE_DIR/shut"
DONE="$NOTE_DIR/repaired"
GOOD=/var/lib/rebuild/chip-last-good
SIGN='Failed to unseal secret using TPM2|TPM key integrity check failed|TPM policy does not match current system state'
SB_VAR=/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c
DOOR=/etc/rebuild-door
KERNELS=/usr/lib/modules
PACMAN_LOCK=/var/lib/pacman/db.lck
VM_KEY=/var/lib/libvirt/secrets/secrets-encryption-key

	# Ai - the system disk's name, from the start line: rd.luks.name=ID=NAME
disk_name() {
	local n
	n="$(tr ' ' '\n' < /proc/cmdline | sed -n 's/^rd\.luks\.name=[^=]*=//p' | head -n1)"
	printf '%s' "${n:-cryptsystem}"
}

disk_dev() {
	cryptsetup status "$(disk_name)" 2> /dev/null | awk '$1 == "device:" {print $2}'
}

paired() {
	local d
	d="$(disk_dev)"
	[[ -n "$d" ]] && cryptsetup luksDump --dump-json-metadata "$d" 2> /dev/null \
		| jq -e 'any(.tokens[]; .type == "systemd-tpm2")' > /dev/null
}

facts() {
	local sb=none
	[[ -r "$SB_VAR" ]] && sb="$(od -An -tu1 -j4 -N1 "$SB_VAR" | tr -d ' ')"
	case "$sb" in 1) sb=on ;; 0) sb=off ;; esac
	printf 'when=%s\n' "$(date '+%Y-%m-%d %H:%M')"
	printf 'firmware=%s, %s\n' "$(cat /sys/class/dmi/id/bios_version 2> /dev/null || echo unknown)" \
		"$(cat /sys/class/dmi/id/bios_date 2> /dev/null || echo unknown)"
	printf 'secureboot=%s\n' "$sb"
	printf 'pcr7=%s\n' "$(cat /sys/class/tpm/tpm0/pcr-sha256/7 2> /dev/null || echo none)"
}

	# Ai - written whole through a temporary file, so a reader never sees half
write_facts() {
	facts > "$1.tmp" && chmod 644 "$1.tmp" && mv "$1.tmp" "$1"
}

val() {
	sed -n "s/^$2=//p" "$1" 2> /dev/null
}


## Look

	# Ai - grep reads the whole log without -q, so the pipe is never cut short
look() {
	mkdir -p "$NOTE_DIR" "$(dirname "$GOOD")"
	if ! paired; then
		rm -f "$NOTE"
		return 0
	fi
	if journalctl -b -u "systemd-cryptsetup@$(disk_name).service" -o cat --no-pager 2> /dev/null \
		| grep -E "$SIGN" > /dev/null; then
			# Ai - after a re-pair this start the note stays gone
		[[ -f "$DONE" ]] || write_facts "$NOTE"
	else
		rm -f "$NOTE"
		write_facts "$GOOD"
	fi
}


## Changed

what_changed() {
	local k before now when
	local -a out=()
	if [[ ! -f "$NOTE" ]]; then
		printf 'The chip opened your disk this start.\n'
		return 0
	fi
	if [[ ! -f "$GOOD" ]]; then
		printf 'There is no earlier start on record to compare with.\n'
		return 0
	fi
	for k in firmware secureboot pcr7; do
		before="$(val "$GOOD" "$k")"
		now="$(val "$NOTE" "$k")"
		[[ "$before" == "$now" ]] && continue
		case "$k" in
			firmware)   out+=("Firmware (BIOS): $before → $now") ;;
			secureboot) out+=("Secure Boot, the seal: $before → $now") ;;
			pcr7)       out+=("Start fingerprint: changed") ;;
		esac
	done
	when="$(val "$GOOD" when)"
	if (( ${#out[@]} )); then
		printf 'Changed since %s, the last start the chip opened:\n\n' "$when"
		printf '  •  %s\n' "${out[@]}"
		printf '\nIf you did not change these, someone may have.\n'
		printf 'The chip stays shut, and your spare passphrase opens the disk, until you re-pair.\n'
	else
		printf 'Nothing about how your PC starts has changed since %s.\n\n' "$when"
		printf 'After wrong PINs the chip locks for a while, then opens again by itself.\n'
		printf 'If it was reset, or keeps asking for the spare passphrase, re-pair it.\n'
	fi
}


## Ask

	# Ai - the same rules as the install: 8 or more, and not the passphrase
pin_problem() {
	if [[ -z "$1" || -z "$2" ]]; then
		printf 'Something was left empty.'
	elif [[ "$2" != "$3" ]]; then
		printf 'The two PINs differ.'
	elif (( ${#2} < 8 )); then
		printf 'The PIN needs 8 characters or more.'
	elif [[ "$2" == "$1" ]]; then
		printf 'The PIN must differ from the spare passphrase.'
	fi
}

	# Ai - the passphrase and PIN go to the root helper through a pipe, never
	#      on a command line, which anyone on the PC can read
repair_window() {
	local out pass pin pin2 problem
	while :; do
		out="$(zenity --forms --width=440 --title="Re-pair the chip" \
			--text="This ties the chip to how your PC starts now. Type the spare passphrase from your paper, then your PIN twice. Your admin password is asked next." \
			--add-password="Spare passphrase" --add-password="PIN" --add-password="PIN again" \
			--separator=$'\x1f' --ok-label="Re-pair")" || return 0
		IFS=$'\x1f' read -r pass pin pin2 <<< "$out"
		out=
		problem="$(pin_problem "$pass" "$pin" "$pin2")"
		[[ -z "$problem" ]] && break
		zenity --error --no-markup --width=400 --title="Not yet" --text="$problem Try again."
	done
	if printf '%s\n%s\n' "$pass" "$pin" | pkexec /usr/local/bin/chip-check --repair; then
		pass='' pin='' pin2=''
		zenity --info --no-markup --width=400 --title="Chip re-paired" \
			--text="Done. The next start asks only your PIN."
	else
		pass='' pin='' pin2=''
		zenity --error --no-markup --width=420 --title="Not re-paired" \
			--text="Re-pairing did not work, most often a mistyped spare passphrase. Nothing changed: the spare passphrase still opens your disk, and the question comes back at the next start."
	fi
}

	# Ai - once per start: a second login the same start does not ask again
ask() {
	local boot seen
	for _ in $(seq 1 30); do
		systemctl is-active --quiet chip-check.service && break
		sleep 2
	done
	[[ -f "$NOTE" ]] || return 0
	boot="$(cat /proc/sys/kernel/random/boot_id)"
	seen="${XDG_CACHE_HOME:-$HOME/.cache}/rebuild/chip-asked"
	[[ "$(cat "$seen" 2> /dev/null)" == "$boot" ]] && return 0
	mkdir -p "$(dirname "$seen")" && printf '%s\n' "$boot" > "$seen"

	if zenity --question --no-markup --width=440 --title="Start-up chip" \
		--text="The chip didn't open your disk this time, so start asked for the spare passphrase.

Did you update the BIOS or change the seal?" \
		--ok-label="Yes, re-pair it" --cancel-label="No, I didn't"; then
		repair_window
	else
		zenity --info --no-markup --width=460 --title="What changed" --text="$(what_changed)"
	fi
}


## Door

	# Ai - the door's key is locked by the chip to the way this PC starts. After
	#      a repair from the stick, a pairing by hand, or a seal switched on, it
	#      can be shut for good while the door still looks whole, and you would
	#      find out from away (found in review, 25 December 2026)
	#      a start the chip does not know is left alone: the question at login
	#      comes first, and your yes makes the door anew
known() {
	[[ ! -f "$NOTE" || "$(val "$NOTE" pcr7)" == "$(val "$GOOD" pcr7)" ]]
}

	# Ai - the hook of 36-away keeps what it put into each start file; it is as
	#      locked there as it is in the start file
door_opens() {
	local d n=0
	for d in "$KERNELS"/*/; do
		[[ -s "$d/pkgbase" ]] || continue
		[[ "$(systemd-creds decrypt --name=hostkey "$DOOR/sealed/$(basename "$d")" - 2> /dev/null)" == "$(< "$DOOR/hostkey")" ]] || return 1
		n=$(( n + 1 ))
	done
	(( n > 0 ))
}

	# Ai - no key, no door: "remote forget" leaves it that way
	#      while pacman works, or was cut off, the start menu would not learn of
	#      the new start files (seal.sh), and a sealed one would refuse them
	#      what did not work once is not tried at every start: 36-away does it
	#      anew, and so does a chip that is paired again
door() {
	[[ -s "$DOOR/keys" ]] || return 0
		# Ai - the look at start and your yes at login can meet here
	mkdir -p "$NOTE_DIR"
	exec 9> "$NOTE_DIR/door.lock"
	flock 9
	if ! known || door_opens; then return 0; fi
	[[ ! -e "$DOOR/failed" && ! -e "$PACMAN_LOCK" ]] || return 1
	printf x | systemd-creds encrypt --with-key=tpm2 --tpm2-device=auto --tpm2-pcrs=7 --name=hostkey - - > /dev/null 2>&1 || return 1
	if mkinitcpio -P > /dev/null 2>&1 && door_opens; then return 0; fi
	rm -rf "$DOOR/sealed"
	: > "$DOOR/failed"
	return 1
}


## VMs

	# Ai - libvirt, which runs the VMs, locks a key of its own with the chip, for
	#      passwords it could keep, and does not start without it (libvirt 12.10,
	#      seen in the test VM on 25 December 2026). A new chip, or one that a
	#      reset has emptied, never opens that key again, so no VM would start.
	#      Then it is set aside, and libvirt makes itself a new one
vm_key() {
	[[ -s "$VM_KEY" ]] || return 0
	systemd-creds decrypt --name="${VM_KEY##*/}" "$VM_KEY" - > /dev/null 2>&1 && return 0
	mv -f "$VM_KEY" "$VM_KEY.old-chip"
	systemctl restart virt-secret-init-encryption.service
	systemctl reset-failed libvirtd.service
	systemctl restart libvirtd.service
}


## Repair

	# Ai - the same pairing as the install (iso.sh, Chip): PCR 7 and a PIN
	#      the new pairing is made first and the old one wiped after, so a
	#      failure leaves things as they were; the passphrase slot is untouched
	#      systemd-cryptenroll takes the passphrase from PASSWORD and the PIN
	#      from NEWPIN, so neither is ever typed into a terminal or argument
repair() {
	local d pass pin rc
	if (( EUID != 0 )); then
		printf 'chip-check --repair needs root\n' >&2
		return 1
	fi
	d="$(disk_dev)"
	if [[ -z "$d" ]]; then
		printf 'system disk not found\n' >&2
		return 1
	fi
	IFS= read -r pass || true
	IFS= read -r pin || true
	if [[ -z "$pass" || -z "$pin" ]]; then
		printf 'no passphrase or PIN given\n' >&2
		return 1
	fi
	PASSWORD="$pass" NEWPIN="$pin" systemd-cryptenroll --wipe-slot=tpm2 \
		--tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes "$d"
	rc=$?
	pass='' pin=''
	if (( rc == 0 )); then
		mkdir -p "$NOTE_DIR"
		: > "$DONE"
		rm -f "$NOTE"
			# Ai - the door for your PIN has its key locked to the same fingerprint
		rm -f "$DOOR/failed"
		door || true
		vm_key || true
	fi
	return "$rc"
}


case "${1:-}" in
	"")             look ;;
	--ask)          ask ;;
	--what-changed) what_changed ;;
	--repair)       repair ;;
	--door)         door ;;
	--door-opens)   door_opens ;;
	--known)        known ;;
	*)
		printf 'usage: chip-check [--ask | --what-changed | --repair | --door | --door-opens | --known]\n' >&2
		exit 2 ;;
esac
