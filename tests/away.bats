#!/usr/bin/env bats

	# Ai - starting the PC from away: the laptop's command pc, the stage that
	#      puts the door for the PIN into the start file, and what Dream does
	#      while nobody sits at the PC
	#      SSH, Tailscale and Moonlight are stand-ins; no network, no root

# shellcheck disable=SC2016,SC2030,SC2031  # the stand-ins expand their own names

bats_require_minimum_version 1.5.0

setup() {
	S="$BATS_TEST_DIRNAME/../scripts"; D="$BATS_TEST_DIRNAME/../dream"
	T="$BATS_TEST_TMPDIR"
	export T HOME="$T/home" LOGDIR="$T/logs" NO_COLOR=1 USER=tester
	unset REBUILD_AUTO REBUILD_RUN STAGE XDG_CONFIG_HOME HYPRLAND_INSTANCE_SIGNATURE
	mkdir -p "$T/bin" "$HOME/.install-state" "$HOME/.config/rebuild"
	PATH="$T/bin:$PATH"
	cd "$T" || return 1
}

stand_in() { printf '#!/bin/bash\n%s\n' "$2" > "$T/bin/$1"; chmod +x "$T/bin/$1"; }


#    The laptop's command


	# Ai - a home with one PC and one Pi. "pc" says how the PC is: on, asleep,
	#      off, or gone; every call is written down in the order it came
a_home() {
	echo "$1" > "$T/pc"
	printf 'dream-pc\n' > "$HOME/.config/rebuild/pc.name"
	echo x > "$HOME/.config/rebuild/pc.ssh"
	echo 1 > "$T/start"
	stand_in tailscale 'case "$1" in ip) echo ADDRESS ;; *) true ;; esac'
	stand_in flatpak '
case "$*" in
	*" list "*) test -e "$T/paired" ;;
	info*) true ;;
	*" pair "*) touch "$T/paired"; echo "moonlight pair $5 $7" >> "$T/calls" ;;
	*) echo "moonlight ${*: -2}" >> "$T/calls" ;;
esac'
	stand_in sleep ':'
	stand_in pkill ':'
	stand_in ssh '
is="$(cat "$T/pc")"; shift 2
while [[ "$1" == -* ]]; do case "$1" in -o) shift 2 ;; *) shift ;; esac; done
host=$1; shift
[[ "$*" == true ]] || echo "$host: $*" >> "$T/calls"
case "$host" in
	pi) printf "\\033]0;owned\\007woken\\n"; case "$is" in on|no-tailscale) exit 0 ;; asleep) echo on > "$T/pc"; exit 0 ;; off) exit 3 ;; no-pi) exit 255 ;; *) exit 1 ;; esac ;;
	pc-door) [[ "$is" == off ]] && echo on > "$T/pc"; exit 255 ;;
	pc-by-pi) [[ "$is" == no-tailscale ]] || exit 255 ;;
	pc) [[ "$is" == on ]] || exit 255 ;;
esac
case "$*" in
	"systemctl suspend") echo asleep > "$T/pc" ;;
	"systemctl reboot") echo 2 > "$T/start"; echo off > "$T/pc.next" ;;
	*boot_id) cat "$T/start.was" 2> /dev/null || cat "$T/start"
		[[ -e "$T/pc.next" ]] && mv "$T/pc.next" "$T/pc" ;;
	"remote pair "*) echo ready ;;
	"remote away") [[ ! -e "$T/broken" ]] || { echo "No desktop is open on the PC"; exit 1; } ;;
	"remote off") [[ ! -e "$T/open" ]] || { echo "The PC would not lock"; exit 1; }; [[ ! -e "$T/cut" ]] || exit 255 ;;
	"cat /etc/rebuild-door/hostkey.pub") cat "$T/doorkey" 2> /dev/null || true ;;
	"systemctl poweroff") echo off > "$T/pc" ;;
esac
exit 0'
	: > "$T/calls"
}
calls() { grep -v ': cat ' "$T/calls" | paste -sd, -; }
	# Ai - it learns the door's key beside the rest, so a test may have to wait
soon() { local _; for _ in {1..50}; do "$@" && return 0; /usr/bin/sleep 0.1; done; return 1; }

