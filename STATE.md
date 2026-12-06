# STATE

Generated: 2026-11-29

## Kernel and boot

```
7.3.6-arch1-1
linux 7.3.6.arch1-1
linux-api-headers 7.3-1
linux-firmware 20261124-1
linux-firmware-amd 20261124-1
linux-firmware-amdgpu 20261124-1
linux-firmware-atheros 20261124-1
linux-firmware-broadcom 20261124-1
linux-firmware-cirrus 20261124-1
linux-firmware-intel 20261124-1
linux-firmware-mediatek 20261124-1
linux-firmware-nvidia 20261124-1
linux-firmware-other 20261124-1
linux-firmware-radeon 20261124-1
linux-firmware-realtek 20261124-1
linux-firmware-ti 20261124-1
linux-firmware-whence 20261124-1
linux-headers 7.3.6.arch1-1
```

## CPU and GPU

```
CPU(s):                                  8
Model name:                              Intel(R) Core(TM) i7-9700K CPU @ 3.60GHz
CPU(s) scaling MHz:                      95%
00:02.0 Display controller: Intel Corporation CoffeeLake-S GT2 [UHD Graphics 630] (rev 02)
	DeviceName: Onboard - Video
	Subsystem: ASUSTeK Computer Inc. Device 8694
	Kernel driver in use: i915
--
01:00.0 VGA compatible controller: NVIDIA Corporation GA104 [GeForce RTX 3060 Ti] (rev a1)
	Subsystem: NVIDIA Corporation Device 147a
	Kernel driver in use: nvidia
	Kernel modules: nouveau, nvidia_drm, nvidia
```

## Graphics stack

```
egl-gbm 1.1.4-1
egl-wayland 4:1.1.24-1
egl-wayland2 1.0.2-1
egl-x11 1.0.6-1
eglexternalplatform 1.2.1-1
lib32-mesa 1:26.3.1-3
lib32-nvidia-utils 620.73.04-1
lib32-vulkan-icd-loader 1.4.363.0-1
mesa 1:26.3.1-3
mesa-utils 9.0.0-7
nvidia-container-toolkit 1.20.2-1
nvidia-open-dkms 620.73.04-1
nvidia-utils 620.73.04-1
vulkan-icd-loader 1.4.363.0-1
wayland 1.26.0-1
wayland-protocols 1.50-1
xorg-server 21.1.26-1
xorg-server-common 21.1.26-1
```

## Desktop and session

```
session: wayland
desktop: Hyprland
gnome-keyring 1:51.1-1
hyprland 0.57.2-2
hyprland-guiutils 0.2.2-7
hyprland-qt-support 0.1.0-14
pipewire 1:1.6.12-1
pipewire-alsa 1:1.6.12-1
pipewire-audio 1:1.6.12-1
pipewire-jack 1:1.6.12-1
pipewire-pulse 1:1.6.12-1
plasma-activities 6.8.3-1
rofi 2.1.1-1
sddm 0.21.0-7
swaync 0.12.6-2
waybar 0.16.0-3
wireplumber 0.5.19-1
```

## Gaming

```
gamescope 3.17.0-1
mangohud 0.8.4-1
steam 1.0.0.87-3
steam-devices 1.0.0.87-3
wine 11.23-1
```

## Explicit packages (official repos)

```
ark
awww
base
base-devel
bash-completion
blueman
bluez
bluez-utils
brightnessctl
btrbk
btrfs-progs
caddy
cliphist
ddcutil
dnsmasq
docker
docker-buildx
docker-compose
dolphin
dosfstools
dotnet-sdk
dunst
edk2-ovmf
efibootmgr
electron
fastfetch
ffmpegthumbs
flatpak
flatseal
fzf
gamescope
git
github-cli
gnome-keyring
gobject-introspection
grim
gst-plugin-pipewire
hypridle
hyprland
hyprlock
hyprpicker
hyprpolkitagent
hyprsunset
imagemagick
inotify-tools
intel-ucode
jq
kde-cli-tools
kitty
kvantum
kvantum-qt5
lib32-nvidia-utils
libnotify
librewolf
libvirt
limine
linux
linux-firmware
linux-headers
luarocks
man-db
man-pages
mangohud
mkcert
mtools
mullvad-vpn
nano
network-manager-applet
networkmanager
nodejs
noto-fonts-emoji
nvidia-container-toolkit
nvidia-open-dkms
nvidia-utils
nwg-displays
nwg-look
obsidian
ollama-cuda
openssh
pacman-contrib
pamixer
parallel
pavucontrol
pipewire
pipewire-alsa
pipewire-audio
pipewire-jack
pipewire-pulse
playerctl
prismlauncher
python-pyqt6
qemu-full
qt5-graphicaleffects
qt5-imageformats
qt5-quickcontrols
qt5-quickcontrols2
qt5-wayland
qt5ct
qt6-wayland
qt6ct
reflector
rofi
satty
sddm
seahorse
slurp
snap-pac
snapper
starship
steam
sudo
swaync
swtpm
syncthing
tealdeer
tesseract
tesseract-data-eng
tpm2-tools
udiskie
ufw
unrar
uv
uwsm
vim
virt-manager
waybar
wine
wireplumber
wl-clip-persist
xdg-desktop-portal-gtk
xdg-desktop-portal-hyprland
xdg-user-dirs
xorg-xrandr
zram-generator
zsh
```

