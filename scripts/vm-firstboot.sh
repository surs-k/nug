#!/usr/bin/env bash

	# Ai - vm-firstboot: slice 1 of the plan, ISO to first boot
	#      runs inside the test VM in place of the stages, started by
	#      vm-guest.sh when vm-test.sh run --first-boot asked for it
	#      start 1  checks the chip and PIN, the PIN login, the admin password
	#               and the spare kernel's menu entry, then sets the menu to
	#               start the spare kernel once, and restarts
	#      start 2  checks the spare kernel really started, puts the menu
	#               back, and prints the report
	#      it never runs on a real PC, and it only uses the fixed test values
	#      from vm-answers.conf

set -uo pipefail

HERE="$(dirname "$(readlink -f "$0")")"

say() { printf '\n=== REBUILD VM: %s ===\n' "$*"; }

systemd-detect-virt --quiet --vm || { say "not a virtual machine, stopping"; exit 1; }

CFG="$HOME/.install-config"
STEP="$HOME/.rebuild/firstboot-step"
RES="$HOME/.rebuild/firstboot.txt"
DONE=/var/lib/rebuild-vm-test.done
DEV=/dev/disk/by-partlabel/cryptsystem

mkdir -p "$HOME/.rebuild"

	# Ai - the answers file is shell, the same one the install read
# shellcheck source=/dev/null  # the answers file is made at install time
val() { ( source "$CFG"; printf '%s' "${!1:-}" ); }

PIN="$(val AUTO_PIN)"
ADMIN="$(val AUTO_ADMIN)"
PASS="$(val AUTO_PASS)"

[[ -n "$PIN" && -n "$ADMIN" && -n "$PASS" ]] || { say "test values missing from $CFG"; exit 1; }

N_FAIL=0
res() {
	local kind=$1 text=$2
	[[ "$kind" == FAIL ]] && N_FAIL=$((N_FAIL+1))
	printf '  [%-4s] %s\n' "$kind" "$text" | tee -a "$RES"
}

	# Ai - su and pkexec only read a password from a terminal, script gives
	#      them one, and the answer is typed a moment after the question
	#      returns the command's own exit code, output in /tmp/fb-tty.out
	#      the answer waits for the Password question, typed too early it is
	#      thrown away when the prompt turns echo off
	#      tty_as runs the same as another account
tty_as() {
	local who=$1 input=$2; shift 2
	local fifo=/tmp/fb-in rc
	rm -f "$fifo" /tmp/fb-tty.out
	mkfifo -m 600 "$fifo"
	: > /tmp/fb-tty.out
	(
		exec 7> "$fifo"
		for _ in $(seq 1 40); do
			grep -q 'Password:' /tmp/fb-tty.out 2>/dev/null && break
			sleep 0.5
		done
		sleep 0.5
		printf '%s\n' "$input" >&7
		sleep 8
	) &
	if [[ "$who" == "$USER" ]]; then
		script -qec "$*" /dev/null < "$fifo" > /tmp/fb-tty.out 2>&1
	else
			# Ai - the braces keep the redirects with this user, only script runs as $who
		{ sudo -n -u "$who" script -qec "$*" /dev/null; } < "$fifo" > /tmp/fb-tty.out 2>&1
	fi
	rc=$?
	wait
	rm -f "$fifo"
	return $rc
}

tty_try() { local input=$1; shift; tty_as "$USER" "$input" "$@"; }

as_probe() { sudo -n -u rbprobe "$@"; }


#    Start 2

if [[ "$(cat "$STEP" 2>/dev/null)" == lts ]]; then

	say "first boot test, start 2 of 2"

	if [[ "$(uname -r)" == *lts* ]]; then
		res ok "the spare kernel started ($(uname -r))"
	else
		res FAIL "asked for the spare kernel, but $(uname -r) started"
	fi

		# Ai - the menu tool writes default_entry back to the standard kernel
	sudo -n /usr/local/bin/limine-header-fix > /dev/null 2>&1
	if sudo -n grep -q '^default_entry: 2$' /boot/limine.conf \
		&& sudo -n /usr/local/bin/limine-header-fix --check > /dev/null 2>&1; then
		res ok "the start menu is back on the standard kernel"
	else
		res FAIL "the start menu did not go back to the standard kernel"
	fi

	rm -f "$STEP"

	say "REPORT START"
	printf 'First boot test\n===============\n\n'
	cat "$RES"
	printf '\n'
	REPORT="$HOME/rebuild-report.txt" bash "$HERE/verify.sh" --plain
	say "REPORT END"

	FAILS="$(grep -c '^\s*\[FAIL\]' "$RES")"
	sudo -n touch "$DONE"
	say "DONE stages=firstboot fails=$FAILS"
	exit 0
fi


#    Start 1

say "first boot test, start 1 of 2"
: > "$RES"


## Kernel

if [[ "$(uname -r)" != *lts* ]]; then
	res ok "the standard kernel started ($(uname -r))"
else
	res FAIL "the spare kernel started where the standard one should"
fi

if MENU="$(sudo -n /usr/local/bin/limine-header-fix --check 2>&1)" \
	&& grep -q 'spare kernel *Linux LTS *in the menu, files found' <<< "$MENU"; then
	res ok "the start menu starts on its own and lists the spare kernel"
else
	res FAIL "the start menu check failed"
	printf '%s\n' "$MENU" | sed 's/^/          /' | tee -a "$RES"
fi


## Chip

