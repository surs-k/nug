#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 20-desktop

LUA="$HOME/.config/hypr/hyprland.lua"
BINDS="$HOME/.local/share/hypr/lua/key_binds.lua"
MON="$HOME/.config/hypr/monitors.lua"

[[ -f "$HOME/.local/share/hypr/hyde.lua" ]] \
	|| { printf 'hyde.lua missing, HyDE is pre-lua, run install.sh -r first\n' >&2; exit 1; }



#    Repos


section "Repos"

if grep -q '^\[multilib\]' /etc/pacman.conf; then
	note "multilib already enabled"
else
	$SUDO cp /etc/pacman.conf /etc/pacman.conf.bak-multilib
	$SUDO sed -i '/^#\[multilib\]$/,+1s/^#//' /etc/pacman.conf
	grep -q '^\[multilib\]' /etc/pacman.conf \
		|| { printf 'multilib uncomment failed, restore the .bak-multilib file\n' >&2; exit 1; }
fi

run "sync repos" $SUDO pacman -Syu --noconfirm



#    Packages


section "Packages"


## Repo

	# Ai - librewolf is in extra now, no AUR build needed
	#      moonlight-qt is gone from this list, it is the client that runs on
	#      the laptop and connects to Sunshine on this PC, it was left here when
	#      v6.0 moved it from the AUR to the official repo, which is why it
	#      installed even with Sunshine turned off
pac signal-desktop obsidian dolphin flatpak curl pciutils xdg-utils xorg-xrandr gamescope


## Keyring

	# Ai - 1password and claude desktop both refuse to start without a secret
	#      service, this supplies one without touching pam
pac gnome-keyring libsecret seahorse


## Purge

	# Ai - moonlight-qt is here so an install made before v7.0 loses it too
for p in code firefox moonlight-qt; do
	if pacman -Qq "$p" &> /dev/null; then
		soft "remove $p" $SUDO pacman -Rns --noconfirm "$p"
	fi
done


## Driver

if [[ "${HAS_NVIDIA:-no}" == yes ]]; then
	pac lib32-nvidia-utils
else
	pac lib32-mesa
fi


## Steam

pac steam



#    Aur


section "Aur"


## Key

OP_KEY=3FEF9748469ADBE15DA7CA80AC2D62742012EA22

if gpg --list-keys "$OP_KEY" &> /dev/null; then
	note "1password key already imported"
else
	run "fetch 1password key" limited download "1password key" \
		curl -fsSL "${CURL_LIMITS[@]}" -o /tmp/1password.asc \
		https://downloads.1password.com/linux/keys/1password.asc
	soft "import 1password key" gpg --import /tmp/1password.asc
fi


## Builds

soft "1password"      limited build 1password yay -S --needed --noconfirm 1password
	# Ai - the browser is signed by the Tor Browser developers key, and they
	#      rotate its signing subkey, so an old copy fails with unknown key
	#      the torproject.org copy is always current, and it is refreshed every
	#      run, keys.openpgp.org returned an old one

MB_KEY=EF6E286DDA85EA2A4BA7DE684E2C6E8793298290

try "mullvad browser key from torproject.org" \
	gpg --auto-key-locate nodefault,wkd --locate-keys torbrowser@torproject.org \
	|| soft "mullvad browser key from a keyserver" \
		gpg --keyserver hkps://keyserver.ubuntu.com --recv-keys "$MB_KEY"

soft "mullvad browser" limited build mullvad-browser-bin yay -S --needed --noconfirm mullvad-browser-bin
soft "vscodium"       limited build vscodium-bin yay -S --needed --noconfirm vscodium-bin

	# Ai - AUR names move around, so each of these tries its alternates before
	#      being recorded as a failure
try_aur() {
	local label=$1; shift
	local pkg

	for pkg in "$@"; do
		if LIMIT_TRIES=1 try "$label via $pkg" limited build "$pkg" \
			yay -S --needed --noconfirm --answerdiff=None \
			--answerclean=None --answeredit=None --removemake "$pkg"; then
			return 0
		fi
	done

	flag "$label could not be installed under any known name"
	return 0
}

