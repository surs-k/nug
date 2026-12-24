#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 20-desktop

LUA="$HOME/.config/hypr/hyprland.lua"
MON="$HOME/.config/hypr/monitors.lua"

	# Ai - without HyDE this stage does the machine's part only: programs,
	#      browser, folders, the login screen, shutdown; windows, keys, idle
	#      times and notifications are Dream's own then (dream/, its Settings)
if with_hyde && [[ ! -f "$HOME/.local/share/hypr/hyde.lua" ]]; then
	printf 'hyde.lua missing, HyDE is pre-lua, run install.sh -r first\n' >&2
	exit 1
fi



#    Repos


section "Repos"

	# Ai - multilib holds the 32-bit parts games need; the laptop plays none,
	#      your call 21 December 2026
if laptop; then
	if grep -q '^\[multilib\]' /etc/pacman.conf; then
		note "32-bit repo kept: an older install left 32-bit parts other programs use"
	else
		note "no games on the laptop, so no 32-bit repo"
	fi
elif grep -q '^\[multilib\]' /etc/pacman.conf; then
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
pac signal-desktop dolphin flatpak curl pciutils xdg-utils xorg-xrandr
laptop || pac gamescope

	# Ai - Obsidian on the PC only: the laptop is for reaching the PC, so
	#      your notes live there (your call, 21 December 2026)
laptop || pac obsidian


## Keyring

	# Ai - 1password and claude desktop both refuse to start without a secret
	#      service, this supplies one; the Login section opens it with the PIN
	#      from power-on
pac gnome-keyring libsecret seahorse


## Purge

	# Ai - moonlight-qt is here so an install made before v7.0 loses it too
	#      a laptop installed before 21 December 2026 had games and Obsidian;
	#      they go too, Obsidian's notes are files in your home and stay
PURGE=(code firefox moonlight-qt)
laptop && PURGE+=(steam gamescope lib32-vulkan-intel lib32-vulkan-radeon lib32-nvidia-utils lib32-mesa obsidian)
for p in "${PURGE[@]}"; do
	if pacman -Qq "$p" &> /dev/null; then
		soft "remove $p" $SUDO pacman -Rns --noconfirm "$p"
	fi
done

	# Ai - with the games gone, the laptop needs no 32-bit repo; it stays on
	#      while any 32-bit package is left, or pacman would stop updating it
if laptop && grep -q '^\[multilib\]' /etc/pacman.conf \
	&& [[ "$(pacman -Qq | grep -c '^lib32-' || true)" == 0 ]]; then
	$SUDO sed -i '/^\[multilib\]$/,+1s/^/#/' /etc/pacman.conf
	note "32-bit repo turned off, the laptop plays no games"
fi


## Driver

if laptop; then
		# Ai - Vulkan for what draws through it besides games; the SSD can move
		#      to another machine, so it gets both makers' drivers
	pac mesa vulkan-intel vulkan-radeon
elif [[ "${HAS_NVIDIA:-no}" == yes ]]; then
	pac lib32-nvidia-utils
else
		# Ai - games draw through Vulkan, and each graphics maker has its own
		#      driver for it; without one here first, Steam brings NVIDIA's,
		#      which fits neither
	VK=()
	GPUS="$(capture lspci -nn | grep -E 'VGA|3D|Display' || true)"
	if contains "$GPUS" "Intel"; then VK+=(vulkan-intel lib32-vulkan-intel); fi
	if contains "$GPUS" "AMD"; then VK+=(vulkan-radeon lib32-vulkan-radeon); fi
	pac lib32-mesa "${VK[@]}"
fi


## Steam

laptop || pac steam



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
	#      a fourth column, pc or laptop, keeps an app to that machine
while IFS='|' read -r fid fname where <&9; do
	[[ -z "$where" || "$where" == "$MACHINE" ]] || continue
	soft "${fname:-$fid}" limited pull "${fname:-$fid}" \
		$SUDO flatpak install -y --noninteractive flathub "$fid"
done 9< <(flat_list "$FLATLIST")

	# Ai - an app the list keeps to the PC goes from a laptop installed before
	#      it was, without its files, which stay in ~/.var/app until Warehouse
	#      deletes them; the PC removes nothing, so an app you added by hand
	#      stays there
if laptop; then
	FLAT_GONE=0
	while IFS='|' read -r fid fname where <&9; do
		if [[ "$where" == pc ]] && flatpak info "$fid" &> /dev/null; then
			soft "remove ${fname:-$fid}, kept to the PC" $SUDO flatpak uninstall -y --noninteractive "$fid"
			FLAT_GONE=1
		fi
	done 9< <(flat_list "$FLATLIST")
	if (( FLAT_GONE )); then
		soft "remove what no app uses now" $SUDO flatpak uninstall --unused -y --noninteractive
	fi
fi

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

	# Ai - Kando, the round screen zoom menu, from Flathub, where its own
	#      website is verified for it (your call 12 December: Arch or Flathub
	#      only); it can run programs outside its fence, as it must to run the
	#      zoom; an AUR copy, and one still running, go once the Flatpak is in