@test "with the PC on, pc shows its screen, closes the door and leaves it on" {
	local a
	for a in "" n x; do                                        # only a yes shuts it down
		a_home on
		run bash "$S/pc.sh" <<< "$a"
		echo "$output"
		[ "$status" -eq 0 ]
		[ "$(calls)" = "pc: remote away,moonlight ADDRESS Desktop,pc: remote off" ]
		[[ "$output" == *"The PC stays on, locked."* ]]
	done
	run bash "$S/pc.sh" < /dev/null                            # its window was closed instead
	[[ "$(calls)" != *systemctl* ]]
}

@test "leaving can shut the PC down, and the next pc knows that" {
	a_home on
	run bash "$S/pc.sh" <<< "y"
	echo "$output"
	[ "$status" -eq 0 ]
	[ "$(calls)" = "pc: remote away,moonlight ADDRESS Desktop,pc: remote off,pc: systemctl poweroff" ]
	[[ "$output" == *"Nobody has tried yet"*"It shuts down."* ]]
	: > "$T/calls"
	run bash "$S/pc.sh" <<< "y"
	[ "$(calls)" = "pi: wake,pc-door: ,pc: remote away,moonlight ADDRESS Desktop,pc: remote off,pc: systemctl poweroff" ]
	[[ "$output" != *"Nobody has tried yet"* ]]
}

@test "a sleeping PC is woken by the Pi first, and stays awake when you say no" {
	a_home asleep
	run bash "$S/pc.sh" <<< "n"
	[ "$(calls)" = "pi: wake,pc: remote away,moonlight ADDRESS Desktop,pc: remote off" ]
}

@test "a PC that started from off gets your PIN through its door" {
	a_home off
	run bash "$S/pc.sh" <<< "n"
	[ "$(calls)" = "pi: wake,pc-door: ,pc: remote away,moonlight ADDRESS Desktop,pc: remote off" ]
	[[ "$output" == *"Its disk asks for your PIN"* ]]
}

@test "without the Pi, or without a sign of life, pc says so and shows nothing" {
	a_home no-pi
	run bash "$S/pc.sh" <<< "n"
	[ "$status" -ne 0 ]
	[[ "$output" == *"The Pi at home does not answer either"* ]]
	a_home gone
	run bash "$S/pc.sh" <<< "n"
	[ "$status" -ne 0 ]
	[[ "$output" == *"no sign of life"* ]]
	run grep moonlight "$T/calls"
	[ -z "$output" ]
}

@test "a PC whose screen would not open is not looked at, and you read why" {
	a_home on; touch "$T/broken"
	run bash "$S/pc.sh" <<< "n"
	[ "$status" -ne 0 ]
	[[ "$output" == *"No desktop is open on the PC"* ]]
	[ "$(calls)" = "pc: remote away" ]
}

@test "a PC that would not lock is started again, not left on" {
	a_home on; touch "$T/open"
	run bash "$S/pc.sh" <<< ""
	[[ "$output" == *"The PC would not lock"* ]]
	[ "$(calls)" = "pc: remote away,moonlight ADDRESS Desktop,pc: remote off,pc: systemctl reboot" ]
}

@test "a PC that no longer answers at the end is not shut down" {
	a_home on; touch "$T/cut"
	run bash "$S/pc.sh" <<< "y"
	[[ "$output" == *"closes within 15"* ]]
	[ "$(calls)" = "pc: remote away,moonlight ADDRESS Desktop,pc: remote off" ]
}

@test "what the Pi and the PC say arrives as plain letters" {
	a_home asleep
	run bash "$S/pc.sh" <<< "n"
	[[ "$output" == *"woken"* ]]
	[[ "$output" != *$'\033'* && "$output" != *$'\007'* ]]
}

@test "a slow Tailscale on the PC is waited for" {
	a_home no-tailscale
	stand_in sleep '[[ "$1" != 3 ]] || echo on > "$T/pc"'
	PC_PATIENCE=1 run bash "$S/pc.sh" <<< "n"
	echo "$output"
	[ "$status" -eq 0 ]
	[[ "$output" == *"takes a little longer"* ]]
	[ "$(calls)" = "pi: wake,pc: remote away,moonlight ADDRESS Desktop,pc: remote off" ]
	a_home no-tailscale
	PC_PATIENCE=0 run bash "$S/pc.sh" <<< "n"
	[ "$status" -ne 0 ]
	[[ "$output" == *"pc shell"* ]]
}

