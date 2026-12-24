#!/usr/bin/env bash

	# Ai - Dream: your own desktop, by itself or beside HyDE
	#      everything grows out of the time at the top of the screen; it runs on
	#      Hyprland, as a login of its own, and changes nothing of HyDE's
	#      a stage of the run where you chose Dream (WANT_DREAM, see 00-lib)
	#      desktop add dream      runs this too; again after an update of the repo
	#      desktop remove dream   takes everything off again
	#      the desktop itself is the folder dream/ in the repo

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 20-desktop

SRC="$REPO/dream"
DST="$HOME/.local/share/dream"          # its files, replaced whole by every update
MINE="$HOME/.config/dream"              # yours, never written over
UNITS="$HOME/.local/share/systemd/user"
LUA="$HOME/.config/hypr/hyprland.lua"

[[ -f "$SRC/shell/shell.qml" ]] || { printf 'No dream folder in the repo at %s\n' "$SRC" >&2; exit 1; }



#    Packages


section "Packages"

	# Ai - beside HyDE nearly all of this is there already
	#      quickshell draws the desktop; the others are the lock, the idle timer,
	#      the night light, pictures and recordings of the screen, reading words
	#      in a picture, and what you copied before; none of them runs all the
	#      time but the idle timer, the password window and the copy list
	#      as a stage beside HyDE it writes down what is new, as  desktop add
	#      does, so  desktop remove dream  can take it off again
PKGS_BEFORE="$(pacman -Qq | sort)"
pac quickshell qt6-svg qt6-imageformats \
	ttf-material-symbols-variable adwaita-fonts noto-fonts-emoji \
	uwsm hyprlock hypridle hyprsunset hyprpicker hyprpolkitagent \
	xdg-desktop-portal-hyprland xdg-desktop-portal-gtk \
	grim slurp satty gpu-screen-recorder tesseract tesseract-data-eng \
	cliphist wl-clipboard wl-clip-persist jq gawk pacman-contrib brightnessctl libnotify \
	adw-gtk-theme breeze-icons kitty ffmpeg perl

if with_hyde && [[ -n "${REBUILD_RUN:-}" ]]; then
	RECORD=/var/lib/rebuild/desktops/dream.pkgs
	NEW="$( { cat "$RECORD" 2> /dev/null || true; comm -13 <(printf '%s\n' "$PKGS_BEFORE") <(pacman -Qq | sort); } | sed '/^$/d' | sort -u)"
	$SUDO mkdir -p "${RECORD%/*}"
	printf '%s\n' "$NEW" | sed '/^$/d' | $SUDO tee "$RECORD" > /dev/null
fi



#    Mouse pointer


section "Mouse pointer"

	# Ai - the one HyDE uses, from its maker's release, checked by its fingerprint
	#      in the system's folder, so the login screen and Flatpaks find it as well
	# shellcheck source=/dev/null
source "$REPO/configs/versions.conf"
POINTER=/usr/share/icons/Bibata-Modern-Ice

pointer_fetch() {
	local dir rc=0
	dir="$(mktemp -d)"
	curl -fsSL --proto '=https' --retry 2 --connect-timeout 15 --max-time 60 -o "$dir/p.tar.xz" \
		"https://github.com/ful1e5/Bibata_Cursor/releases/download/v$BIBATA/Bibata-Modern-Ice.tar.xz" \
		&& printf '%s  %s\n' "$BIBATA_SHA" "$dir/p.tar.xz" | sha256sum -c --quiet \
		&& tar -C "$dir" --no-same-owner -xf "$dir/p.tar.xz" Bibata-Modern-Ice \
		&& printf '%s\n' "$BIBATA" > "$dir/Bibata-Modern-Ice/version" \
		&& $SUDO rm -rf "${POINTER:?}" \
		&& $SUDO cp -r --no-preserve=ownership "$dir/Bibata-Modern-Ice" "$POINTER" || rc=1
	rm -rf "${dir:?}"
	return "$rc"
}

if [[ "$(cat "$POINTER/version" 2> /dev/null)" == "$BIBATA" ]]; then
	note "already there"
else
	soft "fetch the pointer" pointer_fetch
fi



#    The draft of November


section "The old draft"

	# Ai - a first draft lived in the same places. What it kept of yours is moved
	#      aside, never deleted, and its lines in HyDE's settings go away
OLD=0

