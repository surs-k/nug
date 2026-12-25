#!/usr/bin/env bash
	# Ai - rehearse.sh: install day, tried first in a VM that holds a copy of
	#      this PC's own files
	#
	#      rehearse.sh make     builds the VM and puts it in virt-manager,
	#                           switched off, with the install stick plugged in
	#      rehearse.sh check    inside that VM after the install: are all the
	#                           files that were copied in still there
	#      rehearse.sh delete   removes the VM and the copy of your files
	#
	#      the VM has this PC's disks in kind, size and name: a 477 GB NVMe
	#      SSD named cryptsystem, a 1.8 TB one named cryptdata, a 1.8 TB SATA
	#      disk named backup; they only take the room that is really used
	#      your files are read from read-only snapshots and go into the VM as
	#      one stream, one way, so nothing here can change the real ones
	#      the disks are made and filled inside a small helper VM: the backup
	#      stand-in carries the real drive's id, so the reinstall finds it as
	#      on the PC, and two disks with one id must never meet on one machine
	#      the copy is locked with the passphrase you type, like the real disk
	#
	#      left out: Steam's games, VM disks, trash, caches and AI models, for
	#      room; Mullvad's saved login, because two machines using one login's
	#      key at once cut each other off
set -euo pipefail

REPO="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
NAME=dream-rehearsal
DIR="${REHEARSE_DIR:-$HOME/vms/$NAME}"
STICKS="${STICK_DIR:-$HOME/vms/stick}"
TOP=/mnt/data-root
SNAPS="$TOP/.rehearse"
LIST=.rehearse-list
ROOM_GB="${REHEARSE_ROOM:-250}"      # free space asked for before it starts
FLOOR_GB="${REHEARSE_FLOOR:-80}"                          # and never less than this while it runs

	# Ai - tar patterns; the first * is the user
LEAVE_OUT=(
	'home/*/.cache/*'
	'home/*/.local/share/Trash/*'
	'home/*/ai-trial/models/*'
	'home/*/firelink/vm-storage/*'
	'home/*/.config/Claude/vm_bundles/*'
	'home/*/.rebuild/stash/mullvad'
	'home/*/.rebuild/stash.old'
	'games/*/steamapps'
	'games/*/*/steamapps'
	'games/steamapps'
	'games/.Trash-*'
	'games/modding/*'
	'vms/*.iso'
	'vms/*/*.iso'
)

say() { printf '\n  %s\n' "$*"; }
die() { printf '\n  %s\n\n' "$*" >&2; exit 1; }
free_gb() { df --output=avail -BG "$1" | tail -n1 | tr -dc 0-9; }


#    Make


	# Ai - the script the helper VM runs; it sees three blank disks, by name,
	#      and your files as a tar stream on a port of its own
