#!/usr/bin/env bash

	# Ai - vm-test: install the whole system into a throwaway virtual machine,
	#      hands off, and bring back the verify report
	#      runs on your PC as you, no root, and touches nothing outside its
	#      own folder, the VM gets three blank virtual disks of its own:
	#      system, data, and a stand-in for the backup HDD
	#
	#      vm-test.sh run      install from scratch, run every stage, fetch the report
	#      vm-test.sh run --laptop
	#                          the same as the laptop: one disk on USB, no
	#                          self hosting, in its own folder (REBUILD_VM_DIR)
	#      vm-test.sh run --dream
	#                          with Dream, your own desktop, and no HyDE at all;
	#                          goes together with --laptop and --stick too
	#      vm-test.sh run --stick FILE
	#                          start from the install stick image stick.sh built,
	#                          through the VM's firmware as a USB disk, and pull
	#                          the stick out once it has copied itself in;
	#                          also works with reinstall
	#      vm-test.sh run --first-boot
	#                          install, then only test the first boot: chip and
	#                          PIN, spare kernel, PIN login, admin password
	#      vm-test.sh reinstall
	#                          install once more over the last run's disks,
	#                          keeping the files; add --wrong-pass to prove that
	#                          a wrong passphrase stops it with nothing erased
	#      vm-test.sh again    after a fix: boot the same VM and carry the stages on
	#      vm-test.sh run --until 20-desktop
	#                          install, run the stages up to that one only, then
	#                          the report; also works with again
	#      vm-test.sh probe F  boot the VM, run script file F inside it, print what it says
	#      vm-test.sh probe F --wrong-pin
	#                          the same, typing one wrong PIN at start first
	#      vm-test.sh open     start the installed VM in a window to look around
	#      vm-test.sh report   show the last report again
	#      vm-test.sh log      follow what the VM is printing
	#      vm-test.sh shot     save a picture of the VM screen
	#      vm-test.sh stop     switch the VM off
	#      vm-test.sh stream on
	#                          let Moonlight on the laptop reach Sunshine in
	#                          the running VM, through this PC; stream off
	#                          takes that away, see Stream
	#      vm-test.sh clean    delete the VM and its disks

set -uo pipefail

SCRIPTS="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
REPO="$(dirname "$SCRIPTS")"

	# Ai - in ~/vms, a subvolume of its own with copy-on-write off, so your
	#      home snapshots and backup copies never hold the VM's disk files
DIR="${REBUILD_VM_DIR:-$HOME/vms/test}"

RAM="${VM_RAM:-6G}"
CPUS="${VM_CPUS:-4}"
DISK="${VM_DISK:-48G}"

	# Ai - how long each half may take before the test gives up, in minutes
ISO_LIMIT="${VM_ISO_LIMIT:-60}"
RUN_LIMIT="${VM_RUN_LIMIT:-300}"

ISO="${VM_ISO:-}"
ANSWERS="${VM_ANSWERS:-$SCRIPTS/vm-answers.conf}"
DESKTOPS=""
KEEP=0
UNTIL=""
GL=1
FIRSTBOOT=0
WRONG_PIN=0
LAPTOP=0
DREAM=0
KEEPFILES=0
WRONGPASS=0
STICK=""

CMD="${1:-help}"
shift || true

while [[ $# -gt 0 ]]; do
	case "$1" in
		--iso)      ISO="${2:-}"; shift 2 ;;
		--desktops) DESKTOPS="${2:-}"; shift 2 ;;
		--keep)     KEEP=1; shift ;;
		--first-boot) FIRSTBOOT=1; shift ;;
		--no-gl)    GL=0; shift ;;
		--wrong-pin) WRONG_PIN=1; shift ;;
		--laptop)   LAPTOP=1; shift ;;
		--dream)    DREAM=1; shift ;;
		--wrong-pass) WRONGPASS=1; shift ;;
		--until)    UNTIL="${2:-}"; shift 2 ;;
		--stick)    STICK="${2:-}"; shift 2 ;;
		-*) printf 'Unknown option: %s\n' "$1" >&2; exit 1 ;;
		*)  PROBE_FILE="$1"; shift ;;
	esac
done

say()  { printf '\n  %s\n' "$*"; }
die()  { printf '\n  %s\n\n' "$*" >&2; exit 1; }

	# Ai - --until takes a stage name, the same as its file in scripts
if [[ -n "$UNTIL" ]] && ! [[ "$UNTIL" =~ ^[0-9]{2}-[a-z-]+$ && -f "$SCRIPTS/$UNTIL.sh" ]]; then
	die "Not a stage: $UNTIL   (for example: --until 20-desktop)"
fi

	# Ai - the firmware this VM was installed with: seal, the one with Secure
	#      Boot, starts in setup mode, ready for your keys, and every install
	#      from 6 December 2026 on gets it; plain, without Secure Boot, stays
	#      for a VM installed before, since its chip pairing counts the
	#      firmware's Secure Boot state (PCR 7) and the seal one would stop
	#      the PIN opening its disk
if [[ -f "$DIR/firmware" ]]; then
	FIRMWARE="$(< "$DIR/firmware")"
elif [[ -f "$DIR/vars.fd" ]]; then
	FIRMWARE=plain
else
	FIRMWARE=seal
fi
[[ "$FIRMWARE" == seal || "$FIRMWARE" == plain ]] || die "Unknown firmware in $DIR/firmware: $FIRMWARE"

	# Ai - which machine this VM stands in for: pc, two disks and the backup
	#      disk, or laptop, one disk on USB as the laptop's external SSD is
	#      run --laptop marks the folder, so open, again and probe agree
KIND=pc
[[ -f "$DIR/machine" ]] && KIND="$(< "$DIR/machine")"
[[ "$KIND" == pc || "$KIND" == laptop ]] || die "Unknown machine in $DIR/machine: $KIND"

	# Ai - an install that has to fail is only ever tried over kept files
(( ! WRONGPASS )) || [[ "$CMD" == reinstall ]] || die "--wrong-pass goes with: vm-test.sh reinstall"

	# Ai - a reinstall keeps the home and the answers in it, so the desktop
	#      can only be chosen for a fresh one
(( ! DREAM )) || [[ "$CMD" == run ]] || die "--dream goes with: vm-test.sh run"


#    Parts

