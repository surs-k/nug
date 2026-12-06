#!/usr/bin/env bash
# =============================================================
# snapshot.sh - read-only system snapshot -> STATE.md
# Run on the Arch machine. Changes nothing on the system.
# Names and versions only. No secrets, IDs, or network data.
# =============================================================
set -u
REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$REPO/STATE.md"

sec() { printf '\n## %s\n\n' "$1" >> "$OUT"; }
blk() { { printf '```\n'; cat; printf '```\n'; } >> "$OUT"; }

printf '# STATE\n\nGenerated: %s\n' "$(date +%F)" > "$OUT"

sec "Kernel and boot"
{ uname -r; pacman -Q | grep -E '^linux' ; } | blk

sec "CPU and GPU"
{ lscpu | grep -E 'Model name|^CPU\(s\)'
  lspci -k | grep -A3 -E 'VGA|3D|Display'; } | blk

sec "Graphics stack"
pacman -Q | grep -Ei -E '^(mesa|nvidia|vulkan|lib32-(mesa|nvidia|vulkan)|xf86-video|wayland|xorg-server|egl)' | blk

sec "Desktop and session"
{ echo "session: ${XDG_SESSION_TYPE:-unknown}"
  echo "desktop: ${XDG_CURRENT_DESKTOP:-unknown}"
  pacman -Q | grep -Ei -E '^(hyprland|sway|plasma|gnome|waybar|rofi|wofi|sddm|gdm|greetd|pipewire|wireplumber)'; } | blk

sec "Gaming"
pacman -Q | grep -Ei -E '^(steam|lutris|wine|proton|gamemode|mangohud|gamescope|vkd3d|dxvk|heroic)' | blk

sec "Explicit packages (official repos)"
pacman -Qqen | blk

sec "Explicit packages (AUR and foreign)"
pacman -Qqem | blk

sec "Enabled system services"
systemctl list-unit-files --state=enabled --type=service --no-legend | awk '{print $1}' | blk

sec "Enabled user services"
systemctl --user list-unit-files --state=enabled --type=service --no-legend 2>/dev/null | awk '{print $1}' | blk

sec "Config folders in ~/.config (names only)"
# shellcheck disable=SC2012  # folder names, listed for reading
ls -1 "$HOME/.config" | blk

sec "Kernel parameters (no UUIDs)"
sed -E 's/[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}/<masked>/g' /proc/cmdline | blk

sec "Drift: installed but not mentioned in repo"
comm -23 <(pacman -Qqe | sort) \
  <(grep -rhoE '[a-z0-9][a-z0-9@._+-]+' "$REPO/scripts" "$REPO/stacks" 2>/dev/null | sort -u) | blk

printf '\nDone. Read this file before sharing it.\n' >> "$OUT"
echo "Wrote $OUT"