helper_script() {
	cat << 'GUEST'
#!/usr/bin/env bash
exec > /dev/ttyS0 2>&1
set -euo pipefail
trap 'printf "\n=== REHEARSE: FAILED line %s ===\n" "$LINENO"; sync; sleep 2; poweroff' ERR
printf '\n=== REHEARSE: started ===\n'
umask 077
modprobe qemu_fw_cfg
cat /sys/firmware/qemu_fw_cfg/by_name/opt/rehearse/pass/raw > /run/pass
umask 022
mkdir -p /new /in
modprobe virtio_console || true
FW=/sys/firmware/qemu_fw_cfg/by_name/opt/rehearse

S=/dev/disk/by-id/virtio-system D=/dev/disk/by-id/virtio-data B=/dev/disk/by-id/virtio-backup
sgdisk -n1:0:+4G -t1:EF00 -c1:EFI -n2:0:0 -t2:8300 -c2:cryptsystem "$S" > /dev/null
sgdisk -n1:0:0 -t1:8300 -c1:cryptdata "$D" > /dev/null
sgdisk -n1:0:0 -t1:8300 -c1:backup "$B" > /dev/null
udevadm settle
sleep 2
mkfs.fat -F32 "$S-part1" > /dev/null

BID=() BKEY=""
if [[ -e "$FW/bkey" ]]; then
	BKEY=/run/bkey
	(umask 077; cat "$FW/bkey/raw" > "$BKEY")
	BID=(--uuid "$(cat "$FW/bid/raw")")
fi

lock() { cryptsetup luksFormat --type luks2 --batch-mode --key-file /run/pass "$@"; }
lock "$S-part2"
lock "$D-part1"
lock "${BID[@]}" "$B-part1"
	# the old system's own key for the data disk, which a reinstall removes
head -c 64 /dev/urandom > /run/oldkey
cryptsetup luksAddKey --batch-mode --key-file /run/pass "$D-part1" /run/oldkey
if [[ -n "$BKEY" ]]; then
	cryptsetup luksAddKey --batch-mode --key-file /run/pass "$B-part1" "$BKEY"
	echo "=== REHEARSE: backup stand-in opens with the saved key ==="
fi
cryptsetup open --key-file /run/pass --allow-discards "$B-part1" b
mkfs.btrfs -q -K -L backup /dev/mapper/b
cryptsetup close b
cryptsetup open --key-file /run/pass --allow-discards "$D-part1" d
mkfs.btrfs -q -K -L data /dev/mapper/d
mount -o compress=zstd:1,noatime,discard=async /dev/mapper/d /new
for a in @home @games @vms @docker @ai; do btrfs -q subvolume create "/new/$a"; done
btrfs -q subvolume create /new/@games/modding
chattr +C /new/@vms
mkdir /new/.btrbk

( while sleep 10; do printf '=== COPIED %s ===\n' "$(df --output=used -BG /new | tail -n1 | tr -dc 0-9)"; done ) &
beat=$!

	# Ai - each area is bound to its short name, so the stream needs no
	#      renaming, which could change a link's target
for a in home:@home ai:@ai docker:@docker games:@games modding:@games/modding vms:@vms; do
	mkdir "/in/${a%%:*}"
	mount --bind "/new/${a#*:}" "/in/${a%%:*}"
done
echo "=== REHEARSE: copying ==="
	# Ai - through cat: the port gives odd sized pieces, and -B gathers them
cat /dev/virtio-ports/files | tar -C /in -xpBf - --numeric-owner --xattrs --xattrs-include='*' --acls
	# Ai - as many files as were sent, or it is no copy; the mods show up
	#      inside games as well, and count once
echo "=== REHEARSE: counting ==="
got="$(find /in -path /in/games/modding -prune -o -type f -printf . | wc -c)"
printf '\n=== FILES %s ===\n' "$got"
umount /in/*

kill "$beat"
(cd /new && find @home @games @docker @ai -xdev -type f -printf '%p\0%s\0') > /new/LISTNAME
chmod 600 /new/LISTNAME
used="$(df --output=used -BG /new | tail -n1 | tr -dc 0-9)"
umount /new
cryptsetup close d
printf '\n=== REHEARSE: DONE used=%s ===\n' "$used"
sync
sleep 2
poweroff
GUEST
}

	# Ai - REHEARSE_FROM is for testing this script: a folder that already
	#      holds home, games and so on, read without admin rights
take_snapshots() {
	local a
	[[ -d "$TOP/@home" ]] || die "$TOP does not show the data disk. Run this on the PC."
	say "Read-only snapshots of your files. Your admin password:"
	sudo -v || die "No admin rights, nothing was done."
	drop_snapshots
	sudo mkdir -m 700 "$SNAPS"
	for a in home:@home ai:@ai docker:@docker games:@games modding:@games/modding vms:@vms; do
		[[ -d "$TOP/${a#*:}" ]] || continue
		sudo btrfs subvolume snapshot -r "$TOP/${a#*:}" "$SNAPS/${a%%:*}" > /dev/null
	done
}

	# Ai - only the six names made above, and rmdir takes an empty folder only
drop_snapshots() {
	local a
	sudo test -d "$SNAPS" || return 0
	for a in home ai docker games modding vms; do
		sudo test -d "$SNAPS/$a" && sudo btrfs subvolume delete "$SNAPS/$a" > /dev/null
	done
	sudo rmdir "$SNAPS"
}

	# Ai - connects first and sends once the VM has its disks ready; tar says
	#      on the side what it sends, and those lines are only counted
	#      a file with two names counts twice here and in the VM
send_files() {
	local areas=() a
	for a in home ai docker games modding vms; do $AS test -d "$SNAPS/$a" && areas+=("$a"); done
	{
		{
			while ! grep -aq 'REHEARSE: copying' "$DIR/make.log" 2> /dev/null; do sleep 1; done
			$AS tar -C "$SNAPS" --create --file=- -vv --sparse --numeric-owner \
				--xattrs --xattrs-include='*' --acls --anchored \
				--no-wildcards --exclude-from="$KEYS/big" \
				--wildcards --no-wildcards-match-slash "${SKIP[@]}" "${areas[@]}" 2>&3
		} | python3 -I -c '
import socket, sys
s = socket.socket(socket.AF_UNIX)
s.connect(sys.argv[1])
while b := sys.stdin.buffer.read(1 << 20):
    s.sendall(b)
s.shutdown(socket.SHUT_WR)
while s.recv(4096):
    pass
' "$KEYS/files.sock"
	} 3>&1 | LC_ALL=C awk '/^[-h]/ { n++ } END { print n + 0 }' > "$KEYS/sent"
}

cleanup() {
	local rc=$?
	set +e
	trap - EXIT
	[[ -n "${QPID:-}" && -f "$QPID" ]] && kill "$(cat "$QPID")" 2> /dev/null
	[[ -n "${SEND:-}" ]] && kill "$SEND" 2> /dev/null
	[[ -n "${KEYS:-}" ]] && rm -rf "${KEYS:?}"
	[[ -n "${BEAT:-}" ]] && kill "$BEAT" 2> /dev/null
	if [[ -z "${REHEARSE_FROM:-}" && -n "${TOOK:-}" ]]; then
		sleep 1
		drop_snapshots || say "Left behind: $SNAPS   run rehearse.sh make or delete again"
	fi
	exit "$rc"
}

cmd_make() {
	local t img a b opts waited=0 gb
	for t in qemu-system-x86_64 qemu-img bsdtar tar python3 virsh; do
		command -v "$t" > /dev/null || die "Missing: $t"
	done
	img="$(find "$STICKS" -maxdepth 1 -name 'dream-os-*.iso' -printf '%T@ %p\n' 2> /dev/null | sort -rn | head -n1 | cut -d' ' -f2-)"
	[[ -n "$img" ]] || die "No stick image. Build one first: bash ~/rebuild/scripts/stick.sh build"
	[[ ! -e "$DIR/system.qcow2" ]] || die "There is a rehearsal already. Remove it first: bash ~/rebuild/scripts/rehearse.sh delete"
	mkdir -p "$DIR"
	(( $(free_gb "$DIR") >= ROOM_GB )) || die "It needs $ROOM_GB GB free, there is $(free_gb "$DIR") GB."
	if [[ -z "${REHEARSE_FROM:-}" && ! -e "$HOME/.rebuild/stash" ]]; then
		die "Save this system's settings first, VMs shut down:  rebuild stash"
	fi

	KEYS="$(mktemp -d "${XDG_RUNTIME_DIR:?}/rehearse.XXXXXX")"
	trap cleanup EXIT
	AS=""
	[[ -n "${REHEARSE_FROM:-}" ]] || AS=sudo

		# Ai - kept in memory (/run), handed to the helper VM, gone at the end
	if [[ -n "${REHEARSE_PASS_FILE:-}" ]]; then
		cp "$REHEARSE_PASS_FILE" "$KEYS/pass"
	else
		say "Type the spare passphrase from your paper. It locks the copy, and the installer in the VM asks for it."
		read -rsp "  Spare passphrase: " a; printf '\n'
		read -rsp "  Once more: " b; printf '\n'
		[[ -n "$a" && "$a" == "$b" ]] || die "Those two differ. Nothing was done."
		(umask 077; printf '%s' "$a" > "$KEYS/pass")
		unset a b
	fi
	if [[ -n "${REHEARSE_FROM:-}" ]]; then
		SNAPS="$REHEARSE_FROM"
	else
		TOOK=1
		take_snapshots
			# Ai - the copy takes longer than sudo remembers you
		( while sleep 60; do sudo -n -v 2> /dev/null || exit; done ) &
		BEAT=$!
	fi

	## Leave out

		# Ai - tar counts what it sends, by name, and the VM counts what it
		#      got; a VM disk over 1 GB is left out by its exact name
	local bkey bid="" sent
	SKIP=()
	for a in "${LEAVE_OUT[@]}"; do SKIP+=("--exclude=$a"); done
	$AS find "$SNAPS/vms" -type f -size +1G -printf 'vms/%P\n' 2> /dev/null > "$KEYS/big" || true
		# Ai - Docker's btrfs layers are subvolumes, which a snapshot leaves
		#      empty, so with that kind only the services' own data comes along
	if $AS test -d "$SNAPS/docker/btrfs"; then
		say "Docker: its services' data comes along, its images do not."
		SKIP+=('--exclude=docker/[!v]*' '--exclude=docker/v[!o]*')
	fi

		# Ai - the backup drive's key and id, for its stand-in
	bkey="$($AS find "$SNAPS/home" -maxdepth 5 -path '*/.rebuild/stash/backup/backup.key' | head -n1)"
	local fw=(-fw_cfg "name=opt/rehearse/pass,file=$KEYS/pass")
	[[ -z "$bkey" ]] || bid="$($AS grep -oiE '[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}' "${bkey%/*}/crypttab" | head -n1 || true)"
	if [[ -n "$bid" ]]; then
		(umask 077; $AS cat "$bkey" > "$KEYS/bkey")
		printf '%s' "$bid" > "$KEYS/bid"
		fw+=(-fw_cfg "name=opt/rehearse/bkey,file=$KEYS/bkey" -fw_cfg "name=opt/rehearse/bid,file=$KEYS/bid")
	fi

	## Disks

	qemu-img create -q -f qcow2 "$DIR/system.qcow2" 477G
	qemu-img create -q -f qcow2 "$DIR/data.qcow2" 1863G
	qemu-img create -q -f qcow2 "$DIR/backup.qcow2" 1863G

	## Helper

		# Ai - it has no network at all: your files are in it; the stick runs a
		#      script handed to it this way, as the test VMs do
	mkdir -p "$DIR/helper"
	bsdtar -xf "$img" -C "$DIR/helper" arch/boot/x86_64/vmlinuz-linux arch/boot/x86_64/initramfs-linux.img
	opts="$(bsdtar -xOf "$img" 'loader/entries/01-archiso*linux.conf' 2> /dev/null | sed -n 's/^options *//p' | head -n1)"
	[[ -n "$opts" ]] || die "Could not read the boot line out of the stick image."
	helper_script | sed "s/LISTNAME/$LIST/g" > "$KEYS/make.sh"
	QPID="$KEYS/qemu.pid"
	say "Copying your files into the VM's data disk. This PC stays usable."
	qemu-system-x86_64 -name rehearse-helper -enable-kvm -machine q35 -cpu host \
		-smp 4 -m 3G \
		-nic none -device virtio-rng-pci -fw_cfg "name=opt/rebuild/auto,file=$KEYS/make.sh" \
		-device virtio-serial-pci -chardev "socket,id=files,path=$KEYS/files.sock,server=on,wait=off" \
		-device virtserialport,chardev=files,name=files \
		-drive "file=$DIR/system.qcow2,if=none,id=s,discard=unmap" -device virtio-blk-pci,drive=s,serial=system \
		-drive "file=$DIR/data.qcow2,if=none,id=d,discard=unmap,cache=none,aio=native" -device virtio-blk-pci,drive=d,serial=data \
		-drive "file=$DIR/backup.qcow2,if=none,id=b,discard=unmap" -device virtio-blk-pci,drive=b,serial=backup \
		"${fw[@]}" \
		-cdrom "$img" -no-reboot -display none \
		-kernel "$DIR/helper/arch/boot/x86_64/vmlinuz-linux" -initrd "$DIR/helper/arch/boot/x86_64/initramfs-linux.img" \
		-append "$opts" \
		-serial "file:$DIR/make.log" -pidfile "$QPID" -daemonize || die "The helper VM did not start."
	send_files &
	SEND=$!

	while ! grep -aq -E 'REHEARSE: (DONE|FAILED)' "$DIR/make.log" 2> /dev/null; do
		kill -0 "$(cat "$QPID" 2> /dev/null || echo 0)" 2> /dev/null || { sleep 2; break; }
		(( $(free_gb "$DIR") > FLOOR_GB )) || die "Stopped: this PC's disk is getting full. Remove the copy: bash ~/rebuild/scripts/rehearse.sh delete"
		sleep 5
		(( ++waited % 12 )) && continue
		(( waited < 48 )) || grep -aq 'REHEARSE: started' "$DIR/make.log" \
			|| die "The helper VM did not get going. Remove it and try again: bash ~/rebuild/scripts/rehearse.sh delete"
		gb="$(grep -a -oE 'COPIED [0-9]+' "$DIR/make.log" | tail -n1 | tr -dc 0-9 || true)"
		printf '    %s min, %s GB copied\n' "$(( waited / 12 ))" "${gb:-0}"
		! grep -aq 'REHEARSE: counting' "$DIR/make.log" || printf '    all in, counting the files\n'
	done
	grep -aq 'REHEARSE: DONE' "$DIR/make.log" || die "The copy did not finish. Log: $DIR/make.log"
	wait "$SEND" || die "Reading your files stopped part way. Remove the copy: bash ~/rebuild/scripts/rehearse.sh delete"
	sent="$(< "$KEYS/sent")"
	a="$(grep -a -oE 'FILES [0-9]+' "$DIR/make.log" | tail -n1 | tr -dc 0-9)"
	[[ "$sent" == "$a" ]] || die "$sent files were sent and $a arrived. Remove the copy: bash ~/rebuild/scripts/rehearse.sh delete"
	for _ in $(seq 1 20); do kill -0 "$(cat "$QPID" 2> /dev/null || echo 0)" 2> /dev/null || break; sleep 1; done
	rm -rf "${DIR:?}/helper"

	## Machine

	mkdir -p "$DIR/tpm"
	cp /usr/share/edk2/x64/OVMF_VARS.4m.fd "$DIR/vars.fd"
	chmod u+w "$DIR/vars.fd"
	printf 'seal\n' > "$DIR/firmware"
	printf 'pc\n' > "$DIR/machine"
	[[ -n "${REHEARSE_NO_VIRT:-}" ]] || define "$img"

	say "$sent files sent, $a arrived."
	say "Ready: $(grep -a -oE 'DONE used=[0-9]+' "$DIR/make.log" | tr -dc 0-9) GB of your files, locked with your spare passphrase."
	say "In virt-manager: QEMU/KVM User session, $NAME. Start it; it starts from the stick."
	printf '\n'
}

	# Ai - dream-vm.sh writes the machine as for the everyday VMs; then its
	#      disks get this PC's kinds, and the stick a USB port
	#      the SSD is tried before the stick: empty of a system it falls
	#      through to the stick, and once installed it starts by itself
define() {
	local img=$1 xml="$DIR/$NAME.xml"
		# Ai - 6 GB, as the test VMs and dream-own have: 8 left a PC of 16 GB
		#      with next to nothing for itself
	DREAM_VM_NAME="$NAME" DREAM_VM_DIR="$DIR" VM_RAM_GB="${VM_RAM_GB:-6}" VM_CPUS="${VM_CPUS:-6}" \
		bash "$REPO/scripts/dream-vm.sh" virt > /dev/null
		# Ai - that also sets a watcher that hands test VMs fresh scripts; this
		#      VM lives from the stick, as the PC will
	no_watcher
	python3 -I - "$xml" "$img" "$(virsh -c qemu:///session domuuid "$NAME" | head -n1)" << 'PYEOF'
import sys, xml.etree.ElementTree as E
path, stick, uuid = sys.argv[1:]
tree = E.parse(path)
dom = tree.getroot()
    # the same VM as the one just written, not a second with its name
if dom.find("uuid") is None:
    E.SubElement(dom, "uuid").text = uuid
    # virt-manager lists a VM by its title, so the title holds its name, as
    # the other VMs' titles do
dom.find("title").text = "Dream OS, " + dom.find("name").text
dom.find("description").text = "A copy of this PC's files, to try install day on. rehearse.sh delete removes it."
dev = dom.find("devices")
kinds = [("nvme0n1", "nvme"), ("nvme1n1", "nvme"), ("sda", "sata")]
for disk, (name, bus) in zip(dev.findall("disk"), kinds):
    t = disk.find("target")
    t.set("dev", name); t.set("bus", bus)
    if bus == "sata":
        t.set("rotation_rate", "7200")
        continue
        # an NVMe disk sits on a controller of its own, which must have a name
    n = name[4]
    c = E.SubElement(dev, "controller", type="nvme", index=n)
    E.SubElement(c, "serial").text = "rehearsal" + n
    E.SubElement(disk, "address", type="drive", controller=n, bus="0", target="0", unit="0")
E.SubElement(dev.find("disk"), "boot", order="1")
s = E.Element("disk", type="file", device="disk")
E.SubElement(s, "driver", name="qemu", type="raw")
E.SubElement(s, "source", file=stick)
E.SubElement(s, "target", dev="sdb", bus="usb", removable="on")
E.SubElement(s, "readonly")
E.SubElement(s, "boot", order="2")
dev.insert(list(dev).index(dev.findall("disk")[-1]) + 1, s)
tree.write(path)
PYEOF
	virsh -q -c qemu:///session define "$xml" > /dev/null || die "virt-manager did not take the VM."
}

no_watcher() {
	local u="$HOME/.config/systemd/user/dream-vm-copy-$NAME"
	[[ -e "$u.path" ]] || return 0
	systemctl --user disable --now "dream-vm-copy-$NAME.path" > /dev/null 2>&1 || true
	rm -f "$u.path" "$u.service"
	systemctl --user daemon-reload
}


#    Check


	# Ai - a file that is gone is what matters; one with another size is
	#      mostly a program's own, changed since the VM started
cmd_check() {
	[[ "$(systemd-detect-virt 2> /dev/null)" == kvm ]] || die "Run this inside the rehearsal VM."
	sudo test -f "$TOP/$LIST" || die "No list of copied files at $TOP. Has rebuild finished?"
	sudo python3 -I - "$TOP" "$LIST" << 'PYEOF'
import collections, os, sys
top, name = sys.argv[1:]
f = open(os.path.join(top, name), "rb").read().split(b"\0")[:-1]
gone, other, n = [], 0, 0
moved = [d for d in os.listdir(os.path.join(top, "@home/" + os.environ.get("SUDO_USER", ""))) if d.startswith("rebuild.before-")]
# HyDE's own files, which the install puts aside
keep = os.path.join(top, "@home", os.environ.get("SUDO_USER", ""), ".rebuild")
aside = [os.path.join(keep, d) for d in (os.listdir(keep) if os.path.isdir(keep) else []) if d.startswith("hyde-aside-")]
for p, size in zip(f[::2], f[1::2]):
    n += 1
    rel = os.fsdecode(p)
    full = os.path.join(top, rel)
    parts = rel.split("/")
    if not os.path.lexists(full) and len(parts) > 3 and parts[0] == "@home" and parts[2] == "rebuild":
        full = next((q for d in moved if os.path.lexists(q := os.path.join(top, *parts[:2], d, *parts[3:]))), full)
    if not os.path.lexists(full) and len(parts) > 2 and parts[0] == "@home":
        full = next((q for d in aside if os.path.lexists(q := os.path.join(d, *parts[2:]))), full)
    try:
        other += os.lstat(full).st_size != int(size)
    except FileNotFoundError:
        gone.append(rel)
print(f"\n  {n} files copied in, {n - len(gone)} still there, {len(gone)} gone, {other} changed since\n")
# a few are named in full, many by their folder
if len(gone) > 20:
    gone = ["/".join(g.split("/")[:5]) for g in gone]
for d, c in collections.Counter(gone).most_common(20):
    print(f"    {c:6}  {d}")
if gone:
    print("\n  Programs clear their own old files; look for a folder of yours in this list.\n")
PYEOF
}


#    Delete


cmd_delete() {
	local yes
	[[ -d "$DIR" ]] || die "No rehearsal to remove."
	if [[ "$(virsh -c qemu:///session domstate "$NAME" 2> /dev/null | head -n1)" == running ]]; then
		die "The rehearsal VM is on. Shut it down first."
	fi
	say "This removes the VM $NAME and the copy of your files in it, $(du -sh "$DIR" | cut -f1). Your real files stay."
	read -rp "  Type YES: " yes
	[[ "$yes" == YES ]] || die "Nothing removed."
	virsh -q -c qemu:///session undefine --keep-nvram --keep-tpm "$NAME" > /dev/null 2>&1 || true
	no_watcher
	rm -rf "${DIR:?}"
	if [[ -d "$SNAPS" ]]; then drop_snapshots; fi
	say "Removed."
}


case "${1:-}" in
	make)   cmd_make ;;
	check)  cmd_check ;;
	delete) cmd_delete ;;
	*)      sed -n '2,9s/^\t# \(Ai - \)\?/  /p' "$0"; exit 1 ;;
esac
