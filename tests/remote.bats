#!/usr/bin/env bats
	# Ai - remote on: which screen the laptop gets, with stand-ins for Hyprland,
	#      systemd and Sunshine; nothing real is started
# shellcheck disable=SC2016  # the stand-ins expand $T themselves

setup() {
	T="$BATS_TEST_TMPDIR"; export T HOME="$BATS_TEST_TMPDIR/home" HYPRLAND_INSTANCE_SIGNATURE=x
	unset XDG_CONFIG_HOME
	mkdir -p "$T/bin" "$HOME"
	printf '#!/bin/sh\ntest -e "$T/vm"\n' > "$T/bin/systemd-detect-virt"
	printf '#!/bin/sh\necho "$*" >> "$T/sys"\n' > "$T/bin/systemctl"
	cat > "$T/bin/hyprctl" <<'S'
#!/bin/sh
echo "$*" >> "$T/hypr"
case "$*" in
	"monitors -j") cat "$T/screens" ;;
	"monitors all") grep -o SUNSHINE "$T/screens" ;;
	"output create headless SUNSHINE") test -e "$T/no-screen" || echo '[{"name":"Virtual-1"},{"name":"SUNSHINE"}]' > "$T/screens" ;;
	"output remove SUNSHINE") echo '[{"name":"Virtual-1"}]' > "$T/screens" ;;
	*"dream lock now"*) test ! -e "$T/second-way" || touch "$T/locked" ;;
	"locked -j") echo "{\"locked\": $(test -e "$T/locked" && echo true || echo false)}" ;;
