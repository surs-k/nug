#!/usr/bin/env bats

	# Ai - Dream is the only desktop: which stages run and when the restart
	#      comes, that a system which still runs HyDE is left alone, that HyDE's
	#      leftovers in a kept home go aside, and what the desktop stage brings
	#      everything runs in a throwaway home with stand-ins for sudo, pacman
	#      and git, so nothing real is touched

# shellcheck disable=SC2016,SC2030,SC2031

bats_require_minimum_version 1.5.0

setup() {
	S="$BATS_TEST_DIRNAME/../scripts"
	export HOME="$BATS_TEST_TMPDIR/home" LOGDIR="$BATS_TEST_TMPDIR/logs" NO_COLOR=1
	export USER="${USER:-tester}" CALLS="$BATS_TEST_TMPDIR/calls.txt"
	unset REBUILD_AUTO REBUILD_RUN STAGE
	unset XDG_DATA_HOME XDG_CONFIG_HOME XDG_STATE_HOME HYPRLAND_INSTANCE_SIGNATURE XDG_CURRENT_DESKTOP
	mkdir -p "$HOME/.install-state" "$BATS_TEST_TMPDIR/bin" "$BATS_TEST_TMPDIR/way" "$BATS_TEST_TMPDIR/x"
	: > "$CALLS"
	cd "$BATS_TEST_TMPDIR" || return 1
}

stage() { bash "$BATS_TEST_DIRNAME/stage.sh" "$1"; }

config() { printf '%s\n' "$@" > "$HOME/.install-config"; }

shows() { grep -qxF -- "$1" <<< "$output" || { echo "missing: $1"; echo "$output"; return 1; }; }

#    A home that had HyDE

@test "HyDE's leftover shell files go aside, and what you typed stays" {
	mkdir -p "$HOME/.config/zsh/conf.d/hyde" "$HOME/.config/uwsm/env.d"
	echo 'export ZDOTDIR=x' > "$HOME/.zshenv"
	echo old > "$HOME/.zshrc"
	echo typed > "$HOME/.config/zsh/.zsh_kept"
	touch "$HOME/.config/zsh/.zshrc" "$HOME/.config/uwsm/env.d/00-hyde.sh" "$HOME/.config/uwsm/env.d/50-mine.sh"
	run stage hyde_leftovers_aside
	[ "$status" -eq 0 ]
	[ ! -e "$HOME/.zshenv" ] && [ ! -e "$HOME/.zshrc" ] && [ ! -e "$HOME/.config/zsh" ]
	[ ! -e "$HOME/.config/uwsm/env.d/00-hyde.sh" ] && [ -e "$HOME/.config/uwsm/env.d/50-mine.sh" ]
	[ "$(cat "$HOME/.zsh_kept")" = typed ]
	[ "$(cat "$HOME"/.rebuild/hyde-aside-*/.zshrc)" = old ]
		# Ai - shell files of your own are not HyDE's
	mkdir -p "$HOME/.config/zsh"
	echo 'export ZDOTDIR=x' > "$HOME/.zshenv"
	run stage hyde_leftovers_aside
	[ -e "$HOME/.zshenv" ] && [ -e "$HOME/.config/zsh" ]
}

@test "of two files with one name the newer is used, and the older one stays beside it" {
	mkdir -p "$HOME/.config/zsh/conf.d/hyde"
	echo 'export ZDOTDIR=x' > "$HOME/.zshenv"
	echo before-hyde > "$HOME/.zsh_kept";  touch -d '-9 days' "$HOME/.zsh_kept"
	echo since > "$HOME/.config/zsh/.zsh_kept"
	echo mine > "$HOME/.zsh_newer"
	echo stale > "$HOME/.config/zsh/.zsh_newer"; touch -d '-9 days' "$HOME/.config/zsh/.zsh_newer"
	run stage hyde_leftovers_aside
	[ "$status" -eq 0 ]
	[ "$(cat "$HOME/.zsh_kept")" = since ]
	[ "$(cat "$HOME/.zsh_kept.~1~")" = before-hyde ]
	[ "$(cat "$HOME/.zsh_newer")" = mine ]
}

@test "the AI trial's own commands go aside, a command of yours stays" {
	mkdir -p "$HOME/.local/bin" "$HOME/.local/share/applications"
	printf '#!/bin/sh\n# Made 12 Dec 2026 for the AI trial; the installer will replace it.\n' > "$HOME/.local/bin/odysseus"
	printf '#!/bin/sh\n# mine\n' > "$HOME/.local/bin/comfyui"
	touch "$HOME/.local/share/applications/ai-trial-odysseus.desktop"
	run stage 'trial_aside odysseus; trial_aside comfyui; trial_aside odysseus'
	[ "$status" -eq 0 ]
	[ ! -e "$HOME/.local/bin/odysseus" ] && [ -s "$HOME/.rebuild/trial-aside/.local/bin/odysseus" ]
	[ ! -e "$HOME/.local/share/applications/ai-trial-odysseus.desktop" ]
	[ -s "$HOME/.local/bin/comfyui" ]
	[ "$(grep -c 'put aside' <<< "$output")" -eq 1 ]
}