DUMP="$(sudo -n cryptsetup luksDump --dump-json-metadata "$DEV" 2>/dev/null)"

if grep -qE '"tpm2-pin": *true' <<< "$DUMP"; then
	res ok "the chip is paired with a PIN"
else
	res FAIL "the chip is not paired with a PIN"
fi

if printf '%s' "$PASS" | sudo -n cryptsetup open --test-passphrase --key-file - "$DEV" 2>/dev/null; then
	res ok "the spare passphrase still opens the system disk"
else
	res FAIL "the spare passphrase does not open the system disk"
fi

	# Ai - what the unlock itself said this start, disk IDs taken out
sudo -n journalctl -b -o cat -t systemd-cryptsetup 2>/dev/null \
	| grep -iE 'tpm2|token|pin|passphrase' \
	| sed -E 's/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/<id>/g' \
	| head -n 8 | sed 's/^/          unlock said: /' | tee -a "$RES"


## Login

if tty_try "$PIN" "su $USER -c 'echo LOGIN-OK'" && grep -q LOGIN-OK /tmp/fb-tty.out; then
	res ok "$USER logs in with the PIN"
else
	res FAIL "$USER cannot log in with the PIN"
fi


## Admin

if tty_try "$ADMIN" "su root -c 'echo ROOT-OK'" && grep -q ROOT-OK /tmp/fb-tty.out; then
	res ok "the admin password is root's password"
else
	res FAIL "the admin password does not open root"
fi

if tty_try "$PIN" "su root -c 'echo ROOT-OK'" || grep -q ROOT-OK /tmp/fb-tty.out; then
	res FAIL "the PIN opens root"
else
	res ok "the PIN does not open root"
fi

	# Ai - the test user has a no password rule, which would hide exactly
	#      this, so a throwaway account in the admin group is asked instead,
	#      with the same PIN as its own password
sudo -n userdel -r rbprobe > /dev/null 2>&1
sudo -n useradd -m -G wheel rbprobe
printf 'rbprobe:%s\n' "$PIN" | sudo -n chpasswd

if printf '%s\n' "$ADMIN" | as_probe sudo -S -k -p '' true 2>/dev/null; then
	res ok "sudo takes the admin password"
else
	res FAIL "sudo refuses the admin password"
fi

if printf '%s\n' "$PIN" | as_probe sudo -S -k -p '' true 2>/dev/null; then
	res FAIL "sudo takes the PIN"
else
	res ok "sudo refuses the PIN"
fi

cd /tmp || res FAIL "could not go to /tmp"
	# Ai - pkexec's own text prompt cannot finish here, with or without the
	#      rule polkit 128 answers it "No session for cookie", so typing the
	#      password into a real pop up waits for the desktop, slice 3
	#      what can be proven here is whose password it asks for
if tty_as root "$ADMIN" "su -l --pty rbprobe -c 'pkexec /usr/bin/true'"; then
	res ok "pop up admin (pkexec) takes the admin password"
else
	res look "pop up admin: typing the password needs the desktop, checked in slice 3"
fi

if grep -q 'Authenticating as: root' /tmp/fb-tty.out; then
	res ok "pop up admin asks for root's password, the admin password, not your PIN"
else
	res FAIL "pop up admin does not ask for root"
	tr -d '\r' < /tmp/fb-tty.out | grep -v '^\s*$' | head -n 6 | sed 's/^/          pkexec said: /' | tee -a "$RES"
fi
cd "$HOME" || res FAIL "could not go back home"

sudo -n userdel -r rbprobe > /dev/null 2>&1
rm -f /tmp/fb-tty.out


## Secrets

	# Ai - in the VM the answers file holds the test values on purpose, so it
	#      and the repo are left out, every other place must not hold them
	#      the values go in on stdin, sudo logs every command line it runs,
	#      so a value in the arguments would plant itself in the journal
if grep -qE '^(LUKS_PASS|PIN|ADMIN_PASS|ROOT_PASS|USER_PASS)=' "$CFG"; then
	res FAIL "a secret was saved into ~/.install-config"
else
	res ok "no secret saved into ~/.install-config"
fi

LEAK=""
for v in "$PIN" "$ADMIN" "$PASS"; do
	LEAK+="$(printf '%s\n' "$v" | sudo -n grep -rlsF -f - --exclude=.install-config --exclude-dir=rebuild --exclude-dir=.rebuild \
		/etc /var/log /root /boot "$HOME" 2>/dev/null)"
done
if [[ -z "$LEAK" ]]; then
	res ok "no secret written anywhere on the disk"
else
	res FAIL "a secret was written to: $(sort -u <<< "$LEAK" | tr '\n' ' ')"
fi


## Spare start

	# Ai - entry 1 is the Arch Linux folder, 2 the standard kernel, 3 the
	#      spare, so pointing the default at 3 starts the spare once
	#      start 2 puts it back
if sudo -n sed -i 's/^default_entry: 2$/default_entry: 3/' /boot/limine.conf \
	&& sudo -n grep -q '^default_entry: 3$' /boot/limine.conf; then
	printf 'lts' > "$STEP"
	say "restarting into the spare kernel"
	sync
	sudo -n systemctl reboot
	sleep 600
	exit 0
fi

res FAIL "could not point the start menu at the spare kernel"
say "REPORT START"
cat "$RES"
say "REPORT END"
sudo -n touch "$DONE"
say "DONE stages=firstboot fails=$N_FAIL"
