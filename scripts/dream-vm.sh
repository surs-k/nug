#!/usr/bin/env bash

	# Ai - dream-vm: your everyday VM, to live in and change as you go
	#      the same machine as the test VM, built by the same install, but in
	#      a folder of its own, ~/vms/dream, so a full test never wipes it
	#      ~/vms is a subvolume of its own with copy-on-write off: the home
	#      snapshots and the backup copies skip it, and its disk files, which
	#      change all day, stay fast
	#
	#      dream-vm.sh             open it in a window
	#      dream-vm.sh stop        switch it off
	#      dream-vm.sh again       after a change to the scripts: start it, run
	#                              the stages again, switch it off
	#      dream-vm.sh install     install it from scratch, which wipes it
	#      dream-vm.sh virt        put it in virt-manager, under the user
	#                              session, to start it from there; run it
	#                              again after the VM's firmware or your
	#                              screen changes
	#      dream-vm.sh serve       hand the VM a fresh copy at each boot while
	#                              it runs from virt-manager; a watcher runs
	#                              it, see Copy
	#      dream-vm.sh inside CMD  run CMD inside the VM while it runs from
	#                              virt-manager, and show what it says
	#      dream-vm.sh stream on   let Moonlight on the laptop reach Sunshine
	#                              in the running VM, through this PC, from
	#                              virt-manager or a window; stream off takes
	#                              it away again
	#      any other vm-test.sh command works the same way, on this VM
	#
	#      never run it from both at once: the disks refuse a second user
	#
	#      a second everyday VM, beside this one:
	#        DREAM_VM_NAME=dream-os-2 dream-vm.sh install
	#        DREAM_VM_NAME=dream-os-2 dream-vm.sh virt
	#      it lives in ~/vms/dream-os-2 with its own disks, firmware settings
	#      and chip, so deleting either VM in virt-manager leaves the other
	#      as it is; every command here takes the same name the same way
	#
	#      your own everyday one, named after its desktop:
	#        DREAM_VM_NAME=dream-own dream-vm.sh install
	#        DREAM_VM_NAME=dream-own dream-vm.sh virt
	#
	#      the one that changes are tried in, "Dream test VM" in virt-manager:
	#        DREAM_VM_NAME=dream-test dream-vm.sh virt
	#
	#      the laptop as a VM, one SSD on USB and nothing hosted:
	#        DREAM_VM_NAME=dream-laptop dream-vm.sh install --laptop
	#        DREAM_VM_NAME=dream-laptop dream-vm.sh virt
	#
	#      a change you want to keep goes into the scripts; the VM takes a fresh
	#      copy of them at every start, from here or from virt-manager, then
	#      rebuild --only STAGE  inside it applies just that stage

VM_NAME="${DREAM_VM_NAME:-dream-os}"
[[ "$VM_NAME" =~ ^[a-z0-9][a-z0-9-]*$ ]] || { printf '\n  DREAM_VM_NAME takes small letters, digits and -\n\n' >&2; exit 1; }
if [[ "$VM_NAME" == dream-os ]]; then
	export REBUILD_VM_DIR="${DREAM_VM_DIR:-$HOME/vms/dream}"
else
	export REBUILD_VM_DIR="${DREAM_VM_DIR:-$HOME/vms/$VM_NAME}"
fi
HERE="$(dirname "$(readlink -f "$0")")"
	# Ai - vm-test.sh stream reaches the VM through libvirt by this name while
	#      virt-manager runs it
export REBUILD_VIRSH_NAME="$VM_NAME"

## Virt

	# Ai - libvirt's user session runs the VM as you, from these same files, so
	#      nothing about your home folder's permissions changes; its system side
	#      runs VMs as another user, which your home folder keeps out
	#      the same machine as vm-test.sh builds: q35, the same firmware and its
	#      settings file, the three disks, user networking, and the chip from the
	#      tpm folder, so its pairing still opens the disk (libvirt 10.10 or later)
	#      the 3D is drawn on the graphics card your screens hang on, and each
	#      frame goes to virt-manager whole (spice GL), so the picture never
	#      tears; as plain pictures it came in strips, and tore
	#      virt-manager draws with that same card: a frame made on the other
	#      card shows black, as tested with an NVIDIA card driving the screens
	#      admin pop-ups need that 3D to draw at all
	#      the VM's sound card plays through virt-manager too (spice audio), so
	#      the VM is heard on your PC beside its own sound, while its window is
	#      open; libvirt's formatdomain page, Sound devices and Audio backends
	#      a private port carries the guest agent, see Agent below