@test "a home older than the system counts as kept, a new one does not" {
	mkdir -p "$BATS_TEST_TMPDIR/etc-later"
	SYS_ETC="$BATS_TEST_TMPDIR/etc-later" run stage 'home_kept && echo kept || echo new'
	if [ "$(stat -c %W "$HOME")" = "$(stat -c %W "$BATS_TEST_TMPDIR/etc-later")" ]; then
		sleep 1.1; rmdir "$BATS_TEST_TMPDIR/etc-later"; mkdir "$BATS_TEST_TMPDIR/etc-later"
		SYS_ETC="$BATS_TEST_TMPDIR/etc-later" run stage 'home_kept && echo kept || echo new'
	fi
	shows kept
	SYS_ETC="$HOME" run stage 'home_kept && echo kept || echo new'
	shows new
}

@test "your own list of places stays on a kept home, a new home gets the standard one" {
	{ echo 'GIVEN="$HOME/.rebuild/given"'; sed -n '/^give() {/,/^}/p' "$S/60-uprefs.sh"; } > give.sh
	mkdir -p "$HOME/.local/share"
	echo standard > std
	echo mine > "$HOME/.local/share/places"
	run stage 'home_kept() { true; }; . ./give.sh; give std "$HOME/.local/share/places"'
	[ "$status" -eq 0 ]
	[ "$(cat "$HOME/.local/share/places")" = mine ]
	run stage 'home_kept() { false; }; . ./give.sh; give std "$HOME/.local/share/places"'
	[ "$(cat "$HOME/.local/share/places")" = standard ]
	[ "$(cat "$HOME/.local/share/places.before-rebuild")" = mine ]
		# Ai - changed since it was given: yours, whatever the home
	echo changed > "$HOME/.local/share/places"
	run stage 'home_kept() { false; }; . ./give.sh; give std "$HOME/.local/share/places"'
	[ "$(cat "$HOME/.local/share/places")" = changed ]
}

@test "the backup places are added after the list of places, not before" {
	local list copies
	list="$(grep -n 'give "$PLACES"' "$S/60-uprefs.sh" | cut -d: -f1)"
	copies="$(grep -n 'scripts/places.py' "$S/60-uprefs.sh" | cut -d: -f1)"
	[ "$copies" -gt "$list" ]
}

@test "HyDE's link for the newer GNOME programs goes aside, a folder of yours stays" {
	mkdir -p "$HOME/.local/share/themes/Old/gtk-4.0" "$HOME/.config"
	ln -s "$HOME/.local/share/themes/Old/gtk-4.0" "$HOME/.config/gtk-4.0"
	run stage hyde_leftovers_aside
	[ "$status" -eq 0 ]
	[ ! -L "$HOME/.config/gtk-4.0" ]
	[ -d "$HOME/.local/share/themes/Old/gtk-4.0" ]
	mkdir "$HOME/.config/gtk-4.0"
	run stage hyde_leftovers_aside
	[ -d "$HOME/.config/gtk-4.0" ]
}

@test "a launcher the installer writes for its own command uses the full path" {
	run grep -nE '^Exec=.*bash -c "(odysseus|comfyui)' "$S/70-docker.sh"
	echo "$output"
	[ "$status" -eq 1 ]
}


#    The stages

@test "Dream is a stage right after the desktop, whatever an old answer says" {
	config WANT_HYDE=yes WANT_DREAM=no WANT_DESKTOPS=plasma
	run bash "$S/run.sh" --list
	[ "$status" -eq 0 ]
	[ "$(awk '/20-desktop/ { getline; print $2 }' <<< "$output")" = 25-shell ]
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
runs_hyde() { [[ -n "${HYDE_HERE:-}" ]]; }
SUDO=nothing
nothing() { [[ "$*" == "systemctl reboot" ]] && echo REBOOT >> "$CALLS"; return 0; }
LIB
}
calls() { tr '\n' ' ' < "$CALLS"; }

@test "the one restart comes after Dream, and the rest carries on" {
	copy_run
	config MACHINE=pc
	run bash repo/scripts/run.sh
	[ "$status" -eq 75 ]
	[ "$(calls)" = "10-base 20-desktop 25-shell REBOOT " ]
		# Ai - a restart gives the machine a new number
	echo another > "$HOME/.install-state/.reboot-due"
	: > "$CALLS"
	run bash repo/scripts/run.sh
	[ "$status" -eq 0 ]
	[[ "$(calls)" == "30-security "*"35-tailnet 36-away " ]]
}

