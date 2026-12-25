#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 10-base



#    Firelink


section "Firelink"

	# Ai - one folder of shortcuts to everything that lives off the root disk
	#      the laptop has none of those places

if ! laptop; then
	mkdir -p "$HOME/firelink"

	ln -sfn /var/lib/libvirt/images "$HOME/firelink/vms"
	ln -sfn /var/lib/docker         "$HOME/firelink/docker"
	ln -sfn /home/ai                "$HOME/firelink/ai"
	ln -sfn /games                  "$HOME/firelink/games"
fi

for d in /games /home/ai; do
	[[ -d "$d" ]] && $SUDO chown "$USERNAME:$USERNAME" "$d"
done



#    Graphics


section "Graphics"

	# Ai - lspci lives in pciutils, which was not installed until 60-uprefs
	#      so this ran with no lspci at all, matched nothing, and quietly chose
	#      mesa on a machine with an NVIDIA card in it
pac pciutils

	# Ai - sysfs is the fallback, 0x10de is NVIDIA's PCI vendor id
	#      it needs no packages and cannot go missing
VENDORS="$(capture cat /sys/bus/pci/devices/*/vendor)"

	# Ai - capture then match
	#      lspci | grep -q can take SIGPIPE and return 141, and under pipefail
	#      that reads as failure, so the branch gets skipped exactly when it
	#      should have run
PCI="$(capture lspci)"

	# Ai - the laptop plays and hosts nothing, so it keeps to the open
	#      Intel and AMD driver even beside an NVIDIA chip: NVIDIA's driver
	#      on a laptop's two graphics chips is the usual black screen
if laptop; then
	contains "$VENDORS" "0x10de" && note "NVIDIA chip found; the laptop leaves it to the open driver"
fi

if ! laptop && { contains "$PCI" "NVIDIA" || contains "$PCI" "nVidia" || contains "$VENDORS" "0x10de"; }; then

	note "NVIDIA detected"

	pac nvidia-open-dkms nvidia-utils linux-headers linux-lts-headers

	$SUDO sed -i 's/^MODULES=.*/MODULES=(i915 nvidia nvidia_modeset nvidia_uvm nvidia_drm)/' \
		/etc/mkinitcpio.conf

		# Ai - wayland compositors need this, and so does sunshine later
	if ! grep -q 'nvidia_drm.modeset=1' /etc/kernel/cmdline 2>/dev/null; then
		$SUDO sed -i 's/$/ nvidia_drm.modeset=1/' /etc/kernel/cmdline
		note "added nvidia_drm.modeset=1 to the kernel cmdline"
	fi

	run "rebuild initramfs" $SUDO mkinitcpio -P

		# Ai - save_cfg only writes the file, the Verify block below reads the
		#      variable, so on a first run it never saw yes and skipped the checks
	HAS_NVIDIA=yes
	save_cfg HAS_NVIDIA yes

else
		# Ai - mesa is the open driver stack for Intel and AMD
		#      seeing this on a machine with an NVIDIA card means detection
		#      failed, not that the card is unsupported
	note "no NVIDIA card found, using mesa"
	note "if this machine has an NVIDIA card, stop and say so"
	pac mesa vulkan-icd-loader
	HAS_NVIDIA=no
	save_cfg HAS_NVIDIA no
fi


## Menu

	# Ai - the cmdline only reaches the boot menu when the menu is rewritten
	#      before v7.0 that waited for 50-bkp-net, so the reboot right after
	#      this stage started the NVIDIA driver without modeset
run "update boot menu" $SUDO /usr/local/bin/limine-header-fix



#    Desktop


section "Desktop"


## Deps

pac archlinux-keyring

	# Ai - the sound stack goes in before anything asks for it
	#      asked for all at once, pacman offers jack2 as the default answer
	#      to "who provides jack", then finds it conflicts with pipewire-jack
	#      and stops unless someone types y, with these already in there is
	#      nothing left to ask
	#      and if jack2 already came in as something else's dependency, it is
	#      swapped out first, pipewire-jack takes its place for whatever needed it
if installed jack2; then
	run "swap jack2 for pipewire-jack" $SUDO pacman -Rdd --noconfirm jack2
fi

pac pipewire pipewire-alsa pipewire-audio pipewire-pulse pipewire-jack wireplumber


## Shell

	# Ai - as root, so chsh doesn't stop the run to ask for your password