if [[ "${WANT_LIBREWOLF:-yes}" == yes ]]; then
		# Ai - librewolf is in extra now, the AUR build is the fallback
	pac librewolf || try_aur "librewolf" librewolf-bin
fi

	# Ai - unofficial repackaging of the official build
	#      claude-desktop tracks the official Linux build, the others are
	#      community repackaging
try_aur "claude desktop" claude-desktop claude-desktop-bin claude-desktop-native



## Search

	# Ai - SearXNG goes into Mullvad Browser as a keyword bookmark, made once by
	#      hand, see Search in Guides/Selfhost.md
	#      v7.3 wrote a policy file for it instead, the browser never took it, so
	#      a file of ours left in the browser's folder is removed again

MB_FILES="$(pacman -Qlq mullvad-browser-bin 2>/dev/null || true)"

while IFS= read -r f; do
	case "$f" in
		*/mullvadbrowser|*/mullvadbrowser.real)
			MB_POL="$(dirname "$f")/distribution/policies.json"
			if [[ -f "$MB_POL" ]] && grep -q 'SearXNG on this PC' "$MB_POL"; then
				$SUDO rm -f "$MB_POL"
				note "removed the unused search policy from Mullvad Browser"
			fi
			break ;;
	esac
done <<< "$MB_FILES"



#    Flatpak


section "Flatpak"

run "add flathub" $SUDO flatpak remote-add --if-not-exists flathub \
	https://dl.flathub.org/repo/flathub.flatpakrepo

	# Ai - the app catalogue, rebuild verify reads it to tell which apps are
	#      published by their own author
soft "fetch the app catalogue" $SUDO flatpak update --appstream -y --noninteractive

	# Ai - the list lives in configs/flatpaks.conf, one app per line, so adding
	#      or dropping an app is an edit to that file and never to this script
	#      each is soft, one app failing to download must not end the stage
FLATLIST="$REPO/configs/flatpaks.conf"

	# Ai - read on its own channel, flatpak would otherwise swallow the list