if flatpak info menu.kando.Kando &> /dev/null && pacman -Qq kando-bin &> /dev/null; then
	pkill -f '/usr/lib/kand[o]' || true
	soft "remove kando's AUR build" $SUDO pacman -Rns --noconfirm kando-bin
fi


## Bluetooth

	# Ai - on, your call 23 December 2026, once on every machine, the ones
	#      installed before that day too; if you turn it off since, a rerun
	#      leaves it off
BT_TOLD="$HOME/.local/state/rebuild-bluetooth"
if [[ ! -e "$BT_TOLD" ]] && pacman -Qq bluez &> /dev/null; then
	mkdir -p "${BT_TOLD%/*}"
	soft "bluetooth on" $SUDO systemctl enable --now bluetooth.service && touch "$BT_TOLD"
fi


## Backups

	# Ai - btrbk makes the copies (50-bkp-net); here is what you see of them:
	#      Back up now in the launcher, and the copies as places in the file
	#      manager, opened like any folder; a place you removed stays away
	#      the laptop makes no copies: your files live on the PC (your call,
	#      21 December 2026)
if laptop; then
	note "no copies made on the laptop: your files live on the PC"
else
	$SUDO tee /usr/share/applications/rebuild-backup.desktop > /dev/null << 'APPEOF'
[Desktop Entry]
Type=Application
Name=Back up now
Comment=Copy your files and the system to the backup drive
Exec=/usr/local/bin/backup now
Icon=drive-harddisk
Terminal=false
Categories=System;
Keywords=backup;copy;btrbk;
APPEOF
	PLACES_TOLD="$HOME/.local/state/rebuild-places"
	if [[ ! -e "$PLACES_TOLD" ]]; then
		mkdir -p "${PLACES_TOLD%/*}"
		soft "the copies as places in Files" python3 -I "$REPO/scripts/places.py" \
			"$HOME/.local/share/user-places.xbel" \
			"file:///mnt/data-root/.btrbk|Earlier versions|view-history" \
			"file:///mnt/backup|Backup drive|drive-harddisk" && touch "$PLACES_TOLD"
	fi
fi


	# Ai - only for HyDE's Hyprland: Dream has these keys and window rules in
	#      dream/keys.json and dream/hypr, and reads nothing written here

od_wanted() { contains "${WANT_STACKS:-searxng}" odysseus || contains "${WANT_STACKS:-}" all; }

	# Ai - ComfyUI needs the card, so its key does too; 70-docker comes later
	#      than this stage, so its launcher entry only counts on a rerun, for
	#      the test VM without a card
cu_wanted() {
	contains "${WANT_STACKS:-}" comfyui || contains "${WANT_STACKS:-}" all || return 1
	[[ "${HAS_NVIDIA:-no}" == yes || -f /usr/share/applications/rebuild-comfyui.desktop ]]
}

if with_hyde; then

	## Backup

	mkdir -p "$(dirname "$LUA")"
	touch "$LUA"
	[[ -f "$LUA.bak-prefs" ]] || cp "$LUA" "$LUA.bak-prefs"


	## Clear

	sed -i '/^-- rebuild binds start$/,/^-- rebuild binds end$/d' "$LUA"
	sed -i '/^-- rebuild opacity start$/,/^-- rebuild opacity end$/d' "$LUA"
	sed -i '/^-- rebuild librewolf start$/,/^-- rebuild librewolf end$/d' "$LUA"
	sed -i '/^-- rebuild steam start$/,/^-- rebuild steam end$/d' "$LUA"
	sed -i '/^-- rebuild files start$/,/^-- rebuild files end$/d' "$LUA"
	sed -i '/^-- rebuild zoom start$/,/^-- rebuild zoom end$/d' "$LUA"
	sed -i '/^-- rebuild ai start$/,/^-- rebuild ai end$/d' "$LUA"


	## Write

		# Ai - lua, because that is the file Hyprland reads on this machine
		#      the Mullvad app starts from the autostart folder 30-security puts it
		#      in, now that the session is HyDE's own (Login, below); Hyprland
		#      started it too, which would open it twice

	# shellcheck disable=SC2129  # one marked block each, so each can be cleared alone
	cat >> "$LUA" << 'LUAEOF'
-- rebuild binds start

hl.unbind("SUPER + P")
hl.bind("SUPER + P", hl.dsp.exec_cmd("flatpak run com.onepassword.OnePassword"), { description = "[Rebuild] 1password" })

hl.unbind("SUPER + B")
hl.bind("SUPER + B", hl.dsp.exec_cmd("flatpak run net.mullvad.MullvadBrowser"), { description = "[Rebuild] mullvad-browser" })

hl.unbind("SUPER + V")
hl.bind("SUPER + V", hl.dsp.exec_cmd("flatpak run io.freetubeapp.FreeTube"), { description = "[Rebuild] freetube" })

hl.bind("SUPER + D", hl.dsp.exec_cmd("signal-desktop"), { description = "[Rebuild] signal" })

hl.unbind("SUPER + E")
hl.bind("SUPER + F", hl.dsp.exec_cmd("dolphin"), { description = "[Rebuild] dolphin" })

hl.window_rule({
	name = "rebuild-mullvad-nomax",
	match = { class = "^(Mullvad Browser)$" },
	suppress_event = "maximize",
})

