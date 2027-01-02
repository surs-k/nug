#!/usr/bin/env bash

	# Ai - Dream: your own desktop, the one this install is for
	#      everything grows out of the time at the top of the screen; it runs on
	#      Hyprland, as a login of its own
	#      rebuild --only 25-shell   brings it up to date with the repo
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

[[ -f "$SRC/shell/shell.qml" ]] || { printf 'No dream folder in the repo at %s\n' "$SRC" >&2; exit 1; }



#    Packages


section "Packages"

	# Ai - quickshell draws the desktop; the others are the lock, the idle timer,
	#      the night light, pictures and recordings of the screen, reading words
	#      in a picture, and what you copied before; none of them runs all the
	#      time but the idle timer, the password window and the copy list
pac python quickshell qt6-svg qt6-imageformats \
	ttf-material-symbols-variable adwaita-fonts noto-fonts-emoji \
	uwsm hyprlock hypridle hyprsunset hyprpicker hyprpolkitagent \
	xdg-desktop-portal-hyprland xdg-desktop-portal-gtk \
	grim slurp satty gpu-screen-recorder tesseract tesseract-data-eng \
	cliphist wl-clipboard wl-clip-persist jq gawk pacman-contrib brightnessctl libnotify \
	adw-gtk-theme breeze-icons kitty ffmpeg perl



#    Mouse pointer


section "Mouse pointer"

	# Ai - Bibata, from its maker's release, checked by its fingerprint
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
	#      aside, never deleted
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
	# Ai - where it came from: Settings brings a picture you removed back from here
printf '%s\n' "$SRC" > "$DST.new/from"
	# Ai - pictures that came with the desktop and that you removed stay away;
	#      "wallpapers.gone" in your settings names them, as theme/file
removed() {
	jq -r '.wallpapers.gone? // {} | if type == "object" then keys[] else empty end' "$MINE/settings.json" 2> /dev/null \
		| grep -E '^[^/]+/[^/]+$' | grep -vE '^\.\.?/|/\.\.?$' || true
}
while IFS= read -r f; do rm -f -- "${DST:?}.new/wallpapers/$f"; done < <(removed)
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

	# Ai - on a first install Flatpak comes later, and 60-uprefs does this
if command -v flatpak > /dev/null; then
	soft "let them read the theme's colours" flatpaks_see_theme
else
	note "Flatpak is not in yet, 60-uprefs does this"
fi


#    The firewall's window


section "The firewall's window"

	# Ai - OpenSnitch is made with the older Qt 5. It only finds the theme's
	#      colours when it looks for them the way KDE's programs do, else it stays
	#      white. It starts with the desktop, so systemd tells it; bin/start does
	#      when you open it
SNITCH="$HOME/.local/share/systemd/user/app-opensnitch_ui@autostart.service.d"
mkdir -p "$SNITCH"
printf '[Service]\nEnvironment=QT_QPA_PLATFORMTHEME=kde KDE_SESSION_VERSION=6\n' > "$SNITCH/dream.conf"
note "wears the theme from the next login on"


#    Drawing tablet


section "Drawing tablet"

	# Ai - a drawing tablet needs no driver of its maker: the kernel reads the
	#      pen, libinput and Hyprland bring it to your programs. All three are
	#      open source and here already
	# Ai - the XP-Pen Deco 01 V3 only tells its tilt wrong: its pen leans 60
	#      degrees at most, but it says the scale goes to 127, so a program saw
	#      half the tilt. Here is the true scale, 57 steps to a radian; it goes
	#      by the tablet's number and is read when you plug it in
	#      source: the kernel's drivers/hid/bpf/progs/XPPen__Deco01V3.bpf.c
sudo tee /etc/udev/hwdb.d/61-drawing-tablets.hwdb > /dev/null << 'EOF'
# Written by rebuild, 25-shell. XP-Pen Deco 01 V3: the pen's tilt, in degrees
evdev:input:b0003v28BDp0947e*-e*,ra*1A,1B,*
 EVDEV_ABS_1A=-60:60:57
 EVDEV_ABS_1B=-60:60:57
EOF
sudo systemd-hwdb update
	# Ai - a game that turns the view, and the PC's picture on the laptop, listen
	#      only to movements, and a pen tells places. bin/pen makes one of the
	#      other. For that whoever sits at the screen may read the tablet, as with
	#      a game controller; no other input, so no keyboard. Plugging one in
	#      starts it, without one nothing runs