while IFS='|' read -r fid fname _ <&9; do
	fid="${fid//[[:space:]]/}"
	fname="${fname#"${fname%%[![:space:]]*}"}"
	fname="${fname%"${fname##*[![:space:]]}"}"
	[[ -n "$fid" && "$fid" != \#* ]] || continue
	soft "${fname:-$fid}" limited pull "${fname:-$fid}" \
		$SUDO flatpak install -y --noninteractive flathub "$fid"
done 9< "$FLATLIST"


## Backups

	# Ai - Pika Backup makes both copies, one window for the HDD inside and the
	#      external drive, it is a window for Borg, which encrypts what it stores
	#      it runs as you, so on the HDD inside it gets a folder of your own
	#      the password is yours to pick in Pika's window, the install never
	#      sees it, and Pika keeps it in your keyring
	#      the external drive needs no folder, Pika finds it when it is plugged in
if mountpoint -q /mnt/backup; then
	$SUDO install -d -m 700 -o "$USER" -g "$(id -gn)" /mnt/backup/pika
	note "Pika's folder on the HDD inside: /mnt/backup/pika"
else
	note "backup HDD not mounted, Pika's folder is made on the next run once it is"
fi
note "set up both copies once in Pika Backup: Setup, Location, then your password"



#    Bluetooth


section "Bluetooth"

	# Ai - HyDE turns the bluetooth service on, this machine has nothing that
	#      uses it, and a radio that is never used is only an open door
	#      nothing is removed, so one command brings it back:
	#      sudo systemctl enable --now bluetooth.service

if systemctl list-unit-files bluetooth.service &> /dev/null \
	&& systemctl is-enabled --quiet bluetooth.service 2>/dev/null; then
	soft "turn bluetooth off" $SUDO systemctl disable --now bluetooth.service
	note "bluetooth service off, it was on"
else
	note "bluetooth service already off"
fi

	# Ai - the tray applet starts itself from the desktop session, not systemd
for f in "$HOME/.config/autostart/blueman.desktop" \
	"$HOME/.config/autostart/blueman-applet.desktop"; do
	if [[ -f "$f" ]]; then
		mv "$f" "$f.disabled"
		note "stopped the bluetooth applet starting with the desktop"
	fi
done



#    Hyprland


section "Hyprland"


## Backup

mkdir -p "$(dirname "$LUA")"
touch "$LUA"
[[ -f "$LUA.bak-prefs" ]] || cp "$LUA" "$LUA.bak-prefs"


## Clear

sed -i '/^-- rebuild binds start$/,/^-- rebuild binds end$/d' "$LUA"


## Write

	# Ai - lua, because that is the file Hyprland reads on this machine
	#      the Mullvad app is started here too, Hyprland never read the
	#      autostart folder 30-security puts it in, so the tray icon was missing

cat >> "$LUA" << 'LUAEOF'
-- rebuild binds start

hl.unbind("SUPER + C")
hl.bind("SUPER + C", hl.dsp.exec_cmd("codium"), { description = "[Rebuild] codium" })

hl.unbind("SUPER + P")
hl.bind("SUPER + P", hl.dsp.exec_cmd("1password"), { description = "[Rebuild] 1password" })

hl.unbind("SUPER + B")
hl.bind("SUPER + B", hl.dsp.exec_cmd("mullvad-browser"), { description = "[Rebuild] mullvad-browser" })

hl.unbind("SUPER + V")
hl.bind("SUPER + V", hl.dsp.exec_cmd("flatpak run io.freetubeapp.FreeTube"), { description = "[Rebuild] freetube" })

hl.unbind("SUPER + S")
hl.bind("SUPER + S", hl.dsp.exec_cmd("steam"), { description = "[Rebuild] steam" })

hl.bind("SUPER + D", hl.dsp.exec_cmd("signal-desktop"), { description = "[Rebuild] signal" })

hl.unbind("SUPER + E")
hl.bind("SUPER + F", hl.dsp.exec_cmd("dolphin"), { description = "[Rebuild] dolphin" })

hl.bind("SUPER + L", hl.dsp.exec_cmd("librewolf"), { description = "[Rebuild] librewolf" })

-- the Mullvad app, for its tray icon, started only if it is not running
-- this file is read again on every reload, the check stops a second window
hl.exec_cmd("pgrep -f mullvad-gui > /dev/null || mullvad-vpn")

hl.window_rule({
	name = "rebuild-mullvad-nomax",
	match = { class = "^(Mullvad Browser)$" },
	suppress_event = "maximize",
})

hl.window_rule({
	name = "rebuild-mullvad",
	match = { class = "^(Mullvad Browser)$" },
	float = true,
	size = "1400 1000",
	center = true,
})

-- rebuild binds end
LUAEOF


## Reload

if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
	soft "reload hyprland" hyprctl reload
	hyde-shell keybinds_hint --reload &> /dev/null || true
else
	note "not inside Hyprland, binds apply at next login"
fi



#    Keyboard


section "Keyboard"

	# Ai - 20-desktop already wrote this, it is re-asserted here at the end of
	#      the file so nothing added in between can win
	#      in lua the last assignment is the one that counts

LUA="$HOME/.config/hypr/hyprland.lua"

mkdir -p "$(dirname "$LUA")"
touch "$LUA"

sed -i '/^-- rebuild keyboard start$/,/^-- rebuild keyboard end$/d' "$LUA"

cat >> "$LUA" << LUAEOF
-- rebuild keyboard start

hl.config({
  input = {
    kb_layout = "us",
    kb_variant = "$KEYMAP"
  }
})

-- rebuild keyboard end
LUAEOF

if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
	soft "reload hyprland" hyprctl reload

	LIVE="$(capture hyprctl getoption input:kb_variant)"

	if contains "$LIVE" "$KEYMAP"; then
		pass "keyboard is $KEYMAP right now"
	else
		flag "Hyprland reports: $LIVE"
		flag "log out and back in, or type: kbfix"
	fi
else
	note "not in a session, layout applies at next login"
fi



#    Monitors


section "Monitors"

	# Ai - the screen layout lives on this PC only, the repo names no monitor
	#      nwg-displays writes it into monitors.lua when you place or turn a
	#      screen, and a layout already in the file, from it or by hand, stays
	#      while the file has none, one rule covers every screen: its largest
	#      size at the fastest refresh for that size; in a VM its preferred
	#      size, since a VM lists sizes far bigger than its window
pac nwg-displays

[[ -f "$MON" ]] || touch "$MON"
[[ -f "$MON.bak-prefs" ]] || cp "$MON" "$MON.bak-prefs"

	# Ai - an older install wrote a block here that named two screens, it
	#      goes before the file is looked at
sed -i '/^-- rebuild monitors start$/,/^-- rebuild monitors end$/d' "$MON"

MONMODE=highres
systemd-detect-virt --quiet --vm && MONMODE=preferred

if grep -Eq '^[[:space:]]*hl\.monitor\(' "$MON"; then
	note "your screen layout in monitors.lua stays as it is"
else
	cat >> "$MON" << MONEOF
-- rebuild monitors start

hl.monitor({
	output = "",
	mode = "$MONMODE",
	position = "auto",
	scale = 1,
})

-- rebuild monitors end
MONEOF
	note "one rule for every screen; place and turn them in nwg-displays"
fi


## Greeter

$SUDO mkdir -p /etc/sddm /etc/sddm.conf.d

	# Ai - the login screen turns the 1920x1080 screen itself, nwg-displays
	#      does not reach it; ROTATE in ~/.install-config picks the way
	#      left is 90 degrees (ROTATE=1), right is 270 (3, the default)
ROTDIR=right
[[ "${ROTATE:-3}" == 1 ]] && ROTDIR=left

	# Ai - only ROTDIR is expanded here, everything else has to reach the file
	#      literally or the greeter script would run with an empty output name
$SUDO tee /etc/sddm/Xsetup-rebuild > /dev/null << XEOF
#!/bin/sh
OUT=\$(xrandr --query | awk '/ connected/{o=\$1} o!="" && /^ +1920x1080/ && /\\+/{print o; exit}')
[ -n "\$OUT" ] && xrandr --output "\$OUT" --rotate $ROTDIR
exit 0
XEOF

$SUDO chmod 755 /etc/sddm/Xsetup-rebuild

$SUDO tee /etc/sddm.conf.d/20-rebuild-rotate.conf > /dev/null << 'SEOF'
[X11]
DisplayCommand=/etc/sddm/Xsetup-rebuild
SEOF



#    Brightness


section "Brightness"

	# Ai - brightness follows the time of day and learns from your changes
	#      ddcutil talks to the monitors over DDC/CI, and ddcutil-service is how
	#      wluma reads them, raw reads came back garbled on this PC's NVIDIA card
	#      the time schedule stands in for a light sensor, which a desktop lacks

pac ddcutil

try_aur "ddcutil-service" ddcutil-service
try_aur "wluma" wluma

	# Ai - the kernel module DDC/CI goes through, loaded at every boot
printf 'i2c-dev\n' | $SUDO tee /etc/modules-load.d/i2c-dev.conf > /dev/null
soft "load i2c-dev" $SUDO modprobe i2c-dev


## Config

	# Ai - written only when missing, so tuning you do later is never replaced
	#      to carry your tuning into the next install, copy it into the repo:
	#      cp ~/.config/wluma/config.toml ~/rebuild/configs/wluma.toml
WLUMA_CONF="$HOME/.config/wluma/config.toml"

if [[ -f "$WLUMA_CONF" ]]; then
	note "wluma config already there, left exactly as it is"
else
	mkdir -p "$(dirname "$WLUMA_CONF")"
	cp "$REPO/configs/wluma.toml" "$WLUMA_CONF"
	note "wluma config written, change the hours in it to match your day"
fi


## Service

	# Ai - starts with your session from now on
	#      a wluma already running by hand in a terminal should be closed first,
	#      two copies would fight over the same monitors
if command -v wluma > /dev/null; then
	soft "wluma at login" systemctl --user enable --now wluma.service
fi



#    Defaults


section "Defaults"


## Editor

CODE_DESKTOP=""

for d in vscodium-wayland.desktop vscodium.desktop codium.desktop; do
	[[ -f "/usr/share/applications/$d" ]] && { CODE_DESKTOP="$d"; break; }
done

if [[ -n "$CODE_DESKTOP" ]]; then
	xdg-mime default "$CODE_DESKTOP" text/plain
	xdg-mime default "$CODE_DESKTOP" text/x-shellscript
	xdg-mime default "$CODE_DESKTOP" text/markdown
	note "text files open with $CODE_DESKTOP"
else
	flag "no vscodium desktop file found, set the editor by hand in dolphin"
fi


## Browser

BROWSER_DESKTOP=""

for d in mullvad-browser.desktop mullvadbrowser.desktop; do
	[[ -f "/usr/share/applications/$d" ]] && { BROWSER_DESKTOP="$d"; break; }
done

if [[ -n "$BROWSER_DESKTOP" ]]; then
	soft "set default browser" xdg-settings set default-web-browser "$BROWSER_DESKTOP"
else
	flag "no mullvad-browser desktop file found, default browser unchanged"
fi



#    Configs


section "Configs"

	# Ai - this used to point at config, the directory is configs
	#      the block silently did nothing every single run
CFG="$REPO/configs"

if [[ -d "$CFG" ]]; then

	[[ -f "$CFG/dolphinrc" ]] && cp "$CFG/dolphinrc" "$HOME/.config/dolphinrc"

	if [[ -f "$CFG/user-places.xbel" ]]; then
		mkdir -p "$HOME/.local/share"
		sed "s|/home/[^/\"]*|/home/$(id -un)|g" "$CFG/user-places.xbel" \
			> "$HOME/.local/share/user-places.xbel"
	fi

	if [[ -d "$CFG/view_properties" ]]; then
		mkdir -p "$HOME/.local/share/dolphin"
		cp -r "$CFG/view_properties" "$HOME/.local/share/dolphin/"
	fi

	note "dolphin settings applied"
else
	flag "no configs directory at $CFG"
fi



#    Verify


section "Verify"

check "multilib enabled"   grep -q '^\[multilib\]' /etc/pacman.conf
check "signal-desktop"     command -v signal-desktop
check "dolphin"            command -v dolphin
check "steam"              command -v steam
check "flatpak"            command -v flatpak
check "pika backup"        flatpak info org.gnome.World.PikaBackup
	# Ai - the HDD folder only where the HDD is mounted, the test VM has none
if mountpoint -q /mnt/backup; then
	check "pika folder"      test -w /mnt/backup/pika
fi
check "bluetooth off"      sh -c '! systemctl is-enabled --quiet bluetooth.service'
warn  "ddcutil"            command -v ddcutil
warn  "wluma"              command -v wluma
warn  "wluma config"       test -f "$HOME/.config/wluma/config.toml"
warn  "wluma at login"     systemctl --user is-enabled --quiet wluma.service
check "keyring present"    command -v gnome-keyring-daemon
check "binds block"        grep -q 'rebuild binds start' "$LUA"
check "block closed"       grep -q 'rebuild binds end' "$LUA"
check "block written once" sh -c "test \"\$(grep -c 'rebuild binds start' '$LUA')\" = 1"
check "keyboard in lua"    grep -q 'kb_variant' "$LUA"
check "screen layout"      grep -Eq '^[[:space:]]*hl\.monitor\(' "$MON"
check "monitors once"      sh -c "test \"\$(grep -c 'rebuild monitors start' '$MON')\" -le 1"
check "layout window"      command -v nwg-displays
check "dolphin config"     test -f "$HOME/.config/dolphinrc"

warn  "codium"             command -v codium
warn  "1password"          command -v 1password
warn  "mullvad-browser"    command -v mullvad-browser
	# Ai - only when you asked for it, a skipped install is not a problem
if [[ "${WANT_LIBREWOLF:-yes}" == yes ]]; then
	warn  "librewolf"        command -v librewolf
fi
warn  "claude desktop"     command -v claude-desktop
warn  "freetube"           flatpak info io.freetubeapp.FreeTube
warn  "krita"              flatpak info org.kde.krita
warn  "flatseal"           flatpak info com.github.tchx84.Flatseal
warn  "warehouse"          flatpak info io.github.flattool.Warehouse
warn  "places installed"   test -f "$HOME/.local/share/user-places.xbel"
warn  "greeter rotate"     test -x /etc/sddm/Xsetup-rebuild

verify_done

stage_done



#    End


section "End"

printf '  Preferences applied.\n'
printf '  SUPER + slash lists every keybind.\n\n'