add_conn() {   # uris or autoconnect
	local key=org.virt-manager.virt-manager.connections cur
	cur="$(gsettings get "$key" "$1" 2> /dev/null)" || return 0
	[[ "$cur" == *"qemu:///session"* ]] && return 0
	case "$cur" in
		"@as []"|"[]") gsettings set "$key" "$1" "['qemu:///session']" ;;
		*)             gsettings set "$key" "$1" "${cur%]}, 'qemu:///session']" ;;
	esac
}

virt() {
	local dir=$REBUILD_VM_DIR code="" c s dev render="" size="${VM_SIZE:-}" uuid xml fw=plain secure=no smm=""
	[[ -f "$dir/system.qcow2" && -f "$dir/vars.fd" && -d "$dir/tpm" ]] \
		|| { printf '\n  Nothing installed in %s yet. Run: dream-vm.sh install\n\n' "$dir" >&2; exit 1; }
		# Ai - the firmware the VM was installed with, see vm-test.sh: the seal
		#      one adds Secure Boot, and SMM to guard its settings
	[[ -f "$dir/firmware" ]] && fw="$(< "$dir/firmware")"
	if [[ "$fw" == seal ]]; then
		c=/usr/share/edk2/x64/OVMF_CODE.secboot.4m.fd
		[[ -f "$c" ]] && code="$c"
		secure=yes
		smm="<smm state='on'/>"
	else
		for c in /usr/share/edk2/x64/OVMF_CODE.4m.fd /usr/share/edk2-ovmf/x64/OVMF_CODE.fd /usr/share/OVMF/OVMF_CODE.fd; do
			[[ -f "$c" ]] && { code="$c"; break; }
		done
	fi
	[[ -n "$code" ]] || { printf '\n  No UEFI firmware found. On Arch:  sudo pacman -S edk2-ovmf\n\n' >&2; exit 1; }
		# Ai - the render node of the card a screen is plugged into, named by
		#      its place on the board, which a restart never changes; the
		#      first render node if no screen is found
	for s in /sys/class/drm/card*-*; do
		[[ "$(cat "$s/status" 2>/dev/null)" == connected ]] || continue
		s="${s##*/}"
		dev="$(basename "$(readlink -f "/sys/class/drm/${s%%-*}/device")")"
		[[ -e "/dev/dri/by-path/pci-$dev-render" ]] && { render="/dev/dri/by-path/pci-$dev-render"; break; }
	done
	# shellcheck disable=SC2012  # device names, the first one
	[[ -e "$render" ]] || render="$(ls /dev/dri/renderD* 2>/dev/null | head -n1)"
		# Ai - the VM's screen takes the shape of your largest screen, so full
		#      screen in virt-manager fills it with no bars at the sides
		#      VM_SIZE=WIDTHxHEIGHT picks another size
		#      virt-manager's auto resize would need a helper channel and a
		#      program inside the VM, and Hyprland may still not follow it
	if [[ -z "$size" ]] && command -v hyprctl > /dev/null && command -v jq > /dev/null; then
		size="$(hyprctl monitors -j 2>/dev/null | jq -r 'max_by(.width * .height) | "\(.width)x\(.height)"' 2>/dev/null)"
	fi
	[[ "$size" =~ ^[0-9]+x[0-9]+$ ]] || size=1280x800
		# Ai - run again, it keeps the VM's own id, or libvirt sees a second VM
		#      by the same name and refuses it
	uuid="$(virsh -c qemu:///session domuuid "$VM_NAME" 2>/dev/null | head -n1)"

		# Ai - the PC's three disks, or the laptop's one SSD on USB, whichever
		#      this VM was installed as
	local disks="" d
	local -a parts=(system:vda:virtio data:vdb:virtio backup:vdc:virtio)
	[[ "$(cat "$dir/machine" 2> /dev/null)" == laptop ]] && parts=(system:sda:usb)
	for d in "${parts[@]}"; do
		IFS=: read -r c s dev <<< "$d"
		disks+="    <disk type='file' device='disk'>
      <driver name='qemu' type='qcow2' discard='unmap'/>
      <source file='$dir/$c.qcow2'/>
      <target dev='$s' bus='$dev'/>
    </disk>
"
	done

	xml="$dir/$VM_NAME.xml"
	local title="Dream OS, your everyday VM"
	[[ "$VM_NAME" == dream-os ]] || title="Dream OS, $VM_NAME"
		# Ai - the one that changes are tried in, called so by you
	[[ "$VM_NAME" != dream-test ]] || title="Dream test VM"
	cat > "$xml" << EOF
<domain type='kvm'>
  <name>$VM_NAME</name>
  ${uuid:+<uuid>$uuid</uuid>}
  <title>$title</title>
  <description>The same VM as dream-vm.sh, from $dir. Never run both at once.</description>
  <memory unit='GiB'>${VM_RAM_GB:-6}</memory>
  <vcpu>${VM_CPUS:-4}</vcpu>
  <os>
    <type arch='x86_64' machine='q35'>hvm</type>
    <loader readonly='yes' secure='$secure' type='pflash' format='raw'>$code</loader>
    <nvram format='raw'>$dir/vars.fd</nvram>
  </os>
  <features><acpi/><apic/>$smm</features>
  <cpu mode='host-passthrough'/>
  <clock offset='utc'/>
  <devices>
$disks
    <interface type='user'>
      <model type='virtio'/>
    </interface>
    <tpm model='tpm-tis'>
      <backend type='emulator' version='2.0'>
        <source type='dir' path='$dir/tpm'/>
      </backend>
    </tpm>
    <rng model='virtio'>
      <backend model='random'>/dev/urandom</backend>
    </rng>
    <controller type='usb' model='qemu-xhci'/>
    <input type='tablet' bus='usb'/>
    <video>
      <model type='virtio' heads='1' primary='yes'>
        <acceleration accel3d='yes'/>
        <resolution x='${size%x*}' y='${size#*x}'/>
      </model>
    </video>
    <graphics type='spice'>
      <listen type='none'/>
      <gl enable='yes' rendernode='$render'/>
    </graphics>
    <sound model='ich9'/>
    <audio id='1' type='spice'/>
    <serial type='pty'>
      <log file='$dir/serial-virt.log' append='off'/>
      <target type='isa-serial'/>
    </serial>
    <console type='pty'/>
    <channel type='unix'>
      <target type='virtio' name='org.qemu.guest_agent.0'/>
    </channel>
    <memballoon model='virtio'/>
  </devices>
</domain>
EOF
	virsh -c qemu:///session define "$xml" > /dev/null || exit 1

		# Ai - virt-manager shows only the connections it knows, so the user
		#      session is added beside the ones you have, once
	add_conn uris
	add_conn autoconnect
	copy_watch
	printf '\n  In virt-manager: "QEMU/KVM User session", then %s.\n' "$title"
	printf '  Its screen is %s: View, Fullscreen fills yours.\n' "$size"
	printf '  Start it there, or with:  %s. Never both at once.\n\n' "$([[ $VM_NAME == dream-os ]] || printf 'DREAM_VM_NAME=%s ' "$VM_NAME")dream-vm.sh"
}


