#!/usr/bin/env bats

	# Ai - the desktop question and a machine without HyDE: which answer counts,
	#      which stages run, which session opens, and that the desktop stage
	#      fetches nothing of HyDE when you chose Dream alone
	#      everything runs in a throwaway home with stand-ins for sudo, pacman
	#      and git, so nothing real is touched

# shellcheck disable=SC2016,SC2030,SC2031

bats_require_minimum_version 1.5.0

setup() {
	S="$BATS_TEST_DIRNAME/../scripts"
	export HOME="$BATS_TEST_TMPDIR/home" LOGDIR="$BATS_TEST_TMPDIR/logs" NO_COLOR=1
	export USER="${USER:-tester}" CALLS="$BATS_TEST_TMPDIR/calls.txt"
	unset REBUILD_AUTO REBUILD_RUN STAGE WANT_HYDE WANT_DREAM WANT_DESKTOPS WANT_CHAOTIC_REMOVE
	unset XDG_DATA_HOME XDG_CONFIG_HOME XDG_STATE_HOME HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP
	mkdir -p "$HOME/.install-state" "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/way" "$BATS_TEST_TMPDIR/x"
	: > "$CALLS"
	cd "$BATS_TEST_TMPDIR" || return 1
}

stage() { bash "$BATS_TEST_DIRNAME/stage.sh" "$1"; }

config() { printf '%s\n' "$@" > "$HOME/.install-config"; }

has_hyde_files() { mkdir -p "$HOME/.local/share/hypr"; touch "$HOME/.local/share/hypr/hyde.lua"; }

shows() { grep -qxF -- "$1" <<< "$output" || { echo "missing: $1"; echo "$output"; return 1; }; }

WHICH='with_hyde && echo HYDE; with_dream && echo DREAM; desktop_unasked && echo ASK; true'


#    The answer

@test "a new machine is asked" {
	config MACHINE=pc
	run stage "$WHICH"
	shows ASK
}

@test "an install from before the question counts as HyDE and is not asked" {
	config WANT_DESKTOPS=none
	run stage "$WHICH"
	[ "$output" = HYDE ]
	config WANT_CHAOTIC_REMOVE=yes
	run stage "$WHICH"
	[ "$output" = HYDE ]
}

@test "a machine that has HyDE is not asked, whatever its answers say" {
	config MACHINE=pc
	has_hyde_files
	run stage "$WHICH"
	[ "$output" = HYDE ]
}

@test "a finished desktop stage counts as HyDE too" {
	config MACHINE=pc
	touch "$HOME/.install-state/20-desktop"
	run stage "$WHICH"
	[ "$output" = HYDE ]
}

@test "the laptop's own answers alone don't count as an older install" {
	config MACHINE=laptop WANT_DOCKER=no WANT_STACKS=none
	run stage "$WHICH"
	shows ASK
}

@test "Dream alone stays Dream alone, also over a home that had HyDE" {
	config WANT_HYDE=no WANT_DREAM=yes WANT_DESKTOPS=none
	has_hyde_files
	run stage "$WHICH"
	[ "$output" = DREAM ]
}

@test "no desktop at all is asked again" {
	config WANT_HYDE=no WANT_DREAM=no
	export DESKTOP_LISTS="$BATS_TEST_TMPDIR/lists"
	run stage "$WHICH"
	shows ASK
		# Ai - with another desktop added there is one, so it is not asked
	mkdir lists
	touch lists/plasma.pkgs
	run stage "$WHICH"
	[ "$output" = "" ]
}

@test "the question: three answers, one letter is enough, anything else asks again" {
	local reply want
	while read -r reply want; do
		config MACHINE=pc
		run stage "N=0; ask() { [[ -f tried ]] && { echo $reply; return; }; touch tried; echo nonsense; }
			ask_desktop > /dev/null"
		[ "$status" -eq 0 ]
		rm -f tried
		[ "$(grep '^WANT_' "$HOME/.install-config" | tr '\n' ' ')" = "$want " ]
	done << 'ANSWERS'
dream WANT_HYDE=no WANT_DREAM=yes
D WANT_HYDE=no WANT_DREAM=yes
HyDE WANT_HYDE=yes WANT_DREAM=no
both WANT_HYDE=yes WANT_DREAM=yes
ANSWERS
}


#    The stages

@test "Dream is a stage right after the desktop, only where it was chosen" {
	config WANT_HYDE=no WANT_DREAM=yes
	run bash "$S/run.sh" --list
	[ "$status" -eq 0 ]
	[ "$(awk '/20-desktop/ { getline; print $2 }' <<< "$output")" = 25-shell ]

	config WANT_HYDE=yes WANT_DREAM=no
	run bash "$S/run.sh" --list
	[ "$status" -eq 0 ]
	run ! grep -q 25-shell <<< "$output"
}

