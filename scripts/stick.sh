#!/usr/bin/env bash
	# Ai - stick.sh: the install stick, with these scripts inside
	#
	#      stick.sh build   makes ~/vms/stick/dream-os-DATE.iso
	#      stick.sh write   puts the newest one on a USB stick, which is erased
	#
	#      build runs in a throwaway VM, because Arch's image builder,
	#      mkarchiso, needs root; nothing is installed on this PC
	#      inside, it builds from a fresh Arch root on the VM's work disk, so
	#      an older ISO's own packages never mix with today's
	#      the VM starts from the Arch ISO only after its signature checks out
	#      against Arch's own keys, and pacman checks every package it fetches
	#      the stick is Arch's own install medium (archiso's releng recipe)
	#      plus: these scripts in /root/rebuild, Colemak, the Broadcom Wi-Fi
	#      driver, and a menu on the first screen: check, Wi-Fi, install, shell
	#
	#      on a USB start with enough memory the stick copies itself into
	#      memory and lets go, so a laptop with one port can swap it for its SSD
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
OUT="${STICK_DIR:-$HOME/vms/stick}"
ISO="${VM_ISO:-$HOME/firelink/vm-storage/iso/archlinux-x86_64.iso}"
KEYRING="${STICK_KEYRING:-/usr/share/pacman/keyrings/archlinux.gpg}"
BUILD_LIMIT="${STICK_LIMIT:-60}"

	# Ai - added to Arch's package list for the stick: Broadcom Wi-Fi left the
	#      ISO after August 2026 when Arch dropped its ready-built driver,
	#      broadcom-wl; the -dkms one is built for the stick's kernel while
	#      the stick is made, which needs that kernel's headers (about 200 MB
	#      more); the check needs lspci
STICK_PACKAGES=(broadcom-wl-dkms linux-headers pciutils)

say() { printf '\n  %s\n' "$*"; }
die() { printf '\n  %s\n\n' "$*" >&2; exit 1; }


#    Pick


	# Ai - only a USB disk that says it is removable, holds nothing mounted,
	#      and is small enough to be a stick: never the laptop's SSD, which is
	#      on USB too but fixed and bigger, never a disk inside the PC
	#      input: lsblk -dnbpo NAME,TRAN,RM,SIZE,TYPE lines, one disk each
STICK_MAX_BYTES=$(( 256 * 1024 * 1024 * 1024 ))

stick_candidates() {
	local need=$1 name tran rm size type
	while read -r name tran rm size type; do
		[[ "$type" == disk && "$tran" == usb && "$rm" == 1 ]] || continue
		(( size >= need && size <= STICK_MAX_BYTES )) || continue
		printf '%s\n' "$name"
	done
}

disk_busy() {
	[[ -n "$(lsblk -nro MOUNTPOINTS "$1" 2> /dev/null | tr -d '[:space:]')" ]]
}


#    Build


need() {
	local t
	for t in "$@"; do
		command -v "$t" > /dev/null || die "$t is missing. On Arch: sudo pacman -S --needed $t"
	done
}

	# Ai - the ISO's signature, fetched from Arch's archive once and kept
	#      beside the stick; gpgv checks it against the keys pacman trusts