@test "when Dream fails the restart still comes, and Dream is tried again after it" {
	copy_run
	config MACHINE=pc
	BREAK=25-shell run bash repo/scripts/run.sh
	[ "$status" -eq 75 ]
	[ "$(calls)" = "10-base 20-desktop 25-shell REBOOT " ]
	echo another > "$HOME/.install-state/.reboot-due"
	: > "$CALLS"
	run bash repo/scripts/run.sh
	[ "$status" -eq 0 ]
	[[ "$(calls)" == "25-shell "* ]]
}

@test "a system that still runs HyDE is left as it is" {
	copy_run
	config MACHINE=pc WANT_HYDE=yes
	touch "$HOME/.install-state/10-base" "$HOME/.install-state/20-desktop"
	local how
	for how in "" "--all" "--from 20-desktop" "--only 60-uprefs" "--retry"; do
			# shellcheck disable=SC2086  # words on purpose
		HYDE_HERE=1 run bash repo/scripts/run.sh $how
		[ "$status" -eq 1 ]
		[[ "$output" == *"still runs HyDE"* ]]
	done
	[ ! -s "$CALLS" ]
	[ -f "$HOME/.install-state/20-desktop" ]
	grep -qx WANT_HYDE=yes "$HOME/.install-config"
}

@test "answers to questions that are gone are taken out, the others stay" {
	copy_run
	config MACHINE=pc WANT_HYDE=yes WANT_DREAM=no WANT_DESKTOPS=plasma WANT_CHAOTIC_REMOVE=yes ROTATE=1
	run bash repo/scripts/run.sh
	[ "$status" -eq 75 ]
	run ! grep -E 'HYDE|DREAM|DESKTOPS|CHAOTIC' "$HOME/.install-config"
	grep -qx ROTATE=1 "$HOME/.install-config"
	config MACHINE=pc
	rm -f "$HOME"/.install-state/*
	: > "$CALLS"
	run bash repo/scripts/run.sh
	[ "$(calls)" = "10-base 20-desktop 25-shell REBOOT " ]
	[[ "$output" == *"stage 2 of 13"* ]]
}

@test "without Dream in, the restart doesn't send you to the login screen" {
	copy_run
	sed -i 's/^auto() .*/auto() { false; }/' repo/scripts/00-lib.sh
	config MACHINE=pc WANT_DOCKER=no WANT_STACKS=none \
		WANT_TAILSCALE=no WANT_OLLAMA=no WANT_SUNSHINE=no WANT_LIBREWOLF=no WANT_WATCH=no
	BREAK=25-shell run bash repo/scripts/run.sh
	[[ "$output" == *"CTRL + ALT + F3"* ]]
	rm -f "$HOME/.install-state/20-desktop"
	run bash repo/scripts/run.sh
	[[ "$output" == *"log in to Dream"* ]]
}

@test "stopping after the desktop stage restarts right there" {
	copy_run
	config MACHINE=pc
	run bash repo/scripts/run.sh --until 20-desktop
	[ "$status" -eq 75 ]
	[ "$(calls)" = "10-base 20-desktop REBOOT " ]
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

@test "the desktop stage fetches and runs nothing of HyDE" {
	[ "$(id -u)" -ne 0 ] || skip "as root it would write to the real system"
	stand_ins
	touch "$HOME/.install-state/10-base"
	config MACHINE=pc "USERNAME=$(id -un)"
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
	config MACHINE=pc "USERNAME=$(id -un)"
	run bash "$S/20-desktop.sh" < /dev/null
	[ "$(cat "$HOME/.zshrc")" = mine ]
}

@test "the shell settings are written right" {
	command -v zsh > /dev/null || skip "zsh is not here"
	zsh -n "$S/../configs/zshrc"
}

@test "a ComfyUI folder without its node packs does not stop the stage" {
	local line
	line="$(grep -m1 'PACKS="\$(' "$S/70-docker.sh")"
	[ -n "$line" ]
	mkdir -p "$BATS_TEST_TMPDIR/cu"
	CU_SHARE="$BATS_TEST_TMPDIR/cu" run stage "$line; echo \"packs \$PACKS\""
	[ "$status" -eq 0 ]
	shows "packs 0"
	mkdir -p "$BATS_TEST_TMPDIR"/cu/custom_nodes/{one,two,.git,__pycache__}
	CU_SHARE="$BATS_TEST_TMPDIR/cu" run stage "$line; echo \"packs \$PACKS\""
	shows "packs 2"
}
