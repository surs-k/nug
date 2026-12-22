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

	# Ai - both of these were found missing mid install before, so they go first
pac luarocks gobject-introspection archlinux-keyring

	# Ai - the sound stack goes in before HyDE asks for it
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


## Clone

	# Ai - HyDE comes from one release, not from its newest code, so two runs
	#      install the same HyDE; the release is one line in
	#      configs/versions.conf, moved on purpose after a VM run
	#      a clone made before the pin is moved to that release in place, and
	#      a change of its own in there stops the move instead of being lost
HYDE_URL=https://github.com/HyDE-Project/HyDE
source "$REPO/configs/versions.conf"

no_pin() {
	WHY="configs/versions.conf names no HyDE release"
	return 1
}
[[ -n "${HYDE_RELEASE:-}" ]] || no_pin

hyde_at_pin() {
	[[ "$(git -C "$HOME/HyDE" describe --tags --exact-match 2>/dev/null)" == "$HYDE_RELEASE" ]]
}

if [[ ! -d "$HOME/HyDE" ]]; then
	run "clone HyDE $HYDE_RELEASE" limited download HyDE \
		git -c advice.detachedHead=false clone -q --branch "$HYDE_RELEASE" --depth 1 \
		"$HYDE_URL" "$HOME/HyDE"
elif hyde_at_pin; then
	note "HyDE $HYDE_RELEASE already cloned"
else
	run "fetch HyDE $HYDE_RELEASE" limited download HyDE \
		git -C "$HOME/HyDE" fetch -q --depth 1 origin tag "$HYDE_RELEASE"
	run "move HyDE to $HYDE_RELEASE" \
		git -C "$HOME/HyDE" -c advice.detachedHead=false checkout -q "$HYDE_RELEASE"
fi


## Shell

	# Ai - HyDE switches the login shell to zsh with chsh, which stops and asks
	#      for your password in the middle of its run
	#      done here as root first, HyDE then finds zsh already set and moves on
pac zsh

if [[ "$(getent passwd "$USERNAME" | cut -d: -f7)" != /usr/bin/zsh ]]; then
	run "login shell to zsh" $SUDO chsh -s /usr/bin/zsh "$USERNAME"
fi


## Font

	# Ai - Cantarell, HyDE's main interface font, is the one thing HyDE's
	#      installer downloads from GNOME's own site, and that site has
	#      refused this PC's downloads for hours at a time, curl included
	#      Arch's copy, the same version, comes from Arch's mirrors instead,
	#      and Cantarell is taken off HyDE's download list while its installer
	#      runs; the list goes back as HyDE wrote it right after
pac cantarell-fonts

HYDE_LIST="$HOME/HyDE/Scripts/dots/archives.toml"
if grep -qx '\[font-cantarell\]' "$HYDE_LIST" 2>/dev/null; then
	TMP_LIST="$(mktemp)"
	awk '/^\[font-cantarell\]$/ {skip = 1; next} /^\[/ {skip = 0} !skip' "$HYDE_LIST" > "$TMP_LIST"
	cat "$TMP_LIST" > "$HYDE_LIST"
	rm -f "$TMP_LIST"
	note "Cantarell taken off HyDE's download list while its installer runs"
else
	note "Cantarell is not on HyDE's download list"
fi


## Install

	# Ai - this one stays loud, it is long and silence looks like a hang
printf '\n  HyDE installer starts now. This takes a while.\n\n'

	# Ai - HyDE's installer asks pacman and itself a few yes or no questions
	#      at a keyboard you press enter, the VM test has no keyboard, so it
	#      is fed empty lines, which take every default the same way
	#      with no keyboard, 90 minutes at most: it took 12 in the VM, and one
	#      download that never answers would hold the whole install for ever;
	#      with one there is no limit, it waits for your answers, and Ctrl+C
	#      is yours
	#      run a second time, or over a kept home, it updates oh-my-zsh with
	#      that project's own script but doesn't say where oh-my-zsh is; the
	#      script then works on HyDE's folder and fails, all three tries
	#      (seen in the VM on 21 December 2026), so ZSH names the folder
hyde_install() {
	local rc=0
	cd "$HOME/HyDE/Scripts" || return 1
	if auto; then
		ZSH="$HOME/.oh-my-zsh" capped 5400 ./install.sh -n < <(yes '' 2>/dev/null || true) || rc=$?
			# Ai - a pacman stopped by the limit leaves its lock behind, and
			#      the next try would stop at it
		if (( rc == 124 )) && ! pgrep -x pacman > /dev/null; then
			$SUDO rm -f /var/lib/pacman/db.lck
		fi
	else
		ZSH="$HOME/.oh-my-zsh" ./install.sh -n || rc=$?
	fi
	cd "$OLDPWD" || return 1
	return "$rc"
}

hyde_gave_up() {
	WHY="HyDE's installer failed three times, ten minutes apart"
	return 1
}

	# Ai - HyDE's installer downloads fonts and cursors from other sites as it
	#      goes, and stops at the first one that says no
	#      a site that says no for a while, as GNOME's once did for twenty
	#      minutes, is waited out: a failed install waits ten minutes and runs
	#      again, three tries in all
	#      only the retry is announced, the list gets a line only if the third
	#      try fails too, and that one stops the stage
hypr_keep
HYDE_DONE=0
for n in 1 2 3; do
	if hyde_install; then HYDE_DONE=1; break; fi
	(( n == 3 )) && break
	info "HyDE's installer failed (try $n of 3), trying again in 10 minutes"
	sleep 600
done

	# Ai - the download list goes back as HyDE wrote it, whatever happened
soft "put HyDE's download list back" git -C "$HOME/HyDE" checkout -- Scripts/dots/archives.toml

	# Ai - and your Hyprland files, whether it finished or gave up