check_iso() {
	local version sig
	[[ -r "$ISO" ]] || die "No Arch ISO at $ISO. Set VM_ISO=/path/to/archlinux-x86_64.iso"
	version="$(bsdtar -xOf "$ISO" arch/version 2> /dev/null || true)"
	[[ "$version" =~ ^[0-9]{4}\.[0-9]{2}\.[0-9]{2}$ ]] || die "Could not read the Arch ISO's version."
	sig="$OUT/archlinux-$version-x86_64.iso.sig"
	if [[ ! -s "$sig" ]]; then
		curl -fsS --max-time 60 -o "$sig.part" \
			"https://archive.archlinux.org/iso/$version/archlinux-$version-x86_64.iso.sig" \
			|| die "Could not fetch the ISO's signature from archive.archlinux.org."
		mv "$sig.part" "$sig"
	fi
		# Ai - Arch ships its keys as text; gpgv wants them unpacked
	local keys ok=0
	keys="$(mktemp -d)"
	gpg --homedir "$keys" --batch --quiet --dearmor -o "$keys/arch.gpg" "$KEYRING" 2> /dev/null \
		&& gpgv --keyring "$keys/arch.gpg" "$sig" "$ISO" > /dev/null 2>&1 && ok=1
	rm -rf "${keys:?}"
	(( ok )) || die "The Arch ISO's signature does NOT check out. Nothing was built. ISO: $ISO"
	say "Arch ISO $version: signature checks out against Arch's keys"
}

	# Ai - the scripts go in as a fresh clone of the current branch, so no
	#      old history, stash or reflog rides along, then the working tree on
	#      top, uncommitted edits included, as vm-test.sh tests them
pack_repo() {
	local dest=$1 branch url
	branch="$(git -C "$REPO" rev-parse --abbrev-ref HEAD)"
	git clone -q --no-local --single-branch --branch "$branch" "$REPO" "$dest/rebuild"
	url="$(git -C "$REPO" remote get-url origin 2> /dev/null || true)"
	if [[ -n "$url" ]]; then
		git -C "$dest/rebuild" remote set-url origin "$url"
	else
		git -C "$dest/rebuild" remote remove origin
	fi
	git -C "$REPO" ls-files -z -co --exclude-standard \
		| python3 -I -c '
import os, sys
names = [n for n in sys.stdin.buffer.read().split(b"\0") if n and os.path.isfile(n)]
sys.stdout.buffer.write(b"\0".join(names) + b"\0")' \
		| (cd "$REPO" && tar --null -T - -cf -) | tar -x -C "$dest/rebuild"
	git -C "$dest/rebuild" config core.fileMode false
	find "$dest/rebuild" -name '*.sh' -exec chmod +x {} +
}

