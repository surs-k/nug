#!/usr/bin/env bash

	# Ai - limine-header-fix
	#      writes /boot/limine.conf in the one shape that starts on its own AND
	#      has room for snapshot entries, and checks that it really does
	#      not a stage, iso.sh runs it from the repo and 10-base installs it as
	#      /usr/local/bin/limine-header-fix, so there is only one copy of the logic
	#      with the boot seal on (seal.sh) it also keeps the seal in step: the
	#      fingerprint after every boot file, and the signed Limine that
	#      carries the menu's own fingerprint

set -euo pipefail


#    Usage


usage() {
	cat << 'USAGEEOF'

  limine-header-fix               repair the boot menu, keep snapshot entries
  limine-header-fix --check       only report, change nothing
  limine-header-fix --flat        emergency shape, no snapshots in the menu
  limine-header-fix --nested      normal shape, snapshots in the menu
  limine-header-fix --timeout 3   seconds the menu waits before starting

  --root /mnt                     work on an install that is not running yet
  --quiet                         say nothing unless something changed

  with the seal on (sudo seal on):
  limine-header-fix --trust-now   seal on runs this once: every file the
                                  menu points at counts as vouched for

USAGEEOF
}


#    Options


ROOT=""
MODE_ARG=""
TIMEOUT_ARG=""
CHECK=no
QUIET=no
TRUST_NOW=no

while [[ $# -gt 0 ]]; do
	case "$1" in
		--root)    ROOT="${2:-}"; ROOT="${ROOT%/}"; shift 2 ;;
		--flat)    MODE_ARG=flat;   shift ;;
		--nested)  MODE_ARG=nested; shift ;;
		--timeout) TIMEOUT_ARG="${2:-}"; shift 2 ;;
		--check)   CHECK=yes; shift ;;
		--quiet)   QUIET=yes; shift ;;
		--trust-now) TRUST_NOW=yes; shift ;;
		-h|--help) usage; exit 0 ;;
		*)
			printf 'unknown option: %s\n' "$1" >&2
			usage >&2
			exit 2 ;;
	esac
done

BOOT="$ROOT/boot"
CONF="$BOOT/limine.conf"
SETTINGS="$ROOT/etc/rebuild-boot.conf"
CMDFILE="$ROOT/etc/kernel/cmdline"
MIDFILE="$ROOT/etc/machine-id"

OS_NAME="Arch Linux"
KERNEL_NAME="Linux"

	# Ai - the spare kernel, linux-lts, sits right under the standard one
	#      it is only written while its files are on the ESP
SPARE_NAME="Linux LTS"


#    Settings


## Read

	# Ai - BOOT_MODE, BOOT_TIMEOUT and BOOT_SEAL live in /etc/rebuild-boot.conf
	#      read line by line rather than sourced, so nothing in it can run
	#      BOOT_SEAL is only ever written by seal.sh
BOOT_MODE=nested
BOOT_TIMEOUT=3
BOOT_SEAL=off

if [[ -f "$SETTINGS" ]]; then
	while IFS='=' read -r k v; do
		v="${v//\"/}"
		case "$k" in
			BOOT_MODE)    BOOT_MODE="$v" ;;
			BOOT_TIMEOUT) BOOT_TIMEOUT="$v" ;;
			BOOT_SEAL)    BOOT_SEAL="$v" ;;
		esac
	done < "$SETTINGS"
fi

[[ -n "$MODE_ARG" ]]    && BOOT_MODE="$MODE_ARG"
[[ -n "$TIMEOUT_ARG" ]] && BOOT_TIMEOUT="$TIMEOUT_ARG"


## Validate

case "$BOOT_MODE" in
	nested|flat) ;;
	*) printf 'BOOT_MODE must be nested or flat, got: %s\n' "$BOOT_MODE" >&2; exit 2 ;;
esac

	# Ai - a number only, "no" would mean never start on its own
if [[ ! "$BOOT_TIMEOUT" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
	printf 'BOOT_TIMEOUT must be a number of seconds, got: %s\n' "$BOOT_TIMEOUT" >&2
	exit 2
fi

case "$BOOT_SEAL" in
	on|off) ;;
	*) printf 'BOOT_SEAL must be on or off, got: %s\n' "$BOOT_SEAL" >&2; exit 2 ;;
esac

if [[ "$TRUST_NOW" == yes && "$BOOT_SEAL" != on ]]; then
	printf '--trust-now is only for seal on\n' >&2
	exit 2
fi


#    Model


## Menu

	# Ai - reads a limine.conf and reports which entry limine will start
	#      limine numbers the entries it shows, and a folder only shows its
	#      contents when it is expanded with a plus, so both are tracked here
	#      the same number is also counted as a flat list, and the two have to
	#      agree, so the answer does not depend on which way limine counts
# shellcheck disable=SC2016  # an awk program: its $ belong to awk
MENU_AWK='
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }

BEGIN { n = 0; cur = 0 }

{
	t = trim($0)
	if (t == "" || substr(t, 1, 1) == "#") next

	if (substr(t, 1, 1) == "/") {
		d = 0
		while (substr(t, d + 1, 1) == "/") d++
		rest = substr(t, d + 1)
		plus = 0
		if (substr(rest, 1, 1) == "+") { plus = 1; rest = substr(rest, 2) }
		n++
		depth[n] = d; expd[n] = plus; title[n] = trim(rest)
		proto[n] = ""; kpath[n] = ""; cmd[n] = ""; mods[n] = ""
		cur = n
		next
	}

	p = index(t, ":")
	if (p == 0) next
	key = tolower(trim(substr(t, 1, p - 1)))
	val = trim(substr(t, p + 1))

	if (key == "timeout" || key == "default_entry" || key == "quiet" || key == "remember_last_entry") {
		if (!(key in glob)) glob[key] = val
		next
	}

	if (cur == 0) next
	if (key == "protocol") proto[cur] = val
	else if (key == "path" || key == "kernel_path") kpath[cur] = val
	else if (key == "cmdline" || key == "kernel_cmdline") cmd[cur] = val
	else if (key == "module_path") mods[cur] = mods[cur] "\n" val
}

