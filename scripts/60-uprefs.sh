#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 20-desktop

LUA="$HOME/.config/hypr/hyprland.lua"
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
	#      service, this supplies one; the Login section opens it with the PIN
	#      from power-on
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


## Builds

	# Ai - 1Password, Mullvad Browser and Prism Launcher are Flatpaks now,
	#      see Flatpak below

	# Ai - AUR names move around, so each of these tries its alternates before
	#      being recorded as a failure
	#      only names on the AUR list, configs/aur.conf, are tried
try_aur() {
	local label=$1; shift
	local pkg

	for pkg in "$@"; do
		aur_listed "$pkg" || { note "$pkg is not on the AUR list, skipped"; continue; }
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
		# Ai - librewolf is in extra now; its AUR build is not on the AUR list
	pac librewolf || flag "librewolf did not install from Arch's repo"
fi

	# Ai - unofficial repackaging of the official build
	#      claude-desktop tracks the official Linux build; the community
	#      repackagings under other names are not on the AUR list
try_aur "claude desktop" claude-desktop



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

	# Ai - 1Password comes from Flathub, where 1Password's own website is
	#      verified for it; sandboxed, it can't reach the browser add-on, which
	#      signs in on its own instead, as the plan accepts (slice 3, step 4)
	#      its Arch build goes only once the Flatpak is in, so 1Password is
	#      never missing in between
if flatpak info com.onepassword.OnePassword &> /dev/null && pacman -Qq 1password &> /dev/null; then
	soft "remove 1password's Arch build" $SUDO pacman -Rns --noconfirm 1password
fi

	# Ai - Mullvad Browser from Flathub, fenced: it sees only Downloads of your
	#      home folder (slice 3, step 4)
	#      Mullvad doesn't publish that Flatpak itself; it packs Mullvad's own
	#      file, checked against its fingerprint, as the AUR build did
	#      the AUR build goes only once the Flatpak is in
mapfile -t MB_OLD < <(pacman -Qq mullvad-browser-bin mullvad-browser-bin-debug 2>/dev/null || true)
if flatpak info net.mullvad.MullvadBrowser &> /dev/null && (( ${#MB_OLD[@]} )); then
	soft "remove mullvad browser's AUR build" $SUDO pacman -Rns --noconfirm "${MB_OLD[@]}"
fi

	# Ai - Prism Launcher, for Minecraft, from Flathub, where its own website
	#      is verified for it; fenced, it sees only Downloads (slice 3, step 4)
	#      an Arch copy keeps its instances and worlds in
	#      ~/.local/share/PrismLauncher, the Flatpak in its own folder, so they
	#      move over once: when no Arch copy is left to use them and the
	#      Flatpak has none yet
PRISM_OLD="$HOME/.local/share/PrismLauncher"
PRISM_NEW="$HOME/.var/app/org.prismlauncher.PrismLauncher/data/PrismLauncher"
if [[ -d "$PRISM_OLD" && ! -e "$PRISM_NEW" ]] \
	&& flatpak info org.prismlauncher.PrismLauncher &> /dev/null \
	&& ! pacman -Qq prismlauncher &> /dev/null; then
	mkdir -p "${PRISM_NEW%/*}"
	run "move prism launcher's worlds into its flatpak" mv "$PRISM_OLD" "$PRISM_NEW"
fi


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

hl.unbind("SUPER + P")
hl.bind("SUPER + P", hl.dsp.exec_cmd("flatpak run com.onepassword.OnePassword"), { description = "[Rebuild] 1password" })

hl.unbind("SUPER + B")
hl.bind("SUPER + B", hl.dsp.exec_cmd("flatpak run net.mullvad.MullvadBrowser"), { description = "[Rebuild] mullvad-browser" })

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



#    Login


section "Login"

	# Ai - type the PIN once, your call (plan, slice 3 step 6): the PIN that
	#      opens the disk at power-on also logs you in and opens your saved
	#      passwords; the lock screen still asks it
	#      at power-on systemd keeps the PIN in the kernel's keyring under the
	#      name luks2-pin, and the kernel deletes it 2.5 minutes later; SDDM
	#      logs you in by itself, pam_systemd_loadkey hands it that PIN, and the
	#      keyring opens because its password is your PIN
	#      (pam_systemd_loadkey(8), the same setup as its example)
	#      luks2-pin, not tpm2-pin: the disk opens through its LUKS2 token, as
	#      no tpm2-device= is set at start; seen in the VM 11 December
	#      a PIN typed more than 2.5 minutes before the login is gone, then the
	#      keyring asks once, nothing breaks
	#      only on an encrypted system disk: without one, logging in by itself
	#      would mean no password at all
	#      if the PIN ever changes, change it in three places together: the
	#      chip, your login and the keyring

LOGIN_USER="$(id -un)"
ONE_PIN=no

	# Ai - /etc/sddm.conf is read after every file in /etc/sddm.conf.d
	#      (sddm.conf(5)), so it wins over HyDE's file, which leaves the
	#      auto-login user empty
SDDM_MAIN=/etc/sddm.conf

if ! grep -qx crypt <<< "$(lsblk -n -s -o TYPE "$(findmnt -n -v -o SOURCE /)" 2> /dev/null)"; then
	note "the system disk isn't encrypted, so the login screen keeps asking"
elif [[ ! -f /usr/share/wayland-sessions/hyprland.desktop ]]; then
	flag "no Hyprland session found, the login screen keeps asking"
elif [[ -f "$SDDM_MAIN" ]] && ! grep -q '^# rebuild, 60-uprefs' "$SDDM_MAIN"; then
	flag "$SDDM_MAIN holds settings from elsewhere, left alone, the login screen keeps asking"
else
	ONE_PIN=yes

	$SUDO tee "$SDDM_MAIN" > /dev/null << SEOF
# rebuild, 60-uprefs: after the PIN opened the disk, log in by itself
# read after /etc/sddm.conf.d, so it wins over HyDE's empty auto-login

[Autologin]
User=$LOGIN_USER
Session=hyprland.desktop
Relogin=false
SEOF

		# Ai - Arch keeps this file through SDDM updates, a new version of it
		#      lands beside it as .pacnew
		#      an older line of ours is replaced, so there is only ever one
	LOADKEY='-auth       optional    pam_systemd_loadkey.so keyname=luks2-pin'
	if ! grep -qxF -- "$LOADKEY" /etc/pam.d/sddm-autologin; then
		$SUDO sed -i '/pam_systemd_loadkey/d' /etc/pam.d/sddm-autologin
		$SUDO sed -i "0,/^-auth.*pam_gnome_keyring\.so/s//$LOADKEY\n&/" /etc/pam.d/sddm-autologin
	fi

		# Ai - SDDM's own keyring otherwise can't see the PIN systemd kept;
		#      takes effect at the next start, SDDM isn't restarted under you
	$SUDO mkdir -p /etc/systemd/system/sddm.service.d
	$SUDO tee /etc/systemd/system/sddm.service.d/rebuild-keyring.conf > /dev/null << 'SEOF'
# rebuild, 60-uprefs: lets SDDM read the PIN systemd kept at power-on
[Service]
KeyringMode=inherit
SEOF
	soft "reload systemd" $SUDO systemctl daemon-reload
	note "from the next start, the PIN at power-on is the only one you type"
fi



#    Defaults


section "Defaults"


## Browser

	# Ai - the Flatpak's launcher sits with Flatpak's own, not in /usr/share
BROWSER_DESKTOP=net.mullvad.MullvadBrowser.desktop

if [[ -f "/var/lib/flatpak/exports/share/applications/$BROWSER_DESKTOP" ]]; then
	soft "set default browser" xdg-settings set default-web-browser "$BROWSER_DESKTOP"
else
	flag "no Mullvad Browser launcher found, default browser unchanged"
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
		cp -R "$CFG/view_properties" "$HOME/.local/share/dolphin/"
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
if [[ "$ONE_PIN" == yes ]]; then
	check "logs in by itself"  grep -qx "User=$LOGIN_USER" "$SDDM_MAIN"
	check "pin opens keyring"  awk '/^-auth.*pam_systemd_loadkey\.so keyname=luks2-pin/ { l = NR } /^-auth.*pam_gnome_keyring\.so/ && !g { g = NR } END { exit !(l && g && l < g) }' /etc/pam.d/sddm-autologin
	check "sddm sees the pin"  grep -qx 'KeyringMode=inherit' /etc/systemd/system/sddm.service.d/rebuild-keyring.conf
fi
check "keyring present"    command -v gnome-keyring-daemon
check "binds block"        grep -q 'rebuild binds start' "$LUA"
check "block closed"       grep -q 'rebuild binds end' "$LUA"
check "block written once" sh -c "test \"\$(grep -c 'rebuild binds start' '$LUA')\" = 1"
check "keyboard in lua"    grep -q 'kb_variant' "$LUA"
check "screen layout"      grep -Eq '^[[:space:]]*hl\.monitor\(' "$MON"
check "monitors once"      sh -c "test \"\$(grep -c 'rebuild monitors start' '$MON')\" -le 1"
check "layout window"      command -v nwg-displays
check "dolphin config"     test -f "$HOME/.config/dolphinrc"

warn  "1password"          flatpak info com.onepassword.OnePassword
warn  "1password Arch gone" sh -c '! pacman -Qq 1password > /dev/null 2>&1'
warn  "mullvad browser"    flatpak info net.mullvad.MullvadBrowser
warn  "mullvad AUR gone"   sh -c '! pacman -Qq mullvad-browser-bin > /dev/null 2>&1'
warn  "prism launcher"     flatpak info org.prismlauncher.PrismLauncher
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
