#!/usr/bin/env bash

	# Ai - vm-test: install the whole system into a throwaway virtual machine,
	#      hands off, and bring back the verify report
	#      runs on your PC as you, no root, and touches nothing outside its
	#      own folder, the VM gets three blank virtual disks of its own:
	#      system, data, and a stand-in for the backup HDD
	#
	#      vm-test.sh run      install from scratch, run every stage, fetch the report
	#      vm-test.sh run --first-boot
	#                          install, then only test the first boot: chip and
	#                          PIN, spare kernel, PIN login, admin password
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
		--until)    UNTIL="${2:-}"; shift 2 ;;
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
qemu_args() {
	local display=$1
		# Ai - a third disk stands in for the backup HDD inside the PC, blank
		#      until a test formats it, and the install never touches it, it
		#      takes the first two disks by name
	[[ -f "$DIR/backup.qcow2" ]] || qemu-img create -q -f qcow2 "$DIR/backup.qcow2" "$DISK" \
		|| die "Could not make the backup disk."
	local machine=q35
		# Ai - the seal firmware keeps its settings out of the system's reach
		#      with SMM, a locked mode of the processor, which q35 has
	[[ "$FIRMWARE" == seal ]] && machine=q35,smm=on
	QARGS=(
		-name rebuild-vm-test
		-enable-kvm -machine "$machine" -cpu host -smp "$CPUS" -m "$RAM"
		-drive "if=pflash,format=raw,readonly=on,file=$OVMF_CODE"
		-drive "if=pflash,format=raw,file=$DIR/vars.fd"
		-drive "file=$DIR/system.qcow2,if=virtio,discard=unmap"
		-drive "file=$DIR/data.qcow2,if=virtio,discard=unmap"
		-drive "file=$DIR/backup.qcow2,if=virtio,discard=unmap"
		-netdev "user,id=n0" -device "virtio-net-pci,netdev=n0"
		-chardev "socket,id=chrtpm,path=$DIR/tpm.sock"
		-tpmdev "emulator,id=tpm0,chardev=chrtpm" -device "tpm-tis,tpmdev=tpm0"
		-device virtio-rng-pci
		-monitor "unix:$DIR/mon.sock,server,nowait"
		-pidfile "$DIR/qemu.pid"
	)
	[[ "$FIRMWARE" == seal ]] && QARGS+=(-global "driver=cfi.pflash01,property=secure,value=on")
		# Ai - edid off in a window, or the VM copies the window's shape, and a
		#      tiling desktop squeezing the window into a column switched the
		#      VM screen off, so the PIN question at start could not be seen
	case "$display" in
		none)   QARGS+=(-display none -device virtio-vga) ;;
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

cmd_run() {
		# Ai - a fresh install always takes the seal firmware
	FIRMWARE=seal
	need_tools
	find_iso
	[[ -r "$ANSWERS" ]] || die "Answers file missing: $ANSWERS"

	alive && die "A test VM is already running.  vm-test.sh stop"

	say "Test folder: $DIR"
	say "Install ISO: $ISO"

	stop_all
	rm -rf "$DIR/www" "$DIR/tpm" "$DIR"/serial-*.log "$DIR/report.txt" "$DIR/problems.txt" "$DIR/pin.txt"
	mkdir -p "$DIR/www"

		# Ai - blank disks every run, a test that starts from leftovers proves nothing
	rm -f "$DIR/system.qcow2" "$DIR/data.qcow2" "$DIR/backup.qcow2"
	qemu-img create -q -f qcow2 "$DIR/system.qcow2" "$DISK" || die "Could not make the system disk."
	qemu-img create -q -f qcow2 "$DIR/data.qcow2"   "$DISK" || die "Could not make the data disk."
	cp "$OVMF_VARS" "$DIR/vars.fd"
	chmod u+w "$DIR/vars.fd"
		# Ai - the blank settings file stays beside it: copying it over vars.fd
		#      puts the VM back in setup mode, with no keys
	cp "$OVMF_VARS" "$DIR/vars-blank.fd"
	printf '%s\n' "$FIRMWARE" > "$DIR/firmware"

		# Ai - the ISO's own kernel is started directly, so the boot line can
		#      carry script=, which the Arch ISO runs by itself once it is up
	bsdtar -xf "$ISO" -C "$DIR" arch/boot/x86_64/vmlinuz-linux arch/boot/x86_64/initramfs-linux.img \
		|| die "Could not read the kernel out of the ISO."
	local opts
	opts="$(bsdtar -xOf "$ISO" 'loader/entries/01-archiso*linux.conf' 2>/dev/null | sed -n 's/^options *//p' | head -n1)"
	[[ -n "$opts" ]] || die "Could not read the boot line out of the ISO."

		# Ai - the repo as it is on disk now, uncommitted edits included, so
		#      what is tested is what you are looking at
	tar -C "$REPO" --exclude=.git -cf "$DIR/www/repo.tar" . || die "Could not pack the repo."

	cp "$ANSWERS" "$DIR/www/answers.conf"
	[[ -n "$DESKTOPS" ]] && { sed -i '/^WANT_DESKTOPS=/d' "$DIR/www/answers.conf"; printf 'WANT_DESKTOPS=%q\n' "$DESKTOPS" >> "$DIR/www/answers.conf"; }

	local port
	port="$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1",0)); print(s.getsockname()[1])')"

	cat > "$DIR/www/auto.sh" << AUTOEOF