END {
	vis = 0
	for (i = 1; i <= n; i++) {
		isdir[i] = (i < n && depth[i + 1] > depth[i]) ? 1 : 0
		ok = 1
		for (k = 1; k < depth[i]; k++) if (!(k in anc) || anc[k] == 0) ok = 0
		anc[depth[i]] = expd[i]
		for (k = depth[i] + 1; k <= 16; k++) if (k in anc) delete anc[k]
		if (depth[i] == 1) top = title[i]
		parent[i] = (depth[i] == 1) ? "" : top
		if (ok) { vis++; vorder[vis] = i }
	}

	os = 0; osplus = 0; kfirst = 0; smark = 0; snaps = 0; zone = ""
	for (i = 1; i <= n; i++) {
		if (depth[i] == 1) {
			zone = ""; sub_zone = ""
			if (title[i] == osname && os == 0) { os = i; osplus = expd[i]; zone = "os" }
			continue
		}
		if (zone == "os" && depth[i] == 2) {
			if (i == os + 1 && tolower(title[i]) == tolower(kname) && proto[i] != "") kfirst = 1
			sub_zone = (title[i] == "Snapshots") ? "snap" : ""
			if (sub_zone == "snap") smark = 1
			continue
		}
		if (zone == "os" && sub_zone == "snap" && depth[i] >= 3 && proto[i] != "") snaps++
	}

	print "entries=" n
	print "has_timeout=" (("timeout" in glob) ? 1 : 0)
	print "timeout=" glob["timeout"]
	print "quiet=" glob["quiet"]
	print "remember=" glob["remember_last_entry"]

	de = ("default_entry" in glob) ? glob["default_entry"] : "1"
	print "default=" de

	vi = 0; fi = 0
	if (de ~ /^[0-9]+$/) {
		idx = de + 0
		if (idx >= 1 && idx <= vis) vi = vorder[idx]
		if (idx >= 1 && idx <= n) fi = idx
	}
	print "vis_entry=" vi
	print "flat_entry=" fi

	if (vi > 0) {
		print "title=" title[vi]
		print "parent=" parent[vi]
		print "dir=" isdir[vi]
		print "protocol=" proto[vi]
		print "path=" kpath[vi]
		print "cmdline=" cmd[vi]
		m = split(mods[vi], parts, "\n")
		for (j = 1; j <= m; j++) if (parts[j] != "") print "module=" parts[j]
	}

	print "os_found=" (os > 0 ? 1 : 0)
	print "os_plus=" osplus
	print "kernel_first=" kfirst
	print "snap_marker=" smark
	print "snap_entries=" snaps
}
'


## Split

	# Ai - takes an existing limine.conf apart into the pieces worth keeping
	#      the Arch entry itself is always rebuilt from the real files, what is
	#      kept is everything under it except the kernel, which is where the
	#      snapshot tool writes its entries, plus any other top level entries
# shellcheck disable=SC2016  # an awk program: its $ belong to awk
SPLIT_AWK='
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t\r]+$/, "", s); return s }

BEGIN { zone = "hdr"; seen = 0; sz = "own" }

{
	line = $0
	sub(/\r$/, "", line)
	t = trim(line)

	if (substr(t, 1, 1) == "/") {
		d = 0
		while (substr(t, d + 1, 1) == "/") d++
		nm = substr(t, d + 1)
		if (substr(nm, 1, 1) == "+") nm = substr(nm, 2)
		nm = trim(nm)

		if (d == 1) {
			if (nm == osname && !seen) { zone = "os"; seen = 1; sz = "own"; next }
			else if (nm == osname)     { zone = "drop"; next }
			else                       zone = "rest"
		} else if (zone == "os" && d == 2) {
			if (tolower(nm) == tolower(kname))      sz = "skip"
			else if (tolower(nm) == tolower(sname)) sz = "skip"
			else if (nm == "Snapshots" && !keepsnap) sz = "skip"
			else                                    sz = "keep"
		}
	} else if (substr(t, 1, 1) != "#") {
		p = index(t, ":")
		if (p > 0) {
			k = tolower(trim(substr(t, 1, p - 1)))
			if (k == "timeout" || k == "default_entry" || k == "quiet" || k == "remember_last_entry") next
		}
	}

	if (zone == "hdr")       print line > hdrfile
	else if (zone == "os")   { if (sz == "keep") print line > keepfile }
	else if (zone == "rest") print line > restfile
}
'


#    Check


## Paths

	# Ai - boot():/x means /x on the partition holding limine.conf, which is
	#      the ESP mounted at /boot