sudo tee /etc/udev/rules.d/70-drawing-tablets.rules > /dev/null << 'EOF'
# Written by rebuild, 25-shell. A drawing tablet on USB: its pen in games (dream/bin/pen)
SUBSYSTEM=="input", KERNEL=="event*", ENV{ID_BUS}=="usb", ENV{ID_INPUT_TABLET}=="1", ENV{ID_INPUT_KEYBOARD}!="1", TAG+="uaccess", TAG+="systemd", ENV{SYSTEMD_USER_WANTS}+="dream-pen.service"
EOF
soft "udev reads its rules again" $SUDO udevadm control --reload
	# Ai - one that is plugged in already has the true scale at once; the desktop
	#      reads it when the tablet is plugged in the next time
sudo udevadm trigger --subsystem-match=input --property-match=ID_INPUT_TABLET=1 --action=change || true



#    Folding


section "Folding"

	# Ai - a laptop that folds over turns its picture, and touch and the pen
	#      with it (hypr/parts/fold.lua). This program reads the motion sensor;
	#      where there is none it ends at once
if laptop; then
	pac iio-sensor-proxy
		# Ai - from the next start on it comes with the sensor by itself. One that
		#      runs is left alone: the desktop is listening to it
	soft "read the motion sensor" $SUDO systemctl start iio-sensor-proxy.service
else
	note "the PC stands still, there is nothing to turn"
fi



#    Power button


section "Power button"

	# Ai - a laptop whose screen is dark looks asleep, and whoever presses its
	#      power button to wake it shut it down, with everything open (found by
	#      you, 1 January 2027). The desktop has the button now (keys.json): it
	#      lights the screen, and unlocked it opens the question you get with Ctrl
	#      Alt Delete. Held for five seconds it still shuts down, desktop or not
	#      the key is only bound where this file is, so the PC stays as it was
BUTTON=/etc/systemd/logind.conf.d/50-rebuild-power-button.conf
if laptop; then
	$SUDO install -d -m 755 /etc/systemd/logind.conf.d
	printf '# Written by rebuild, 25-shell. The desktop asks first\n[Login]\nHandlePowerKey=ignore\nHandlePowerKeyLongPress=poweroff\n' \
		| $SUDO tee "$BUTTON" > /dev/null
	$SUDO chmod 644 "$BUTTON"
		# Ai - read anew, not started anew: that could end your session
	soft "systemd reads that" $SUDO systemctl reload systemd-logind.service
else
	note "the PC's power button stays as it is"
fi



#    Brightness


section "Brightness"

	# Ai - the desktop sets the monitors' brightness itself, by the clock and by
	#      hand (shell/core/Bright.qml); ddcutil asks a monitor over its cable
if laptop; then
	note "the laptop's own screen needs nothing more"
else
		# Ai - wluma did this before. It looked at the screens and asked the
		#      monitors all day long: a fifth of a processor core on the PC,
		#      measured 25 December. The hours of its settings are Dream's now
		#      it goes first: ddcutil came with it, and would go with it
	systemctl --user disable --now wluma.service > /dev/null 2>&1 || true
	for p in wluma wluma-debug ddcutil-service ddcutil-service-debug; do
		pacman -Qq "$p" > /dev/null 2>&1 || continue
		soft "remove $p" $SUDO pacman -Rns --noconfirm "$p"
	done
	WLUMA="$HOME/.config/wluma"
	if [[ -f "$WLUMA/config.toml" ]]; then
			# Ai - unless you changed them, its settings go too
		if [[ "$(sha256sum < "$WLUMA/config.toml")" == "121454e92f2a82353c7b7201d46a2c08418942b3e6337d277aae92ce6dbd2fbb  -" ]]; then
			rm "$WLUMA/config.toml"
			rmdir --ignore-fail-on-non-empty "$WLUMA"
		else
			note "your own wluma settings stay in $WLUMA, nothing reads them now"
		fi
	fi

	pac ddcutil
		# Ai - the kernel module DDC/CI goes through, loaded at every boot
	printf 'i2c-dev\n' | $SUDO tee /etc/modules-load.d/i2c-dev.conf > /dev/null
	module i2c-dev
fi



#    Session


section "Session"

	# Ai - what only this desktop gets: uwsm, which starts it, reads the file
	#      when the desktop is called Dream, and for no other one
install -Dm644 "$SRC/session/env.sh" "$HOME/.config/uwsm/env-dream.d/10-dream.sh"

	# Ai - none of these is switched on: Dream's own settings start them
install -Dm644 -t "$UNITS" "$SRC"/session/dream-*.service
soft "systemd knows its parts" systemctl --user daemon-reload

	# Ai - a settings list of its own that lies over yours: colours, icons and
	#      letters of other programs change in Dream and nowhere else
$SUDO install -Dm644 "$SRC/session/dconf" /etc/dconf/profile/dream
$SUDO install -Dm644 "$SRC/session/dream.desktop" /usr/share/wayland-sessions/dream.desktop
note "the login screen lists Dream"

	# Ai - an earlier version could add other desktops with a command; Dream is
	#      the only one now (your call, 24 December), so the command, its
	#      launcher entry and its mark go