need_tools() {
	local t missing=""
	for t in qemu-system-x86_64 qemu-img swtpm bsdtar python3 tar; do
		command -v "$t" > /dev/null 2>&1 || missing+=" $t"
	done
	[[ -z "$missing" ]] || die "Missing tools:$missing
  On Arch:  sudo pacman -S qemu-full swtpm libarchive python"

	[[ -r /dev/kvm && -w /dev/kvm ]] || die "No access to /dev/kvm, the VM would be far too slow."

	OVMF_CODE=""
	local c
	if [[ "$FIRMWARE" == seal ]]; then
		c=/usr/share/edk2/x64/OVMF_CODE.secboot.4m.fd
		[[ -f "$c" ]] && OVMF_CODE="$c"
		OVMF_VARS=/usr/share/edk2/x64/OVMF_VARS.4m.fd
	else
		for c in /usr/share/edk2/x64/OVMF_CODE.4m.fd /usr/share/edk2-ovmf/x64/OVMF_CODE.fd /usr/share/OVMF/OVMF_CODE.fd; do
			[[ -f "$c" ]] && { OVMF_CODE="$c"; break; }
		done
		OVMF_VARS="${OVMF_CODE/CODE/VARS}"
	fi
	[[ -n "$OVMF_CODE" ]] || die "No UEFI firmware found. On Arch:  sudo pacman -S edk2-ovmf"
	[[ -f "$OVMF_VARS" ]] || die "Firmware settings file missing: $OVMF_VARS"
}

find_iso() {
	[[ -n "$ISO" ]] && { [[ -r "$ISO" ]] || die "Cannot read $ISO"; return 0; }
	local f
	for f in "$DIR"/archlinux-*.iso "$HOME"/Downloads/archlinux-*.iso \
		"$HOME"/firelink/vm-storage/iso/archlinux-*.iso /var/lib/libvirt/images/archlinux-*.iso; do
		[[ -r "$f" ]] && { ISO="$f"; return 0; }
	done
	die "No Arch install ISO found.
  Download archlinux-x86_64.iso from https://archlinux.org/download/ and check
  it as that page describes, then:  vm-test.sh run --iso /path/to/archlinux-x86_64.iso"
}

mon() {
	python3 - "$DIR/mon.sock" "$1" << 'PYEOF' 2>/dev/null
import socket, sys, time
s = socket.socket(socket.AF_UNIX)
s.settimeout(5)
s.connect(sys.argv[1])
time.sleep(0.3)
s.sendall((sys.argv[2] + "\n").encode())
time.sleep(0.7)
PYEOF
}

alive() { [[ -f "$DIR/qemu.pid" ]] && kill -0 "$(cat "$DIR/qemu.pid")" 2>/dev/null; }


## PIN

	# Ai - the installed VM asks for the PIN at every start, on the screen and
	#      down the serial line, and nobody is there to type it
	#      the serial line is a socket that also writes the log, so this side
	#      can watch the log for the question and type the answer back
	#      only test values from the answers file, never anything of yours
answer() { sed -n "s/^$1=//p" "$ANSWERS" | tail -n1 | sed 's/^"\(.*\)"$/\1/'; }

serial_args() {
	local log=$1
	rm -f "$DIR/serial.sock"
	SARGS=(
		-chardev "socket,id=ser0,path=$DIR/serial.sock,server=on,wait=off,logfile=$log,logappend=off"
		-serial chardev:ser0
	)
}

serial_send() {
	python3 - "$DIR/serial.sock" "$1" << 'PYEOF' 2>/dev/null
import socket, sys, time
s = socket.socket(socket.AF_UNIX)
s.settimeout(5)
s.connect(sys.argv[1])
time.sleep(0.3)
s.sendall((sys.argv[2] + "\r").encode())
time.sleep(0.5)
s.close()
PYEOF
}

	# Ai - one wrong PIN first, when asked, to prove the chip refuses it
	#      every question answered goes into pin.txt, so the report shows
	#      exactly how the disk was opened at each start
feed_pin() {
	local log=$1 wrong=${2:-0}
	local pin pass seen_pin=0 seen_pass=0 n
	pin="$(answer AUTO_PIN)"
	pass="$(answer AUTO_PASS)"
	: > "$DIR/pin.txt"
	while alive; do
		if [[ -f "$log" ]]; then
			n="$(grep -aoE 'Please enter (TPM2|LUKS2 token) PIN' "$log" | wc -l)"
			if (( n > seen_pin )); then
				seen_pin=$n
				sleep 1
				if (( wrong )); then
					wrong=0
					serial_send "00000000"
					printf 'start asked the PIN, typed a wrong one\n' >> "$DIR/pin.txt"
				else
					serial_send "$pin"
					printf 'start asked the PIN, typed the test PIN\n' >> "$DIR/pin.txt"
				fi
			fi
			n="$(grep -aoi 'Please enter passphrase for disk' "$log" | wc -l)"
			if (( n > seen_pass )); then
				seen_pass=$n
				sleep 1
				serial_send "$pass"
				printf 'start asked the SPARE PASSPHRASE, typed it\n' >> "$DIR/pin.txt"
			fi
		fi
		sleep 2
	done
}

start_feeder() {
	feed_pin "$@" &
	echo $! > "$DIR/feed.pid"
}

start_tpm() {
	if [[ -f "$DIR/tpm.pid" ]] && kill -0 "$(cat "$DIR/tpm.pid")" 2>/dev/null; then
		return 0
	fi
	mkdir -p "$DIR/tpm"
	rm -f "$DIR/tpm.sock"
	swtpm socket --tpm2 --tpmstate "dir=$DIR/tpm" \
		--ctrl "type=unixio,path=$DIR/tpm.sock" \
		--daemon --pid "file=$DIR/tpm.pid" || die "The virtual TPM chip did not start."
}

stop_all() {
	if alive; then
		mon system_powerdown
		for _ in $(seq 1 30); do alive || break; sleep 1; done
		alive && kill "$(cat "$DIR/qemu.pid")" 2>/dev/null
	fi
	[[ -f "$DIR/tpm.pid" ]] && kill "$(cat "$DIR/tpm.pid")" 2>/dev/null
	[[ -f "$DIR/http.pid" ]] && kill "$(cat "$DIR/http.pid")" 2>/dev/null
	[[ -f "$DIR/feed.pid" ]] && kill "$(cat "$DIR/feed.pid")" 2>/dev/null
	rm -f "$DIR/qemu.pid" "$DIR/tpm.pid" "$DIR/http.pid" "$DIR/feed.pid" "$DIR/mon.sock" "$DIR/serial.sock"
}

	# Ai - one place builds the machine, so the install boot, the test boot
	#      and the look around boot are the same hardware
	# Ai - the render node of the card a screen is plugged into, the same pick
	#      as dream-vm.sh's; the first render node if no screen is found