-- the terminal asks to open maximized, which covers the windows beside it;
-- ignored, so it tiles like every other window (your call, 12 December)
hl.window_rule({
	name = "rebuild-terminal-nomax",
	match = { class = "^(kitty)$" },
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

		# Ai - LibreWolf has no key of its own any more: you said it is only for
		#      local hosting (21 December 2026), Odysseus and ComfyUI open it
		#      themselves, and its key, Super+L, also locked the screen; the Clear
		#      step above takes the old one out
	if ! laptop; then
		cat >> "$LUA" << 'LUAEOF'
-- rebuild steam start
hl.unbind("SUPER + S")
hl.bind("SUPER + S", hl.dsp.exec_cmd("steam"), { description = "[Rebuild] steam" })
-- rebuild steam end
LUAEOF
	fi


	## Opacity

		# Ai - HyDE makes the window you use 90% solid and the others 75%
		#      the one you use is fully solid now, the others keep HyDE's 75%
		#      HyDE's own file is replaced on every update, this one is not

	# shellcheck disable=SC2129  # one marked block each, so each can be cleared alone
	cat >> "$LUA" << 'LUAEOF'
-- rebuild opacity start

-- The window you are using is fully solid; the others keep HyDE's 75%.
hl.config({
  decoration = {
    active_opacity = 1
  }
})

-- rebuild opacity end
LUAEOF


	## Files

		# Ai - HyDE floats Dolphin, the file explorer; it tiles like every other
		#      window now (your call, 12 December), its copy and progress windows
		#      keep floating, by the titles HyDE floats them by, plus moving and
		#      deleting
		#      the long dash in those titles is written as its three bytes,
		#      \226\128\148, as this script keeps to plain characters

	cat >> "$LUA" << 'LUAEOF'
-- rebuild files start

-- Dolphin, the file explorer, tiles like other windows; its job windows float.
hl.window_rule({
	name = "rebuild-files-tiled",
	match = { class = "^(org\\.kde\\.dolphin)$" },
	float = false,
})
hl.window_rule({
	name = "rebuild-files-dialogs",
	match = { class = "^(org\\.kde\\.dolphin)$", title = "^(Progress Dialog|Copying|Moving|Deleting|File Already Exists) \226\128\148 Dolphin$" },
	float = true,
})

-- rebuild files end
LUAEOF


	## Zoom keys

		# Ai - the view lock, Kando's own window rule from kando.menu so the menu
		#      floats over everything, and the key, which starts Kando only for
		#      the menu; Super+Z is HyDE's, for moving windows, so Super+Shift+Z

	cat >> "$LUA" << 'LUAEOF'
-- rebuild zoom start

-- Screen zoom: Super+Shift+Z opens a round menu that zooms the screen, not
-- the app, so a browser keeps its window size, and its fingerprint.
-- While zoomed the view stays put. Settings: ~/.config/screen-zoom.conf
hl.config({
  cursor = {
    zoom_rigid = true,
    zoom_detached_camera = true
  }
})

hl.window_rule({
	name = "rebuild-kando",
	match = { class = "^(menu\\.kando\\.Kando)$", title = "^(Kando Menu)$" },
	no_blur = true,
	opaque = true,
	move = { 0, 0 },
	rounding = 0,
	size = { "100%", "100%" },
	border_size = 0,
	no_anim = true,
	float = true,
	pin = true,
})

-- Kando, the round menu, runs only while the menu is open
hl.bind("SUPER + SHIFT + Z", hl.dsp.exec_cmd("screen-zoom menu"), { description = "[Rebuild] screen zoom menu" })

-- rebuild zoom end
LUAEOF


	## Ai keys

		# Ai - Super+O opens Odysseus's window, the same as its launcher entry
		#      (70-docker), only when Odysseus is one of the services; HyDE leaves
		#      Super+O free (your call 15 December)
		#      Super+Shift+C does the same for ComfyUI, free in HyDE too
	if od_wanted || cu_wanted; then
		printf -- '-- rebuild ai start\n\n' >> "$LUA"
		if od_wanted; then
			cat >> "$LUA" << 'LUAEOF'
-- Super+O: Odysseus in a window of its own; Ctrl+C there empties the graphics card
hl.bind("SUPER + O", hl.dsp.exec_cmd("gtk-launch rebuild-odysseus"), { description = "[Rebuild] odysseus" })

LUAEOF
		fi
		if cu_wanted; then
			cat >> "$LUA" << 'LUAEOF'
-- Super+Shift+C: ComfyUI in a window of its own; Ctrl+C there stops it
hl.bind("SUPER + SHIFT + C", hl.dsp.exec_cmd("gtk-launch rebuild-comfyui"), { description = "[Rebuild] comfyui" })

LUAEOF
		fi
		printf -- '-- rebuild ai end\n' >> "$LUA"
	fi


	## Reload

	if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
		soft "reload hyprland" hyprctl reload
		hyde-shell keybinds_hint --reload &> /dev/null || true
	else
		note "not inside Hyprland, binds apply at next login"
	fi


else
	note "Dream brings its own keys and window rules, dream/keys.json and dream/hypr"
fi


#    Keyboard


section "Keyboard"

if with_hyde; then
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

else
	note "Dream types the layout 20-desktop set for the whole computer"
fi


#    Monitors


section "Monitors"

	# Ai - the screen layout lives on this PC only, the repo names no monitor
	#      nwg-displays writes it into monitors.lua when you place or turn a
	#      screen, and a layout already in the file, from it or by hand, stays
	#      while the file has none, one rule covers every screen: its largest
	#      size at the fastest refresh for that size; in a VM its preferred
	#      size, since a VM lists sizes far bigger than its window
	#      Dream reads this file too, then what you chose in its Settings,
	#      Screens, so it needs no nwg-displays
if with_hyde; then pac nwg-displays; fi

mkdir -p "${MON%/*}"
[[ -f "$MON" ]] || touch "$MON"
[[ -f "$MON.bak-prefs" ]] || cp "$MON" "$MON.bak-prefs"

	# Ai - an older install wrote a block here that named two screens, it
	#      goes before the file is looked at
sed -i '/^-- rebuild monitors start$/,/^-- rebuild monitors end$/d' "$MON"

MONMODE=highres
systemd-detect-virt --quiet --vm && MONMODE=preferred

	# Ai - a laptop panel is small and sharp, so Hyprland picks its scale;
	#      "auto" is how Hyprland's own default config spells it
MONSCALE=1
laptop && MONSCALE='"auto"'

if grep -Eq '^[[:space:]]*hl\.monitor\(' "$MON"; then
	note "your screen layout in monitors.lua stays as it is"
else
	cat >> "$MON" << MONEOF
-- rebuild monitors start

hl.monitor({
	output = "",
	mode = "$MONMODE",
	position = "auto",
	scale = $MONSCALE,
})

-- rebuild monitors end
MONEOF
	note "one rule for every screen; place and turn them in $(if with_hyde; then printf 'nwg-displays'; else printf "Dream's Settings"; fi)"
fi


## Greeter

$SUDO mkdir -p /etc/sddm /etc/sddm.conf.d

	# Ai - the login screen turns the 1920x1080 screen itself, the desktop's
	#      own settings do not reach it; ROTATE in ~/.install-config picks the way
	#      left is 90 degrees (ROTATE=1), right is 270 (3, the default)
	# Ai - the turned screen is the PC's; a laptop's own 1920x1080 panel
	#      would come up sideways, so the laptop turns nothing
if laptop; then
	$SUDO rm -f /etc/sddm.conf.d/20-rebuild-rotate.conf /etc/sddm/Xsetup-rebuild
	note "the login screen keeps the laptop's panel as it is"
else
	ROTDIR=right
	[[ "${ROTATE:-3}" == 1 ]] && ROTDIR=left

		# Ai - only ROTDIR is expanded here, everything else has to reach the file
		#      literally or the greeter script would run with an empty output name
	$SUDO tee /etc/sddm/Xsetup-rebuild > /dev/null << XEOF
#!/bin/sh
systemd-detect-virt --quiet --vm && exit 0   # a virtual screen stands the right way up
OUT=\$(xrandr --query | awk '/ connected/{o=\$1} o!="" && /^ +1920x1080/ && /\\+/{print o; exit}')
[ -n "\$OUT" ] && xrandr --output "\$OUT" --rotate $ROTDIR
exit 0
XEOF

	$SUDO chmod 755 /etc/sddm/Xsetup-rebuild

	$SUDO tee /etc/sddm.conf.d/20-rebuild-rotate.conf > /dev/null << 'SEOF'
[X11]
DisplayCommand=/etc/sddm/Xsetup-rebuild
SEOF
fi



#    Brightness


section "Brightness"

	# Ai - brightness follows the time of day and learns from your changes
	#      ddcutil talks to the monitors over DDC/CI, and ddcutil-service is how
	#      wluma reads them, raw reads came back garbled on this PC's NVIDIA card
	#      the time schedule stands in for a light sensor, which a desktop lacks

	# Ai - a laptop sets its own panel's light with its keys, so the PC's
	#      monitor tools stay off it
if laptop; then
	note "the laptop's brightness keys set its screen; no monitor tools needed"
else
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
	#      the session is HyDE's own, through uwsm, as the login screen had it:
	#      only that one starts the programs in the autostart folders, like
	#      OpenSnitch's question window and the chip question; plain Hyprland
	#      started none of them from 10 December on, seen in the VM 12 December
	#      with Dream chosen it is Dream's, which goes through uwsm too; the
	#      choice is login_session's, in 00-lib
SDDM_MAIN=/etc/sddm.conf

if ! grep -qx crypt <<< "$(lsblk -n -s -o TYPE "$(findmnt -n -v -o SOURCE /)" 2> /dev/null)"; then
	note "the system disk isn't encrypted, so the login screen keeps asking"
elif ! LOGIN_SESSION="$(login_session "$(sed -n 's/^Session=//p' "$SDDM_MAIN" 2> /dev/null | head -n 1)")"; then
	flag "no desktop session found, the login screen keeps asking"
elif [[ -f "$SDDM_MAIN" ]] && ! grep -q '^# rebuild, 60-uprefs' "$SDDM_MAIN"; then
	flag "$SDDM_MAIN holds settings from elsewhere, left alone, the login screen keeps asking"
else
	ONE_PIN=yes

		# Ai - the one you chose with "desktop default" stays, if it is still there
	$SUDO tee "$SDDM_MAIN" > /dev/null << SEOF
# rebuild, 60-uprefs: after the PIN opened the disk, log in by itself
# read after /etc/sddm.conf.d, so it wins over an empty auto-login there

[Autologin]
User=$LOGIN_USER
Session=$LOGIN_SESSION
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


## Shutdown

	# Ai - at shutdown your login closes only once every app in it has quit:
	#      uwsm's small waiter in the login session asks the desktop to close,
	#      then waits for Hyprland, which ends after your apps
	#      an app that ignores the request held it, seen in the VM 12 December:
	#      1Password 90 s, the limit for apps you open, and Mullvad's app 5 s,
	#      the limit systemd gives autostarted apps (TimeoutStopSec=5s in the
	#      units its xdg-autostart generator writes)
	#      SDDM is stopped at the same moment and gives its helper, which
	#      holds your login, 5 s to finish, then kills it (Auth.cpp,
	#      Auth::stop); so every app, opened or autostarted, now gets 3 s,
	#      then it is closed hard, and the login is closed within those 5 s
	#      (3.4 s with two hung stand-in apps in the VM)
	#      not by stopping SDDM after the login: SDDM then sees you log out
	#      and starts the login screen, which the shutdown cuts half way
	#      and no hang-up signal: logind's login sessions send it right after
	#      the stop signal (SendSIGHUP, systemd.kill(5)); SDDM's helper ends
	#      your login properly on the stop signal, but the hang-up, which it
	#      does not handle, killed it first, at every shutdown, VM and PC,
	#      logged as "crashed (exit code 1)" (sddm 0.21.0, HelperApp.cpp and
	#      SignalHandler.cpp handle SIGTERM only); a shell in a terminal or
	#      SSH login gets the stop signal, then the hard stop at the limit
	#      the login session keeps the 5 s limit from before, for what is
	#      left in it once SDDM's helper is gone
	#      prefix drop-ins reach every session-*.scope, and every app-*.scope
	#      and app-*.service, the units apps run in, opened or autostarted
	#      (systemd.unit(5)), the user ones for every user's own manager
STOP_DROPIN=/etc/systemd/system/session-.scope.d/50-rebuild-stop.conf
APP_DROPIN=/etc/systemd/user/app-.scope.d/50-rebuild-stop.conf
APP_SVC_DROPIN=/etc/systemd/user/app-.service.d/50-rebuild-stop.conf
STOP_WANT="# rebuild, 60-uprefs: a login gets 5 s to close at shutdown, not 90 s, and
# no hang-up signal, which SDDM's helper does not handle
[Scope]
TimeoutStopSec=5s
SendSIGHUP=no"
APP_WANT="# rebuild, 60-uprefs: an app gets 3 s to quit at logout or shutdown, then
# it is closed hard, so your login closes within SDDM's 5 s
[Scope]
TimeoutStopSec=3s"
APP_SVC_WANT="# rebuild, 60-uprefs: an app gets 3 s to quit at logout or shutdown, then
# it is closed hard, so your login closes within SDDM's 5 s
[Service]
TimeoutStopSec=3s"

put_dropin() {   # file, content: written when it differs, true if written
	[[ "$($SUDO cat "$1" 2> /dev/null)" == "$2" ]] && return 1
	$SUDO mkdir -p "${1%/*}"
	printf '%s\n' "$2" | $SUDO tee "$1" > /dev/null
}

STOP_NEW=no
put_dropin "$STOP_DROPIN" "$STOP_WANT" && STOP_NEW=yes
put_dropin "$APP_DROPIN" "$APP_WANT" && STOP_NEW=yes
put_dropin "$APP_SVC_DROPIN" "$APP_SVC_WANT" && STOP_NEW=yes
if [[ "$STOP_NEW" == yes ]]; then
	soft "reload systemd for the shutdown order" $SUDO systemctl daemon-reload
	soft "reload your apps' manager" systemctl --user daemon-reload
	note "at shutdown apps get 3 s, then your login closes properly"
else
	note "shutdown order already in place"
fi


#    Defaults


section "Defaults"


## Browser

	# Ai - the Flatpak's launcher sits with Flatpak's own, not in /usr/share
BROWSER_DESKTOP=net.mullvad.MullvadBrowser.desktop

if [[ -f "/var/lib/flatpak/exports/share/applications/$BROWSER_DESKTOP" ]]; then
		# Ai - a login learns where Flatpak keeps its launchers, but on a first
		#      install Flatpak came after the login, so it is told here
	soft "set default browser" env XDG_DATA_DIRS="/var/lib/flatpak/exports/share:/usr/local/share:/usr/share" \
		xdg-settings set default-web-browser "$BROWSER_DESKTOP"
else
	flag "no Mullvad Browser launcher found, default browser unchanged"
fi


## Home folders

	# Ai - xdg-user-dirs makes Desktop, Documents, Music, Pictures, Public,
	#      Templates and Videos in your home at login, and you never use
	#      them (your call, 12 December); Downloads stays
	#      a folder is turned off by pointing it at your home folder, and one
	#      pointed there is not made again ("To disable a directory, point it
	#      to the homedir", freedesktop wiki, xdg-user-dirs; its 0.7 changelog:
	#      "Don't recreate dirs set to $HOME"), so each is pointed home with
	#      xdg-user-dirs-update --set, then removed while empty; one with
	#      files in it is left as it is
pac xdg-user-dirs
HOME_OFF=(DESKTOP:Desktop DOCUMENTS:Documents MUSIC:Music PICTURES:Pictures
	PUBLICSHARE:Public TEMPLATES:Templates VIDEOS:Videos)
home_off_ok() {   # true when every folder is off: pointed home, and gone
	local e v
	for e in "${HOME_OFF[@]}"; do
		v="$(xdg-user-dir "${e%%:*}")"
		[[ "${v%/}" == "$HOME" ]] || return 1
		[[ ! -e "$HOME/${e#*:}" ]] || return 1
	done
}
HOME_KEPT=()
for hf in "${HOME_OFF[@]}"; do
	hd="$HOME/${hf#*:}"
	if [[ -d "$hd" && -n "$(ls -A "$hd" 2> /dev/null)" ]]; then
		HOME_KEPT+=("${hf#*:}")
		continue
	fi
	if ! xdg-user-dirs-update --set "${hf%%:*}" "$HOME"; then
		HOME_KEPT+=("${hf#*:}")
		continue
	fi
	if [[ -d "$hd" ]] && ! rmdir "$hd" 2> /dev/null; then
		HOME_KEPT+=("${hf#*:}")
	fi
done
if ((${#HOME_KEPT[@]})); then
	flag "left as they are, they have files in them or could not be changed: ${HOME_KEPT[*]}"
fi
note "Desktop, Documents, Music, Pictures, Public, Templates and Videos are off"

	# Ai - HyDE's screenshot and screen recording read the Pictures and Videos
	#      folders from the session, not from the file above, and fall back to
	#      ~/Pictures and ~/Videos, which would make them again
	#      (~/.local/lib/hyde/screenshot.sh and screenrecord.sh, seen in the
	#      VM 12 December); uwsm loads every file in ~/.config/uwsm/env.d at
	#      login (its README), so this one hands the session the folders the
	#      file names: with both off, screenshots go to ~/Screenshots and
	#      recordings to ~/Recordings, each made when first used
	#      Dolphin's Create New skips a templates folder that is your home
	#      folder (KIO, knewfilemenu.cpp), so Templates off is safe there
	#      Dream keeps its pictures and recordings in those two by itself
HOME_ENV="$HOME/.config/uwsm/env.d/50-rebuild-folders.sh"
if with_hyde; then
	mkdir -p "${HOME_ENV%/*}"
	cat > "$HOME_ENV" << 'ENVEOF'
# rebuild, 60-uprefs: HyDE's screenshots and recordings go to the folders
# user-dirs.dirs names, not to ~/Pictures and ~/Videos
if [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs" ]; then
	. "${XDG_CONFIG_HOME:-$HOME/.config}/user-dirs.dirs"
	XDG_PICTURES_DIR=${XDG_PICTURES_DIR%/}
	XDG_VIDEOS_DIR=${XDG_VIDEOS_DIR%/}
	export XDG_PICTURES_DIR XDG_VIDEOS_DIR
fi
ENVEOF
	note "screenshots go to ~/Screenshots and recordings to ~/Recordings from your next login"
fi


## Notifications

	# Ai - a notification about an error stays until you click it away;
	#      HyDE's dunst shows the rest for 5 s, and an error gone that fast
	#      cannot be read (your call 15 December)
	#      an error here is one whose title or text says error, fail, deny or
	#      denied, like OpenSnitch's "deny action applied"; urgent ones
	#      already stay (HyDE's urgency_critical, timeout 0)
	#      dunst reads drop-ins from dunstrc.d after the dunstrc HyDE makes,
	#      and they win (dunst(1), FILES); override_dbus_timeout also beats
	#      a time the program asked for itself, OpenSnitch asks for 30 s
	#      (dunst(5), rules); HyDE's dunstrc turns on regular expressions,
	#      enable_posix_regex (seen in the VM 15 December)
	#      wider, with parts on lines of their own (your call 15 December):
	#      HyDE's 300 px left a column of about 150 px beside a 128 px icon;
	#      the title is bold on its own line, the text below it, and the age
	#      dunst adds once a notification is a minute old, "(2m 18s old)",
	#      lands on a line of its own: dunst puts it right after the text and
	#      trims a new line at the end, so an empty tag follows the new line
	#      to keep it; until the age shows, that last line is empty
	#      (measured in the VM 15 December: a 7-line test grew one line with
	#      the tag and not without it, and did not grow again once aged)
	#      Dream shows notifications itself, with no dunst
DUNST_DROP="$HOME/.config/dunst/dunstrc.d/50-rebuild-notifications.conf"
if with_hyde; then
	mkdir -p "${DUNST_DROP%/*}"
	rm -f "${DUNST_DROP%/*}/50-rebuild-errors.conf"
	cat > "$DUNST_DROP" << 'DUNSTEOF'
# rebuild, 60-uprefs: wider notifications, each part on its own line, and
# a notification about an error stays until you click it

[global]
    width = 500
    format = "<b>%s</b>\n%b\n<span></span>"

[rebuild-error-title]
    summary = "[Ee]rror|[Ff]ail|[Dd]en(y|ied)"
    timeout = 0
    override_dbus_timeout = 0

[rebuild-error-text]
    body = "[Ee]rror|[Ff]ail|[Dd]en(y|ied)"
    timeout = 0
    override_dbus_timeout = 0
DUNSTEOF
	if pgrep -u "$(id -u)" -x dunst > /dev/null; then
		soft "dunst reads it" dunstctl reload
	fi
	note "notifications are wider, and about an error they stay until you click them"

fi


#    Configs


section "Configs"

	# Ai - this used to point at config, the directory is configs
	#      the block silently did nothing every single run
CFG="$REPO/configs"

	# Ai - a settings file is given once; after that it is yours, and a rerun
	#      only replaces it while it is still exactly what was given
	#      the first time, what was there is kept as FILE.before-rebuild
GIVEN="$HOME/.rebuild/given"
give() {   # the file to give, where it goes
	local new=$1 dest=$2 last
	last="$GIVEN/${dest##*/}"
	mkdir -p "$GIVEN" "${dest%/*}"
	if [[ -e "$dest" && -e "$last" ]] && ! cmp -s "$last" "$dest"; then
		note "your own ${dest##*/} is kept"
		return 0
	fi
	if [[ -e "$dest" && ! -e "$last" ]] && ! cmp -s "$new" "$dest"; then
		cp "$dest" "$dest.before-rebuild"
	fi
	cp "$new" "$dest"
	cp "$new" "$last"
}

if [[ -d "$CFG" ]]; then

	[[ -f "$CFG/dolphinrc" ]] && give "$CFG/dolphinrc" "$HOME/.config/dolphinrc"

	if [[ -f "$CFG/user-places.xbel" ]]; then
		PLACES="$(mktemp)"
		sed "s|/home/[^/\"]*|/home/$(id -un)|g" "$CFG/user-places.xbel" > "$PLACES"
		give "$PLACES" "$HOME/.local/share/user-places.xbel"
		rm -f "$PLACES"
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

check "signal-desktop"     command -v signal-desktop
check "dolphin"            command -v dolphin
if laptop; then
	warn  "no games here"    sh -c '! command -v steam && ! command -v gamescope'
	warn  "no virtual machines" sh -c '! command -v virsh'
else
	check "multilib enabled" grep -q '^\[multilib\]' /etc/pacman.conf
	check "steam"            command -v steam
	warn  "prism launcher"   flatpak info org.prismlauncher.PrismLauncher
fi
check "flatpak"            command -v flatpak
if laptop; then
	warn  "no obsidian here"   sh -c '! pacman -Qq obsidian > /dev/null 2>&1'
	warn  "no krita here"      sh -c '! flatpak info org.kde.krita > /dev/null 2>&1'
else
	check "obsidian"           command -v obsidian
	check "back up now"        test -f /usr/share/applications/rebuild-backup.desktop
fi
check "bluetooth settled"  test -e "$BT_TOLD"
laptop && check "lid locks" grep -q '^HandleLidSwitch=lock' /etc/systemd/logind.conf.d/50-rebuild-lid.conf
if ! laptop; then
	warn  "ddcutil"            command -v ddcutil
	warn  "wluma"              command -v wluma
	warn  "wluma config"       test -f "$HOME/.config/wluma/config.toml"
	warn  "wluma at login"     systemctl --user is-enabled --quiet wluma.service
fi
if [[ "$ONE_PIN" == yes ]]; then
	check "logs in by itself"  grep -qx "User=$LOGIN_USER" "$SDDM_MAIN"
	check "pin opens keyring"  awk '/^-auth.*pam_systemd_loadkey\.so keyname=luks2-pin/ { l = NR } /^-auth.*pam_gnome_keyring\.so/ && !g { g = NR } END { exit !(l && g && l < g) }' /etc/pam.d/sddm-autologin
	check "sddm sees the pin"  grep -qx 'KeyringMode=inherit' /etc/systemd/system/sddm.service.d/rebuild-keyring.conf
fi
check "keyring present"    command -v gnome-keyring-daemon
check "quick shutdown"     grep -qx 'TimeoutStopSec=5s' /etc/systemd/system/session-.scope.d/50-rebuild-stop.conf
check "login ends properly" grep -qx 'SendSIGHUP=no' /etc/systemd/system/session-.scope.d/50-rebuild-stop.conf
check "apps quit in 3 s"    grep -qx 'TimeoutStopSec=3s' /etc/systemd/user/app-.scope.d/50-rebuild-stop.conf
check "autostarted too"     grep -qx 'TimeoutStopSec=3s' /etc/systemd/user/app-.service.d/50-rebuild-stop.conf
check "box for crop"       command -v slurp
check "zoom command"       test -x /usr/local/bin/screen-zoom
check "zoom settings"      test -f "$ZOOM_CONF"
warn  "round menu, kando"  flatpak info menu.kando.Kando
warn  "kando AUR gone"     sh -c '! pacman -Qq kando-bin > /dev/null 2>&1'
warn  "zoom menu in kando" grep -q '"shortcutID": "screen-zoom"' "$KANDO_DIR/menus.json"
warn  "kando stays offline" grep -q '"enableVersionCheck": false' "$KANDO_DIR/config.json"
warn  "kando tray icon off" grep -q '"trayIconFlavor": "none"' "$KANDO_DIR/config.json"
check "screen layout"      grep -Eq '^[[:space:]]*hl\.monitor\(' "$MON"
check "monitors once"      sh -c "test \"\$(grep -c 'rebuild monitors start' '$MON')\" -le 1"
check "dolphin config"     test -f "$HOME/.config/dolphinrc"

warn  "1password"          flatpak info com.onepassword.OnePassword
warn  "1password Arch gone" sh -c '! pacman -Qq 1password > /dev/null 2>&1'
warn  "mullvad browser"    flatpak info net.mullvad.MullvadBrowser
warn  "mullvad AUR gone"   sh -c '! pacman -Qq mullvad-browser-bin > /dev/null 2>&1'
	# Ai - only when you asked for it, a skipped install is not a problem
if [[ "${WANT_LIBREWOLF:-yes}" == yes ]]; then
	warn  "librewolf"        command -v librewolf
fi
warn  "claude desktop"     command -v claude-desktop
warn  "freetube"           flatpak info io.freetubeapp.FreeTube
laptop || warn  "krita"    flatpak info org.kde.krita
warn  "flatseal"           flatpak info com.github.tchx84.Flatseal
warn  "warehouse"          flatpak info io.github.flattool.Warehouse
warn  "places installed"   test -f "$HOME/.local/share/user-places.xbel"
warn  "home folders off"   home_off_ok
laptop || warn  "greeter rotate"     test -x /etc/sddm/Xsetup-rebuild

	# Ai - what this stage writes for HyDE's Hyprland alone
if with_hyde; then
	laptop || check "steam's key once" sh -c "test \"\$(grep -c 'rebuild steam start' '$LUA')\" = 1"
	check "idle times"         grep -q '^# rebuild managed' "$IDLE"
	check "no sleep when idle" sh -c "! grep -q 'systemctl suspend' '$IDLE'"
	check "binds block"        grep -q 'rebuild binds start' "$LUA"
	check "block closed"       grep -q 'rebuild binds end' "$LUA"
	check "block written once" sh -c "test \"\$(grep -c 'rebuild binds start' '$LUA')\" = 1"
	check "opacity block"      grep -q 'rebuild opacity end' "$LUA"
	check "opacity once"       sh -c "test \"\$(grep -c 'rebuild opacity start' '$LUA')\" = 1"
	check "files block"        grep -q 'rebuild files end' "$LUA"
	check "files once"         sh -c "test \"\$(grep -c 'rebuild files start' '$LUA')\" = 1"
		# Ai - the file being right proves nothing, this asks hyprland itself
	check "zoom block"         grep -q 'rebuild zoom end' "$LUA"
	check "zoom once"          sh -c "test \"\$(grep -c 'rebuild zoom start' '$LUA')\" = 1"
	if od_wanted; then
		check "odysseus key"       grep -q 'gtk-launch rebuild-odysseus' "$LUA"
	fi
	if cu_wanted; then
		check "comfyui key"        grep -q 'gtk-launch rebuild-comfyui' "$LUA"
	fi
	if od_wanted || cu_wanted; then
		check "ai block"           grep -q 'rebuild ai end' "$LUA"
		check "ai block once"      sh -c "test \"\$(grep -c 'rebuild ai start' '$LUA')\" = 1"
	fi
	check "kando only on use"  grep -q 'exec_cmd("screen-zoom menu")' "$LUA"
	if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
		warn "window you use solid" sh -c "hyprctl getoption decoration:active_opacity | grep -q 'float: 1.0'"
		warn "zoom view stays put" sh -c "hyprctl getoption cursor:zoom_rigid | grep -q 'true'"
	fi
	check "keyboard in lua"    grep -q 'kb_variant' "$LUA"
	check "layout window"      command -v nwg-displays
	warn  "shots follow"       grep -q XDG_PICTURES_DIR "$HOME/.config/uwsm/env.d/50-rebuild-folders.sh"
	warn  "errors stay"        grep -q override_dbus_timeout "$HOME/.config/dunst/dunstrc.d/50-rebuild-notifications.conf"
fi
	# Ai - a bare Hyprland would be a screen with nothing on it
if [[ "$ONE_PIN" == yes ]] && ! with_hyde; then
	check "your desktop opens by itself" sh -c "! grep -q '^Session=hyprland' '$SDDM_MAIN'"
fi

verify_done

stage_done



#    End


section "End"

printf '  Preferences applied.\n'
printf '  SUPER + slash lists every keybind.\n\n'
printf '  SUPER + SHIFT + Z opens the screen zoom menu; settings in ~/.config/screen-zoom.conf.\n\n'