if [[ -e "$MINE/GUIDE.md" || -e "$MINE/hypr/dream.lua" ]]; then
	ASIDE="$MINE-draft"
	while [[ -e "$ASIDE" ]]; do ASIDE+="-older"; done
	mv "$MINE" "$ASIDE"
	note "the draft's settings are kept in $ASIDE"
	OLD=1
fi

if [[ -L "$HOME/.config/quickshell/dream" ]]; then
	rm "$HOME/.config/quickshell/dream"
	OLD=1
elif [[ -f "$HOME/.config/quickshell/dream/shell.qml" ]]; then
	rm -rf "$HOME/.config/quickshell/dream"
	OLD=1
fi

if [[ -f "$LUA" ]] && grep -q '^-- rebuild dream start$' "$LUA"; then
	sed -i '/^-- rebuild dream start$/,/^-- rebuild dream end$/d' "$LUA"
	OLD=1
fi

if [[ -e /usr/local/bin/dream-session ]]; then
	$SUDO rm -f /usr/local/bin/dream-session
	OLD=1
fi

(( OLD )) || note "none here"



#    Files


section "Files"


## Its own

	# Ai - the new folder is made beside the old one and swapped in, so a Dream
	#      that is running never sees half of it
rm -rf "${DST:?}.new" "${DST:?}.old"
mkdir -p "$DST.new"
cp -R "$SRC/." "$DST.new/"
rm -f "$DST.new"/wallpapers/*.py
chmod 755 "$DST.new"/bin/*
[[ -d "$DST" ]] && mv "$DST" "$DST.old"
mv "$DST.new" "$DST"
rm -rf "${DST:?}.old"
note "the desktop is in $DST"

mkdir -p "$HOME/.local/bin"
ln -sfn "$DST/bin/dream" "$HOME/.local/bin/dream"
note "its command is: dream"


## Yours

	# Ai - empty at first: the Settings window writes what you change, and
	#      views, tiles and pieces you make yourself go in here too
mkdir -p "$MINE/hypr" "$MINE/island" "$MINE/tiles" "$MINE/side" "$MINE/wallpapers"
note "your own things go in $MINE, an update never touches them"



#    Programs from Flathub


section "Programs from Flathub"

	# Ai - they live apart and see none of the theme. The newer GNOME ones take
	#      their colours from one small file, which they may now read, not change
if command -v flatpak > /dev/null; then
	soft "let them read the theme's colours" flatpak override --user --filesystem=xdg-config/gtk-4.0:ro
else
	note "no flatpak here"
fi


#    The firewall's window


section "The firewall's window"

	# Ai - OpenSnitch is made with the older Qt 5. It only finds the theme's
	#      colours when it looks for them the way KDE's programs do, else it stays
	#      white. It starts with the desktop, so systemd tells it; bin/start does
	#      when you open it. HyDE has its own way, so beside HyDE nothing changes
SNITCH="$HOME/.local/share/systemd/user/app-opensnitch_ui@autostart.service.d"
if with_hyde; then
	rm -f "$SNITCH/dream.conf"
	note "left to HyDE"
else
	mkdir -p "$SNITCH"
	printf '[Service]\nEnvironment=QT_QPA_PLATFORMTHEME=kde KDE_SESSION_VERSION=6\n' > "$SNITCH/dream.conf"
	note "wears the theme from the next login on"
fi


#    Session


section "Session"

	# Ai - what only this desktop gets: uwsm, which starts it, reads the file
	#      when the desktop is called Dream, and for no other one
install -Dm644 "$SRC/session/env.sh" "$HOME/.config/uwsm/env-dream.d/10-dream.sh"

	# Ai - none of these is switched on: Dream's own settings start them, so
	#      they never run in HyDE
install -Dm644 -t "$UNITS" "$SRC"/session/dream-*.service
soft "systemd knows its parts" systemctl --user daemon-reload

	# Ai - a settings list of its own that lies over yours: colours, icons and
	#      letters of other programs change in Dream and stay as they are in HyDE
$SUDO install -Dm644 "$SRC/session/dconf" /etc/dconf/profile/dream
$SUDO install -Dm644 "$SRC/session/dream.desktop" /usr/share/wayland-sessions/dream.desktop
note "the login screen lists Dream"

	# Ai - the command that added this must also know how to take it off again,
	#      so it comes along in the version of this repo
$SUDO install -Dm755 "$SCRIPTS/desktop.sh" /usr/local/bin/desktop

	# Ai - other programs find Dream's colours ready at the very first login
soft "colours for other programs" env DREAM_DIR="$DST" "$DST/bin/dress"

	# Ai - when Dream is what you are in, it takes the new version at once and
	#      your windows stay
if [[ "${XDG_CURRENT_DESKTOP:-}" == *Dream* ]]; then
	soft "the running desktop is renewed" systemctl --user try-restart dream-shell.service dream-idle.service dream-clip.service
	hyprctl reload > /dev/null 2>&1 || true
fi



#    Login screen


section "Login screen"

	# Ai - you see it after "Log out"; at start the PIN lets you straight in
	#      beside HyDE its login screen stays as it is
	#      the login screen can't read your home, so it gets a copy of its own
LOGIN=/usr/share/sddm/themes/dream
if with_hyde; then
	note "HyDE's login screen stays"
else
	$SUDO rm -rf "${LOGIN:?}"
	$SUDO install -d -m 755 "$LOGIN" /etc/sddm.conf.d
	$SUDO install -m 644 "$SRC"/login/* "$LOGIN/"
	$SUDO install -m 644 "$SRC/wallpapers/$(jq -r '.["Glass night"].wallpaper' "$SRC/shell/looks.json")" "$LOGIN/wallpaper.jpg"
	printf '[Theme]\nCurrent=dream\nCursorTheme=%s\nCursorSize=24\n' "$([[ -d "$POINTER" ]] && echo Bibata-Modern-Ice)" | $SUDO tee /etc/sddm.conf.d/30-rebuild-dream.conf > /dev/null
	note "the login screen looks like Dream's lock screen"
fi



#    Verify


section "Verify"

check "quickshell"                  command -v qs
check "the desktop's files"         test -f "$DST/shell/shell.qml"
check "its lists can be read"       jq -e . "$DST/shell/defaults.json" "$DST/shell/looks.json" "$DST/keys.json" "$DST/hints.json"
check "every theme has a picture"   sh -c "jq -r '.[].wallpaper' '$DST/shell/looks.json' | while read -r f; do test -z \"\$f\" || test -f '$DST/wallpapers/'\"\$f\" || exit 1; done"
	# Ai - the file being there proves nothing, this asks Hyprland to read it
check "Hyprland reads its settings" sh -c "DREAM_DIR='$DST' Hyprland --verify-config -c '$DST/hypr/hyprland.lua' 2>&1 | grep -q 'config ok'"
check "the dream command"           sh -c "test \"\$('$HOME/.local/bin/dream' where)\" = '$DST'"
check "a look for the lock"         sh -c "test \"\$(DREAM_DIR='$DST' '$DST/bin/dream' look | wc -l)\" -ge 9"
check "entry on the login screen"   test -f /usr/share/wayland-sessions/dream.desktop
with_hyde || check "the login screen"  sh -c "test -s '$LOGIN/Main.qml' && test -s '$LOGIN/wallpaper.jpg'"
with_hyde && check "HyDE's entry is untouched" test -f /usr/share/wayland-sessions/hyprland.desktop
check "its own environment"         test -f "$HOME/.config/uwsm/env-dream.d/10-dream.sh"
check "its own settings list"       test -f /etc/dconf/profile/dream
warn  "the mouse pointer"           test -f "$POINTER/cursors/left_ptr"
check "icons as letters"            sh -c "fc-list | grep -q 'Material Symbols Rounded'"
warn  "colours for other programs"  test -s "$HOME/.local/state/dream/xdg/kdeglobals"
warn  "systemd knows the shell"     systemctl --user cat dream-shell.service
	# Ai - the draft hooked itself into HyDE's settings, this one must not
with_hyde && check "HyDE's settings are clean" sh -c "! grep -qs 'rebuild dream start' '$LUA'"

verify_done

stage_done



#    End


section "End"

if ! with_hyde; then
	printf '  Dream is in. It is the desktop of this machine.\n\n'
	printf '  Bring it up to date later:  desktop add dream\n\n'
elif [[ -n "${REBUILD_RUN:-}" ]]; then
	printf '  Dream is in, beside HyDE, and HyDE is untouched.\n\n'
	printf '  Which one opens at every start:  desktop default dream, or hyde\n\n'
else
	printf '  Dream is on the login screen. HyDE is untouched.\n\n'
	printf '  Log out, choose Dream in the list on the login screen, and log in.\n'
	printf '  The same way leads back.\n\n'
	printf '  Open it at every start:   desktop default dream\n'
	printf '  Take it off again:        desktop remove dream\n\n'
fi