pac zsh

if [[ "$(getent passwd "$USERNAME" | cut -d: -f7)" != /usr/bin/zsh ]]; then
	run "login shell to zsh" $SUDO chsh -s /usr/bin/zsh "$USERNAME"
fi


## Letters

	# Ai - first: the login screen, Steam and others only ask for "a font",
	#      and pacman then takes the first by name, gnu-free-fonts
	#      noto-fonts reads nearly every script, the cjk one Chinese,
	#      Japanese and Korean, which are empty boxes without it
	#      Dream's own letters and signs come with 25-shell
pac noto-fonts noto-fonts-cjk


## Parts

	# Ai - what the machine and Dream stand on; Dream's own programs come
	#      with 25-shell
	#      hyprland, uwsm      places the windows; starts the session
	#      sddm                the login screen
	#      bluez, bluez-utils  Bluetooth, and its command for a device that
	#                          wants a code
	#      nm-connection-editor
	#                          the window for network settings Dream's own
	#                          page doesn't have, without its tray icon
	#      udisks2, upower     USB drives, and the battery
	#      imagemagick         the colours of a wallpaper
	#      ark, ffmpegthumbs, kde-cli-tools
	#                          for Files: archives, pictures of films, and
	#                          which program opens what
	#      fastfetch           the picture of the system in new terminals,
	#                          when you switch that on
pac hyprland uwsm sddm networkmanager nm-connection-editor bluez bluez-utils \
	udisks2 upower imagemagick ark ffmpegthumbs kde-cli-tools fastfetch \
	zsh-completions zsh-autosuggestions zsh-syntax-highlighting


## Services

	# Ai - the login screen from the next start on, never now: it would
	#      take the screen away under this run
run  "login screen at start" $SUDO systemctl enable sddm.service
run  "network at start"      $SUDO systemctl enable NetworkManager.service


## HyDE's leftovers

	# Ai - a kept home that wore HyDE still tells zsh and uwsm to look for
	#      it, and every new terminal opens with its error lines (24 December)
	#      only HyDE's own files go, and they are put aside, not deleted
hyde_leftovers_aside


## Terminal

	# Ai - yours is never replaced, a kept home has one
if [[ -e "$HOME/.zshrc" || -L "$HOME/.zshrc" ]]; then
	note "your ~/.zshrc stays as it is"
else
	install -m 644 "$REPO/configs/zshrc" "$HOME/.zshrc"
	note "shell settings written to ~/.zshrc, yours from now on"
fi


## Session

	# Ai - what every program of a session gets; uwsm reads every file in
	#      env.d at login
	#      the two HYPRLAND ones: uwsm tells systemd about the session,
	#      so Hyprland must not do it a second time, too early
	#      ELECTRON: Signal, Obsidian and the like draw through Wayland,
	#      so their letters are sharp
	#      the NVIDIA ones are from Hyprland's own NVIDIA page; with an
	#      Intel chip beside the card, films keep the Intel decoder
SESSION_ENV="$HOME/.config/uwsm/env.d/20-rebuild-session.sh"
mkdir -p "${SESSION_ENV%/*}"
cat > "$SESSION_ENV" << 'ENVEOF'
# rebuild, 20-desktop: what every program of a desktop session gets
export HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_SD_VARS=1
export ELECTRON_OZONE_PLATFORM_HINT=auto
ENVEOF
if [[ "${HAS_NVIDIA:-no}" == yes ]]; then
	printf 'export __GLX_VENDOR_LIBRARY_NAME=nvidia\n' >> "$SESSION_ENV"
	if ! contains "$(grep -E 'VGA|3D|Display' <<< "$PCI" || true)" "Intel"; then
		printf 'export LIBVA_DRIVER_NAME=nvidia\n' >> "$SESSION_ENV"
	fi
fi


## Open with

	# Ai - Files finds the programs for "Open with" through a menu file
	#      only full desktops bring; without one the list is short
	#      this one says: every program there is
APP_MENU=/etc/xdg/menus/applications.menu
if [[ ! -f "$APP_MENU" ]]; then
	$SUDO install -d -m 755 "${APP_MENU%/*}"
	$SUDO tee "$APP_MENU" > /dev/null << 'MENUEOF'