if [[ -e /usr/local/bin/desktop ]] && grep -q 'add, remove and list desktops' /usr/local/bin/desktop; then
	$SUDO rm -f /usr/local/bin/desktop /usr/share/applications/rebuild-desktops.desktop
	note "the old command for other desktops is gone"
fi
rm -f "$MARKERS/26-desktops"

	# Ai - other programs find Dream's colours ready at the very first login
soft "colours for other programs" env DREAM_DIR="$DST" "$DST/bin/dress"

	# Ai - when Dream is what you are in, it takes the new version at once and
	#      your windows stay
if [[ "${XDG_CURRENT_DESKTOP:-}" == *Dream* ]]; then
	soft "the running desktop is renewed" systemctl --user try-restart dream-shell.service dream-idle.service dream-clip.service
	[[ -z ${WAYLAND_DISPLAY:-} ]] || soft "the pen in games" systemctl --user restart --no-block dream-pen.service
	hyprctl reload > /dev/null 2>&1 || true
fi



#    Login screen


section "Login screen"

	# Ai - you see it after "Log out"; at start the PIN lets you straight in
	#      the login screen can't read your home, so it gets a copy of its own
LOGIN=/usr/share/sddm/themes/dream
$SUDO rm -rf "${LOGIN:?}"
$SUDO install -d -m 755 "$LOGIN" /etc/sddm.conf.d
$SUDO install -m 644 "$SRC"/login/* "$LOGIN/"
$SUDO install -m 644 "$SRC/wallpapers/$(jq -r '.["Glass night"].wallpaper' "$SRC/shell/looks.json")" "$LOGIN/wallpaper.jpg"
printf '[Theme]\nCurrent=dream\nCursorTheme=%s\nCursorSize=24\n' "$([[ -d "$POINTER" ]] && echo Bibata-Modern-Ice)" | $SUDO tee /etc/sddm.conf.d/30-rebuild-dream.conf > /dev/null
note "the login screen has Dream's own look"



#    Verify


section "Verify"

check "quickshell"                  command -v qs
check "the desktop's files"         test -f "$DST/shell/shell.qml"
check "its lists can be read"       jq -e . "$DST/shell/defaults.json" "$DST/shell/looks.json" "$DST/keys.json" "$DST/hints.json"
	# Ai - or you removed it
pictured() {
	local f away
	away=$(removed)
	while IFS= read -r f; do
		[[ -z $f || -f $DST/wallpapers/$f ]] || grep -Fxq -- "$f" <<< "$away" || return 1
	done < <(jq -r '.[].wallpaper' "$DST/shell/looks.json")
}
check "every theme has a picture"   pictured
	# Ai - the file being there proves nothing, this asks Hyprland to read it
check "Hyprland reads its settings" sh -c "DREAM_DIR='$DST' Hyprland --verify-config -c '$DST/hypr/hyprland.lua' 2>&1 | grep -q 'config ok'"
check "the dream command"           sh -c "test \"\$('$HOME/.local/bin/dream' where)\" = '$DST'"
check "a look for the lock"         sh -c "test \"\$(DREAM_DIR='$DST' '$DST/bin/dream' look | wc -l)\" -ge 9"
check "entry on the login screen"   test -f /usr/share/wayland-sessions/dream.desktop
check "the login screen"           sh -c "test -s '$LOGIN/Main.qml' && test -s '$LOGIN/wallpaper.jpg'"
check "its own environment"         test -f "$HOME/.config/uwsm/env-dream.d/10-dream.sh"
check "its own settings list"       test -f /etc/dconf/profile/dream
warn  "the mouse pointer"           test -f "$POINTER/cursors/left_ptr"
check "icons as letters"            sh -c "fc-list | grep -q 'Material Symbols Rounded'"
warn  "colours for other programs"  test -s "$HOME/.local/state/dream/xdg/kdeglobals"
check "the pen in games"            sh -c "test -x '$DST/bin/pen' && test -s /etc/udev/rules.d/70-drawing-tablets.rules"
warn  "systemd knows the shell"     systemctl --user cat dream-shell.service
if laptop; then
	check "feels which way is up"       command -v monitor-sensor
	check "the power button asks"       grep -qx HandlePowerKey=ignore "$BUTTON"
else
	warn "monitors can be set"          command -v ddcutil
	warn "wluma is gone"                sh -c '! pacman -Qq wluma > /dev/null 2>&1'
fi

verify_done

stage_done



#    End


section "End"

printf '  Dream is in. It is the desktop of this machine.\n\n'
printf '  Bring it up to date later:  rebuild --only 25-shell\n\n'