@test "a problem of the Dream stage from before the restart stays on the list" {
	mkdir -p "$LOGDIR"
	printf 'soft\t25-shell     keep\n' > "$LOGDIR/failures.txt"
	config WANT_HYDE=no WANT_DREAM=yes
	run stage 'roll_failures 30-security'
	grep -q keep "$LOGDIR/failures.txt"
	config WANT_HYDE=yes WANT_DREAM=no
	run stage 'roll_failures 30-security'
	run ! grep -q keep "$LOGDIR/failures.txt"
}

	# Ai - run.sh itself, in a copy of the scripts whose stages only write their
	#      name down; it runs hands off, and the restart is a stand-in
copy_run() {
	local f
	mkdir -p repo
	cp -R "$S" repo/scripts
	for f in repo/scripts/[1-9][0-9]-*.sh; do
		printf '#!/usr/bin/env bash\nn="$(basename "$0" .sh)"\necho "$n" >> "$CALLS"\n[[ "$n" == "${BREAK:-}" ]] && exit 1\ntouch "$HOME/.install-state/$n"\n' > "$f"
	done
	cat >> repo/scripts/00-lib.sh << 'LIB'
auto() { true; }
routed() { true; }
resolves() { true; }
sudo_keepalive() { :; }
run_guard() { :; }
SUDO=nothing
nothing() { [[ "$*" == "systemctl reboot" ]] && echo REBOOT >> "$CALLS"; return 0; }
LIB
}
calls() { tr '\n' ' ' < "$CALLS"; }

@test "with Dream chosen the one restart comes after it, and the rest carries on" {
	copy_run
	config MACHINE=pc WANT_HYDE=no WANT_DREAM=yes
	run bash repo/scripts/run.sh
	[ "$status" -eq 75 ]
	[ "$(calls)" = "10-base 20-desktop 25-shell REBOOT " ]
		# Ai - a restart gives the machine a new number
	echo another > "$HOME/.install-state/.reboot-due"
	: > "$CALLS"
	run bash repo/scripts/run.sh
	[ "$status" -eq 0 ]
	[[ "$(calls)" == "26-desktops 30-security "*"35-tailnet " ]]
}

@test "when Dream fails the restart still comes, and Dream is tried again after it" {
	copy_run
	config MACHINE=pc WANT_HYDE=no WANT_DREAM=yes
	BREAK=25-shell run bash repo/scripts/run.sh
	[ "$status" -eq 75 ]
	[ "$(calls)" = "10-base 20-desktop 25-shell REBOOT " ]
	echo another > "$HOME/.install-state/.reboot-due"
	: > "$CALLS"
	run bash repo/scripts/run.sh
	[ "$status" -eq 0 ]
	[[ "$(calls)" == "25-shell 26-desktops "* ]]
}

@test "an older install runs as before: no Dream stage, the answer is written down" {
	copy_run
	config MACHINE=pc WANT_DESKTOPS=none
	run bash repo/scripts/run.sh
	[ "$status" -eq 75 ]
	[ "$(calls)" = "10-base 20-desktop REBOOT " ]
	grep -qx WANT_HYDE=yes "$HOME/.install-config"
	grep -qx WANT_DREAM=no "$HOME/.install-config"
	: > "$CALLS"
	run bash repo/scripts/run.sh
	[ "$status" -eq 0 ]
	run ! grep 25-shell "$CALLS"
	run bash repo/scripts/run.sh --only 25-shell
	[ "$(tail -n 1 "$CALLS")" = 25-shell ]
}

@test "Dream added by hand beside HyDE is no stage and keeps its mark" {
	copy_run
	config MACHINE=pc WANT_HYDE=yes WANT_DREAM=no
	touch "$HOME/.install-state/10-base" "$HOME/.install-state/25-shell"
	run bash repo/scripts/run.sh --from 20-desktop
	[ "$status" -eq 75 ]
	[ "$(calls)" = "20-desktop REBOOT " ]
	[ -f "$HOME/.install-state/25-shell" ]
	[[ "$output" == *"stage 2 of 12"* ]]
		# Ai - asked for by name it runs, and what comes after it
	: > "$CALLS"
	run bash repo/scripts/run.sh --from 25-shell
	[ "$status" -eq 0 ]
	[[ "$(calls)" == "25-shell 26-desktops "* ]]
}

@test "without Dream in, the restart doesn't send you to the login screen" {
	copy_run
	sed -i 's/^auto() .*/auto() { false; }/' repo/scripts/00-lib.sh
	config MACHINE=pc WANT_HYDE=no WANT_DREAM=yes WANT_DESKTOPS=none WANT_DOCKER=no WANT_STACKS=none \
		WANT_TAILSCALE=no WANT_OLLAMA=no WANT_SUNSHINE=no WANT_LIBREWOLF=no WANT_WATCH=no
	BREAK=25-shell run bash repo/scripts/run.sh
	[[ "$output" == *"CTRL + ALT + F3"* ]]
	rm -f "$HOME/.install-state/20-desktop"
	run bash repo/scripts/run.sh
	[[ "$output" == *"log in to Dream"* ]]
}

