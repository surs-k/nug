#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 20-desktop



#    Command


section "Command"

	# Ai - desktop back copies settings out of the snapshot with rsync
pac rsync

	# Ai - one command for every desktop on this PC, see desktop.sh
$SUDO install -Dm755 "$SCRIPTS/desktop.sh" /usr/local/bin/desktop

	# Ai - and one entry in the app launcher, so it is found by looking, not
	#      by remembering a command
$SUDO tee /usr/share/applications/rebuild-desktops.desktop > /dev/null << 'APPEOF'
[Desktop Entry]
Type=Application
Name=Desktops
GenericName=Add, remove or switch desktops
Comment=Shows every desktop on this PC and how to add or remove one
Exec=sh -c 'desktop; printf "\n  Type a command above, or exit to close.\n\n"; exec "${SHELL:-bash}"'
Icon=preferences-desktop-display
Terminal=true
Categories=Settings;System;
Keywords=desktop;session;plasma;gnome;hyde;switch;
APPEOF

note "the desktop command and the Desktops launcher entry are in"



#    Mango


section "Mango"

	# Ai - MangoWM, a second desktop on the login screen
	#      on hold, your call 10 December: it passed in the VM, but its
	#      mouse felt wonky and it needed fixes HyDE doesn't, so the install
	#      leaves it off; WANT_MANGO=on rebuild --only 26-desktops adds it
MANGO="${WANT_MANGO:-off}"
MANGO_CFG="$HOME/.config/mango/config.conf"
MANGO_AGENT=/usr/lib/polkit-gnome/polkit-gnome-authentication-agent-1

if [[ "$MANGO" != on ]]; then
	note "MangoWM is on hold, add it with: WANT_MANGO=on rebuild --only 26-desktops"
else
		# Ai - from Arch's own repo, so normal updates keep it current
		#      it keeps its own settings: HyDE's keys and theme don't carry over
	pac mangowm polkit-gnome kitty

		# Ai - Mango reads ~/.config/mango/config.conf and falls back to
		#      /etc/mango only when that file is missing; its docs say to start
		#      from a copy of the default
		#      a copy that is already there is yours and is left alone
	if [[ -f "$MANGO_CFG" ]]; then
		note "your Mango settings are already there, left as they are"
	else
		mkdir -p "${MANGO_CFG%/*}"
			# Ai - the default opens foot, which is not installed; kitty is
			#      HyDE's terminal
			#      the docs don't say which of two binds on one key wins, so the
			#      line is swapped, not added again
			#      the default layout is plain us; your keymap goes right under it,
			#      as xkb_rules_variant (Mango's wiki, configuration-input)
		sed -e 's/^bind=Alt,Return,spawn,foot$/bind=Alt,Return,spawn,kitty/' \
			-e "/^xkb_rules_layout=/a xkb_rules_variant=$KEYMAP" \
			/etc/mango/config.conf > "$MANGO_CFG"
			# Ai - the admin pop-up, so a program asking for admin rights shows a
			#      box in Mango too; it asks the admin password, never the PIN
			#      (iso.sh, Polkit)
			#      GNOME's pop-up, not HyDE's: in the VM on 10 December, Mango sent
			#      every click on HyDE's pop-up to the window under it, so its
			#      password box lost the keyboard; GNOME's took clicks and typing
			#      HyDE keeps its own pop-up
		printf '\n# admin pop-up\nexec_once=%s\n' "$MANGO_AGENT" >> "$MANGO_CFG"
		note "Mango settings written to ~/.config/mango/config.conf"
	fi
fi



#    Extras


section "Extras"

WANT="${WANT_DESKTOPS:-none}"

if [[ "$WANT" == none || -z "$WANT" ]]; then
	note "no extra desktops chosen, add one any time with: desktop add NAME"
else
	IFS=',' read -ra PICKS <<< "$WANT"
	for d in "${PICKS[@]}"; do
		[[ -n "$d" ]] || continue
			# Ai - Dream is in already where 25-shell is a stage of the run
		[[ "$d" == dream ]] && with_dream && continue
			# Ai - one desktop failing to install must not take the rest with it
		soft "add $d" /usr/local/bin/desktop add "$d"
	done
fi



#    Verify


section "Verify"

check "desktop command"   test -x /usr/local/bin/desktop
check "launcher entry"    test -f /usr/share/applications/rebuild-desktops.desktop
check "catalog readable"  sh -c '/usr/local/bin/desktop catalog | grep -q plasma'
check "rsync for going back" command -v rsync

if with_hyde; then
	check "hyde on the login screen"  test -f /usr/share/wayland-sessions/hyprland.desktop
fi
if with_dream; then
	check "dream on the login screen" test -f /usr/share/wayland-sessions/dream.desktop
fi
if [[ "$MANGO" == on ]]; then
	check "mango on the login screen" test -f /usr/share/wayland-sessions/mango.desktop
	check "mango settings"            test -f "$MANGO_CFG"
	check "admin pop-up program"      test -x "$MANGO_AGENT"
		# Ai - warn, not check: the settings file is yours to change
	warn  "mango starts the admin pop-up" grep -qx "exec_once=$MANGO_AGENT" "$MANGO_CFG"
	warn  "mango opens kitty"             grep -qx 'bind=Alt,Return,spawn,kitty' "$MANGO_CFG"
	warn  "mango types $KEYMAP"           grep -qx "xkb_rules_variant=$KEYMAP" "$MANGO_CFG"
fi

warn  "sddm still the login screen" systemctl is-enabled sddm

if [[ "$WANT" != none && -n "$WANT" ]]; then
	IFS=',' read -ra PICKS <<< "$WANT"
	for d in "${PICKS[@]}"; do
		[[ -n "$d" && "$d" != dream ]] || continue
		warn "$d recorded" test -f "/var/lib/rebuild/desktops/$d.pkgs"
	done
fi

verify_done

stage_done



#    End


section "End"

printf '  Desktops: type desktop, or open Desktops in the app launcher.\n\n'