render_node() {
	local s dev
	RENDER=""
	for s in /sys/class/drm/card*-*; do
		[[ "$(cat "$s/status" 2> /dev/null)" == connected ]] || continue
		s="${s##*/}"
		dev="$(basename "$(readlink -f "/sys/class/drm/${s%%-*}/device")")"
		[[ -e "/dev/dri/by-path/pci-$dev-render" ]] && { RENDER="/dev/dri/by-path/pci-$dev-render"; return 0; }
	done
	for s in /dev/dri/renderD*; do
		[[ -e "$s" ]] && { RENDER="$s"; return 0; }
	done
	return 1
}

qemu_args() {
	local display=$1
		# Ai - a third disk stands in for the backup HDD inside the PC, blank
		#      until a test formats it, and the install never touches it, it
		#      takes the first two disks by name
	if [[ "$KIND" == pc ]]; then
		[[ -f "$DIR/backup.qcow2" ]] || qemu-img create -q -f qcow2 "$DIR/backup.qcow2" "$DISK" \
			|| die "Could not make the backup disk."
	fi
	local machine=q35
		# Ai - the seal firmware keeps its settings out of the system's reach
		#      with SMM, a locked mode of the processor, which q35 has
	[[ "$FIRMWARE" == seal ]] && machine=q35,smm=on
	QARGS=(
		-name rebuild-vm-test
		-enable-kvm -machine "$machine" -cpu host -smp "$CPUS" -m "$RAM"
		-drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE"
		-drive "if=pflash,format=raw,file=$DIR/vars.fd"
		-netdev "user,id=n0" -device "virtio-net-pci,netdev=n0"
		-chardev "socket,id=chrtpm,path=$DIR/tpm.sock"
		-tpmdev "emulator,id=tpm0,chardev=chrtpm" -device "tpm-tis,tpmdev=tpm0"
		-device virtio-rng-pci
		-monitor "unix:$DIR/mon.sock,server,nowait"
		-pidfile "$DIR/qemu.pid"
	)
	[[ "$FIRMWARE" == seal ]] && QARGS+=(-global "driver=cfi.pflash01,property=secure,value=on")
		# Ai - the laptop's SSD is a USB disk, and so is the test's; the plain
		#      kind, because the VM's firmware can't start from a UAS one
	if [[ "$KIND" == laptop ]]; then
		QARGS+=(
			-device "qemu-xhci,id=usbssd"
			-drive "file=$DIR/system.qcow2,if=none,id=ssd,discard=unmap"
			-device "usb-storage,bus=usbssd.0,drive=ssd"
		)
	else
		QARGS+=(
			-drive "file=$DIR/system.qcow2,if=virtio,discard=unmap"
			-drive "file=$DIR/data.qcow2,if=virtio,discard=unmap"
			-drive "file=$DIR/backup.qcow2,if=virtio,discard=unmap"
		)
	fi
		# Ai - edid off in a window, or the VM copies the window's shape, and a
		#      tiling desktop squeezing the window into a column switched the
		#      VM screen off, so the PIN question at start could not be seen
		# Ai - VM_HEADLESS_GL=1 gives a VM with no window the 3D card that
		#      virt-manager gives the everyday VMs, drawn on the graphics card
		#      your screens hang on; Sunshine needs it to see the VM's screen
	case "$display" in
		none)
			if [[ "${VM_HEADLESS_GL:-0}" == 1 ]] && render_node; then
				QARGS+=(-display "egl-headless,rendernode=$RENDER" -device virtio-vga-gl)
			else
				QARGS+=(-display none -device virtio-vga)
			fi ;;
		window)
			if (( GL )); then
				QARGS+=(-display "gtk,gl=on,grab-on-hover=on" -device "virtio-vga-gl,edid=off,xres=1280,yres=800")
			else
				QARGS+=(-display "gtk,grab-on-hover=on" -device "virtio-vga,edid=off,xres=1280,yres=800")
			fi
			QARGS+=(-device qemu-xhci -device usb-tablet -audiodev "none,id=a0") ;;
	esac
}

	# Ai - prints new lines of the VM log until a marker shows or time runs out
	#      1 marker seen, 2 the VM stopped first, 3 out of time
	# Ai - a run that goes quiet gets a line every 5 minutes, naming the last
	#      thing it said, so a stall shows while it happens and not hours later
follow_until() {
	local log=$1 marker=$2 minutes=$3 early=${4:-}
	local shown=0 total end early_end new last="" heard told
	end=$(( $(date +%s) + minutes * 60 ))
	heard=$(date +%s)
	told=$heard
	early_end=$(( $(date +%s) + 600 ))
	while true; do
		if [[ -f "$log" ]]; then
			total="$(wc -l < "$log")"
			if (( total > shown )); then
				new="$(sed -n "$(( shown + 1 )),${total}p" "$log" | tr -d '\r' | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g' | grep -av '^\s*$' \
					| grep -avE '^\[ *[0-9]+\.[0-9]+\] |^\[  OK  \] |^ +(Starting|Stopping|Mounting|Unmounting|Activating|Finished|Reached) ' | cut -c1-160)"
				shown=$total
				if [[ -n "$new" ]]; then
					printf '%s\n' "$new"
					last="${new##*$'\n'}"
					heard=$(date +%s)
					told=$heard
				fi
			fi
			grep -aq "$marker" "$log" && return 0
			if [[ -n "$early" ]] && (( $(date +%s) > early_end )) && ! grep -aq "$early" "$log"; then
				return 4
			fi
		fi
		alive || { sleep 1; grep -aq "$marker" "$log" 2>/dev/null && return 0; return 2; }
		(( $(date +%s) > end )) && return 3
		if (( $(date +%s) - told >= 300 )); then
			told=$(date +%s)
			printf '  .. nothing new for %s min, last line: %s\n' \
				"$(( (told - heard) / 60 ))" "${last:-none yet}"
		fi
		sleep 3
	done
}


#    Run

	# Ai - a reinstall blanks the VM's firmware settings, and marks the VM as
	#      seal; when it stops before anything was erased, the old system is
	#      whole and needs both back, or its PIN would no longer open the disk
	#      a saved copy is never overwritten, it can be the only good one