@test "only one pc at a time, or the first would close the second" {
	a_home on
	exec 8> "$HOME/.config/rebuild/running"
	flock -n 8
	run bash "$S/pc.sh" 8>&- <<< "n"
	exec 8>&-
	[ "$status" -ne 0 ]
	[[ "$output" == *"still open in another window"* ]]
	[ -z "$(calls)" ]
}

@test "a new key of the PC's door is learned on every visit, and only a key" {
	a_home on
	local k="$HOME/.config/rebuild/pc.hosts"
	printf 'pc ssh-ed25519 AAAAhost\npc-door ssh-ed25519 AAAAold\n' > "$k"
	echo 'ssh-ed25519 AAAAnew no-name' > "$T/doorkey"
	run bash "$S/pc.sh" <<< "n"
	soon grep -qx 'pc-door ssh-ed25519 AAAAnew' "$k"
	[ "$(grep -c . "$k")" -eq 2 ]
	printf 'ssh-ed25519 A"b;c\npc-door x y\n' > "$T/doorkey"
	run bash "$S/pc.sh" restart
	grep -qx 'pc-door ssh-ed25519 AAAAnew' "$k"
	[ "$(grep -c . "$k")" -eq 2 ]
}

@test "pc off warns until this PC has once started from off" {
	a_home on
	run bash "$S/pc.sh" off <<< "y"
	[[ "$output" == *"Nobody has tried yet"* ]]
	run bash "$S/pc.sh" <<< "n"
	[[ "$output" == *"Its disk asks for your PIN"* ]]
	run bash "$S/pc.sh" off <<< "n"
	[[ "$output" != *"Nobody has tried yet"* && "$output" == *"Only the Pi can start it"* ]]
}

@test "a restart counts only when the PC answers with a new start" {
	a_home on
	run bash "$S/pc.sh" restart
	echo "$output"
	[ "$status" -eq 0 ]
	[ "$(calls)" = "pc: systemctl reboot,pi: wake,pc-door: " ]
	[[ "$output" == *"The PC is up."* ]]
}

@test "a laptop that was never told which PC says what to type" {
	rm -rf "$HOME/.config/rebuild"
	run bash "$S/pc.sh"
	[ "$status" -ne 0 ]
	[[ "$output" == *"pc setup"* ]]
}