boot_file() {
	local p=$1
	p="${p%%#*}"
	case "$p" in
		boot\(\):/*) printf '%s/%s' "$BOOT" "${p#boot():/}" ;;
		*)           return 1 ;;
	esac
}


## Report

row() { printf '  %-16s %s\n' "$1" "$2"; }

secs() { [[ "$1" == 1 ]] && printf '1 second' || printf '%s seconds' "$1"; }

check_conf() {
	local conf=$1
	local shown=${2:-$1}
	local out line k v f
	local has_timeout=0 timeout="" quiet="" remember="" default="" vis=0 flat=0
	local title="" parent="" dir=0 protocol="" kpath="" cmdline=""
	local os_found=0 os_plus=0 kernel_first=0 snap_marker=0 snap_entries=0
	local -a modules=()
	local bad=0

	if [[ ! -f "$conf" ]]; then
		row "limine.conf" "missing: $conf"
		return 1
	fi

	out="$(awk -v osname="$OS_NAME" -v kname="$KERNEL_NAME" "$MENU_AWK" "$conf")"

	while IFS= read -r line; do
		k="${line%%=*}"
		v="${line#*=}"
		case "$k" in
			has_timeout)  has_timeout="$v" ;;
			timeout)      timeout="$v" ;;
			quiet)        quiet="$v" ;;
			remember)     remember="$v" ;;
			default)      default="$v" ;;
			vis_entry)    vis="$v" ;;
			flat_entry)   flat="$v" ;;
			title)        title="$v" ;;
			parent)       parent="$v" ;;
			dir)          dir="$v" ;;
			protocol)     protocol="$v" ;;
			path)         kpath="$v" ;;
			cmdline)      cmdline="$v" ;;
			module)       modules+=("$v") ;;
			os_found)     os_found="$v" ;;
			os_plus)      os_plus="$v" ;;
			kernel_first) kernel_first="$v" ;;
			snap_marker)  snap_marker="$v" ;;
			snap_entries) snap_entries="$v" ;;
		esac
	done <<< "$out"

	row "file" "$shown"

		# Ai - every line below that says FAIL is a reason it would not start alone
	if [[ "$has_timeout" != 1 ]]; then
		row "timeout" "FAIL  missing"
		bad=1
	elif [[ ! "$timeout" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
		row "timeout" "FAIL  $timeout, it would never start on its own"
		bad=1
	else
		row "timeout" "$(secs "$timeout")"
	fi

	if [[ "${quiet,,}" == yes ]]; then
		row "quiet" "FAIL  on, it hides the reason a boot fails"
		bad=1
	fi

	if [[ "${remember,,}" == yes ]]; then
		row "remember" "FAIL  on, one snapshot boot would become the default"
		bad=1
	fi

	if [[ ! "$default" =~ ^[0-9]+$ ]]; then
		row "default entry" "FAIL  $default is not an entry number"
		bad=1
	elif (( vis == 0 )); then
		row "default entry" "FAIL  #$default is past the end of the menu"
		bad=1
	elif (( vis != flat )); then
		row "default entry" "FAIL  #$default means different entries depending on how it is counted"
		bad=1
	else
		if [[ -n "$parent" ]]; then
			row "default entry" "#$default  $title, inside $parent"
		else
			row "default entry" "#$default  $title"
		fi

			# Ai - a folder has nothing of its own to check, and it is the
			#      one reason that matters, the rest would only be noise
		if (( dir == 1 )); then
			row "shape" "FAIL  that entry is a folder, limine will not start a folder"
			bad=1
		elif [[ -z "$protocol" ]]; then
			row "protocol" "FAIL  none, the entry cannot boot"
			bad=1
		fi

		if (( dir == 1 )); then
			:
		elif [[ -z "$kpath" ]]; then
			row "kernel" "FAIL  no path"
			bad=1
		elif f="$(boot_file "$kpath")"; then
				# Ai - shown without its fingerprint, the seal's own row checks those
			if [[ -f "$f" ]]; then
				row "kernel" "${kpath%%#*}  found"
			else
				row "kernel" "FAIL  ${kpath%%#*}  not on the ESP"
				bad=1
			fi
		else
			row "kernel" "${kpath%%#*}  not checked"
		fi

		(( dir == 1 )) && modules=()

		for v in "${modules[@]}"; do
			if f="$(boot_file "$v")"; then
				if [[ -f "$f" ]]; then
					row "module" "${v%%#*}  found"
				else
					row "module" "FAIL  ${v%%#*}  not on the ESP"
					bad=1
				fi
			else
				row "module" "${v%%#*}  not checked"
			fi
		done

		if (( dir == 0 )) && [[ "$cmdline" != *root=* ]]; then
			row "cmdline" "FAIL  no root=, the kernel would not find the system"
			bad=1
		fi
	fi

	if [[ "$BOOT_MODE" == nested ]]; then
		if (( os_found == 0 || os_plus == 0 || kernel_first == 0 )); then
			row "shape" "FAIL  not /+$OS_NAME with //$KERNEL_NAME first inside it"
			bad=1
		fi

		if [[ -n "$cmdline" && "$cmdline" != *rootflags=subvol=/@* ]]; then
			row "snapshots" "warn  cmdline lacks rootflags=subvol=/@, the snapshot tool needs it"
		fi

		if (( snap_marker == 1 )); then
			row "snapshots" "$snap_entries in the menu"
		else
			row "snapshots" "none yet, the menu gets them once 50-bkp-net runs"
		fi
	fi

	if grep -q 'boot():/vmlinuz-linux-lts' "$conf"; then
		if [[ -f "$BOOT/vmlinuz-linux-lts" && -f "$BOOT/initramfs-linux-lts.img" ]]; then
			row "spare kernel" "$SPARE_NAME  in the menu, files found"
		else
			row "spare kernel" "FAIL  $SPARE_NAME is in the menu but its files are not on the ESP"
			bad=1
		fi
	elif [[ -f "$BOOT/vmlinuz-linux-lts" ]]; then
		row "spare kernel" "warn  installed but not in the menu, run limine-header-fix"
	fi

	if (( bad == 0 )); then
		row "result" "starts on its own"
		return 0
	fi

	row "result" "FAIL  would not start on its own"
	return 1
}


#    Seal


	# Ai - the boot seal goes on once, by seal on (seal.sh); until then
	#      BOOT_SEAL is off and the menu is written as before, with no
	#      fingerprints in it
	#      with it on, the firmware starts Limine only with your signature on
	#      it, Limine reads this menu only if it matches the fingerprint
	#      Limine carries, and starts a file only if it matches the one after
	#      its path:   path: boot():/vmlinuz-linux#<b2sum>
	#      a fingerprint is only written for a file something vouches for,
	#      never for whatever is on the ESP: the ESP is not encrypted, so a
	#      file swapped while the PC was off would be blessed by the next update
	#      what vouches, all of it on the encrypted disk:
	#        a kernel: the same bytes as an installed kernel package
	#        an initramfs: mkinitcpio's hook notes each one as it builds it
	#        a file a package put on the ESP: the package's own checksum
	#        a snapshot copy: the same bytes as a file vouched for before
	#        every file in the menu the moment the seal went on
	#      a file nothing vouches for gets no fingerprint, so only its entry
	#      is refused at start, and the run says so

SEAL_DIR="$ROOT/var/lib/rebuild/seal"
TRUSTED="$SEAL_DIR/trusted"
KEPT="$SEAL_DIR/limine.efi"
MADE="$SEAL_DIR/made-from"
LIMINE_EFI="$ROOT/usr/share/limine/BOOTX64.EFI"
LOADERS=("$BOOT/EFI/limine/limine_x64.efi" "$BOOT/EFI/BOOT/BOOTX64.EFI")
	# Ai - a copy of the menu the signed Limine carries, so there is always one
	#      that starts, whatever another tool did to the menu itself
SEALED="$CONF.sealed"


## Paths

	# Ai - a path line: indent, key, its boot():/ file, maybe a fingerprint
	#      a $ before boot() marks a gzip file, fingerprinted as it is stored
PATH_RE='^([[:space:]]*)([A-Za-z_]+)[[:space:]]*:[[:space:]]*([$]?boot[(][)]:/[^#[:space:]]+)(#[0-9A-Fa-f]*)?[[:space:]]*$'

	# Ai - any other line that ends in a fingerprint
OTHER_RE='^(.*)#[0-9A-Fa-f]{128}[[:space:]]*$'

	# Ai - what the kernel is told at start; one changed word there can hand
	#      over the system, whatever the files are
LINE_RE='^[[:space:]]*([Kk][Ee][Rr][Nn][Ee][Ll]_)?[Cc][Mm][Dd][Ll][Ii][Nn][Ee][[:space:]]*:[[:space:]]*(.*)$'
one_space() { local w; read -ra w <<< "$1"; printf '%s' "${w[*]-}"; }

	# Ai - known: today's own line, the same one for a rewind point, or one the
	#      last signed menu had
line_ok() {
	local l
	l="$(one_space "$1")"
	[[ -n "${OK_LINES["=$l"]:-}" || "$TRUST_NOW" == yes ]] && return 0
	l="$(sed -E 's|/@snapshots/[0-9]+/snapshot|/@|; s| systemd\.volatile=overlay$||' <<< "$l")"
	[[ "$l" == "$(one_space "$CMDLINE")" ]]
}

is_path_key() {
	case "${1,,}" in
		path|kernel_path|module_path|image_path|dtb_path) return 0 ;;
	esac
	return 1
}

target_file() {
	local t=${1#\$}
	printf '%s/%s' "$BOOT" "${t#boot():/}"
}

b2() { b2sum < "$1" | cut -d' ' -f1; }

	# Ai - where Limine keeps its menu's fingerprint: one place, inside the part
	#      your signature covers; the same words anywhere else in the file, or
	#      twice, prove nothing, since bytes after that part can be added freely
MARK='++CONFIG_B2SUM_SIGNATURE++'
slot() { grep -aboF -e "$MARK" "$1" 2> /dev/null | cut -d: -f1; }
carries() {
	local at
	at="$(slot "$LIMINE_EFI")"
	[[ "$at" =~ ^[0-9]+$ && "$(slot "$1")" == "$at" ]] || return 1
	[[ "$(tail -c +$(( at + ${#MARK} + 1 )) "$1" | head -c 128)" == "$2" ]]
}

	# Ai - is this file the menu that both copies of Limine carry, and are
	#      they signed with your key? then its fingerprints were written by
	#      this tool, in whichever rewind point the system runs now
	#      without sbctl the copy kept on the encrypted disk answers instead
carried() {
	local f want
	[[ -f "$1" ]] || return 1
	want="$(b2 "$1")"
	for f in "${LOADERS[@]}"; do
		if command -v sbctl > /dev/null; then
			carries "$f" "$want" || return 1
			[[ "$(sbctl --disable-landlock verify "$f" 2>&1 || true)" == *"is signed"* ]] || return 1
		else
			cmp -s "$KEPT" "$f" && [[ "$(cat "$MADE" 2> /dev/null)" == "$want "* ]] || return 1
		fi
	done
	return 0
}

	# Ai - another tool may have written the menu before this one runs; a menu
	#      the signed Limine does not carry stops the PC at start, so however
	#      this run ends early, the last menu that starts goes back
keep_start() {
	[[ "$BOOT_SEAL" == on && -z "$ROOT" ]] || return 0
	if ! carried "$CONF" && carried "$SEALED"; then
		cp -f "$SEALED" "$CONF.back" && mv -f "$CONF.back" "$CONF" && sync \
			&& printf '\n  boot seal: the last menu that starts is back in place\n\n' >&2
	fi
	return 0
}

declare -A SUM_OF=() OK_SUMS=() OK_LINES=()
FP=""
REFUSED=()
USED=()

	# Ai - a file's fingerprint, worked out once per run, left in FP
sum_of() {
	if [[ -z "${SUM_OF[$1]:-}" ]]; then
		SUM_OF[$1]="$(b2 "$1")"
	fi
	FP="${SUM_OF[$1]}"
}


## Vouch

load_trusted() {
	local s _ k c line told full bare
		# Ai - going back to an older system brings its older list along, which
		#      does not know the files the newer rewind points start from
	for c in "$CONF" "$SEALED"; do
		carried "$c" || continue
			# Ai - a refused entry stays in the signed menu without its
			#      fingerprints, so its start line says nothing; only a line whose
			#      files all have one was looked at and found right
			#      the extra "/" at the end closes the last entry
		told="" full=0 bare=0
		while IFS= read -r line; do
			if [[ "$line" =~ ^[[:space:]]*/ ]]; then
				if [[ -n "$told" ]] && (( full > 0 && bare == 0 )); then
					OK_LINES["=$told"]=1
				fi
				told="" full=0 bare=0
			elif [[ "$line" =~ $LINE_RE ]]; then
				told="$(one_space "${BASH_REMATCH[2]}")"
			elif [[ "$line" =~ $PATH_RE ]] && is_path_key "${BASH_REMATCH[2]}"; then
				[[ "$line" =~ $PATH_RE ]]
				s=${BASH_REMATCH[4]#\#}
				if [[ "$s" =~ ^[0-9a-f]{128}$ ]]; then
					OK_SUMS[$s]=1
					full=$(( full + 1 ))
				else
					bare=$(( bare + 1 ))
				fi
			fi
		done < <(cat "$c"; printf '\n/\n')
		break
	done
	if [[ -f "$TRUSTED" ]]; then
		while read -r s _; do
			if [[ "$s" =~ ^[0-9a-f]{128}$ ]]; then
				OK_SUMS[$s]=1
			fi
		done < "$TRUSTED"
	fi
	for k in "$ROOT"/usr/lib/modules/*/vmlinuz; do
		if [[ -f "$k" ]]; then
			sum_of "$k"
			OK_SUMS[$FP]=1
		fi
	done
	return 0
}

	# Ai - a file a package put on the ESP, the microcode for one, has to
	#      match the checksum pacman keeps for it
from_package() {
	local f=$1 pkg ver mtree want have
	pkg="$(pacman -Qqo "$f" 2> /dev/null | head -n1)" || return 1
	[[ -n "$pkg" ]] || return 1
	ver="$(pacman -Q "$pkg" 2> /dev/null | awk '{print $2}')" || return 1
	mtree="/var/lib/pacman/local/$pkg-$ver/mtree"
	[[ -f "$mtree" ]] || return 1
	want="$(zcat "$mtree" 2> /dev/null | awk -v p="./${f#/}" '
		$1 == p { for (i = 2; i <= NF; i++) if (sub(/^sha256digest=/, "", $i)) print $i }' || true)"
	[[ -n "$want" ]] || return 1
	have="$(sha256sum < "$f" | cut -d' ' -f1)"
	[[ "$have" == "$want" ]]
}

	# Ai - leaves in FP the fingerprint to write for a boot():/ path, or
	#      fails when its file is missing or nothing vouches for it
vouch() {
	local target=$1 f inner
	f="$(target_file "$target")"
	[[ -f "$f" ]] || return 1
	sum_of "$f"
	[[ -n "${OK_SUMS[$FP]:-}" ]] && return 0
	if [[ "$TRUST_NOW" == yes ]]; then
		OK_SUMS[$FP]=1
		return 0
	fi
	if [[ "$target" == \$* ]]; then
		inner="$(gzip -dc < "$f" 2> /dev/null | b2sum | cut -d' ' -f1 || true)"
		if [[ -n "${OK_SUMS[$inner]:-}" ]]; then
			OK_SUMS[$FP]=1
			return 0
		fi
	fi
	if from_package "$f"; then
		OK_SUMS[$FP]=1
		return 0
	fi
	return 1
}


## Write

	# Ai - every path line gets a fresh fingerprint, or none when nothing
	#      vouches for its file, an old one is never carried over
seal_paths() {
	local in=$1 out=$2 line pad key target n=0 entry=0
	local -A strange=()
	: > "$out"
		# Ai - an entry's files get their fingerprints only when its start line
		#      is one this tool knows, and that line comes after them
	while IFS= read -r line || [[ -n "$line" ]]; do
		n=$(( n + 1 ))
		if [[ "$line" =~ ^[[:space:]]*/ ]]; then
			entry=$n
		elif [[ "$line" =~ $LINE_RE ]] && ! line_ok "${BASH_REMATCH[2]}"; then
			strange[$entry]=1
		fi
	done < "$in"
	n=0 entry=0
	while IFS= read -r line || [[ -n "$line" ]]; do
		n=$(( n + 1 ))
		[[ ! "$line" =~ ^[[:space:]]*/ ]] || entry=$n
		if [[ "$line" =~ $PATH_RE ]] && is_path_key "${BASH_REMATCH[2]}"; then
			pad=${BASH_REMATCH[1]} key=${BASH_REMATCH[2]} target=${BASH_REMATCH[3]}
			if [[ -n "${strange[$entry]:-}" ]]; then
				line="$pad$key: $target"
				REFUSED+=("an entry with a start line nobody here wrote: $target")
			elif vouch "$target"; then
				line="$pad$key: $target#$FP"
				USED+=("$FP $target")
			else
				line="$pad$key: $target"
				REFUSED+=("$target")
			fi
		elif [[ "$line" =~ $OTHER_RE ]]; then
				# Ai - a fingerprint this tool did not write, on a file it cannot
				#      look at or a line that starts nothing: never signed
			line="${BASH_REMATCH[1]}"
			REFUSED+=("$(printf '%s' "${line#"${line%%[![:space:]]*}"}" | cut -c1-80)")
		fi
		printf '%s\n' "$line" >> "$out"
	done < "$in"
	return 0
}

	# Ai - with the seal off no fingerprint is kept, so none can go stale
unseal_paths() {
	local in=$1 out=$2 line
	: > "$out"
	while IFS= read -r line || [[ -n "$line" ]]; do
		if [[ "$line" =~ $PATH_RE ]] && is_path_key "${BASH_REMATCH[2]}" && [[ -n "${BASH_REMATCH[4]}" ]]; then
			line="${BASH_REMATCH[1]}${BASH_REMATCH[2]}: ${BASH_REMATCH[3]}"
		fi
		printf '%s\n' "$line" >> "$out"
	done < "$in"
	return 0
}

	# Ai - only the fingerprints the menu uses now are kept; mkinitcpio's
	#      hook adds to the same list, under the same lock
save_trusted() {
	local tmp
	install -d -m 755 "$SEAL_DIR"
	tmp="$(mktemp "$SEAL_DIR/.trusted.XXXXXX")"
	if (( ${#USED[@]} )); then
		printf '%s\n' "${USED[@]}" | sort -u -k1,1 > "$tmp"
	fi
	if [[ -f "$TRUSTED" ]] && cmp -s "$tmp" "$TRUSTED"; then
		rm -f "$tmp"
	else
		chmod 644 "$tmp"
		mv -f "$tmp" "$TRUSTED"
	fi
	return 0
}


## Limine

	# Ai - the Limine for a menu: the package's own copy, the menu's
	#      fingerprint put in, then signed with your key
	#      always from a fresh copy: sbctl cannot sign a Limine that already
	#      carries a fingerprint and a signature (sbctl issue 408)
	#      the signed copy is kept, so a run that changes nothing writes nothing
	#      sbctl runs without its landlock sandbox: the snapshot tool's service
	#      starts this, and its system call filter would stop sbctl's
LOADER_NEW=""
MADE_NEW=""

make_loader() {
	local conf=$1 want made f same=1 out
	want="$(b2 "$conf")"
	made="$want $(b2 "$LIMINE_EFI")"
	if [[ -f "$KEPT" && "$(cat "$MADE" 2> /dev/null)" == "$made" ]]; then
		for f in "${LOADERS[@]}"; do
			cmp -s "$KEPT" "$f" || same=0
		done
		(( same )) && return 0
	fi
	cp "$LIMINE_EFI" "$WORK/fresh.efi"
	if ! out="$(limine enroll-config --quiet "$WORK/fresh.efi" "$want" 2>&1)"; then
		printf 'boot seal: Limine would not take the menu'\''s fingerprint\n%s\n' "$out" >&2
		return 1
	fi
	if ! out="$(sbctl --disable-landlock sign -o "$WORK/signed.efi" "$WORK/fresh.efi" 2>&1)"; then
		printf 'boot seal: sbctl could not sign Limine\n%s\n' "$out" >&2
		return 1
	fi
	if ! grep -aqF "++CONFIG_B2SUM_SIGNATURE++$want" "$WORK/signed.efi"; then
		printf 'boot seal: the signed Limine lost the menu'\''s fingerprint\n' >&2
		return 1
	fi
	out="$(sbctl --disable-landlock verify "$WORK/signed.efi" 2>&1 || true)"
	if [[ "$out" != *"is signed"* ]]; then
		printf 'boot seal: sbctl does not find your signature on the new Limine\n%s\n' "$out" >&2
		return 1
	fi
	LOADER_NEW="$WORK/signed.efi"
	MADE_NEW="$made"
	return 0
}

	# Ai - both copies, the boot entry's and the firmware's fallback path
	#      written beside the old ones first, while the old pair still starts;
	#      what is left then is renaming, so a full disk stops it in time
ready_loader() {
	local f
	[[ -n "$LOADER_NEW" ]] || return 0
	for f in "${LOADERS[@]}"; do
		mkdir -p "$(dirname "$f")"
		if ! { cp -f "$LOADER_NEW" "$f.new" && cmp -s "$LOADER_NEW" "$f.new"; }; then
			rm -f "${LOADERS[@]/%/.new}"
			printf 'boot seal: no room for the new Limine on the boot partition\n' >&2
			return 1
		fi
	done
	sync
}
put_loader() {
	local f
	if [[ -z "$LOADER_NEW" ]]; then
		cmp -s "$CONF" "$SEALED" || cp -f "$CONF" "$SEALED"
		return 0
	fi
	for f in "${LOADERS[@]}"; do
		mv -f "$f.new" "$f"
	done
	sync
	cp -f "$CONF" "$SEALED"
	sync
	install -d -m 755 "$SEAL_DIR"
	cp -f "$LOADER_NEW" "$KEPT"
	printf '%s\n' "$MADE_NEW" > "$MADE"
	printf 'boot seal: Limine renewed, signed with your key and carrying this menu'\''s fingerprint\n'
	return 0
}


## Check

	# Ai - every path carries a fingerprint that matches its file, and both
	#      copies of Limine are the one made for this menu
	#      reads only, so any user can run it, the report too
seal_check() {
	local conf=$1 line target old f n=0 bare=0 off=0 bad=0 same=1
	while IFS= read -r line || [[ -n "$line" ]]; do
		if [[ "$line" =~ $PATH_RE ]] && is_path_key "${BASH_REMATCH[2]}"; then
			target=${BASH_REMATCH[3]} old=${BASH_REMATCH[4]#\#}
			n=$(( n + 1 ))
			f="$(target_file "$target")"
			if [[ -z "$old" ]]; then
				bare=$(( bare + 1 ))
			elif [[ ! -f "$f" ]]; then
				off=$(( off + 1 ))
			else
				sum_of "$f"
				[[ "$FP" == "$old" ]] || off=$(( off + 1 ))
			fi
		fi
	done < "$conf"

	if [[ -f "$KEPT" && "$(cat "$MADE" 2> /dev/null)" == "$(b2 "$conf") $(b2 "$LIMINE_EFI")" ]]; then
		for f in "${LOADERS[@]}"; do
			cmp -s "$KEPT" "$f" || same=0
		done
	else
		carried "$conf" || same=0
	fi

	if (( bare )); then
		row "seal" "FAIL  $bare boot file line(s) with no fingerprint, their entries are refused at start"
		bad=1
	fi
	if (( off )); then
		row "seal" "FAIL  $off boot file line(s) whose file changed, their entries are refused at start"
		bad=1
	fi
	if (( ! same )); then
		row "seal" "FAIL  Limine does not carry this menu, the next start is refused: sudo seal again"
		bad=1
	fi
	if (( bad == 0 )); then
		row "seal" "on, $n boot file lines fingerprinted, Limine signed and carrying this menu"
	fi
	return "$bad"
}


if [[ "$CHECK" == yes ]]; then
	printf '\n'
	RC=0
	check_conf "$CONF" || RC=1
	if [[ "$BOOT_SEAL" == on && -f "$CONF" ]]; then
		seal_check "$CONF" || RC=1
	fi
	printf '\n'
	exit "$RC"
fi


#    Write


## Guard

if [[ $EUID -ne 0 ]]; then
	printf 'run with sudo, this writes to the ESP\n' >&2
	exit 1
fi

if [[ ! -d "$BOOT" ]]; then
	printf 'no %s, is the ESP mounted\n' "$BOOT" >&2
	exit 1
fi

	# Ai - the snapshot tool runs this after every save, and a stage may run it
	#      at the same moment, so only one copy writes at a time
trap '(( $? == 0 )) || keep_start' EXIT

	# Ai - Limine takes the first menu it finds, and these places come before
	#      ours; a good copy there with a changed menu in ours is a trick to
	#      get the changed one sealed here, so then ours goes back as well
if [[ "$BOOT_SEAL" == on && -z "$ROOT" ]]; then
	for c in EFI/limine EFI/BOOT boot/limine boot limine; do
		if [[ -f "$BOOT/$c/limine.conf" ]]; then
			mv -f "$BOOT/$c/limine.conf" "$BOOT/$c/limine.conf.disabled"
			printf 'boot seal: a second menu in %s, put there by something else, is moved aside\n' "$c" >&2
			keep_start
		fi
	done
fi

if command -v flock > /dev/null && [[ -d /run/lock ]]; then
	exec 9> /run/lock/limine-header-fix.lock
	flock -w 60 9 || { printf 'another copy is still writing, giving up\n' >&2; exit 1; }
fi


## Inputs

	# Ai - refuse to write anything without a real cmdline to put in it
CMDLINE=""
[[ -f "$CMDFILE" ]] && CMDLINE="$(tr -s '[:space:]' ' ' < "$CMDFILE")"
CMDLINE="${CMDLINE# }"
CMDLINE="${CMDLINE% }"

if [[ -z "$CMDLINE" ]]; then
	printf 'no %s, refusing to write limine.conf\n' "$CMDFILE" >&2
	exit 1
fi

MID=""
[[ -f "$MIDFILE" ]] && MID="$(tr -d '[:space:]' < "$MIDFILE")"

	# Ai - snapshot entries only have a home while the tool that makes them is
	#      installed, once it is gone its old entries go too
SNAPTOOL=no
[[ -x "$ROOT/usr/bin/limine-snapper-sync" ]] && SNAPTOOL=yes

	# Ai - the flat shape has room for one entry only, so no spare there
SPARE=no
[[ -f "$BOOT/vmlinuz-linux-lts" && -f "$BOOT/initramfs-linux-lts.img" ]] && SPARE=yes


## Split

WORK="$(mktemp -d)"
NEW="$(mktemp "$BOOT/.limine.conf.XXXXXX")"

# shellcheck disable=SC2329  # the trap on the next line runs it
cleanup_tmp() { local rc=$?; rm -rf "$WORK"; rm -f "$NEW"; (( rc == 0 || rc == 3 )) || keep_start; }
trap cleanup_tmp EXIT

	# Ai - the rewind tool has just written this menu and no Limine carries it
	#      yet; sealing takes seconds, and a restart or a power cut in those
	#      seconds would find a PC that refuses to start
	#      so the last menu that starts goes back first, and the new one is
	#      worked on beside it
SRC="$CONF"
if [[ "$BOOT_SEAL" == on && -z "$ROOT" && -f "$CONF" ]] && ! cmp -s "$CONF" "$SEALED"; then
	cp -f "$CONF" "$WORK/menu"
	SRC="$WORK/menu"
	keep_start 2> /dev/null
fi

: > "$WORK/hdr"
: > "$WORK/keep"
: > "$WORK/rest"

KEEPSNAP=0
[[ "$SNAPTOOL" == yes ]] && KEEPSNAP=1

if [[ -f "$SRC" ]]; then
	awk -v osname="$OS_NAME" -v kname="$KERNEL_NAME" -v sname="$SPARE_NAME" -v keepsnap="$KEEPSNAP" \
		-v hdrfile="$WORK/hdr" -v keepfile="$WORK/keep" -v restfile="$WORK/rest" \
		"$SPLIT_AWK" "$SRC"
fi

	# Ai - blank lines at either end of a piece are dropped, the gaps between
	#      pieces are put back one at a time below
squeeze() {
	awk '
		NF { for (; blank > 0; blank--) print ""; print; started = 1; next }
		started { blank++ }
	' "$1"
}

HDR="$(squeeze "$WORK/hdr")"
KEEP="$(squeeze "$WORK/keep")"
REST="$(squeeze "$WORK/rest")"

	# Ai - the flat shape cannot hold anything under the entry, a single sub
	#      entry turns it back into a folder
[[ "$BOOT_MODE" == flat ]] && KEEP=""

if [[ "$BOOT_MODE" == nested && "$SNAPTOOL" == yes && "$KEEP" != *//Snapshots* && "$KEEP" != *//+Snapshots* ]]; then
	KEEP="${KEEP:+$KEEP$'\n'}    //Snapshots"
fi


## Build

	# Ai - nested is the normal shape
	#      the folder is expanded with the plus, the kernel is the first thing in
	#      it, so entry 1 is the folder and entry 2 is the kernel, and
	#      default_entry points straight at the kernel
	#      flat is the escape hatch, one bootable entry and nothing under it

kernel_lines() {
	local pad=$1 kern=${2:-linux}
	printf '%sprotocol: linux\n' "$pad"
	printf '%spath: boot():/vmlinuz-%s\n' "$pad" "$kern"
	[[ -f "$BOOT/intel-ucode.img" ]] && printf '%smodule_path: boot():/intel-ucode.img\n' "$pad"
	[[ -f "$BOOT/amd-ucode.img" ]]   && printf '%smodule_path: boot():/amd-ucode.img\n' "$pad"
	printf '%smodule_path: boot():/initramfs-%s.img\n' "$pad" "$kern"
	printf '%scmdline: %s\n' "$pad" "$CMDLINE"
}

{
	printf 'timeout: %s\n' "$BOOT_TIMEOUT"

	[[ "$BOOT_MODE" == nested ]] && printf 'default_entry: 2\n'

	[[ -n "$HDR" ]] && printf '%s\n' "$HDR"

	printf '\n'

	if [[ "$BOOT_MODE" == nested ]]; then
		printf '/+%s\n' "$OS_NAME"
		[[ -n "$MID" ]] && printf '    comment: machine-id=%s\n' "$MID"
		printf '    //%s\n' "$KERNEL_NAME"
		kernel_lines '        '
		if [[ "$SPARE" == yes ]]; then
			printf '    //%s\n' "$SPARE_NAME"
			kernel_lines '        ' linux-lts
		fi
		[[ -n "$KEEP" ]] && printf '%s\n' "$KEEP"
	else
		printf '/%s\n' "$OS_NAME"
		[[ -n "$MID" ]] && printf '    comment: machine-id=%s\n' "$MID"
		kernel_lines '    '
	fi

	if [[ -n "$REST" ]]; then
		printf '\n'
		printf '%s\n' "$REST"
	fi
} > "$NEW"


## Fingerprints

	# Ai - with the seal on every path gets its fingerprint here, see Seal
	#      the keys and the signing live on this PC, so never with --root
if [[ "$BOOT_SEAL" == on ]]; then
	if [[ -n "$ROOT" ]]; then
		printf 'the boot seal is kept on the running system only, not with --root\n' >&2
		exit 1
	fi
	for t in limine sbctl b2sum; do
		command -v "$t" > /dev/null || { printf 'the boot seal needs %s, and it is missing\n' "$t" >&2; exit 1; }
	done
	[[ -f "$LIMINE_EFI" ]] || { printf 'no %s, is limine installed\n' "$LIMINE_EFI" >&2; exit 1; }
	load_trusted
	seal_paths "$NEW" "$WORK/sealed"
else
	unseal_paths "$NEW" "$WORK/sealed"
fi
cat "$WORK/sealed" > "$NEW"


## Prove

	# Ai - the new file has to pass the same check, or it is not written at all
	#      a menu that cannot start is never put in place of one that can
if ! REPORT="$(check_conf "$NEW" "$SRC")"; then
	printf '\n  refusing to write, the result would not start on its own\n\n' >&2
	printf '%s\n\n' "$REPORT" >&2
	exit 1
fi


## Save

	# Ai - a choice given on the command line is remembered for every later run,
	#      including the ones the snapshot tool starts on its own
if [[ -n "$MODE_ARG$TIMEOUT_ARG" || ! -f "$SETTINGS" ]]; then
	mkdir -p "$(dirname "$SETTINGS")"
	printf 'BOOT_MODE=%s\nBOOT_TIMEOUT=%s\n' "$BOOT_MODE" "$BOOT_TIMEOUT" > "$SETTINGS"
	if [[ "$BOOT_SEAL" == on ]]; then
		printf 'BOOT_SEAL=on\n' >> "$SETTINGS"
	fi
fi

	# Ai - with the seal on, the Limine for the new menu is made before the
	#      menu is saved, so a menu never goes in without a Limine that
	#      carries it; if that fails, the old menu and Limine stay as a pair
if [[ "$BOOT_SEAL" == on ]] && ! { make_loader "$NEW" && ready_loader; }; then
	printf '\n  boot seal: Limine was not renewed for this menu\n\n' >&2
	exit 1
fi

if [[ -f "$CONF" ]] && cmp -s "$NEW" "$CONF"; then
	[[ "$QUIET" == yes ]] || printf 'boot menu already correct, %s shape, %s\n' "$BOOT_MODE" "$(secs "$BOOT_TIMEOUT")"
else
	[[ -f "$CONF" ]] && cp -f "$CONF" "$CONF.prev"
	mv -f "$NEW" "$CONF"
	sync
	printf 'boot menu written, %s shape, %s\n' "$BOOT_MODE" "$(secs "$BOOT_TIMEOUT")"
	[[ -f "$CONF.prev" ]] && printf 'previous version kept at %s.prev\n' "$CONF"
fi

if [[ "$BOOT_SEAL" == on ]]; then
	put_loader
	save_trusted
fi

[[ "$QUIET" == yes ]] || printf '%s\n' "$REPORT"

	# Ai - a file nothing vouches for: written with no fingerprint, so its
	#      entry is refused at start; the run fails so the hook or stage shows it
if (( ${#REFUSED[@]} )); then
	printf '\n  boot seal: nothing vouches for these files, so their entries are refused at start:\n' >&2
	printf '%s\n' "${REFUSED[@]}" | sort -u | sed 's/^/    /' >&2
	printf '  if you did not change them, look before you go on\n' >&2
	printf '  to build them again from the encrypted disk: sudo mkinitcpio -P,\n' >&2
	printf '  or reinstall the kernel or microcode package\n\n' >&2
	exit 3
fi


## Watcher

	# Ai - the sync tool cannot work with the flat shape and would complain on
	#      every snapshot, so it is paused with it and resumed with nested
	#      only on a running system, never inside --root
if [[ -z "$ROOT" && -n "$MODE_ARG" ]] && command -v systemctl > /dev/null; then
	if systemctl cat limine-snapper-sync.service > /dev/null 2>&1 \
		&& [[ "$SNAPTOOL" == yes ]]; then
		if [[ "$MODE_ARG" == flat ]]; then
			systemctl disable --now limine-snapper-sync.service > /dev/null 2>&1 || true
			printf 'snapshot sync paused, limine-header-fix --nested turns it back on\n'
		else
			systemctl enable --now limine-snapper-sync.service > /dev/null 2>&1 || true
			printf 'snapshot sync running\n'
		fi
	fi
fi

exit 0
