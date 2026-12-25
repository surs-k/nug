#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 30-security

	# Ai - no virtual machines on the laptop, your call 21 December 2026
	#      a laptop installed before then had them; their parts go, and any
	#      VM files of yours stay where they are
	#      QEMU itself and its firmware stay: Claude Desktop needs them
if laptop; then
	OLD=()
	for p in virt-manager libvirt qemu-full swtpm; do
		pacman -Qq "$p" &> /dev/null && OLD+=("$p")
	done
	if (( ${#OLD[@]} )); then
		soft "remove virtual machine parts" $SUDO pacman -Rns --noconfirm "${OLD[@]}"
	fi
	note "no virtual machines on the laptop"
	stage_done
	exit 0
fi

CPU="$(capture cat /proc/cpuinfo)"

if ! contains "$CPU" "vmx" && ! contains "$CPU" "svm"; then
	printf 'No hardware virtualisation found in /proc/cpuinfo\n' >&2
	exit 1
fi



#    Libvirt


section "Libvirt"


## Install

	# Ai - ebtables is no longer needed, libvirt uses its own private nftables
	#      table and does not go through the system filter table at all
pac qemu-full virt-manager libvirt dnsmasq iptables-nft edk2-ovmf swtpm


## Backend

$SUDO mkdir -p /etc/libvirt

if grep -q '^firewall_backend' /etc/libvirt/network.conf 2>/dev/null; then
	note "firewall backend already pinned"
else
	$SUDO cp /etc/libvirt/network.conf /etc/libvirt/network.conf.bak-rebuild 2>/dev/null || true
	printf 'firewall_backend = "nftables"\n' | $SUDO tee -a /etc/libvirt/network.conf > /dev/null
	note "pinned libvirt to the nftables backend"
fi


## Service

run "enable libvirtd" $SUDO systemctl enable --now libvirtd

wait_for 20 $SUDO virsh version


## Groups

	# Ai - kvm lets your own VMs use the processor directly, nothing more
	#      the libvirt group is left out, your call 21 December 2026: Arch's
	#      libvirt lets its members run the PC's own VMs with no password, and
	#      whoever can do that can read and change any file as root (tried in
	#      a VM, 23 December: root's folder listed, no password asked)
	#      virt-manager asks the admin password for those instead, and keeps
	#      it a few minutes; VMs under QEMU/KVM User session never ask
run "add user to kvm" $SUDO usermod -aG kvm "$USERNAME"

if in_group libvirt; then
	run "leave the libvirt group" $SUDO gpasswd -d "$USERNAME" libvirt
	note "virt-manager asks the admin password for the PC's own VMs from your next login"
fi


## Ordering

$SUDO mkdir -p /etc/systemd/system/libvirtd.service.d

$SUDO tee /etc/systemd/system/libvirtd.service.d/after-ufw.conf > /dev/null << 'EOF'
[Unit]
After=ufw.service
EOF

run "reload systemd" $SUDO systemctl daemon-reload



#    Network


section "Network"


## Subnet

HAVE="$(capture ip -br -4 addr show virbr0)"

if [[ "$HAVE" =~ 192\.168\.([0-9]+)\.1/ ]]; then
	SUBNET="192.168.${BASH_REMATCH[1]}"
	REBUILD_NET=no
	note "virbr0 already on $SUBNET.0/24"
else
	REBUILD_NET=yes

		# Ai - this only needs stopping if it is actually running
		#      on a fresh install it never is, and reporting that as a failure
		#      was pure noise in the list
	RUNNING="$(capture $SUDO virsh net-list --name)"

	if contains "$RUNNING" "default"; then
		soft "stop default net" $SUDO virsh net-destroy default
	else
		note "default network is not running, nothing to stop"
	fi

	INUSE="$(capture ip -4 route show)$(capture ip -4 addr show)"

	for n in 122 133 144 155; do
		contains "$INUSE" "192.168.$n." || { SUBNET="192.168.$n"; break; }
	done

	[[ -n "${SUBNET:-}" ]] || { printf 'No free subnet\n' >&2; exit 1; }
	note "virbr0 will use $SUBNET.0/24"
fi


## Define

	# Ai - the element is <name>, not <n>
	#      libvirt silently refuses to define a network without a real name tag,
	#      which is why the default network kept coming back missing
	#      the mtu tag is the fix for guests that connect but hang on anything
	#      large, mullvad wireguard runs about 1420 and a 1500 byte guest packet
	#      is dropped with no error anywhere

if [[ "$REBUILD_NET" == yes ]]; then

		# Ai - a fresh file of our own, not a fixed name anyone could make first
	NETXML="$(mktemp --suffix=.xml)"

	cat > "$NETXML" << EOF
<network>
  <name>default</name>
  <forward mode='nat'/>
  <bridge name='virbr0' stp='on' delay='0'/>
  <mtu size='$TUNNEL_MTU'/>
  <ip address='$SUBNET.1' netmask='255.255.255.0'>
    <dhcp>
      <range start='$SUBNET.2' end='$SUBNET.254'/>
    </dhcp>
  </ip>
</network>
EOF

	soft "undefine old net"  $SUDO virsh net-undefine default
	run  "define default"    $SUDO virsh net-define "$NETXML"
	run  "start default"     $SUDO virsh net-start default
	rm -f "$NETXML"
fi

run "autostart default" $SUDO virsh net-autostart default


## Kept

	# Ai - VMs from the last install, their disks are already on @vms
	#      once only, so a VM you deleted since does not come back
	#      their chips and firmware settings first, and only where none exists,
	#      so a VM in use is never given an older chip
if waiting libvirt; then
	for part in swtpm:/var/lib/libvirt/swtpm nvram:/var/lib/libvirt/qemu/nvram; do
		from="$STASH/libvirt-${part%%:*}"
		to="${part#*:}"
		$SUDO test -d "$from" || continue
		while IFS= read -r x; do
			$SUDO test -e "$to/$x" && continue
			$SUDO install -d -m 711 "$to"
			soft "put back ${part%%:*} of a kept VM" $SUDO cp -a "$from/$x" "$to/$x"
		done < <($SUDO ls "$from")
	done
	if stashed libvirt-swtpm && id tss > /dev/null 2>&1; then
			# Ai - the account's number can differ after a reinstall
		soft "chips belong to the chip service" $SUDO chown -R tss:tss /var/lib/libvirt/swtpm
	fi

		# Ai - a VM's install disc can lie in your home, which is closed; libvirt
		#      then lets its own account pass through, noted down by number, and
		#      on a new system that number can be another account's
	KVM_ID="$(id -u libvirt-qemu 2> /dev/null || true)"
	OLD_ID="$(capture getfacl -np "$HOME" | sed -n 's/^user:\([0-9][0-9]*\):--x.*/\1/p')"
	if [[ "$KVM_ID" =~ ^[0-9]+$ && "$OLD_ID" =~ ^[0-9]+$ && "$OLD_ID" != "$KVM_ID" ]]; then
		soft "VMs may reach their discs in your home" setfacl -x "u:$OLD_ID" -m "u:$KVM_ID:x" "$HOME"
	fi

	DEFINED="$(capture $SUDO virsh list --all --name)"
		# Ai - names can hold spaces, so this reads them a line at a time, and
		#      a whole line has to match: win11 is not win11-test
	while IFS= read -r x; do
		vm="${x%.xml}"
		if grep -qxF -- "$vm" <<< "$DEFINED"; then
			note "VM $vm already defined"
		else
			soft "define VM $vm" $SUDO virsh define "$STASH/libvirt/$x"
		fi
	done < <($SUDO ls "$STASH/libvirt")

		# Ai - the mark only when every one is there now
	DEFINED="$(capture $SUDO virsh list --all --name)"
	ALL=1
	while IFS= read -r x; do
		grep -qxF -- "${x%.xml}" <<< "$DEFINED" || ALL=0
	done < <($SUDO ls "$STASH/libvirt")

		# Ai - the list of a VM's saved states goes in after the VM: libvirt
		#      threw away a list that was there before it (tried 24 December
		#      2026), and it reads the lists only when it starts
	if stashed libvirt-snapshot; then
		STATES=/var/lib/libvirt/qemu/snapshot
		BACK=0
		while IFS= read -r x; do
			grep -qxF -- "$x" <<< "$DEFINED" || continue
			[[ -z "$($SUDO ls -A "$STATES/$x" 2> /dev/null)" ]] || continue
			$SUDO test -d "$STATES" || $SUDO install -d -m 711 "$STATES"
			soft "put back the saved states of a kept VM" $SUDO cp -aT "$STASH/libvirt-snapshot/$x" "$STATES/$x"
			BACK=1
		done < <($SUDO ls "$STASH/libvirt-snapshot")
		(( BACK == 0 )) || soft "libvirt reads their list" $SUDO systemctl restart libvirtd.service
	else
		aside "The stash is from before it kept the list of your VMs' saved states. If one had
some, the list is in the old system's copy: /mnt/backup/old-system-*/var/lib/libvirt/qemu/snapshot"
	fi

	if (( ALL )); then put_back libvirt; fi
fi


## Firewall

if ip link show virbr0 &> /dev/null; then

		# Ai - guests reach the host dnsmasq for dhcp and dns
	soft "allow guest dhcp" $SUDO ufw allow in on virbr0 to any port 67 proto udp
	soft "allow guest dns"  $SUDO ufw allow in on virbr0 to any port 53

		# Ai - guests must not reach the rest of the lan
	soft "block lan 10"     $SUDO ufw route deny in on virbr0 to 10.0.0.0/8
	soft "block lan 172"    $SUDO ufw route deny in on virbr0 to 172.16.0.0/12
	soft "block lan 192"    $SUDO ufw route deny in on virbr0 to 192.168.0.0/16

		# Ai - nor your own devices on the tailnet; put before the rule below also
		#      on a machine that has that one already
	soft "block tailnet"    $SUDO ufw route prepend deny in on virbr0 to 100.64.0.0/10
	soft "block link local" $SUDO ufw route prepend deny in on virbr0 to 169.254.0.0/16

	soft "allow guest out"  $SUDO ufw route allow in on virbr0
else
	flag "virbr0 absent, firewall rules skipped"
fi



#    Throwaway computer


section "Throwaway computer"

	# Ai - one VM that keeps nothing, for files and sites you don't trust, your
	#      call 21 December 2026; how it works is in throwaway.sh
	#      its folder is yours, so its system arrives without admin rights, the
	#      first time you open it: 3 GB nobody needs on install day
pac virt-viewer libisoburn libnotify
	# shellcheck source=/dev/null
source "$REPO/configs/versions.conf"
$SUDO install -d -m 755 -o "$USERNAME" -g "$(id -gn "$USERNAME")" /var/lib/libvirt/images/throwaway
sed -e "s|@URL@|$THROWAWAY_URL|" -e "s|@SHA@|$THROWAWAY_SHA|" "$SCRIPTS/throwaway.sh" \
	| $SUDO install -Dm755 /dev/stdin /usr/local/bin/throwaway
$SUDO install -Dm644 /dev/stdin /usr/local/share/applications/rebuild-throwaway.desktop << 'EOF'
[Desktop Entry]
Type=Application
Name=Throwaway computer
Comment=For files and sites you don't trust. Forgets everything when you close it
Exec=/usr/local/bin/throwaway %F
Icon=computer
Categories=System;
Keywords=vm;virtual;sandbox;untrusted;disposable;
EOF
note "Throwaway computer is in the launcher; put files for it in ~/Throwaway"



#    Verify


section "Verify"

check "kvm device"       test -c /dev/kvm
check "libvirt asks the admin password" not_in_group libvirt
check "default defined"  says '^default *$' $SUDO virsh net-list --all --name
check "default running"  says '^default *$' $SUDO virsh net-list --name
check "virbr0 gateway"   says "${SUBNET//./\\.}\.1/" ip -br addr show virbr0
check "virbr0 mtu"       says "mtu $TUNNEL_MTU( |$)" ip link show virbr0

check "throwaway command" sh -c "bash -n /usr/local/bin/throwaway && ! grep -q '@SHA@' /usr/local/bin/throwaway"
warn  "libvirt nft table" sh -c 'sudo nft list table ip libvirt_network'

verify_done

stage_done



#    End


section "End"

printf '  Virtualisation ready.\n'
printf '  virt-manager asks the admin password for the PC'"'"'s own VMs.\n'
printf '  Your groups change at your next login.\n'
printf '  Nothing later in the run needs them, so there is no reboot here.\n\n'
