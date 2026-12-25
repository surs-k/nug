# shellcheck shell=sh
# What only the Dream desktop gets, and no other one on this computer.
# uwsm reads this file last, so it wins over what other files set before it.

# left over from a session that was used from away and ended there; with it the
# screens would stay dark although somebody just logged in (hypr/parts/away.lua)
rm -f "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/rebuild-away"

export DREAM_DIR="$HOME/.local/share/dream"
export HYPRLAND_CONFIG="$DREAM_DIR/hypr/hyprland.lua"

# uwsm looks after the session, so Hyprland must not tell systemd a second time
export HYPRLAND_NO_SD_NOTIFY=1 HYPRLAND_NO_SD_VARS=1
# programs made with Electron draw on Wayland themselves, sharp at any scale
export ELECTRON_OZONE_PLATFORM_HINT=auto

case ":$PATH:" in *":$HOME/.local/bin:"*) ;; *) export PATH="$HOME/.local/bin:$PATH" ;; esac

# Programs take their colours, letters and icons from here. Dream writes into a
# list of its own that lies over yours, so it changes nothing of yours.
# A name without a file behind it would stop programs, hence the test.
[ -f /etc/dconf/profile/dream ] && export DCONF_PROFILE=dream

# Qt programs, such as Files, follow the same colours as the others. KDE's read
# them from "kdeglobals" in the first of these folders.
export QT_QPA_PLATFORMTHEME=gtk3
unset QT_STYLE_OVERRIDE
export XDG_CONFIG_DIRS="${XDG_STATE_HOME:-$HOME/.local/state}/dream/xdg:${XDG_CONFIG_DIRS:-/etc/xdg}"

# the mouse pointer, the same in the desktop and in every program
[ -f /usr/share/icons/Bibata-Modern-Ice/index.theme ] && export XCURSOR_THEME=Bibata-Modern-Ice XCURSOR_SIZE=24

# the terminal: your own kitty settings first, then the colours of the look
export KITTY_CONFIG_DIRECTORY="${XDG_STATE_HOME:-$HOME/.local/state}/dream/kitty"