#!/usr/bin/env bash
exec > /dev/ttyS0 2>&1
printf '\n=== REBUILD VM: install started ===\n'
mkdir -p /root/rebuild
curl -fsS http://10.0.2.2:$port/repo.tar | tar -x -C /root/rebuild
curl -fsS http://10.0.2.2:$port/answers.conf -o /root/.install-config
chmod 600 /root/.install-config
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
	qemu-system-x86_64 "${QARGS[@]}" \
		-cdrom "$ISO" -no-reboot \
		-kernel "$DIR/arch/boot/x86_64/vmlinuz-linux" \
		-initrd "$DIR/arch/boot/x86_64/initramfs-linux.img" \
		-append "$opts script=http://10.0.2.2:$port/auto.sh" \
		-serial "file:$DIR/serial-1.log" -daemonize || die "The VM did not start."

	follow_until "$DIR/serial-1.log" "ISO DONE rc=" "$ISO_LIMIT" "REBUILD VM: install started"
	local rc=$?

	kill "$(cat "$DIR/http.pid")" 2>/dev/null
	rm -f "$DIR/http.pid"

	case "$rc" in
		3) stop_all; die "Part 1 ran out of time. Log: $DIR/serial-1.log" ;;
		4) stop_all; die "The ISO never started the install script. Log: $DIR/serial-1.log" ;;
	esac

	grep -aq "ISO DONE rc=0" "$DIR/serial-1.log" || { stop_all; die "The disk install failed. Log: $DIR/serial-1.log"; }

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
}

cmd_extract() {
	local log="$DIR/serial-2.log"
	[[ -f "$log" ]] || return 1
	tr -d '\r' < "$log" | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g' \
		| awk '/REBUILD VM: REPORT START/ {on=1; next} /REBUILD VM: REPORT END/ {on=0} on' > "$DIR/report.txt"
	tr -d '\r' < "$log" | sed 's/\x1b\[[0-9;?]*[a-zA-Z]//g' \
		| awk '/REBUILD VM: PROBLEMS START/ {on=1; next} /REBUILD VM: PROBLEMS END/ {on=0} on' > "$DIR/problems.txt"
}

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

cmd_clean() {
	stop_all
	rm -rf "$DIR"
	say "Deleted $DIR"
}

case "$CMD" in
	run)     cmd_run ;;
	again)   cmd_again ;;
	probe)   cmd_probe "${PROBE_FILE:-}" ;;
	open)    cmd_open ;;
	report)  cmd_extract; cmd_report ;;
	shot)    cmd_shot ;;
	log)     cmd_log ;;
	stop)    stop_all; say "VM off." ;;
	clean)   cmd_clean ;;
	*)
		sed -n '3,20p' "$0" | sed 's/^\t# Ai - /  /; s/^\t#      /  /; s/^\t#$//'
		printf '\n  Options for run:  --first-boot   --desktops plasma,gnome   --iso FILE   --keep\n\n' ;;
esac