cmd_build() {
	need qemu-system-x86_64 qemu-img bsdtar gpg gpgv curl python3 b2sum git
	mkdir -p "$OUT"
	check_iso

	local work="$OUT/work" day name port
	day="$(date +%F)"
	name="dream-os-$day.iso"
	rm -rf "$work"
	mkdir -p "$work/www" "$work/overlay"

	pack_repo "$work/overlay"
	(cd "$work/overlay" && tar -cf "$work/www/overlay.tar" rebuild)
	say "Scripts packed: $(git -C "$REPO" rev-parse --short HEAD) plus uncommitted edits"

	cat > "$work/www/zlogin-add" << 'EOF'

# Ai - Dream OS: the stick's menu on the first screen; type menu to come back
alias menu='bash /root/rebuild/scripts/stick-menu.sh'
[[ "$(tty)" == /dev/tty1 ]] && bash /root/rebuild/scripts/stick-menu.sh
EOF

	port="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')"

	cat > "$work/www/build.sh" << BUILDEOF
#!/usr/bin/env bash
exec > /dev/ttyS0 2>&1
set -euo pipefail
trap 'printf "\n=== STICK BUILD: FAILED line %s ===\n" "\$LINENO"; sleep 2; poweroff' ERR
printf '\n=== STICK BUILD: started ===\n'
H=http://10.0.2.2:$port
mkfs.ext4 -q -F /dev/vda
mkdir -p /work
mount /dev/vda /work
mkdir -p /work/cache
mount --bind /work/cache /var/cache/pacman/pkg
pacman -Sy --noconfirm --needed archlinux-keyring
mkdir -p /work/root
pacstrap -c -K /work/root base archiso
mkdir -p /work/root/build
cp -r /work/root/usr/share/archiso/configs/releng /work/root/build/profile
P=/work/root/build/profile
curl -fsS \$H/overlay.tar | tar -x -C \$P/airootfs/root
printf '%s\n' ${STICK_PACKAGES[*]} >> \$P/packages.x86_64
sort -u -o \$P/packages.x86_64 \$P/packages.x86_64
curl -fsS \$H/zlogin-add >> \$P/airootfs/root/.zlogin
printf 'KEYMAP=colemak\n' > \$P/airootfs/etc/vconsole.conf
sed -i -e 's/^iso_name=.*/iso_name="dream-os"/' \
	-e 's/^iso_label="ARCH_/iso_label="DREAMOS_/' \
	-e 's/^iso_publisher=.*/iso_publisher="Dream OS"/' \
	-e 's/^iso_application=.*/iso_application="Dream OS install stick"/' \$P/profiledef.sh
arch-chroot /work/root mkarchiso -v -w /build/w -o /build/out /build/profile
iso=\$(ls /work/root/build/out/*.iso | head -n1)
size=\$(stat -c %s "\$iso")
sum=\$(b2sum "\$iso" | cut -d' ' -f1)
dd if="\$iso" of=/dev/vdb bs=4M conv=fsync status=none
printf '\n=== STICK BUILD: DONE size=%s b2=%s ===\n' "\$size" "\$sum"
sync
sleep 2
poweroff
BUILDEOF

	bsdtar -xf "$ISO" -C "$work" arch/boot/x86_64/vmlinuz-linux arch/boot/x86_64/initramfs-linux.img \
		|| die "Could not read the kernel out of the ISO."
	local opts
	opts="$(bsdtar -xOf "$ISO" 'loader/entries/01-archiso*linux.conf' 2> /dev/null | sed -n 's/^options *//p' | head -n1)"
	[[ -n "$opts" ]] || die "Could not read the boot line out of the ISO."

	qemu-img create -q -f qcow2 "$work/work.qcow2" 40G
	qemu-img create -q -f raw "$work/out.raw" 4G

	(cd "$work/www" && exec python3 -m http.server "$port" --bind 127.0.0.1 > "$work/http.log" 2>&1) &
	local http=$!
	trap 'kill "$http" 2> /dev/null || true; [[ -f "$work/qemu.pid" ]] && kill "$(cat "$work/qemu.pid")" 2> /dev/null || true' EXIT

	say "Building the stick in a throwaway VM (up to $BUILD_LIMIT minutes)"
	qemu-system-x86_64 -name rebuild-stick-build -enable-kvm -machine q35 -cpu host \
		-smp "${VM_CPUS:-4}" -m "${VM_RAM:-6G}" \
		-netdev user,id=n0 -device virtio-net-pci,netdev=n0 -device virtio-rng-pci \
		-drive "file=$work/work.qcow2,if=virtio,format=qcow2" \
		-drive "file=$work/out.raw,if=virtio,format=raw" \
		-cdrom "$ISO" -no-reboot -display none \
		-kernel "$work/arch/boot/x86_64/vmlinuz-linux" \
		-initrd "$work/arch/boot/x86_64/initramfs-linux.img" \
		-append "$opts cow_spacesize=2G script=http://10.0.2.2:$port/build.sh" \
		-serial "file:$work/serial.log" -pidfile "$work/qemu.pid" -daemonize \
		|| die "The build VM did not start."

	local waited=0 line
	while ! grep -aq -E '=== STICK BUILD: (DONE|FAILED)' "$work/serial.log" 2> /dev/null; do
		(( waited++ < BUILD_LIMIT * 12 )) || die "The build ran out of time. Log: $work/serial.log"
		kill -0 "$(cat "$work/qemu.pid" 2> /dev/null || echo 0)" 2> /dev/null \
			|| { grep -aq 'STICK BUILD: DONE' "$work/serial.log" && break; die "The build VM stopped early. Log: $work/serial.log"; }
		(( waited % 60 == 0 )) && printf '  still building, %s min\n' "$(( waited / 12 ))"
		sleep 5
	done
	grep -aq 'STICK BUILD: FAILED' "$work/serial.log" && die "The build failed. Log: $work/serial.log"

	line="$(grep -a -o 'STICK BUILD: DONE size=[0-9]* b2=[0-9a-f]*' "$work/serial.log" | tail -n1)"
	local size=${line#*size=} sum=${line#*b2=}
	size=${size%% *}
	for _ in $(seq 1 30); do kill -0 "$(cat "$work/qemu.pid" 2> /dev/null || echo 0)" 2> /dev/null || break; sleep 1; done

	head -c "$size" "$work/out.raw" > "$OUT/$name.part"
	[[ "$(b2sum "$OUT/$name.part" | cut -d' ' -f1)" == "$sum" ]] \
		|| die "The stick copied out of the VM does not match what the VM built."
	mv "$OUT/$name.part" "$OUT/$name"
	printf '%s  %s\n' "$sum" "$name" > "$OUT/$name.b2"
	kill "$http" 2> /dev/null || true
	trap - EXIT
	rm -rf "$work"
	say "Stick image ready: $OUT/$name ($(( size / 1048576 )) MiB)"
	say "Put it on a stick:  bash ~/rebuild/scripts/stick.sh write"
}


#    Write


cmd_write() {
	local img size dev pick
	img="$(find "$OUT" -maxdepth 1 -name 'dream-os-*.iso' -printf '%T@ %p\n' 2> /dev/null | sort -rn | head -n1 | cut -d' ' -f2-)"
	[[ -n "$img" ]] || die "No stick image yet. Build one first: bash ~/rebuild/scripts/stick.sh build"
	(cd "$OUT" && b2sum -c --quiet "$(basename "$img").b2") || die "The image $img is damaged. Build it again."
	size="$(stat -c %s "$img")"

	mapfile -t found < <(lsblk -dnbpo NAME,TRAN,RM,SIZE,TYPE | stick_candidates "$size")
	local free=()
	for dev in "${found[@]}"; do disk_busy "$dev" || free+=("$dev"); done
	(( ${#free[@]} )) || die "No USB stick found. Plug one in (2 GB or more, it gets erased), and if it opened in the file manager, eject it there first."

	say "Image: $(basename "$img")"
	local i=1
	for dev in "${free[@]}"; do
		printf '    %s  %s  %s  %s\n' "$i" "$dev" "$(lsblk -dno SIZE "$dev" | tr -d ' ')" "$(lsblk -dno MODEL "$dev")"
		i=$(( i + 1 ))
	done
	if (( ${#free[@]} == 1 )); then
		dev="${free[0]}"
	else
		read -rp "  Which one, 1-${#free[@]}: " pick
		if ! [[ "$pick" =~ ^[0-9]+$ ]] || (( pick < 1 || pick > ${#free[@]} )); then
			die "Nothing written."
		fi
		dev="${free[$(( pick - 1 ))]}"
	fi

	printf '\n  %s  %s  WILL BE ERASED\n' "$dev" "$(lsblk -dno SIZE "$dev" | tr -d ' ')"
	read -rp "  Type YES to write the stick: " pick
	[[ "$pick" == YES ]] || die "Nothing written."

	sudo dd if="$img" of="$dev" bs=4M conv=fsync oflag=direct status=progress
	sync
	say "Checking what landed on the stick"
	[[ "$(sudo head -c "$size" "$dev" | b2sum | cut -d' ' -f1)" == "$(cut -d' ' -f1 "$img.b2")" ]] \
		|| die "The stick does not read back the same. Try another stick."
	say "Stick written and checked. Unplug it."
}


if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	case "${1:-}" in
		build) cmd_build ;;
		write) cmd_write ;;
		*) sed -n '2,8p' "$0" | sed 's/^\t# Ai - /  /; s/^\t#      /  /; s/^\t#$//' ;;
	esac
fi
