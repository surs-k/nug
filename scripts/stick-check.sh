#!/usr/bin/env bash
	# Ai - the stick's check: what this machine has, before anything is erased
	#      it only reads; every line says ok, info or look, and a look says
	#      what to do; no serial numbers or addresses are shown
set -uo pipefail

line() { printf '  %-5s %s\n' "$1" "$2"; }
PCI="$(lspci -k 2> /dev/null || true)"

printf '\n  What this machine has\n\n'

	# Ai - firmware: the installer and the boot menu need UEFI
if [[ -d /sys/firmware/efi ]]; then
	line ok "Started in UEFI mode"
	sb="$(od -An -t u1 -j4 -N1 /sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c 2> /dev/null | tr -d ' ')"
	sm="$(od -An -t u1 -j4 -N1 /sys/firmware/efi/efivars/SetupMode-8be4df61-93ca-11d2-aa0d-00e098032b8c 2> /dev/null | tr -d ' ')"
	if [[ "$sb" == 1 ]]; then
		line look "Secure Boot is on; this stick started anyway, so leave it"
	elif [[ "$sm" == 1 ]]; then
		line ok "Secure Boot off, in setup mode: ready for the seal later"
	else
		line info "Secure Boot off"
	fi
else
	line look "Started in old BIOS mode; pick the stick's UEFI entry in the boot menu"
fi

	# Ai - memory, and whether the stick let go after copying itself in
mem=$(( $(sed -n 's/^MemTotal: *\([0-9]*\).*/\1/p' /proc/meminfo) / 1048576 ))
line info "Memory: about $mem GiB"
if [[ -z "$(findmnt -no SOURCE /run/archiso/bootmnt 2> /dev/null)" ]]; then
	line ok "The stick copied itself into memory: you can unplug it now"
else
	line info "The stick is still in use: leave it in until the install ends"
fi

	# Ai - processor and graphics; the laptop install uses the open Intel and
	#      AMD driver whatever is found, the PC adds NVIDIA's when it has one
cpu="$(sed -n 's/^vendor_id[[:space:]]*: //p' /proc/cpuinfo | head -n1)"
case "$cpu" in
	GenuineIntel) line ok "Intel processor" ;;
	AuthenticAMD) line ok "AMD processor" ;;
	*) line info "Processor: ${cpu:-unknown}" ;;
esac
	#      by the makers' PCI numbers: 8086 Intel, 1002 AMD, 10de NVIDIA
gpus="$(lspci -nn 2> /dev/null | grep -E 'VGA|3D|Display' || true)"
grep -q '\[8086:' <<< "$gpus" && line ok "Intel graphics"
grep -q '\[1002:' <<< "$gpus" && line ok "AMD graphics"
grep -q '\[10de:' <<< "$gpus" && line info "NVIDIA graphics: the PC install uses it; the laptop install leaves it off"
grep -q -v -E '\[(8086|1002|10de):' <<< "$gpus" && line info "Other graphics, such as a VM's"
[[ -z "$gpus" ]] && line look "No graphics card found"

	# Ai - Wi-Fi: Broadcom cards need the wl driver, which this stick carries
	#      and the laptop install adds; Marvell's and Intel's firmware ship too
net_line=0
while read -r d; do
	[[ -d "$d/wireless" ]] || continue
	net_line=1
	mod="$(basename "$(readlink -f "$d/device/driver/module" 2> /dev/null)" 2> /dev/null)"
	case "$mod" in
		wl) line ok "Wi-Fi: Broadcom, wl driver; the install adds it" ;;
		"") line look "Wi-Fi card without a driver; use a cable, and send a photo of this screen" ;;
		*)  line ok "Wi-Fi works here (driver $mod)" ;;
	esac
done < <(printf '%s\n' /sys/class/net/*)
if (( ! net_line )); then
	if grep -qi 'network controller' <<< "$PCI"; then
		line look "A Wi-Fi card with no driver; use a cable, and send a photo of this screen"
	else
		line info "No Wi-Fi card"
	fi
fi
if curl -fsS --max-time 5 -o /dev/null https://archlinux.org 2> /dev/null; then
	line ok "Online"
else
	line look "Not online: pick Wi-Fi in the menu, or plug in a cable"
fi

	# Ai - sound: many Intel laptops since about 2019 need Sound Open
	#      Firmware, which the laptop install adds
if grep -qi 'audio' <<< "$PCI"; then
	if grep -A3 -i audio <<< "$PCI" | grep -c 'snd_sof' > /dev/null; then
		line ok "Sound: Intel's newer kind (SOF); the install adds its firmware"
	else
		line ok "Sound card found"
	fi
else
	line info "No sound card found"
fi

compgen -G '/sys/class/power_supply/BAT*' > /dev/null && line info "A battery: this is a laptop"

	# Ai - the disks, without the stick; model and size only
printf '\n  Disks\n\n'
me="$(lsblk -rpno NAME,FSTYPE,LABEL 2> /dev/null | awk '$2 == "iso9660" && $3 ~ /^(ARCH|DREAMOS)_/ { print $1; exit }' \
	| xargs -r lsblk -rsno NAME,TYPE 2> /dev/null | awk '$2 == "disk" { print $1; exit }')"
lsblk -dno NAME,SIZE,TRAN,MODEL -e 7,11 2> /dev/null | while read -r n rest; do
	[[ "$n" == "$me" || "$n" == zram* ]] && continue
	printf '    %s  %s\n' "$n" "$rest"
done
printf '\n'