## Explicit packages (AUR and foreign)

```
claude-desktop
ddcutil-service
gale-bin
hyprquery-git
limine-snapper-sync
mullvad-browser-bin
sunshine-bin
vscodium-bin
wlogout
wluma
yay-bin
```

## Enabled system services

```
docker.service
getty@.service
libvirtd.service
limine-snapper-sync.service
mullvad-daemon.service
NetworkManager-dispatcher.service
NetworkManager-wait-online.service
NetworkManager.service
ollama.service
sddm.service
sshd.service
systemd-resolved.service
systemd-timesyncd.service
ufw.service
```

## Enabled user services

```
syncthing.service
wireplumber.service
wluma.service
xdg-user-dirs.service
```

## Config folders in ~/.config (names only)

```
1Password
anthropic
arkrc
autostart
baloofileinformationrc
baloofilerc
BraveSoftware
cfg_backups
chromium
Claude
comfy-cli
ComfyUI-LoRA-Manager
com.kesomannen.gale
dconf
dolphinrc
dream
dunst
electron-flags.conf
fastfetch
gh
git
google-chrome
google-chrome-beta
google-chrome-unstable
gtk-3.0
gtk-4.0
hyde
hypr
juxta
kdeglobals
kiorc
kitty
kservicemenurc
ktrashrc
Kvantum
librewolf
matplotlib
menus
microsoft-edge-dev
mimeapps.list
Mullvad VPN
nwg-displays
nwg-look
obsidian
obs-studio
parallel
pavucontrol.ini
pulse
pypr
qt5ct
qt6ct
quickshell
rebuild
rebuild-health.sh
rofi
Signal
StardewValley
sunshine
swaync
systemd
trashrc
user-dirs.dirs
user-dirs.locale
uwsm
vivaldi
vivaldi-snapshot
VSCodium
waybar
wlogout
wluma
xdg-terminals.list
xsettingsd
yay
zsh
```

## Kernel parameters (no UUIDs)

```
rd.luks.name=<masked>=cryptsystem root=/dev/mapper/cryptsystem rootflags=subvol=/@ rw nvidia_drm.modeset=1
```

## Drift: installed but not mentioned in repo

```
ark
awww
blueman
bluez
bluez-utils
brightnessctl
caddy
cliphist
dotnet-sdk
dunst
electron
fastfetch
ffmpegthumbs
fzf
gale-bin
github-cli
grim
gst-plugin-pipewire
hypridle
hyprlock
hyprpicker
hyprpolkitagent
hyprquery-git
hyprsunset
imagemagick
kde-cli-tools
kitty
kvantum
kvantum-qt5
man-db
man-pages
mkcert
network-manager-applet
nodejs
noto-fonts-emoji
nwg-displays
nwg-look
pacman-contrib
pamixer
pavucontrol
playerctl
prismlauncher
python-pyqt6
qt5-graphicaleffects
qt5-imageformats
qt5-quickcontrols
qt5-quickcontrols2
qt5-wayland
qt6-wayland
satty
slurp
starship
swaync
tealdeer
tesseract
tesseract-data-eng
udiskie
unrar
uv
uwsm
wl-clip-persist
wlogout
xdg-desktop-portal-gtk
xdg-desktop-portal-hyprland
xdg-user-dirs
```

Done. Read this file before sharing it.
