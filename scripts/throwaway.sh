#!/usr/bin/env bash

	# Ai - throwaway: a computer inside a window, for files and sites you don't trust
	#
	#        throwaway             open it; what lies in ~/Throwaway comes along
	#        throwaway FILE...     open it with these files
	#        throwaway get         only fetch or renew its system
	#
	#      it starts Fedora's live system, which lives in memory only: there is
	#      no disk to keep anything on, so every start is the first one
	#      your files go in on a disc it can only read; nothing comes back out:
	#      no shared folder, no shared clipboard, no USB
	#      it runs under libvirt's own account, on the network that may reach
	#      the internet and not your home network (40-virt.sh)
	#      closing the window ends it. It hangs on one virsh, and libvirt ends it
	#      with that virsh (--autodestroy), also after a crash of this script
	#      installed by 40-virt.sh as /usr/local/bin/throwaway

set -uo pipefail

PLACE="${THROWAWAY_PLACE:-/var/lib/libvirt/images/throwaway}"
IN="$HOME/Throwaway"
NAME=throwaway
MEM="${THROWAWAY_MEM:-4096}"

	# Ai - filled in by 40-virt.sh from configs/versions.conf
URL='@URL@'
SHA='@SHA@'
ISO="$PLACE/${URL##*/}"

tell() {
	printf '%s\n' "$1"
	[[ -t 1 ]] || notify-send -a Throwaway -i computer "Throwaway computer" "$1" 2> /dev/null || true
}
die() { tell "$1" >&2; exit 1; }


#    Its system


get() {
	if [[ -f "$ISO" ]]; then printf 'Its system is here: %s\n' "${ISO##*/}"; return; fi
	[[ -w "$PLACE" ]] || die "The folder $PLACE is missing. In a terminal: rebuild --only 40-virt"
	printf 'Fetching its system once, about 3 GB. It goes on where it stopped if you close this.\n\n'
	curl -fL --proto '=https' --retry 3 -C - -o "$ISO.part" "$URL" || die "The download stopped. Start it again to go on."
	printf '\nChecking it.\n'
	if ! printf '%s  %s\n' "$SHA" "$ISO.part" | sha256sum -c --quiet; then
		rm -f "$ISO.part"
		die "What arrived is not what Fedora published, so it was deleted. Try again."
	fi
	mv "$ISO.part" "$ISO"
		# Ai - an older one is of no use any more
	find "$PLACE" -maxdepth 1 -name '*.iso' ! -name "${ISO##*/}" ! -name 'files-*' -delete
}


#    Your files


	# Ai - a disc is made of them, a link is copied as a link and not followed
files() {
	local out=$1 p n i=1; shift
	local -a put=()
	local -A seen=()
	for p in "$@"; do
		p="$(realpath -s -- "$p")"
		[[ -e "$p" ]] || die "Not found: $p"
		n="${p##*/}"
			# Ai - two of the same name, from two folders: the second gets a number
		while [[ -n "${seen[$n]:-}" ]]; do i=$(( i + 1 )); n="$i ${p##*/}"; done
		seen[$n]=1
		p="${p//\\/\\\\}"; n="${n//\\/\\\\}"
		put+=("/${n//=/\\=}=${p//=/\\=}")
	done
	(( ${#put[@]} )) || return 1
		# Ai - only yours to read; libvirt takes it over when the computer starts
	( umask 077; xorrisofs -quiet -r -J -joliet-long -V YOUR_FILES -graft-points -o "$out" "${put[@]}" 2> /dev/null ) \
		|| die "Your files could not be put on its disc. Is the drive full?"
}


#    The computer


describe() {
	local disc=$1 cpus drive=""
	[[ -n "$disc" ]] && drive="<disk type='file' device='cdrom'><source file='$disc'/><target dev='sdb' bus='sata'/><readonly/></disk>"
	cpus=$(( $(nproc) / 2 )); (( cpus < 1 )) && cpus=1; (( cpus > 4 )) && cpus=4
	cat << EOF
<domain type='kvm'>
  <name>$NAME</name>
  <memory unit='MiB'>$MEM</memory>
  <vcpu>$cpus</vcpu>
  <os><type arch='x86_64' machine='q35'>hvm</type><boot dev='cdrom'/></os>
  <features><acpi/><apic/></features>
  <cpu mode='host-passthrough'/>
  <on_poweroff>destroy</on_poweroff><on_reboot>restart</on_reboot><on_crash>destroy</on_crash>
  <devices>
    <disk type='file' device='cdrom'><source file='$ISO'/><target dev='sda' bus='sata'/><readonly/></disk>
    $drive
    <controller type='usb' model='none'/>
    <interface type='network'><source network='default'/><model type='virtio'/></interface>
    <input type='tablet' bus='virtio'/><input type='keyboard' bus='virtio'/>
    <graphics type='spice'><listen type='none'/><clipboard copypaste='no'/><filetransfer enable='no'/></graphics>
    <sound model='ich9'/><audio id='1' type='spice'/>
    <video><model type='virtio'><resolution x='1600' y='900'/></model></video>
    <rng model='virtio'><backend model='random'>/dev/urandom</backend></rng>
    <memballoon model='none'/>
  </devices>
</domain>
EOF
}

open() {
	local disc="" line said=""
		# Ai - one at a time: a second start must not take the first one's disc away
	exec 9> "$PLACE/.open" || die "The folder $PLACE is missing. In a terminal: rebuild --only 40-virt"
	flock -n 9 || die "It is open already."
	work="$(mktemp -d)"
		# Ai - a disc a crash left behind goes at the next start
	rm -f "$PLACE"/files-*.iso
		# Ai - your files' disc goes first, whatever else fails; bash forgets
		#      V_PID when virsh has ended by itself
		#      work is not local: the end comes after this function
	trap 'rm -f "${PLACE:?}"/files-*.iso; [[ -z "${work:-}" ]] || rm -rf "$work"; [[ -z "${V_PID:-}" ]] || kill "$V_PID" 2> /dev/null' EXIT

	shopt -s nullglob dotglob
	(( $# )) || set -- "$IN"/*
	shopt -u nullglob dotglob
	if (( $# )); then disc="$PLACE/files-$$.iso"; files "$disc" "$@"; fi
	describe "$disc" > "$work/it.xml"

	coproc V { exec 9>&-; exec virsh -c qemu:///system 2>&1; }
	printf 'create %s --autodestroy\n' "$work/it.xml" >&"${V[1]}"
	while IFS= read -r -t 120 line <&"${V[0]}"; do
		case "$line" in
			*"created from"*) said=yes; break ;;
			*uthentica*|*uthoriz*) die "It needs your admin password to start." ;;
				# Ai - virsh says first that it failed and on the next line why
			*rror:*) said="${line#*rror: }"
				read -r -t 1 line <&"${V[0]}" && [[ "$line" == *rror:* ]] && said="${line#*rror: }"
				case "$said" in *uthentica*|*uthoriz*) die "It needs your admin password to start." ;; esac
				die "It did not start: $said" ;;
		esac
	done
	[[ "$said" == yes ]] || die "It did not start."
	virt-viewer -c qemu:///system --attach "$NAME" > /dev/null 2>&1 9>&- || true
}


case "${1:-}" in
	get)       get ;;
	-h|--help) sed -n '4,8s/^\t#      \{0,1\}//p' "$0" ;;
	*)
		if [[ ! -f "$ISO" ]]; then
				# Ai - the first time there is something to see and to wait for
			[[ -t 1 ]] || exec kitty --title "Throwaway computer" "$0" "$@"
			get
		fi
		open "$@" ;;
esac