save_firmware() {
	[[ -f "$DIR/vars-before.fd" ]] && return 0
	cp "$DIR/vars.fd" "$DIR/vars-before.fd"
	if [[ -f "$DIR/firmware" ]]; then cp "$DIR/firmware" "$DIR/firmware-before"; else printf 'plain\n' > "$DIR/firmware-before"; fi
}

	# Ai - Ctrl+C ends this script, not the VM: it would go on and erase a
	#      second after "nothing was erased"; so it is held still first, and
	#      then either stopped for good or left to finish
	#      once the erasing began, the saved settings belong to a system that
	#      is gone, and go too, or the next refused reinstall would put them
	#      over good ones
restore_firmware() {
	local pid=""
	[[ -f "$DIR/vars-before.fd" ]] || return 0
	if alive; then
		pid="$(cat "$DIR/qemu.pid")"
		kill -STOP "$pid"
		sleep 0.5
	fi
	if grep -aqE 'wipe system disk|wipe ssd|remake the system parts' "$DIR/serial-1.log" 2> /dev/null; then
		rm -f "$DIR/vars-before.fd" "$DIR/firmware-before"
		[[ -n "$pid" ]] && kill -CONT "$pid"
		return 0
	fi
	if [[ -n "$pid" ]]; then
		kill -KILL "$pid"
		while alive; do sleep 0.2; done
		[[ -f "$DIR/http.pid" ]] && kill "$(cat "$DIR/http.pid")" 2>/dev/null
		rm -f "$DIR/http.pid"
	fi
	mv "$DIR/vars-before.fd" "$DIR/vars.fd"
	mv "$DIR/firmware-before" "$DIR/firmware"
	say "Nothing was erased, the old system has its firmware settings back."
}