@test "stopping after the desktop stage restarts right there" {
	copy_run
	config MACHINE=pc WANT_HYDE=no WANT_DREAM=yes
	run bash repo/scripts/run.sh --until 20-desktop
	[ "$status" -eq 75 ]
	[ "$(calls)" = "10-base 20-desktop REBOOT " ]
}


#    Which one opens

opens() { run stage "WAYLAND_SESSIONS=way X_SESSIONS=x; login_session '$1' || echo NONE"; }

@test "Dream opens by itself where it was chosen" {
	touch way/hyprland.desktop way/hyprland-uwsm.desktop way/dream.desktop
	config WANT_HYDE=no WANT_DREAM=yes
	opens ""; [ "$output" = dream.desktop ]
	config WANT_HYDE=yes WANT_DREAM=yes
	opens ""; [ "$output" = dream.desktop ]
}

@test "without HyDE a bare Hyprland never opens" {
	touch way/hyprland.desktop way/hyprland-uwsm.desktop
	config WANT_HYDE=no WANT_DREAM=yes
	opens hyprland-uwsm.desktop; [ "$output" = NONE ]
	touch way/dream.desktop
	opens hyprland-uwsm.desktop; [ "$output" = dream.desktop ]
}

@test "the one you chose stays while it is there, and HyDE is as before" {
	touch way/hyprland-uwsm.desktop way/dream.desktop x/plasma.desktop
	config WANT_HYDE=yes WANT_DREAM=yes
	opens hyprland-uwsm.desktop; [ "$output" = hyprland-uwsm.desktop ]
	opens plasma.desktop; [ "$output" = plasma.desktop ]
	opens gone.desktop; [ "$output" = dream.desktop ]
	config WANT_DESKTOPS=none
	opens ""; [ "$output" = hyprland-uwsm.desktop ]
}


#    The desktop stage

	# Ai - stand-ins: each writes down that it was called and does nothing
	#      sudo swallows what is written through it
stand_ins() {
	local c
	for c in sudo pacman git systemctl localectl loadkeys hyprctl mkinitcpio lspci; do
		printf '#!/usr/bin/env bash\nprintf "%%s\\n" "%s $*" >> "$CALLS"\n[[ "%s" == sudo && ! -t 0 ]] && timeout 2 cat > /dev/null\nexit 0\n' "$c" "$c" > "bin/$c"
		chmod +x "bin/$c"
	done
		# Ai - the sudo keeper sleeps 50 seconds, and bats would wait for it
	printf '#!/bin/sh\nexec /usr/bin/sleep 0.2\n' > bin/sleep
	chmod +x bin/sleep
	export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

@test "the desktop stage without HyDE fetches and runs nothing of it" {
	[ "$(id -u)" -ne 0 ] || skip "as root it would write to the real system"
	stand_ins
	touch "$HOME/.install-state/10-base"
	config MACHINE=pc "USERNAME=$(id -un)" WANT_HYDE=no WANT_DREAM=yes
	run bash "$S/20-desktop.sh" < /dev/null
	run ! grep -iE '^git |hyde|install\.sh' "$CALLS"
	[ ! -e "$HOME/HyDE" ]
	[ ! -e "$HOME/.config/hypr/hyprland.lua" ]
		# Ai - and it brings what the machine needs itself
	grep -qE '^sudo pacman -S .* hyprland uwsm sddm ' "$CALLS"
	grep -q '^sudo systemctl enable sddm' "$CALLS"
	run ! grep -E 'pacman -S .*(waybar|rofi|dunst|wlogout|firefox|nwg-|kvantum|blueman)' "$CALLS"
	cmp "$HOME/.zshrc" "$S/../configs/zshrc"
	grep -q ELECTRON_OZONE "$HOME/.config/uwsm/env.d/20-rebuild-session.sh"
}

@test "a shell settings file of yours is never replaced" {
	[ "$(id -u)" -ne 0 ] || skip "as root it would write to the real system"
	stand_ins
	touch "$HOME/.install-state/10-base"
	echo "mine" > "$HOME/.zshrc"
	config MACHINE=pc "USERNAME=$(id -un)" WANT_HYDE=no WANT_DREAM=yes
	run bash "$S/20-desktop.sh" < /dev/null
	[ "$(cat "$HOME/.zshrc")" = mine ]
}

@test "the shell settings are written right" {
	command -v zsh > /dev/null || skip "zsh is not here"
	zsh -n "$S/../configs/zshrc"
}


#    The desktop command

@test "the desktop command names HyDE only where it is" {
	config WANT_HYDE=no WANT_DREAM=yes
	run bash "$S/desktop.sh" list
	run ! grep -qi hyde <<< "$output"
	has_hyde_files
	config WANT_HYDE=yes
	run bash "$S/desktop.sh" list
	grep -q "HyDE on Hyprland" <<< "$output"
}