@test "what setup keeps is readable by you only, and holds no address" {
	a_home on
	stand_in tailscale 'case "$1 $2" in
	"status --json") echo "{\"Peer\":{\"a\":{\"OS\":\"linux\",\"Online\":true,\"DNSName\":\"dream-pc.x.\"},\"b\":{\"OS\":\"linux\",\"Online\":true,\"DNSName\":\"pi-1.x.\"},\"c\":{\"OS\":\"iOS\",\"Online\":true,\"DNSName\":\"phone.x.\"},\"d\":{\"OS\":\"linux\",\"Online\":true,\"DNSName\":\"\$(id).x.\"}}}" ;;
	ip*) echo ADDRESS ;; esac'
	rm "$HOME/.config/rebuild"/*
	run bash "$S/pc.sh" setup <<< $'1\n\n'
	echo "$output"
	[ "$status" -eq 0 ]
	[[ "$output" == *"1  dream-pc"* && "$output" == *"2  pi-1"* && "$output" != *phone* && "$output" != *'(id)'* ]]
	[ "$(cat "$HOME/.config/rebuild/pc.name")" = dream-pc ]
	[ "$(stat -c %a "$HOME/.config/rebuild")" = 700 ]
	[ "$(stat -c %a "$HOME/.config/rebuild/pc.ssh")" = 600 ]
	grep -q 'ip -4 pi-1' "$HOME/.config/rebuild/pc.ssh"
	run grep -rE 'ADDRESS|([0-9]+\.){3}[0-9]+' "$HOME/.config/rebuild"
	[ -z "$output" ]
		# Ai - OpenSSH itself reads what was written
	run env -u T PATH=/usr/bin ssh -G -F "$HOME/.config/rebuild/pc.ssh" pc-door
	grep -qx 'user root' <<< "$output"
	grep -qxE 'stricthostkeychecking (true|yes)' <<< "$output"
		# Ai - SSH itself never asks: a Pi in the wrong hands could word that
		#      question as the disk's. The roads through the Pi get more time
	local h
	for h in pc:6 pi:6 pc-by-pi:30 pc-door:30; do
		run env -u T PATH=/usr/bin ssh -G -F "$HOME/.config/rebuild/pc.ssh" "${h%:*}"
		grep -qx 'batchmode yes' <<< "$output" || { echo "$h asks"; false; }
		grep -qx "connecttimeout ${h#*:}" <<< "$output" || { echo "$h waits another time"; false; }
	done
		# Ai - and Moonlight met the PC, by its address, with the digits the PC got
	local digits
	digits="$(sed -n 's/^pc: remote pair \([0-9]*\)$/\1/p' "$T/calls")"
	[[ "$digits" =~ ^[0-9]{4}$ ]]
	[[ "$(calls)" == *"pc: remote pair,pc: remote pair $digits,moonlight pair ADDRESS $digits,pc: remote off" ]]
}

@test "a PC that Moonlight knows already is not paired again" {
	a_home on; touch "$T/paired"
	stand_in tailscale 'case "$1 $2" in
	"status --json") echo "{\"Peer\":{\"a\":{\"OS\":\"linux\",\"Online\":true,\"DNSName\":\"dream-pc.x.\"}}}" ;;
	ip*) echo ADDRESS ;; esac'
	run bash "$S/pc.sh" setup <<< $'1\n\n'
	[ "$status" -eq 0 ]
	[[ "$output" == *"knows the PC already"* ]]
	run grep moonlight "$T/calls"
	[ -z "$output" ]
}


@test "pc key makes one key and puts its public half where you see it" {
	rm -rf "$HOME/.config/rebuild"
	run bash "$S/pc.sh" key
	[ "$status" -eq 0 ]
	[ "$(stat -c %a "$HOME/.config/rebuild")" = 700 ]
	grep -q '^ssh-ed25519 ' "$HOME/laptop-key.pub"
	cp "$HOME/laptop-key.pub" "$T/first"
	bash "$S/pc.sh" key > /dev/null
	cmp "$T/first" "$HOME/laptop-key.pub"
		# Ai - the PC shows the same six letters when it asks
	run bash "$S/pc.sh" key
	[[ "$output" == *"Its key ends in  $(cut -d' ' -f2 "$T/first" | tail -c 7)"* ]]
}

@test "a setup that fails leaves the way home that worked before" {
	a_home gone
	stand_in tailscale 'case "$1 $2" in
	"status --json") echo "{\"Peer\":{\"a\":{\"OS\":\"linux\",\"Online\":true,\"DNSName\":\"dream-pc.x.\"}}}" ;;
	ip*) echo ADDRESS ;; esac'
	run bash "$S/pc.sh" setup <<< $'1\n\n'
	[ "$status" -ne 0 ]
	[[ "$output" == *"laptop-key.pub"* ]]
	[ "$(cat "$HOME/.config/rebuild/pc.ssh")" = x ]
	[ "$(cat "$HOME/.config/rebuild/pc.name")" = dream-pc ]
}


#    The PC's stage


	# Ai - the stage in a copy, with every admin command written down instead
copy_stage() {
	mkdir -p repo
	cp -R "$S" repo/scripts
	sed -i "s|^DOOR=.*|DOOR=$T/door|" repo/scripts/36-away.sh
	cat >> repo/scripts/00-lib.sh <<- 'LIB'
	sudo_keepalive() { :; }
	require_stage() { :; }
	laptop() { [[ -n "${LAPTOP:-}" ]]; }
	SUDO=wrote
	wrote() { echo "$*" >> "$T/admin"; }
	LIB
	: > "$T/admin"
}

@test "the stage does nothing until you ask for it" {
	copy_stage
	WANT_AWAY=no run bash repo/scripts/36-away.sh
	[ "$status" -eq 0 ]
	[ ! -s "$T/admin" ]
}

@test "a PC that knows no key stops with what to do, and changes nothing" {
	copy_stage
	mkdir -p "$HOME/.ssh"
	printf '# mine\ncommand="x" ssh-ed25519 AAAA me\n\n' > "$HOME/.ssh/authorized_keys"
	WANT_AWAY=yes run bash repo/scripts/36-away.sh
	[ "$status" -ne 0 ]
	[[ "$output" == *"knows no key of your laptop yet"* ]]
	[ ! -s "$T/admin" ]
}

@test "the laptop's key comes on a stick, once, and only when you say yes" {
	eval "$(sed -n '/^door_keys()/,/^}/p; /^bring_key()/,/^}/p' "$S/36-away.sh" | sed "s|/run/media/|$T/media/|")"
	export DOOR=/etc/rebuild-door LET_IN="$HOME/.ssh/authorized_keys" USERNAME=tester
	note() { :; }
	yesno() { echo "$*" >> "$T/asked"; [[ ! -e "$T/no" ]]; }
	ssh-keygen -q -t ed25519 -N '' -C 'someone@laptop' -f "$T/k"
	mkdir -p "$T/media/tester/STICK"
	cp "$T/k.pub" "$T/media/tester/STICK/laptop-key.pub"
	touch "$T/no"; bring_key
	[ ! -e "$LET_IN" ]
	rm "$T/no"; mkdir -m 700 "$HOME/.ssh"; printf 'ssh-ed25519 AAAA old' > "$LET_IN"; bring_key
	[ "$(sed -n 1p "$LET_IN")" = "ssh-ed25519 AAAA old" ]
	[ "$(sed -n 2p "$LET_IN")" = "$(cut -d' ' -f1,2 "$T/k.pub") laptop" ]
	[ "$(stat -c %a "$LET_IN")" = 600 ]
	bring_key
	[ "$(grep -c . "$LET_IN")" -eq 2 ]
	[ "$(grep -c . "$T/asked")" -eq 2 ]
	grep -q "ends in  $(cut -d' ' -f2 "$T/k.pub" | tail -c 7) n$" "$T/asked"
	printf 'command="sh" ssh-ed25519 AAAA x\n' > "$HOME/laptop-key.pub"; bring_key
	[ "$(grep -c . "$LET_IN")" -eq 2 ]
}

@test "asking for the stage by name is the yes" {
	copy_stage
	printf '#!/bin/bash\nsource "${0%%/*}/00-lib.sh"\necho "$WANT_AWAY" > "$T/away"\n' > repo/scripts/36-away.sh
	printf 'MACHINE=pc\n' > "$HOME/.install-config"
	touch "$HOME/.install-state/35-tailnet" "$HOME/.install-state/50-bkp-net"
	printf 'run_guard() { :; }\nruns_hyde() { false; }\nauto() { true; }\nrouted() { true; }\nresolves() { true; }\n' >> repo/scripts/00-lib.sh
	run bash repo/scripts/run.sh --only 36-away
	echo "$output"
	[ "$(cat "$T/away")" = yes ]
	grep -qx 'WANT_AWAY=yes' "$HOME/.install-config"
}

@test "only plain keys go into the start file, without names or options of their own" {
	eval "$(sed -n '/^door_keys()/,/^}/p' "$S/36-away.sh")"
	export DOOR=/etc/rebuild-door
	ssh-keygen -q -t ed25519 -N '' -C 'someone@laptop' -f "$T/k"
	{ cat "$T/k.pub"; echo '# a note'; echo 'command="sh" ssh-ed25519 AAAA x'; echo 'ssh-ed25519 AA"AA x'; echo; } > "$T/list"
	run door_keys < "$T/list"
	[ "${#lines[@]}" -eq 1 ]
	[ "$output" = "restrict,pty,command=\"/etc/rebuild-door/ask\" $(cut -d' ' -f1,2 "$T/k.pub")" ]
}

	# Ai - the hook out of the stage, with mkinitcpio's own words written down
load_hook() {
	sed -n '/^\$SUDO tee "\$DOOR_HOOK"/,/^EOF$/p' "$S/36-away.sh" | sed "1d;\$d; s|d=/etc/rebuild-door|d=$T/door|; s|/usr/local/bin/chip-check|chip-check|" > "$T/hook"
	mkdir -p "$T/door"; echo 'a key' > "$T/door/keys"
	export KERNELVERSION=7.0
	stand_in chip-check '[[ ! -e "$T/strange" ]]'
	local w
	for w in add_module add_udev_rule add_file add_systemd_unit add_symlink add_binary add_dir; do
		eval "$w() { [[ \"\${1:-}\" != - ]] || cat > /dev/null; echo \"$w \$*\" >> \"\$T/image\"; }"
	done
	map() { local f=$1 x; shift; for x in "$@"; do "$f" "$x"; done; }
	warning() { echo "warning: $*" >> "$T/warned"; }
	BUILDROOT="$T/root"; mkdir -p "$BUILDROOT/etc"
	# shellcheck source=/dev/null
	source "$T/hook"
	: > "$T/image"
}

@test "a chip that won't lock the door's key leaves the door out, never half a start file" {
	load_hook
	stand_in systemd-creds 'exit 1'
	build
	[ ! -s "$T/image" ]
	grep -q "can't be started" "$T/warned"
}

@test "the door's key goes in locked, never as it is" {
	load_hook
	stand_in systemd-creds 'echo LOCKED'
	build
	grep -qx "add_file - $T/door/hostkey.cred 600" "$T/image"
	[ "$(cat "$T/door/sealed/7.0")" = LOCKED ]
	run grep -E 'hostkey( |$)' "$T/image"
	[ -z "$output" ]
	grep -q 'sockets.target.wants/rebuild-door.socket' "$T/image"
	grep -q 'emergency.service.d' "$T/image"
}

@test "with no laptop let in, or after a start that nobody has said yes to, there is no door" {
	load_hook
	stand_in systemd-creds 'echo LOCKED'
	touch "$T/strange"
	mkdir -p "$T/door/sealed"; echo old > "$T/door/sealed/7.0"
	build
	[ ! -s "$T/image" ]
	[ ! -e "$T/door/sealed/7.0" ]
	grep -q "started differently" "$T/warned"
	rm "$T/strange"; : > "$T/door/keys"
	build
	[ ! -s "$T/image" ]
}

@test "a rebuild after remote forget takes the door away and goes on" {
	copy_stage
	mkdir -p "$T/door"
	WANT_AWAY=yes run bash repo/scripts/36-away.sh
	echo "$output"
	[ "$status" -eq 0 ]
	grep -qx "truncate -s 0 $T/door/keys" "$T/admin"
	grep -qx 'mkinitcpio -P' "$T/admin"
}

@test "the door's own SSH settings let in keys only, for one command" {
	local f="$T/sshd.conf"
	sed -n '/^\$SUDO tee "\$DOOR\/sshd.conf"/,/^EOF$/p' "$S/36-away.sh" | sed '1d;$d' | sed "s|\$DOOR|$T|" > "$f"
	for w in "PasswordAuthentication no" "KbdInteractiveAuthentication no" "AuthenticationMethods publickey" \
		"DisableForwarding yes" "ForceCommand $T/ask" "PermitRootLogin forced-commands-only" "UsePAM no"; do
		grep -qx "$w" "$f" || { echo "missing: $w"; false; }
	done
}

@test "a chip that is paired again gets a door that fits" {
	grep -A12 '^	if (( rc == 0 )); then' "$S/chip-check.sh" | grep -qx '		door || true'
}

@test "a chip that is paired again gives the VMs a key they can open" {
	a_door
	grep -A12 '^	if (( rc == 0 )); then' "$S/chip-check.sh" | grep -qx '		vm_key || true'
	eval "$(sed -n '/^vm_key()/,/^}/p' "$S/chip-check.sh")"
	export VM_KEY="$T/vm/a-key"
	mkdir -p "$T/vm"; stand_in systemctl 'echo "$*" >> "$T/did"'
	vm_key
	echo "one SECRET" > "$VM_KEY"
	vm_key
	[ ! -e "$T/did" ]
	echo two > "$T/chip"
	vm_key
	[ ! -e "$VM_KEY" ]
	[ -s "$VM_KEY.old-chip" ]
	grep -qx 'restart libvirtd.service' "$T/did"
}

	# Ai - the chip is a stand-in that opens only what it locked itself: "chip"
	#      holds its number, which a new chip or another start changes
a_door() {
	mkdir -p "$T/door/sealed" "$T/note" "$T/modules/7.0" "$T/modules/6.1-gone"
	echo linux > "$T/modules/7.0/pkgbase"
	echo SECRET > "$T/door/hostkey"; echo 'a key' > "$T/door/keys"
	echo one > "$T/chip"; echo "one SECRET" > "$T/door/sealed/7.0"
	sed -e "s|^DOOR=.*|DOOR=$T/door|; s|^KERNELS=.*|KERNELS=$T/modules|; s|^NOTE_DIR=.*|NOTE_DIR=$T/note|; s|^PACMAN_LOCK=.*|PACMAN_LOCK=$T/lck|; s|^GOOD=.*|GOOD=$T/good|" \
		"$S/chip-check.sh" > "$T/chip-check"
	stand_in systemd-creds 'case "$1" in
	encrypt) cat > /dev/null; [[ ! -e "$T/dead" ]] && echo locked ;;
	decrypt) read -r chip what < "${@: -2:1}"; [[ "$chip" == "$(cat "$T/chip")" ]] && echo "$what" ;; esac'
	stand_in mkinitcpio 'echo made >> "$T/made"; [[ ! -e "$T/full" ]] || exit 1
	mkdir -p "$T/door/sealed"; echo "$(cat "$T/chip") SECRET" > "$T/door/sealed/7.0"'
}

@test "a door whose key the chip no longer opens is made anew at the next start" {
	a_door
	bash "$T/chip-check" --door-opens
	bash "$T/chip-check" --door
	[ ! -e "$T/made" ]
	echo two > "$T/chip"
	run bash "$T/chip-check" --door-opens
	[ "$status" -ne 0 ]
	bash "$T/chip-check" --door
	bash "$T/chip-check" --door-opens
	[ "$(grep -c . "$T/made")" -eq 1 ]
}

@test "after a start the chip did not know, the door waits for your yes" {
	a_door
	echo two > "$T/chip"
	echo pcr7=A > "$T/good"; echo pcr7=B > "$T/note/shut"
	bash "$T/chip-check" --door
	[ ! -e "$T/made" ]
	run bash "$T/chip-check" --known
	[ "$status" -ne 0 ]
		# Ai - locked after wrong PINs, but the start is the same as ever
	echo pcr7=A > "$T/note/shut"
	bash "$T/chip-check" --known
	bash "$T/chip-check" --door
	[ -e "$T/made" ]
}

@test "a chip that locks nothing, or a full disk, never counts as a door that opens" {
	a_door
	echo two > "$T/chip"; touch "$T/dead"
	run bash "$T/chip-check" --door
	[ "$status" -ne 0 ]
	[ ! -e "$T/made" ]
	rm "$T/dead"; touch "$T/full" "$T/lck"
	run bash "$T/chip-check" --door
	[ "$status" -ne 0 ]
	[ ! -e "$T/made" ]
	rm "$T/lck"
	run bash "$T/chip-check" --door
	[ "$status" -ne 0 ]
		# Ai - once is enough, until the stage or a new pairing clears it
	rm "$T/full" "$T/made"
	run bash "$T/chip-check" --door
	[ "$status" -ne 0 ]
	[ ! -e "$T/made" ]
	run bash "$T/chip-check" --door-opens
	[ "$status" -ne 0 ]
	rm "$T/door/failed"
	bash "$T/chip-check" --door
	bash "$T/chip-check" --door-opens
	: > "$T/door/keys"; rm "$T/made"; echo three > "$T/chip"
	bash "$T/chip-check" --door
	[ ! -e "$T/made" ]
}


#    Dream while nobody sits there


@test "used from away only the streamed screen is on, and the PC's own keyboards go quiet" {
	command -v lua > /dev/null || skip "lua is not here"
	export DREAM_DIR="$D" XDG_RUNTIME_DIR="$T/run"
	mkdir -p "$T/run"
	cat > away.lua <<- 'LUA'
	package.path = os.getenv("DREAM_DIR") .. "/hypr/?.lua;" .. package.path
	dream = require("parts.read")
	local screens, off, keys, late, again = {}, {}, {}, false, nil
	hl = { on = function() end, timer = function(f, how) if how.type == "repeat" then again = f end return {} end, get_monitors = function() return {} end,
		unbind = function(k) keys[k] = nil end, bind = function(k, does, how) keys[k] = does .. (how.locked and " locked" or "") end,
		dsp = { exec_cmd = function(c) return c end },
		monitor = function(m) screens[#screens + 1] = m.output .. (m.disabled and " off" or " on") end,
		device = function(d) off[#off + 1] = d.name end,
		get_devices = function() return { { name = "at-keyboard" }, { name = "usb-board" }, { name = "usb-board-1" }, { name = "libvirtualhid-keyboard" }, { name = "new-thing" },
			{ name = "my-bluetooth-board" }, { name = "(libvirtualhid)-ps5-controller" }, { name = "power-button" }, late and { name = "late-board" } or nil } end }
	local read = dream.read
	dream.read = function(p)
		if p ~= "/proc/bus/input/devices" then return read(p) end
		return 'N: Name="AT Keyboard"\nS: Sysfs=/devices/platform/i8042/x\n\nN: Name="USB Board"\nS: Sysfs=/devices/pci0/usb1/x\n\nN: Name="libvirtualhid Keyboard"\nS: Sysfs=/devices/virtual/input/input11\n'
			.. '\nN: Name="My Bluetooth Board"\nS: Sysfs=/devices/virtual/misc/uhid/0005:1:1.1/input/input12\n\nN: Name="(libvirtualhid) PS5 Controller"\nS: Sysfs=/devices/virtual/misc/uhid/0003:1:1.2/input/input13\n'
			.. '\nN: Name="Power Button"\nS: Sysfs=/devices/platform/LNXPWRBN:00/input/input2\n' .. (late and '\nN: Name="Late Board"\nS: Sysfs=/devices/pci0/usb2/x\n' or "") .. (late == "bad" and '\nN: Name="Power Button"\nS: Sysfs=/devices/pci0/usb3/x\n' or "")
	end
	require("parts.away") require("parts.screens")
	dream.screens() dream.away()
	print(table.concat(screens, ","), table.concat(off, ","), keys.XF86PowerOff)
	if again then
		off = {} again() late = true again() again()
		late = "bad" again()
		print(table.concat(off, ","))
	end
	LUA
	run lua away.lua
	[ "$status" -eq 0 ] || { echo "$output"; false; }
	[[ "$output" != *SUNSHINE* && "$output" != *board* ]]
	touch "$T/run/rebuild-away"
	run lua away.lua
	[ "${lines[0]}" = "$(printf ' off,SUNSHINE on\tat-keyboard,usb-board,usb-board-1,my-bluetooth-board\tremote off locked')" ] || { echo "$output"; false; }
		# Ai - plugged in later, and a stick that calls itself the power button
	[ "${lines[1]}" = "late-board,power-button" ] || { echo "$output"; false; }
}

@test "after a start from away the lock comes first, and the rest waits for it" {
	command -v lua > /dev/null || skip "lua is not here"
	export DREAM_DIR="$D"
	sed "s|/run/rebuild-away|$T/mark|" "$D/hypr/parts/start.lua" > start.lua
	cat > begin.lua <<- 'LUA'
	package.path = os.getenv("DREAM_DIR") .. "/hypr/?.lua;" .. package.path
	dream = require("parts.read")
	local begin
	hl = { on = function(what, f) if what == "hyprland.start" then begin = f end end, exec_cmd = function(c) print(c) end }
	dofile("start.lua")
	begin()
	LUA
	run lua begin.lua
	[ "${#lines[@]}" -eq 1 ]
	[[ "$output" != *"lock now"* && "$output" != *"hyprctl locked"* ]]
	touch "$T/mark"
	run lua begin.lua
	[ "${#lines[@]}" -eq 2 ]
	[[ "${lines[0]}" == *"/bin/dream lock now" ]]
	[[ "${lines[1]}" == "locked() {"*"for _ in "*"dream-shell.service"* ]]
		# Ai - no lock, no desktop: it logs out before anything else starts
	stand_in hyprctl 'cat "$T/lock"'
	stand_in seq 'echo 1 2'
	stand_in sleep ':'
	for w in uwsm systemctl; do stand_in "$w" "echo $w \"\$1 \$2\" >> \"\$T/did\""; done
	echo '{"locked": false}' > "$T/lock"
	bash -c "${lines[1]}" || true
	[ "$(cat "$T/did")" = "uwsm stop " ]
	echo '{"locked": true}' > "$T/lock"; rm "$T/did"
	bash -c "${lines[1]}"
	grep -q 'uwsm finalize' "$T/did"
	run ! grep -q 'uwsm stop' "$T/did"
}

@test "the streamed screen does not go dark while a film runs on it" {
	export DREAM_DIR="$D" XDG_STATE_HOME="$T/state" XDG_RUNTIME_DIR="$T/run"
	stand_in hypridle ':'
	run bash "$D/bin/dream" idle
	[ "$status" -eq 0 ]
	grep -q "on-timeout = test -e $T/run/rebuild-away || hyprctl dispatch" "$T/state/dream/hypridle.conf"
		# Ai - put to sleep from away, it would wake up at home dark and deaf
	grep -qxF "	before_sleep_cmd = loginctl lock-session; [ ! -e $T/run/rebuild-away ] || systemd-run --user --quiet --collect /usr/local/bin/remote off" "$T/state/dream/hypridle.conf"
}

@test "a new login clears what a session used from away left behind" {
	mkdir -p "$T/run"; touch "$T/run/rebuild-away"
	XDG_RUNTIME_DIR="$T/run" sh -c '. "$1"' _ "$D/session/env.sh"
	[ ! -e "$T/run/rebuild-away" ]
}