cmd_run() {
	if (( KEEPFILES )); then
			# Ai - a VM started from virt-manager is not in our own notes,
			#      but it holds its disk, and then this can't read it
		[[ -f "$DIR/system.qcow2" ]] || die "No earlier install to reinstall over. Run: vm-test.sh run"
		qemu-img info "$DIR/system.qcow2" > /dev/null 2>&1 || die "This VM's disk is in use, shut the VM down first."
	fi

		# Ai - a fresh install always takes the seal firmware
	FIRMWARE=seal
	need_tools
	if [[ -n "$STICK" ]]; then
		[[ -r "$STICK" ]] || die "Cannot read the stick image $STICK"
		ISO="$STICK"
	else
		find_iso
	fi
	[[ -r "$ANSWERS" ]] || die "Answers file missing: $ANSWERS"

	alive && die "A test VM is already running.  vm-test.sh stop"

	say "Test folder: $DIR"
	say "Install ISO: $ISO"

	stop_all
	(( KEEPFILES )) || rm -rf "$DIR/tpm"
	rm -rf "$DIR/www" "$DIR"/serial-*.log "$DIR/report.txt" "$DIR/problems.txt" "$DIR/pin.txt"
	mkdir -p "$DIR/www"

		# Ai - blank disks every run, a test that starts from leftovers proves nothing
		#      the laptop's one disk is 400G, so the system part is a quarter of
		#      it, 100 GiB, and not the 64 GiB floor; qcow2 grows only as written
		#      reinstall is the other test: an install over the last
		#      run's disks that has to leave the files alone; its firmware
		#      goes back to setup mode, as Secure Boot is turned off on a
		#      real PC to start the ISO
	(( KEEPFILES )) || rm -f "$DIR/system.qcow2" "$DIR/data.qcow2" "$DIR/backup.qcow2" \
		"$DIR/vars-before.fd" "$DIR/firmware-before"
	if (( KEEPFILES )); then
		KIND="$(cat "$DIR/machine" 2>/dev/null || echo pc)"
		save_firmware
		trap restore_firmware EXIT
	elif (( LAPTOP )); then
		KIND=laptop
		qemu-img create -q -f qcow2 "$DIR/system.qcow2" "${VM_DISK:-400G}" || die "Could not make the laptop's disk."
	else
		KIND=pc
		qemu-img create -q -f qcow2 "$DIR/system.qcow2" "$DISK" || die "Could not make the system disk."
		qemu-img create -q -f qcow2 "$DIR/data.qcow2"   "$DISK" || die "Could not make the data disk."
	fi
	printf '%s\n' "$KIND" > "$DIR/machine"
	cp "$OVMF_VARS" "$DIR/vars.fd"
	chmod u+w "$DIR/vars.fd"
		# Ai - the blank settings file stays beside it: copying it over vars.fd
		#      puts the VM back in setup mode, with no keys
	cp "$OVMF_VARS" "$DIR/vars-blank.fd"
	printf '%s\n' "$FIRMWARE" > "$DIR/firmware"

		# Ai - the ISO's own kernel is started directly, so the boot line can
		#      carry script=, which the Arch ISO runs by itself once it is up
		#      the stick starts as a real machine starts it, so it gets its
		#      script over fw_cfg instead, which its menu looks for
	local opts=""
	if [[ -z "$STICK" ]]; then
		bsdtar -xf "$ISO" -C "$DIR" arch/boot/x86_64/vmlinuz-linux arch/boot/x86_64/initramfs-linux.img \
			|| die "Could not read the kernel out of the ISO."
		opts="$(bsdtar -xOf "$ISO" 'loader/entries/01-archiso*linux.conf' 2>/dev/null | sed -n 's/^options *//p' | head -n1)"
		[[ -n "$opts" ]] || die "Could not read the boot line out of the ISO."
	fi

		# Ai - the repo as it is on disk now, uncommitted edits included, so
		#      what is tested is what you are looking at
	tar -C "$REPO" --exclude=.git -cf "$DIR/www/repo.tar" . || die "Could not pack the repo."

	cp "$ANSWERS" "$DIR/www/answers.conf"
	[[ -n "$DESKTOPS" ]] && { sed -i '/^WANT_DESKTOPS=/d' "$DIR/www/answers.conf"; printf 'WANT_DESKTOPS=%q\n' "$DESKTOPS" >> "$DIR/www/answers.conf"; }
		# Ai - the desktop question, answered: Dream alone; without --dream the
		#      answers name none, which the install takes for HyDE
	(( DREAM )) && { sed -i '/^WANT_HYDE=/d; /^WANT_DREAM=/d' "$DIR/www/answers.conf"; printf 'WANT_HYDE=no\nWANT_DREAM=yes\n' >> "$DIR/www/answers.conf"; }
	sed -i '/^MACHINE=/d' "$DIR/www/answers.conf"
	printf 'MACHINE=%s\n' "$KIND" >> "$DIR/www/answers.conf"
	(( KEEPFILES )) && printf 'AUTO_KEEP=yes\n' >> "$DIR/www/answers.conf"
		# Ai - with a passphrase that is not the old one, the install has to
		#      stop with nothing erased, and the old system still starts
	(( WRONGPASS )) && printf 'AUTO_PASS=%s\n' not-the-old-one >> "$DIR/www/answers.conf"

	local port
	port="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')"

	cat > "$DIR/www/auto.sh" << AUTOEOF
#!/usr/bin/env bash
exec > /dev/ttyS0 2>&1
if [[ -f /root/rebuild/scripts/iso.sh ]]; then
	printf '\n=== REBUILD VM: scripts from the stick ===\n'
	bash /root/rebuild/scripts/stick-check.sh
	if [[ -z "\$(findmnt -no SOURCE /run/archiso/bootmnt)" ]]; then
		printf '\n=== REBUILD VM: stick released ===\n'
		sleep 15
	else
		printf '\n=== REBUILD VM: stick in use ===\n'
	fi
else
	mkdir -p /root/rebuild
	curl -fsS http://10.0.2.2:$port/repo.tar | tar -x -C /root/rebuild
fi
printf '\n=== REBUILD VM: install started ===\n'
for _ in \$(seq 1 60); do
	curl -fsS http://10.0.2.2:$port/answers.conf -o /root/.install-config && break
	sleep 2
done
chmod 600 /root/.install-config
	# Ai - the stick and the laptop's disk are both on USB, and whichever is
	#      found first is sda, so the disk is looked up: the one that is fixed
if grep -qx MACHINE=laptop /root/.install-config; then
	disk="\$(lsblk -dnpo NAME,TYPE,RM | awk '\$2 == "disk" && \$3 == 0 && \$1 ~ /^.dev.sd/ {print \$1}')"
	[[ -b "\$disk" ]] && printf 'AUTO_LAPTOP_DISK=%s\n' "\$disk" >> /root/.install-config
fi
export REBUILD_AUTO=1 TERM=dumb
bash /root/rebuild/scripts/iso.sh
rc=\$?
printf '\n=== REBUILD VM: ISO DONE rc=%s ===\n' "\$rc"
sync
sleep 2
poweroff
AUTOEOF

	( cd "$DIR/www" && exec python3 -m http.server "$port" --bind 127.0.0.1 > "$DIR/http.log" 2>&1 ) &
	echo $! > "$DIR/http.pid"

	start_tpm


	## Install

	say "Part 1 of 2: installing from the ISO onto blank disks (up to $ISO_LIMIT minutes)"

	qemu_args none
	if [[ -n "$STICK" ]]; then
		qemu-system-x86_64 "${QARGS[@]}" -no-reboot \
			-device "qemu-xhci,id=stickbus" \
			-drive "if=none,id=stick,format=raw,readonly=on,file=$STICK" \
			-device "usb-storage,bus=stickbus.0,drive=stick,id=stickdev,removable=on,bootindex=0" \
			-fw_cfg "name=opt/rebuild/auto,file=$DIR/www/auto.sh" \
			-serial "file:$DIR/serial-1.log" -daemonize || die "The VM did not start."
			# Ai - a laptop with one port swaps the stick for its SSD once the
			#      stick has copied itself in; the test pulls it out the same way
		follow_until "$DIR/serial-1.log" "REBUILD VM: stick " 10 > /dev/null
		if grep -aq "REBUILD VM: stick released" "$DIR/serial-1.log"; then
			mon "device_del stickdev"
			say "The stick copied itself into memory and was pulled out"
		else
			say "The stick did NOT copy itself into memory; it stays in"
		fi
	else
		qemu-system-x86_64 "${QARGS[@]}" \
			-cdrom "$ISO" -no-reboot \
			-kernel "$DIR/arch/boot/x86_64/vmlinuz-linux" \
			-initrd "$DIR/arch/boot/x86_64/initramfs-linux.img" \
			-append "$opts script=http://10.0.2.2:$port/auto.sh" \
			-serial "file:$DIR/serial-1.log" -daemonize || die "The VM did not start."
	fi

	follow_until "$DIR/serial-1.log" "ISO DONE rc=" "$ISO_LIMIT" "REBUILD VM: install started"
	local rc=$?

	kill "$(cat "$DIR/http.pid")" 2>/dev/null
	rm -f "$DIR/http.pid"

	case "$rc" in
		3) stop_all; die "Part 1 ran out of time. Log: $DIR/serial-1.log" ;;
		4) stop_all; die "The ISO never started the install script. Log: $DIR/serial-1.log" ;;
	esac

	if (( WRONGPASS )); then
		stop_all
		grep -aq "ISO DONE rc=0" "$DIR/serial-1.log" && die "It installed with a wrong passphrase. Log: $DIR/serial-1.log"
		grep -aq "does not open the kept files, nothing was erased" "$DIR/serial-1.log" \
			|| die "It stopped, but not at the passphrase. Log: $DIR/serial-1.log"
		say "Refused, as it should be. Now prove the old system still starts: vm-test.sh probe FILE"
		return 0
	fi

	grep -aq "ISO DONE rc=0" "$DIR/serial-1.log" || { stop_all; die "The disk install failed. Log: $DIR/serial-1.log"; }

	trap - EXIT
	rm -f "$DIR/vars-before.fd" "$DIR/firmware-before"

	for _ in $(seq 1 60); do alive || break; sleep 1; done
	alive && kill "$(cat "$DIR/qemu.pid")" 2>/dev/null
	rm -f "$DIR/qemu.pid"
	[[ -f "$DIR/tpm.pid" ]] && kill "$(cat "$DIR/tpm.pid")" 2>/dev/null
	rm -f "$DIR/tpm.pid"
	sleep 1


	run_stages
}

	# Ai - the repo is served to the VM for the whole of part 2, vm-guest.sh
	#      takes a fresh copy at each boot
serve_repo() {
	mkdir -p "$DIR/www"
	tar -C "$REPO" --exclude=.git -cf "$DIR/www/repo.tar" . || die "Could not pack the repo."
	rm -f "$DIR/www/again" "$DIR/www/firstboot" "$DIR/www/until"
	[[ -n "$UNTIL" ]] && printf '%s' "$UNTIL" > "$DIR/www/until"
	[[ "${1:-}" == again ]] && date +%s > "$DIR/www/again"
	(( FIRSTBOOT )) && date +%s > "$DIR/www/firstboot"
	( cd "$DIR/www" && exec python3 -m http.server 8377 --bind 127.0.0.1 > "$DIR/http.log" 2>&1 ) &
	echo $! > "$DIR/http.pid"
}