<!DOCTYPE Menu PUBLIC "-//freedesktop//DTD Menu 1.0//EN" "http://www.freedesktop.org/standards/menu-spec/1.0/menu.dtd">
<!-- rebuild, 20-desktop: every program, for "Open with" in Files -->
<Menu>
	<Name>Applications</Name>
	<DefaultAppDirs/>
	<DefaultDirectoryDirs/>
	<Include><All/></Include>
</Menu>
MENUEOF
fi



#    Keyboard


section "Keyboard"

	# Ai - Dream and the login screen take the layout this computer was set up
	#      with, the one localectl writes below

XKB_CONF=/etc/X11/xorg.conf.d/00-keyboard.conf


## Console

printf 'KEYMAP=%s\n' "$KEYMAP" | $SUDO tee /etc/vconsole.conf > /dev/null

soft "apply console keymap" $SUDO loadkeys "$KEYMAP"

soft "set x11 keymap" $SUDO localectl --no-convert set-x11-keymap us pc105 "$KEYMAP"

	# Ai - the passphrase prompt at boot comes from the initramfs
run "rebuild initramfs" $SUDO mkinitcpio -P


## Command

	# Ai - one short word to put the layout back
	#      when this breaks you cannot type, and every fix so far has been a
	#      paragraph of qwerty guesswork
	#      it sets the running session first, with no password to type on the
	#      wrong keys, then takes back a layout chosen in Dream's Settings, and
	#      asks for the password only if the computer's own layout is wrong too
$SUDO tee /usr/local/bin/kbfix > /dev/null << KBEOF
#!/usr/bin/env bash
set -euo pipefail

live() { hyprctl eval 'hl.config({ input = { kb_layout = "us", kb_variant = "$KEYMAP" } })' > /dev/null 2>&1 || true; }
live

MINE="\$HOME/.config/dream/settings.json"
if [[ -f "\$MINE" ]] && jq -e '.input.layout // "auto" | . != "auto"' "\$MINE" > /dev/null 2>&1; then
	jq 'del(.input.layout, .input.variant)' "\$MINE" > "\$MINE.kbfix" && cat "\$MINE.kbfix" > "\$MINE"
	rm -f "\$MINE.kbfix"
fi

if ! grep -qs '"XkbVariant" "$KEYMAP"' $XKB_CONF; then
	sudo localectl --no-convert set-x11-keymap us pc105 "$KEYMAP"
	hyprctl reload > /dev/null 2>&1 || true
fi
live

printf 'keyboard set to $KEYMAP\n'
printf 'if it did not take, log out and back in\n'
KBEOF

$SUDO chmod 755 /usr/local/bin/kbfix

note "if the layout ever breaks again, type: kbfix"


## Live

if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
	soft "reload hyprland" hyprctl reload
fi



#    Verify


section "Verify"

check "session starter"   command -v uwsm
check "session settings"  test -s "$SESSION_ENV"
check "login screen on"   systemctl is-enabled sddm
check "network on"        systemctl is-enabled NetworkManager
check "login and desktop keymap" grep -q "\"XkbVariant\" \"$KEYMAP\"" "$XKB_CONF"
check "shell is zsh"      sh -c "getent passwd '$USERNAME' | grep -q ':/usr/bin/zsh\$'"
check "shell settings"    test -s "$HOME/.zshrc"
warn  "open with has programs" test -f "$APP_MENU"
check "hyprland present"  command -v Hyprland
laptop || check "firelink" test -d "$HOME/firelink"
check "console keymap"    grep -q "$KEYMAP" /etc/vconsole.conf
check "kbfix command"     test -x /usr/local/bin/kbfix

	# Ai - the file being right proves nothing, this asks hyprland itself
if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
	warn "layout live" sh -c "hyprctl getoption input:kb_variant | grep -q $KEYMAP"
fi

if [[ "${HAS_NVIDIA:-no}" == yes ]]; then
	check "nvidia driver"  pacman -Qq nvidia-open-dkms
	check "modeset in cmdline" grep -q 'nvidia_drm.modeset=1' /etc/kernel/cmdline
	check "modeset in menu"    grep -q 'nvidia_drm.modeset=1' /boot/limine.conf
fi

	# Ai - this stage ends in the one reboot of the run, so the menu is proven
	#      right before it rather than after
check "menu starts alone" menu_starts

warn  "sddm enabled"      systemctl is-enabled sddm

verify_done

stage_done



#    End


section "End"

printf '  The login screen and what the desktop stands on are in.\n\n'
