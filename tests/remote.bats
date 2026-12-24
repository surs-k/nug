#!/usr/bin/env bats
	# Ai - remote on: which screen the laptop gets, with stand-ins for Hyprland,
	#      systemd and Sunshine; nothing real is started
# shellcheck disable=SC2016  # the stand-ins expand $T themselves

setup() {
	T="$BATS_TEST_TMPDIR"; export T HOME="$BATS_TEST_TMPDIR/home" HYPRLAND_INSTANCE_SIGNATURE=x
	mkdir -p "$T/bin" "$HOME"
	printf '#!/bin/sh\ntest -e "$T/vm"\n' > "$T/bin/systemd-detect-virt"
	printf '#!/bin/sh\necho "$*" >> "$T/sys"\n' > "$T/bin/systemctl"
	cat > "$T/bin/hyprctl" <<'S'
#!/bin/sh
echo "$*" >> "$T/hypr"
case "$*" in
	"monitors -j") cat "$T/screens" ;;
	"monitors all") grep -o SUNSHINE "$T/screens" ;;
esac
exit 0
S
	chmod +x "$T/bin"/*; PATH="$T/bin:$PATH"
	echo '[{"name":"Virtual-1"}]' > "$T/screens"
	CONF="$HOME/.config/sunshine/sunshine.conf"
	R="$BATS_TEST_DIRNAME/../scripts/remote.sh"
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