cmd_again() {
	need_tools
	[[ -f "$DIR/system.qcow2" ]] || die "Nothing installed yet. Run: vm-test.sh run"
	alive && die "The test VM is already running.  vm-test.sh stop"
	stop_all
	[[ -f "$DIR/serial-2.log" ]] && mv "$DIR/serial-2.log" "$DIR/serial-2-$(date +%H%M%S).log"
	run_stages again
}

cmd_probe() {
	local file=$1
	need_tools
	[[ -r "$file" ]] || die "Give a script file to run inside the VM."
	[[ -f "$DIR/system.qcow2" ]] || die "Nothing installed yet. Run: vm-test.sh run"
	alive && die "The test VM is already running.  vm-test.sh stop"
	stop_all
	serve_repo
	cp "$file" "$DIR/www/probe.sh"
	start_tpm
	qemu_args none
	rm -f "$DIR/serial-probe.log"
	serial_args "$DIR/serial-probe.log"
	qemu-system-x86_64 "${QARGS[@]}" "${SARGS[@]}" -daemonize || die "The VM did not start."
	start_feeder "$DIR/serial-probe.log" "$WRONG_PIN"
	follow_until "$DIR/serial-probe.log" "REBUILD VM: PROBE END" 15 > /dev/null
	tr -d '\r' < "$DIR/serial-probe.log" | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g' \
		| awk '/REBUILD VM: PROBE START/ {on=1; next} /REBUILD VM: PROBE END/ {on=0} on'
	rm -f "$DIR/www/probe.sh"
	(( KEEP )) || stop_all
}

run_stages() {
	local rc

	if [[ -n "$UNTIL" ]]; then
		say "Part 2 of 2: starting the installed system and running the stages up to $UNTIL (up to $RUN_LIMIT minutes)"
	else
		say "Part 2 of 2: starting the installed system and running every stage (up to $RUN_LIMIT minutes)"
	fi

	serve_repo "${1:-}"
	start_tpm
	qemu_args none
	serial_args "$DIR/serial-2.log"
	qemu-system-x86_64 "${QARGS[@]}" "${SARGS[@]}" -daemonize || die "The installed VM did not start."

		# Ai - the very first start after the install gets one wrong PIN first
	local wrong=0
		#      only on a fresh install, the chip locks after a few wrong PINs
		#      and a VM restarted again and again would add one each time
	[[ "${1:-}" != again ]] && wrong=1
	start_feeder "$DIR/serial-2.log" "$wrong"

	follow_until "$DIR/serial-2.log" "REBUILD VM: DONE" "$RUN_LIMIT" "REBUILD VM: boot"
	rc=$?

	case "$rc" in
		2) die "The VM switched off before finishing. Log: $DIR/serial-2.log" ;;
		3) die "Part 2 ran out of time, the VM is still running.
  Log: $DIR/serial-2.log     Look inside: vm-test.sh shot" ;;
		4) [[ -s "$DIR/pin.txt" ]] && sed 's/^/  /' "$DIR/pin.txt"
		   die "The installed system never reached the test runner (boot or disk unlock failed).
  Look at its screen: vm-test.sh shot" ;;
	esac

	cmd_extract

	if (( KEEP )); then
		say "The VM is still running. Switch it off with: vm-test.sh stop"
	else
		stop_all
	fi

	cmd_report
	say "Look around inside it:  vm-test.sh open     (user and password are in $ANSWERS)"
	printf '\n'
	passed
}

	# Ai - this script's own exit code says whether the test passed: every
	#      stage finished, the chip opened the disk, and the report calls
	#      nothing wrong
	#      a run told to stop early leaves things out on purpose, a firewall
	#      say, and there the report's [ bad] lines don't count
passed() {
	local end bad='( bad|FAIL)'
	if [[ -n "$UNTIL" ]] || (( FIRSTBOOT )); then bad='FAIL'; fi
	end="$(grep -a 'REBUILD VM: DONE' "$DIR/serial-2.log" 2>/dev/null | tail -n1)"
	if ! grep -qE 'stages=(0 |firstboot fails=0([^0-9]|$))' <<< "$end"; then
		say "NOT PASSED: a stage did not finish, see the problems above."
		return 1
	fi
	if (( CHIP_SHUT )); then
		say "NOT PASSED: the chip did not open the disk."
		return 1
	fi
	if grep -qE "^ *\\[$bad\\]" "$DIR/report.txt"; then
		say "NOT PASSED: the report calls something wrong, see its lines above."
		return 1
	fi
}

cmd_extract() {
	local log="$DIR/serial-2.log"
	[[ -f "$log" ]] || return 1
	tr -d '\r' < "$log" | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g' \
		| awk '/REBUILD VM: REPORT START/ {on=1; next} /REBUILD VM: REPORT END/ {on=0} on' > "$DIR/report.txt"
	tr -d '\r' < "$log" | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g' \
		| awk '/REBUILD VM: PROBLEMS START/ {on=1; next} /REBUILD VM: PROBLEMS END/ {on=0} on' > "$DIR/problems.txt"
}