## Copy

	# Ai - started from virt-manager, the VM gets the fresh copy too: a watcher
	#      of your own (a systemd user unit, no admin rights) sees libvirt mark
	#      the VM as running and serves the copy the way vm-test.sh does,
	#      on 127.0.0.1, so only this PC and its VMs reach it
	#      the VM takes it as it boots, so an edit made to the scripts inside
	#      the VM is replaced at its next boot, as with dream-vm.sh
	#      a restart from inside the VM keeps the same machine running, so a
	#      new boot is seen by the note the VM writes to its serial log at every
	#      boot, and each boot gets a copy packed at that moment
	#      the port opens only for that, until the copy is taken, five minutes
	#      at most, and nothing is served if vm-test.sh serves already, so a
	#      test VM never gets this copy in place of its own
COPY_WAIT="${DREAM_COPY_WAIT:-300}"
RUN_PID="${DREAM_VM_PIDFILE:-${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/libvirt/qemu/run/$VM_NAME.pid}"

copy_once() {
	local www=$1
	if (: > /dev/tcp/127.0.0.1/8377) 2> /dev/null; then
		printf 'vm-test.sh serves already, no copy this time\n'
		return 0
	fi
	mkdir -p "$www"
	tar -C "$(dirname "$HERE")" --exclude=.git -cf "$www/repo.tar" . || return 1
	python3 -I - "$www/repo.tar" "$RUN_PID" "$COPY_WAIT" << 'PYEOF'
import http.server, os, sys, time

tar, pidf, wait = sys.argv[1], sys.argv[2], int(sys.argv[3])
taken = False

class Copy(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        global taken
        if self.path != "/repo.tar":
            self.send_error(404)
            return
        self.send_response(200)
        self.send_header("Content-Length", str(os.path.getsize(tar)))
        self.end_headers()
        with open(tar, "rb") as f:
            while chunk := f.read(1 << 16):
                self.wfile.write(chunk)
        taken = True

    def log_message(self, *args):
        pass

server = http.server.HTTPServer(("127.0.0.1", 8377), Copy)
server.timeout = 5
end = time.monotonic() + wait
while not taken and time.monotonic() < end and os.path.exists(pidf):
    server.handle_request()
server.server_close()
print("the VM took the fresh copy" if taken else "the VM did not ask for the copy")
PYEOF
	rm -f "$www/repo.tar"
}

boots() { grep -a -c 'REBUILD VM: boot' "$REBUILD_VM_DIR/serial-virt.log" 2> /dev/null || true; }

serve() {
	local seen=-1 now
	while [[ -f "$RUN_PID" ]]; do
		now="$(boots)"
		now="${now:-0}"
			# Ai - a fresh log, the machine was started again in between
		(( seen > now )) && seen=0
		if (( seen < 0 || now > seen )); then
			copy_once "$REBUILD_VM_DIR/www-virt"
			seen="$(boots)"
			seen="${seen:-0}"
		fi
		sleep 1
	done
}

	# Ai - the watcher: systemd starts  dream-vm.sh serve  whenever libvirt's
	#      mark for a running VM of this name appears; what it did is in
	#      journalctl --user -u dream-vm-copy (dream-vm-copy-NAME for another)
	#      one watcher per VM; dream-os keeps its first name
copy_watch() {
	local units="$HOME/.config/systemd/user" unit=dream-vm-copy
	[[ "$VM_NAME" == dream-os ]] || unit="dream-vm-copy-$VM_NAME"
	mkdir -p "$units"
	cat > "$units/$unit.path" << EOF
[Unit]
Description=Watch for $VM_NAME starting from virt-manager

[Path]
PathExists=%t/libvirt/qemu/run/$VM_NAME.pid

[Install]
WantedBy=default.target
EOF
	cat > "$units/$unit.service" << EOF
[Unit]
Description=Hand $VM_NAME a fresh copy of the scripts as it starts

[Service]
Environment=DREAM_VM_NAME=$VM_NAME
Environment=DREAM_VM_DIR=$REBUILD_VM_DIR
ExecStart=$HERE/dream-vm.sh serve
EOF
	systemctl --user daemon-reload
	systemctl --user enable --now "$unit.path" > /dev/null 2>&1 \
		|| printf '\n  The copy watcher did not start:  systemctl --user status %s.path\n' "$unit" >&2
}


## Agent

	# Ai - the guest agent is a small service in the VM that runs a command for
	#      the host and hands back what it said, over the private port, with no
	#      network and no login; the install adds it in hands off mode only,
	#      which is refused outside a VM, so the real PC never gets it
	#      the command runs as root in the VM, the reach the host already has
	#      through the VM's disks and screen
	#      the words are joined and run by bash in there, as ssh does, so
	#      quote a pipe:  dream-vm.sh inside 'journalctl -b | tail'
inside() {
	local -a v=(virsh -c qemu:///session)
	local out st pid i
	(( $# )) || { printf '\n  Run what? For example:  dream-vm.sh inside tail /var/log/pacman.log\n\n' >&2; return 1; }
	command -v jq > /dev/null || { printf '\n  jq is needed:  sudo pacman -S jq\n\n' >&2; return 1; }

	out="$("${v[@]}" qemu-agent-command "$VM_NAME" "$(jq -nc --arg s "$*" \
		'{execute: "guest-exec", arguments: {path: "/bin/bash", arg: ["-c", $s], "capture-output": true}}')" 2>&1)" \
		|| { printf '\n  The VM did not answer: %s\n  Start it from virt-manager first; the guest agent answers once it has booted.\n\n' "$out" >&2; return 1; }
	pid="$(jq -r '.return.pid' <<< "$out")"

		# Ai - asks every half second until it is done, ten minutes at most
	for (( i = 0; i < 1200; i++ )); do
		st="$("${v[@]}" qemu-agent-command "$VM_NAME" \
			"$(jq -nc --argjson p "$pid" '{execute: "guest-exec-status", arguments: {pid: $p}}')")" || return 1
		[[ "$(jq -r '.return.exited' <<< "$st")" == true ]] && break
		sleep 0.5
	done
	[[ "$(jq -r '.return.exited' <<< "$st")" == true ]] \
		|| { printf '\n  Still running after ten minutes, left running in the VM.\n\n' >&2; return 1; }

	jq -r '.return["out-data"] // empty' <<< "$st" | base64 -d
	jq -r '.return["err-data"] // empty' <<< "$st" | base64 -d >&2
	return "$(jq -r '.return.exitcode // 1' <<< "$st")"
}


case "${1:-open}" in
	open)    shift || true; exec "$HERE/vm-test.sh" open "$@" ;;
	install) shift; exec "$HERE/vm-test.sh" run "$@" ;;
	virt)    virt ;;
	serve)   serve ;;
	inside)  shift; inside "$@" ;;
	*)       exec "$HERE/vm-test.sh" "$@" ;;
esac