hypr_put_back

(( HYDE_DONE )) || hyde_gave_up

	# Ai - HyDE's own record of its release, read by  hyde-shell version  and
	#      by the report; its installer no longer writes it (v26.08.21 restores
	#      with a new tool, and only the old restore script ran the version
	#      script), so HyDE's own version script is run here, from the clone
soft "record HyDE's release" env -C "$HOME/HyDE" Scripts/version.sh --cache


## Look

	# Ai - the theme carries the windows' look: rounded corners, 10 in
	#      Catppuccin Mocha, plus borders, gaps and blur; HyDE's theme switch
	#      turns it into a file Hyprland reads, but only once it knows where
	#      Hyprland's config is, which a desktop session tells it, so at
	#      install it skipped that and the windows came out square, as seen
	#      in the VM on 8 December 2026; nothing writes it later
	#      the switch runs again here for the theme already set, told the
	#      same place the session names (uwsm's env-hyprland.d/00-hyde.sh)
HYDE_LUA="${XDG_DATA_HOME:-$HOME/.local/share}/hypr/hyde.lua"
THEME_LOOK="${XDG_STATE_HOME:-$HOME/.local/state}/hyde/lua_state/hypr_theme.lua"
soft "write the theme's window look" env PATH="$HOME/.local/bin:$PATH" HYPRLAND_CONFIG="$HYDE_LUA" \
	"$HOME/.local/lib/hyde/theme.switch.sh" -q



#    Repos


section "Repos"

if [[ "${WANT_CHAOTIC_REMOVE:-no}" == yes ]] && grep -q '\[chaotic-aur\]' /etc/pacman.conf; then
	$SUDO sed -i '/\[chaotic-aur\]/,+1d' /etc/pacman.conf
	soft "remove chaotic keyring" $SUDO pacman -Rns --noconfirm chaotic-keyring chaotic-mirrorlist
	run  "resync repos" $SUDO pacman -Syu --noconfirm
else
	note "leaving chaotic-aur alone"
fi



#    Keyboard


section "Keyboard"

	# Ai - hyprland.lua is what Hyprland actually reads on this machine
	#      it writes that file itself at first launch and then ignores
	#      hyprland.conf entirely, which is why every .conf edit did nothing
	#      the layout goes in the lua, and nothing here touches .conf again

LUA="$HOME/.config/hypr/hyprland.lua"

mkdir -p "$(dirname "$LUA")"


## Restore

	# Ai - an earlier version renamed this file aside, put it back as the base
if [[ ! -f "$LUA" && -f "$LUA.disabled" ]]; then
	mv "$LUA.disabled" "$LUA"
	note "restored hyprland.lua, an earlier version had moved it aside"
fi

touch "$LUA"


## Console

printf 'KEYMAP=%s\n' "$KEYMAP" | $SUDO tee /etc/vconsole.conf > /dev/null

soft "apply console keymap" $SUDO loadkeys "$KEYMAP"

soft "set x11 keymap" $SUDO localectl --no-convert set-x11-keymap us pc105 "$KEYMAP"

	# Ai - the passphrase prompt at boot comes from the initramfs
run "rebuild initramfs" $SUDO mkinitcpio -P


## Desktop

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

note "colemak written to hyprland.lua"


## Command

	# Ai - one short word to put the layout back
	#      when this breaks you cannot type, and every fix so far has been a
	#      paragraph of qwerty guesswork
$SUDO tee /usr/local/bin/kbfix > /dev/null << KBEOF
#!/usr/bin/env bash
set -euo pipefail

LUA="\$HOME/.config/hypr/hyprland.lua"

mkdir -p "\$(dirname "\$LUA")"
touch "\$LUA"

sed -i '/^-- rebuild keyboard start\$/,/^-- rebuild keyboard end\$/d' "\$LUA"

cat >> "\$LUA" << 'INNER'
-- rebuild keyboard start

hl.config({
  input = {
    kb_layout = "us",
    kb_variant = "$KEYMAP"
  }
})

-- rebuild keyboard end
INNER

hyprctl reload 2>/dev/null || true

printf 'keyboard set to $KEYMAP\n'
printf 'if it did not take, log out and back in\n'
KBEOF

$SUDO chmod 755 /usr/local/bin/kbfix

note "if the layout ever breaks again, type: kbfix"


## Greeter

$SUDO mkdir -p /etc/sddm.conf.d/hypr

if [[ -f /etc/sddm.conf.d/hypr/sddm-hyprland.conf ]]; then
	grep -q kb_variant /etc/sddm.conf.d/hypr/sddm-hyprland.conf \
		|| $SUDO sed -i "/kb_layout/a\\    kb_variant = $KEYMAP" \
			/etc/sddm.conf.d/hypr/sddm-hyprland.conf
	note "login screen set to $KEYMAP"
fi


## Live

if [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
	soft "reload hyprland" hyprctl reload
fi



#    Verify


section "Verify"

check "hyde config dir"   test -d "$HOME/.config/hypr"
check "HyDE is $HYDE_RELEASE" hyde_at_pin
check "HyDE recorded $HYDE_RELEASE" grep -qx "HYDE_VERSION='$HYDE_RELEASE'" \
	"${XDG_STATE_HOME:-$HOME/.local/state}/hyde/version"
check "hyprland present"  command -v Hyprland
warn  "theme's window look" test -s "$THEME_LOOK"
laptop || check "firelink" test -d "$HOME/firelink"
check "console keymap"    grep -q "$KEYMAP" /etc/vconsole.conf
check "lua keymap"        grep -q 'kb_variant' "$HOME/.config/hypr/hyprland.lua"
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

printf '  Desktop installed.\n\n'