CHIP_SHUT=0
cmd_report() {
	[[ -s "$DIR/report.txt" ]] || die "No report yet. Run: vm-test.sh run"
	if [[ -s "$DIR/pin.txt" ]]; then
		printf '\nHow the disk was opened at each start\n=====================================\n\n'
		sed 's/^/  /' "$DIR/pin.txt"
		printf '\n'
			# Ai - the spare passphrase at start means the chip did not open it,
			#      except once in a run that turned the seal on: the seal changes
			#      how the PC starts, the chip stays shut at the next start, and
			#      30-security pairs it again
		local spare sealed=0
		spare="$(grep -c 'SPARE PASSPHRASE' "$DIR/pin.txt")"
		if grep -aqE '\[ok\] +turn the seal on' < <(tr -d '\r' 2> /dev/null < "$DIR/serial-2.log" | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g'); then
			sealed=1
		fi
		if (( spare == 0 )); then
			printf '  [ok  ] the chip and PIN opened the disk at every start\n\n'
		elif (( sealed && spare == 1 )); then
			printf '  [ok  ] the seal went on in this run, so one start needed the spare passphrase, as expected\n\n'
		else
			CHIP_SHUT=1
			printf '  [FAIL] the chip did not open the disk, the spare passphrase was needed\n'
			printf '         (after several wrong PINs the chip locks for a while, a fresh run resets it)\n\n'
		fi
	fi
	cat "$DIR/report.txt"
	if [[ -s "$DIR/problems.txt" ]]; then
		printf '\n\nStages that reported a problem\n==============================\n\n'
		cat "$DIR/problems.txt"
	fi
	say "Report file:  $DIR/report.txt"
	grep -a 'REBUILD VM: DONE' "$DIR/serial-2.log" 2>/dev/null | tail -n1 | tr -d '\r' | sed 's/^/  /'
}


#    Open

cmd_open() {
	need_tools
	[[ -f "$DIR/system.qcow2" ]] || die "Nothing installed yet. Run: vm-test.sh run"
	alive && die "The test VM is already running.  vm-test.sh stop"
	stop_all
		# Ai - the VM takes a fresh copy of the repo as it starts
	serve_repo
	start_tpm
	qemu_args window
	say "Opening the VM in a window. Close the window or run vm-test.sh stop to end."
	say "If the screen stays black, try: vm-test.sh open --no-gl"
	say "Keys go to the VM while the pointer is over it. Ctrl+Alt+G gives them back to your desktop."
	say "At start it asks the PIN: $(answer AUTO_PIN)   Log in as $(answer USERNAME) with the same PIN."
	say "The admin password, for sudo and pop up windows: $(answer AUTO_ADMIN)"
	qemu-system-x86_64 "${QARGS[@]}" -serial "file:$DIR/serial-open.log" -daemonize || die "The VM did not start."
		# Ai - closing the window ends the VM, but the copy server ran on, so a
		#      later start of the everyday VM from virt-manager took that old
		#      copy (8 December 2026); this waits for the VM to end, then stops
		#      the server and the chip, as vm-test.sh stop does
	setsid -f bash -c 'while kill -0 "$(cat "$1/qemu.pid" 2> /dev/null)" 2> /dev/null; do sleep 5; done
		for f in http tpm; do
			[[ -f "$1/$f.pid" ]] && kill "$(cat "$1/$f.pid")" 2> /dev/null
			rm -f "$1/$f.pid"
		done' reap "$DIR" > /dev/null 2>&1 < /dev/null
}

cmd_shot() {
	alive || die "The VM is not running."
	local out
	out="$DIR/screen-$(date +%H%M%S).ppm"
	mon "screendump $out"
	sleep 1
	[[ -s "$out" ]] || die "No picture came back."
	if command -v magick > /dev/null 2>&1; then
		magick "$out" "${out%.ppm}.png" && rm -f "$out" && out="${out%.ppm}.png"
	fi
	say "Saved $out"
}

cmd_log() {
	local f
	# shellcheck disable=SC2012  # our own log names, newest first
	f="$(ls -t "$DIR"/serial-*.log 2>/dev/null | head -n1)"
	[[ -n "$f" ]] || die "No log yet."
	tail -n 40 -f "$f"
}


## Stream

	# Ai - nothing outside this PC reaches the VM: its network is QEMU's own,
	#      behind this PC, so stream on asks QEMU to pass Sunshine's streaming
	#      ports from this PC to the VM; Moonlight on the laptop connects to
	#      this PC's address and lands in the VM
	#      the same ports as Sunshine's door in Gufw; its settings page, 47990,
	#      stays inside the VM
	#      only on this PC's address at home, not on every address it has:
	#      Tailscale lets its own network past the firewall, so a port on every
	#      address would answer the whole tailnet; STREAM_ADDR picks another,
	#      127.0.0.1 for a second test VM on this PC, which reaches this PC
	#      there
	#      while virt-manager runs the VM its monitor is reached through
	#      libvirt, which dream-vm.sh names; while this script runs it, through
	#      the monitor socket in its folder
	#      the ports last until stream off or the VM switches off; a restart
	#      from inside the VM keeps them, it is the same QEMU
	#      source: QEMU's own help, hostfwd_add and hostfwd_remove (QEMU 11.2);
	#      the list's columns from libslirp 4.9.8
STREAM_PORTS=(tcp:47984 tcp:47989 tcp:48010 udp:47998 udp:47999 udp:48000)

by_virsh() {
	[[ -n "${REBUILD_VIRSH_NAME:-}" ]] \
		&& [[ "$(virsh -c qemu:///session domstate "$REBUILD_VIRSH_NAME" 2> /dev/null)" == running ]]
}

	# Ai - asks the VM's monitor one thing and prints its answer; fails when
	#      the monitor gives none
ask() {
	if by_virsh; then
		virsh -c qemu:///session qemu-monitor-command "$REBUILD_VIRSH_NAME" --hmp "$1" 2>&1 | tr -d '\r'
		return "${PIPESTATUS[0]}"
	fi
	python3 -I - "$DIR/mon.sock" "$1" << 'PYEOF' 2>&1
import re, socket, sys
s = socket.socket(socket.AF_UNIX)
s.settimeout(5)
s.connect(sys.argv[1])
buf = b""
def prompt():
    global buf
    while b"(qemu) " not in buf:
        d = s.recv(4096)
        if not d:
            break
        buf += d
prompt()
buf = b""
s.sendall((sys.argv[2] + "\n").encode())
prompt()
t = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", buf.decode(errors="replace")).replace("\r", "")
print("\n".join(t.rsplit("(qemu) ", 1)[0].split("\n")[1:]).strip())
PYEOF
}

	# Ai - where a port of this PC leads into this VM, from the VM's own list,
	#      whose columns are the protocol, a number, this PC's address (* for
	#      every one) and the port; prints the address, fails when it leads
	#      nowhere
fwd_addr() {   # TCP or UDP, port
	[[ "$FWDS" =~ (^|$'\n')[[:space:]]*$1\[HOST_FORWARD\][[:space:]]+-?[0-9]+[[:space:]]+([^[:space:]]+)[[:space:]]+$2[[:space:]] ]] \
		|| return 1
	printf '%s\n' "${BASH_REMATCH[2]}"
}

	# Ai - this PC's address at home with its network's size, not the VPN's,
	#      a VM bridge's or a container's
home_cidr() {
	ip -4 -br addr show scope global 2> /dev/null \
		| awk '$1 !~ /^(wg|tun|tailscale|docker|virbr|br-|veth|podman|lo)/ && $3 { print $3; exit }'
}

	# Ai - this PC's own firewall: Gufw's door once the PC runs this install;
	#      until then plain ufw, two lines to open the ports to the home
	#      network only, and the same two to close them
pc_door() {   # open or close, the home network
	local d=""
	if command -v gufw > /dev/null; then
		if [[ "$1" == open ]]; then
			printf '  On this PC:     the same door in this PC'"'"'s Gufw\n'
		else
			printf '  On this PC:     close Sunshine'"'"'s door in Gufw\n'
		fi
	elif [[ -n "$2" ]] && systemctl is-active --quiet ufw 2> /dev/null; then
		if [[ "$1" == open ]]; then
			printf '  On this PC:     its firewall lets nobody in yet; open the ports to the home network:\n'
		else
			printf '  On this PC:     close them in its firewall again:\n'
			d="delete "
		fi
		printf '                    sudo ufw %sallow from %s to any port 47984,47989,48010 proto tcp\n' "$d" "$2"
		printf '                    sudo ufw %sallow from %s to any port 47998:48000 proto udp\n' "$d" "$2"
	fi
}

cmd_stream() {
	local what=${PROBE_FILE:-status} id e p proto who out info a b c net="" n=0 todo=() added=()
	by_virsh || alive || die "The VM is not running. Start it, then:  stream on"
	info="$(ask "info network")" || die "QEMU's monitor did not answer: ${info##*$'\n'}"
	id="$(sed -n 's/^[ \\]*\([A-Za-z0-9_.-]*\): index=[0-9]*,type=user.*/\1/p' <<< "$info" | head -n1)"
	[[ -n "$id" ]] || die "The VM has no QEMU network to pass the ports through."
	FWDS="$(ask "info usernet")" || die "QEMU's monitor did not answer: ${FWDS##*$'\n'}"
	c="$(home_cidr)"
	[[ -n "$c" ]] && net="$(python3 -I -c 'import ipaddress, sys; print(ipaddress.ip_interface(sys.argv[1]).network)' "$c" 2> /dev/null)"

	case "$what" in
		on)
			a="${STREAM_ADDR:-${c%/*}}"
			[[ -n "$a" ]] || die "This PC has no address at home to pass the ports from. Is it on the network?"
			[[ "$a" == "${c%/*}" ]] || net=""
				# Ai - every port checked before any is passed, so a busy one
				#      leaves nothing half done
			for e in "${STREAM_PORTS[@]}"; do
				proto=${e%%:*} p=${e#*:}
				if b="$(fwd_addr "${proto^^}" "$p")"; then
					[[ "$b" == "$a" ]] && continue
					die "Port $p already leads into this VM from another of this PC's addresses.  stream off  first."
				fi
					# Ai - a port this PC already uses: its own Sunshine, or
					#      another VM that streams
				if [[ "$proto" == tcp ]]; then
					who="$(ss -Hltnp "sport = :$p" 2> /dev/null)"
				else
					who="$(ss -Hlunp "sport = :$p" 2> /dev/null)"
				fi
				if [[ -n "$who" ]]; then
					who="$(grep -o -m1 '(("[^"]*"' <<< "$who" | tr -d '("')"
					[[ "$who" == qemu-system* ]] && die "Port $p on this PC already leads into another VM.
  Stop that one first:  DREAM_VM_NAME=its-name bash ~/rebuild/scripts/dream-vm.sh stream off"
					die "Port $p on this PC is in use${who:+ by $who}.
  If that is this PC's own Sunshine:  remote off   then  stream on  again."
				fi
				todo+=("$e")
			done
			for e in "${todo[@]}"; do
				proto=${e%%:*} p=${e#*:}
				if ! out="$(ask "hostfwd_add $id $proto:$a:$p-:$p")" || [[ -n "$out" ]]; then
					for b in "${added[@]}"; do
						ask "hostfwd_remove $id ${b%%:*}:$a:${b#*:}" > /dev/null
					done
					die "QEMU would not pass port $p, so none was passed: ${out:-no answer}"
				fi
				added+=("$e")
			done
			say "Sunshine's streaming ports on this PC now lead into the VM,"
			printf '  until it switches off or:  stream off\n\n'
			printf '  In the VM:      remote on, and open Sunshine'"'"'s door in Gufw: Rules, +, Preconfigured, Sunshine\n'
			pc_door open "$net"
			printf '  On the laptop:  Moonlight, +, then this PC'"'"'s address:  %s\n\n' "$a" ;;

		off)
			for e in "${STREAM_PORTS[@]}"; do
				proto=${e%%:*} p=${e#*:}
				b="$(fwd_addr "${proto^^}" "$p")" || continue
				[[ "$b" == "*" ]] && b=""
				out="$(ask "hostfwd_remove $id $proto:$b:$p")"
				[[ -z "$out" || "$out" == *removed* ]] || printf '  port %s: %s\n' "$p" "$out" >&2
			done
			say "Sunshine's ports lead nowhere now."
			pc_door close "$net"
			printf '  In the VM:      remote off, and close Sunshine'"'"'s door in Gufw\n\n' ;;

		status)
			for e in "${STREAM_PORTS[@]}"; do
				proto=${e%%:*} p=${e#*:}
				fwd_addr "${proto^^}" "$p" > /dev/null && n=$(( n + 1 ))
			done
			if (( n == 6 )); then
				say "Streaming ports lead into the VM: on"
			elif (( n )); then
				say "$n of Sunshine's 6 ports lead into the VM. Run  stream off  then  stream on"
			else
				say "Streaming ports lead into the VM: off"
			fi ;;

		*) die "stream takes on, off or status" ;;
	esac
}

cmd_clean() {
	stop_all
	rm -rf "$DIR"
	say "Deleted $DIR"
}

case "$CMD" in
	run)     cmd_run ;;
	reinstall) KEEPFILES=1; cmd_run ;;
	again)   cmd_again ;;
	probe)   cmd_probe "${PROBE_FILE:-}" ;;
	open)    cmd_open ;;
	report)  cmd_extract; cmd_report ;;
	shot)    cmd_shot ;;
	log)     cmd_log ;;
	stop)    stop_all; say "VM off." ;;
	stream)  cmd_stream ;;
	clean)   cmd_clean ;;
	*)
		sed -n '/^\t# Ai - vm-test:/,/^$/p' "$0" | sed 's/^\t# Ai - /  /; s/^\t#      /  /; s/^\t#$//'
		printf '\n  Options for run:  --first-boot   --desktops plasma,gnome   --iso FILE   --stick FILE   --keep\n\n' ;;
esac