esac
exit 0
S
	chmod +x "$T/bin"/*; PATH="$T/bin:$PATH"
	echo '[{"name":"Virtual-1"}]' > "$T/screens"
	CONF="$HOME/.config/sunshine/sunshine.conf"
		# Ai - the mark and the lock file lie in a throwaway folder
	sed "s|^AWAY_MARK=.*|AWAY_MARK=\"$T/away\"|; s|/etc/rebuild-door|$T/door|g" "$BATS_TEST_DIRNAME/../scripts/remote.sh" > "$T/remote"
	chmod +x "$T/remote"; R="$T/remote"
}

@test "in a VM the laptop gets the VM's own screen, and no other one is made" {
	touch "$T/vm"
	run bash "$R" on
	[ "$status" -eq 0 ]
	grep -qx 'output_name = Virtual-1' "$CONF"
	run grep -c 'create headless' "$T/hypr"
	[ "$output" = 0 ]
}

@test "on the PC it gets one of its own, and what you open opens there" {
	run bash "$R" on
	grep -qx 'output_name = SUNSHINE' "$CONF"
	grep -q 'output create headless SUNSHINE' "$T/hypr"
	grep -q 'dispatch hl.dsp.focus({monitor="SUNSHINE"})' "$T/hypr"
}

@test "Sunshine starts anew only when the screen is another one" {
	bash "$R" on; grep -c ' stop ' "$T/sys" > "$T/one"
	bash "$R" on; grep -c ' stop ' "$T/sys" > "$T/two"
	[ "$(cat "$T/one")" = 1 ]
	[ "$(cat "$T/two")" = 1 ]
	[ "$(grep -c '^output_name' "$CONF")" = 1 ]
}

@test "Sunshine is told which card draws the laptop's screen, by its place in the PC" {
	eval "$(sed -n '/^nvidia_card()/,/^}/p' "$BATS_TEST_DIRNAME/../scripts/80-remote.sh")"
	local d
	for d in 0000:00:02.0:0x8086:0x038000 0000:01:00.0:0x10de:0x030000 0000:01:00.1:0x10de:0x040300; do
		mkdir -p "$T/pci/${d:0:12}"
		echo "${d:13:6}" > "$T/pci/${d:0:12}/vendor"; echo "${d:20}" > "$T/pci/${d:0:12}/class"
	done
	PCI="$T/pci" run nvidia_card
	[ "$output" = /dev/dri/by-path/pci-0000:01:00.0-render ]
	rm -r "$T/pci/0000:01:00.0"
	PCI="$T/pci" run nvidia_card
	[ "$status" -ne 0 ]
	[ -z "$output" ]
}

@test "a screen name that isn't one never reaches the settings" {
	touch "$T/vm"; echo '[{"name":"x\" y"}]' > "$T/screens"
	run bash "$R" on
	grep -qx 'output_name = SUNSHINE' "$CONF"
}

@test "remote game makes a VM's screen smaller, off gives it back; the PC's stays" {
	touch "$T/vm"
	bash "$R" game; grep -q 'eval hl.monitor({output="Virtual-1", mode="1280x720@60"' "$T/hypr"
	bash "$R" off; grep -qx reload "$T/hypr"
	rm "$T/vm" "$T/hypr"
	bash "$R" game
	run grep -c 'eval\|reload' "$T/hypr"
	[ "$output" = 0 ]
}


#    Nobody at the PC


away_here() {
	printf '#!/bin/sh\ntest "$1" = lock-session || exit 0\necho lock >> "$T/hypr"; test -e "$T/stuck" || touch "$T/locked"\n' > "$T/bin/loginctl"
	printf '#!/bin/sh\necho "$*" >> "$T/run"\n' > "$T/bin/systemd-run"
	printf '#!/bin/sh\n:\n' > "$T/bin/sleep"
	printf '#!/bin/sh\necho "$*" >> "$T/sys"\ncase "$*" in *is-active*) exit 1 ;; "start --no-ask"*) test ! -e "$T/no-door" ;; esac\n' > "$T/bin/systemctl"
	chmod +x "$T/bin"/*
}

@test "remote away locks before anything is shown, and marks the PC as left alone" {
	away_here
	run bash "$R" away
	echo "$output"
	[ "$status" -eq 0 ]
	[ -e "$T/away" ]
	[ "$(grep -nx 'lock' "$T/hypr" | cut -d: -f1)" -lt "$(grep -n 'create headless' "$T/hypr" | cut -d: -f1)" ]
	grep -q 'rebuild-remote-watch' "$T/run"
	grep -qx 'output_name = SUNSHINE' "$CONF"
}

@test "a PC that will not lock is not shown" {
	away_here; touch "$T/stuck"
	run bash "$R" away
	[ "$status" -ne 0 ]
	[ ! -e "$T/away" ]
	run grep -c 'start' "$T/sys"
	[ "$output" = 0 ]
}

@test "coming back to a stream that still runs changes no screen" {
	away_here
	bash "$R" away; : > "$T/hypr"
	bash "$R" away
	run grep -c '^reload' "$T/hypr"
	[ "$output" = 0 ]
}

@test "remote off locks, takes the mark away and brings the screens back" {
	away_here
	bash "$R" away; rm "$T/locked"; : > "$T/hypr"
	run bash "$R" off
	[ "$status" -eq 0 ]
	[ ! -e "$T/away" ]
	[ -e "$T/locked" ]
	grep -qx reload "$T/hypr"
	grep -q 'dpms({ action = "enable" })' "$T/hypr"
}

@test "a PC that will not lock again stays dark, says so, and somebody keeps trying" {
	away_here
	bash "$R" away; rm "$T/locked"; touch "$T/stuck"; : > "$T/hypr"
	run bash "$R" off
	[ "$status" -ne 0 ]
	[[ "$output" == *"would not lock"* ]]
	[ -e "$T/away" ]
	run grep -cE '^reload|output remove' "$T/hypr"
	[ "$output" = 0 ]
	: > "$T/run"
	run bash "$R" away
	[ "$status" -ne 0 ]
	grep -q 'rebuild-remote-watch' "$T/run"
}

@test "the lock has a second way when nobody hears the first" {
	away_here; touch "$T/stuck" "$T/second-way"
	run bash "$R" away
	[ "$status" -eq 0 ]
	[ -e "$T/locked" ]
}

@test "with no desktop there is nothing to lock, and the mark goes" {
	away_here
	bash "$R" away; rm "$T/locked"; touch "$T/stuck"
	printf '#!/bin/sh\necho "$*" >> "$T/hypr"\nexit 1\n' > "$T/bin/hyprctl"
	run bash "$R" off
	[ "$status" -eq 0 ]
	[ ! -e "$T/away" ]
}

@test "without the screen for the laptop nothing is streamed" {
	away_here; touch "$T/no-screen"
	run bash "$R" away
	[ "$status" -ne 0 ]
	[[ "$output" == *"could not be made"* ]]
	[ ! -e "$T/away" ]
	run grep -c '^--user start' "$T/sys"
	[ "$output" = 0 ]
}

	# Ai - the watcher counts in rounds; each "sleep 30" is one line in rounds
watching() {
	printf '#!/bin/sh\necho x >> "$T/rounds"\ntest "$(grep -c . "$T/rounds")" != "${CUT_AT:-0}" || rm -f "$T/stream"\n' > "$T/bin/sleep"
	printf '#!/bin/sh\ncat "$T/stream" 2> /dev/null\n' > "$T/bin/ss"
	chmod +x "$T/bin"/*; : > "$T/rounds"
}

@test "a stream that shows only the lock counts as gone, and the screens stay dark" {
	away_here
	bash "$R" away
	watching; echo open > "$T/stream"; : > "$T/hypr"
	run bash "$R" watch
	[ "$status" -eq 0 ]
	[ ! -e "$T/away" ]
	[ "$(grep -c . "$T/rounds")" -ge 24 ]
	grep -q 'dpms({ action = "disable" })' "$T/hypr"
}

@test "a stream in use is left alone, and a minute after it ends the PC locks" {
	away_here
	bash "$R" away; rm "$T/locked"
	watching; echo open > "$T/stream"; : > "$T/hypr"
	CUT_AT=40 run bash "$R" watch
	[ "$status" -eq 0 ]
	[ "$(grep -c . "$T/rounds")" -ge 63 ]
	[ -e "$T/locked" ]
}

@test "remote pair gives Sunshine the laptop's digits and makes no screen" {
	away_here
	printf '#!/bin/sh\necho open\n' > "$T/bin/ss"
	mkdir -p "$HOME/.config/sunshine"
	printf '{"root":{"named_devices":[]}}' > "$HOME/.config/sunshine/sunshine_state.json"
		# Ai - alone it only waits, so the laptop can ask whether it is known
	run bash "$R" pair
	echo "$output"
	[ "$status" -eq 0 ]
	grep -q '^--user start' "$T/sys"
		# Ai - with digits: Sunshine reads them, and a laptop came
	cat > "$T/bin/systemd-run" << 'EOF'
#!/bin/sh
echo "$*" > "$T/ran"; cat > "$T/digits"
[ -e "$T/nobody" ] || printf '{"root":{"named_devices":[{"name":"x"}]}}' > "$HOME/.config/sunshine/sunshine_state.json"
EOF
	chmod +x "$T/bin/systemd-run"
	touch "$T/nobody"
	run bash "$R" pair 1234
	[ "$status" -ne 0 ]
	rm "$T/nobody"
	run bash "$R" pair 1234
	echo "$output"
	[ "$status" -eq 0 ]
	[ "$(head -n 1 <<< "$output")" = ready ]
	[ "$(cat "$T/digits")" = 1234 ]
	[[ "$(cat "$T/ran")" == *"sunshine -0" ]]
	grep -q '^--user stop rebuild-remote-pair' "$T/sys"
	[ "$(jq -r '.root.named_devices[].name' "$HOME/.config/sunshine/sunshine_state.json")" = laptop ]
	[ ! -e "$T/hypr" ]
}

@test "remote forget shuts a lost laptop out of the PC, its start file and the Pi" {
	mkdir -p "$HOME/.ssh" "$T/door"
	printf 'ssh-ed25519 AAAA/me+ me\nssh-ed25519 AAAA/lost+= laptop\n' > "$HOME/.ssh/authorized_keys"
	printf 'restrict,pty,command="x" ssh-ed25519 AAAA/me+\nrestrict,pty,command="x" ssh-ed25519 AAAA/lost+=\n' > "$T/door/keys"
	printf '#!/bin/sh\ntest ! -e "$T/no-sudo" || exit 1\ntest "$1" = -v || "$@"\n' > "$T/bin/sudo"
	printf '#!/bin/sh\necho "$*" >> "$T/made"\n' > "$T/bin/mkinitcpio"
		# an old card's Pi is still listed, the one written again is pi-1
	printf '#!/bin/sh\necho "OLD pi me linux offline, last seen 9d ago"\necho "ADDRESS pi-1 me linux -"\necho "NO pixel me android -"\n' > "$T/bin/tailscale"
	printf '#!/bin/sh\necho "$*" >> "$T/pi"\n' > "$T/bin/ssh"
	mkdir -p "$HOME/.config/sunshine"
	printf '{"username":"me","root":{"named_devices":[{"name":"laptop"}]}}' > "$HOME/.config/sunshine/sunshine_state.json"
	chmod +x "$T/bin"/*
		# Ai - a wrong admin password changes nothing
	touch "$T/no-sudo"
	run bash "$R" forget
	[ "$status" -ne 0 ]
	grep -q ' laptop$' "$HOME/.ssh/authorized_keys"
	rm "$T/no-sudo"
	run bash "$R" forget
	echo "$output"
	[ "$status" -eq 0 ]
	[ "$(cat "$HOME/.ssh/authorized_keys")" = 'ssh-ed25519 AAAA/me+ me' ]
	[ "$(cat "$T/door/keys")" = 'restrict,pty,command="x" ssh-ed25519 AAAA/me+' ]
	grep -qx -- '-P' "$T/made"
	[ "$(jq -c . "$HOME/.config/sunshine/sunshine_state.json")" = '{"username":"me","root":{"named_devices":[]}}' ]
	grep -q "pi@ADDRESS sed -i '/^restrict,/d'" "$T/pi"
		# Ai - one that was cut off after the first half is finished by the next
	echo 'restrict,pty,command="x" ssh-ed25519 AAAA/lost+=' >> "$T/door/keys"
	bash "$R" forget
	[ "$(cat "$T/door/keys")" = 'restrict,pty,command="x" ssh-ed25519 AAAA/me+' ]
		# Ai - no list of keys any more, and a Tailscale that knows no Pi
	rm "$HOME/.ssh/authorized_keys"
	printf '#!/bin/sh\nexit 1\n' > "$T/bin/tailscale"
	run bash "$R" forget
	[ "$status" -eq 0 ]
	[ ! -s "$T/door/keys" ]
	[[ "$output" == *"The Pi was not reached"* ]]
	[[ "$output" == *"Take the laptop off your tailnet too"* ]]
}

@test "a door that will not open leaves no PC with dark screens behind" {
	away_here; touch "$T/no-door"
	run bash "$R" away
	[ "$status" -ne 0 ]
	[ ! -e "$T/away" ]
}
