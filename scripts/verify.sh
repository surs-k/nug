#!/usr/bin/env bash

	# Ai - rebuild verify: what this system really is, in plain words
	#      it changes nothing, it only looks
	#      every line says what was found, why it matters, and the command
	#      that shows the same thing, so nothing here has to be taken on trust
	#      no addresses, serials or keys are printed or saved, only yes and no,
	#      names and counts
	#      stands alone on purpose, a stage library that stops on errors is
	#      the wrong base for a tool whose job is to find them

set -uo pipefail

REPORT="${REPORT:-$HOME/rebuild-report.txt}"

PLAIN=0
[[ "${1:-}" == "--plain" || ! -t 1 ]] && PLAIN=1

if (( PLAIN )); then
	G="" Y="" R="" D="" O=""
else
	G=$'\e[32m' Y=$'\e[33m' R=$'\e[31m' D=$'\e[2m' O=$'\e[0m'
fi

N_OK=0 N_LOOK=0 N_BAD=0 N_GAP=0

	# Ai - run with sudo, the settings it reads are still the owner's
if [[ $EUID -eq 0 && -n "${SUDO_USER:-}" ]]; then
	HOME="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
	export HOME
fi

	# Ai - which machine this is, from the install's answers: the laptop has
	#      no HDD inside, so no copy is asked for there
MACHINE="$(sed -n 's/^MACHINE=//p' "$HOME/.install-config" 2> /dev/null | tail -n1)"
[[ "$MACHINE" == laptop ]] || MACHINE=pc

	# Ai - an older system that still runs HyDE, see 00-lib; the report has to
	#      stay right there until its new install
runs_hyde() { pacman -Qq hyprquery-git > /dev/null 2>&1; }

OUT="$(mktemp)"
trap 'rm -f "$OUT"' EXIT


#    Output

head1() { printf '\n\n%s\n%s\n\n' "$1" "$(printf '%*s' "${#1}" '' | tr ' ' '=')" | tee -a "$OUT"; }

	# Ai - ok    as wanted
	#      look  works, but worth your eyes or a decision
	#      bad   not as wanted, and it weakens something
	#      gap   on the plan (plan.html), not built yet
line() {
	local kind=$1 text=$2 why=${3:-} see=${4:-} tag col
	case "$kind" in
		ok)   tag="[ ok ]"; col=$G; N_OK=$((N_OK+1)) ;;
		look) tag="[look]"; col=$Y; N_LOOK=$((N_LOOK+1)) ;;
		bad)  tag="[ bad]"; col=$R; N_BAD=$((N_BAD+1)) ;;
		gap)  tag="[ gap]"; col=$Y; N_GAP=$((N_GAP+1)) ;;
		*)    tag="[info]"; col=$D ;;
	esac
	printf '  %s%s%s  %s\n' "$col" "$tag" "$O" "$text"
	printf '  %s  %s\n' "$tag" "$text" >> "$OUT"
	if [[ -n "$why" ]]; then
		printf '          %swhy   %s%s\n' "$D" "$why" "$O"
		printf '          why   %s\n' "$why" >> "$OUT"
	fi
	if [[ -n "$see" ]]; then
		printf '          %scheck %s%s\n' "$D" "$see" "$O"
		printf '          check %s\n' "$see" >> "$OUT"
	fi
}

have() { command -v "$1" > /dev/null 2>&1; }

	# Ai - root is asked for once, and every check that needs it says so when
	#      it could not get it, instead of reporting a wrong answer
ROOT_OK=0
if [[ $EUID -eq 0 ]]; then
	ROOT_OK=1
elif sudo -n true 2>/dev/null; then
	ROOT_OK=1
elif [[ -t 0 ]]; then
	printf '\n  Some checks read things only root can see. Your password, once:\n\n'
	sudo -v && ROOT_OK=1
fi

root() {
	if [[ $EUID -eq 0 ]]; then "$@"; else sudo -n "$@"; fi
}

VIRT="$(systemd-detect-virt 2>/dev/null || true)"
IN_VM=0
[[ -n "$VIRT" && "$VIRT" != none ]] && IN_VM=1

printf 'Rebuild verify report\n%s\n' "$(date '+%Y-%m-%d %H:%M')" > "$OUT"
(( IN_VM )) && printf 'Running inside a virtual machine (%s)\n' "$VIRT" >> "$OUT"

printf '\n  Rebuild verify   %s\n' "$(date '+%Y-%m-%d %H:%M')"
(( IN_VM )) && printf '  Inside a virtual machine (%s): hardware checks describe the VM, not your PC.\n' "$VIRT"
(( ROOT_OK )) || printf '  %sNo root access: checks that need it are marked.%s\n' "$Y" "$O"



#    Security


head1 "Security: who can get in"


## Disks

crypt_under() {
	local src
	src="$(findmnt -no SOURCE "$1" 2>/dev/null | sed 's/\[.*//')"
	[[ -n "$src" ]] || return 2
	grep -qx crypt < <(lsblk -snro TYPE "$src" 2>/dev/null)
}

for mp in / /home; do
	if crypt_under "$mp"; then
		line ok "$mp is on an encrypted disk" \
			"a stolen or resold disk shows nothing without the key" \
			"lsblk -o NAME,TYPE,MOUNTPOINTS"
	else
		line bad "$mp is NOT on an encrypted disk" \
			"anyone holding the disk can read it" \
			"lsblk -o NAME,TYPE,MOUNTPOINTS"
	fi
done


## Unlock

SB=unknown
if have bootctl; then
	case "$(bootctl status 2>/dev/null | sed -n 's/^ *Secure Boot: *//p' | head -n1)" in
		enabled*) SB=on ;;
		disabled*) SB=off ;;
	esac
fi

TPM_UNLOCK=unknown
PIN=unknown
SLOTS=unknown
ROOTDEV="$(findmnt -no SOURCE / | sed 's/\[.*//')"
LUKSDEV="$(lsblk -snrpo NAME,TYPE "$ROOTDEV" 2>/dev/null | awk '$2=="part" || $2=="disk" {print $1; exit}')"

if (( ROOT_OK )) && [[ -n "$LUKSDEV" ]]; then
	DUMP="$(root cryptsetup luksDump "$LUKSDEV" 2>/dev/null || true)"
		# Ai - the printed dump does not always spell out the PIN, the
		#      header's own data does
	JDUMP="$(root cryptsetup luksDump --dump-json-metadata "$LUKSDEV" 2>/dev/null || true)"
	if [[ -n "$DUMP" ]]; then
		if grep -q 'systemd-tpm2' <<< "$DUMP"; then TPM_UNLOCK=yes; else TPM_UNLOCK=no; fi
		if grep -qE '"tpm2-pin": *true' <<< "$JDUMP"; then PIN=yes; else PIN=no; fi
		SLOTS="$(grep -cE '^ +[0-9]+: luks2' <<< "$DUMP")"
	fi
fi

case "$SB" in
	on)  line ok "Secure Boot is on" "the firmware only starts boot files that are signed" "bootctl status" ;;
	off) line gap "Secure Boot is off" \
			"the plan turns it on with the seal, sudo seal on, once the rescue card is tested; until then nothing checks the boot files before the disk unlocks" \
			"bootctl status" ;;
	*)   line look "Could not read the Secure Boot state" "" "bootctl status" ;;
esac

	# Ai - the boot seal: limine-header-fix's own check, which needs no root
SEAL=off
grep -qs '^BOOT_SEAL=on$' /etc/rebuild-boot.conf && SEAL=on
if [[ "$SEAL" == on ]]; then
		# Ai - every new snapshot rewrites the menu, then its seal, half a
		#      second in which the two don't match; a report made at noon sharp
		#      met the hourly snapshot and called a good seal bad (seen in the
		#      VM, 21 December 2026), so it looks again before it says so
	menu_sealed() {
		[[ -x /usr/local/bin/limine-header-fix ]] || return 1
		local n
		for n in 1 2 3 4; do
			/usr/local/bin/limine-header-fix --check > /dev/null 2>&1 && return 0
			(( n == 4 )) || sleep 4
		done
		return 1
	}
	if menu_sealed; then
		if [[ "$SB" == on ]]; then
			line ok "The boot seal is on" \
				"Limine is signed with your key and carries the menu's fingerprint, and every boot file in the menu carries its own, so a file changed while the PC was off is refused" \
				"seal"
		else
			line look "The boot seal is ready, but Secure Boot is not on yet" \
				"nothing checks the signature or the fingerprints until the firmware runs Secure Boot with your keys" \
				"seal"
		fi
	else
		line bad "The boot seal is out of step with the boot files" \
			"a start may be refused; the check names what does not match" \
			"seal    then, if nothing there looks wrong: sudo seal again"
	fi
fi

case "$TPM_UNLOCK" in
	yes)
		if [[ "$PIN" == yes ]]; then
			line ok "The system disk opens with the chip and your PIN" \
				"the chip gives the key out only for the right PIN, and locks after too many wrong ones" \
				"sudo cryptsetup luksDump <system partition>   (look for tpm2-pin: true)"
		elif [[ "$SB" == on ]]; then
			line look "The system disk opens through the chip with no PIN" \
				"tied to checked boot files, but the plan wants the PIN too" \
				"sudo cryptsetup luksDump <system partition>"
		else
			line bad "The system disk opens by itself, with Secure Boot off and no PIN" \
				"whoever holds the PC can change the boot line, get a root shell, and the disk opens for them; the encryption then only protects a disk taken out of the PC" \
				"sudo cryptsetup luksDump <system partition>   (look for systemd-tpm2 and tpm2-pin)"
		fi ;;
	no)
		line look "The system disk asks for its passphrase at every boot" \
			"safe, but the plan wants the chip and a PIN, so the spare passphrase stays on paper" \
			"sudo cryptsetup luksDump <system partition>" ;;
	*)
		line look "Could not read how the system disk unlocks (needs root)" "" "rebuild verify" ;;
esac

[[ "$SLOTS" =~ ^[0-9]+$ ]] && line info "The system disk has $SLOTS way(s) to unlock it (passphrase, TPM, key files)" \
	"each one is a door; more than you expect is worth a look" \
	"sudo systemd-cryptenroll <system partition>"

	# Ai - chip-check leaves a note after a start where the chip stayed shut
if [[ -f /run/chip-check/shut ]]; then
	line look "The chip stayed shut this start, so the spare passphrase opened the disk" \
		"a question waits at login: re-pair the chip, or see what changed" \
		"chip-check --what-changed"
elif systemctl is-enabled --quiet chip-check.service 2> /dev/null; then
	line ok "Each start is checked for a chip that stayed shut" \
		"after one, a question at login offers to re-pair it or show what changed" \
		"systemctl status chip-check"
fi


## Boot menu

CONF=/boot/limine.conf
if [[ -r "$CONF" ]] || (( ROOT_OK )); then
	LIM="$(cat "$CONF" 2>/dev/null || root cat "$CONF" 2>/dev/null || true)"
	if [[ "$SEAL" == on && "$SB" == on ]]; then
		line ok "The boot menu editor is off" "the seal turns it off: nobody at the keyboard can rewrite the boot line" "seal"
	elif grep -qiE '^\s*editor_enabled:\s*no' <<< "$LIM"; then
		line ok "The boot menu editor is off" "nobody at the keyboard can rewrite the boot line" "grep editor_enabled /boot/limine.conf"
	else
		line look "The boot menu editor is on" \
			"anyone at the keyboard during boot can add one word to the boot line and get a root shell; turning it off costs you the same trick for repairs" \
			"grep editor_enabled /boot/limine.conf"
	fi

	if grep -q 'boot():/vmlinuz-linux-lts' <<< "$LIM"; then
		if [[ -f /boot/vmlinuz-linux-lts && -f /boot/initramfs-linux-lts.img ]]; then
			line ok "The spare kernel (Linux LTS) is in the start menu" \
				"if an update breaks the standard kernel, pick Linux LTS at start" \
				"grep -A2 'Linux LTS' /boot/limine.conf"
		else
			line bad "The start menu lists the spare kernel but its files are missing" \
				"picking it at start would fail" "ls /boot"
		fi
	elif pacman -Q linux-lts > /dev/null 2>&1; then
		line look "The spare kernel is installed but not in the start menu" \
			"it cannot be picked at start until the menu is rewritten" "sudo limine-header-fix"
	else
		line gap "No spare kernel" \
			"the plan wants Linux LTS beside the standard kernel, in case an update breaks it" \
			"pacman -Q linux-lts"
	fi
fi


## Firewall

if have ufw && (( ROOT_OK )); then
	UFW="$(root ufw status verbose 2>/dev/null || true)"
	if grep -q 'Status: active' <<< "$UFW"; then
		if grep -q 'deny (incoming)' <<< "$UFW"; then
			line ok "Firewall is on and refuses incoming connections by default" "" "sudo ufw status verbose"
		else
			line bad "Firewall is on but does not refuse incoming connections by default" "" "sudo ufw status verbose"
		fi
		RULES="$(root ufw status 2>/dev/null | grep -c 'ALLOW' || true)"
		line info "Firewall has $RULES allow rule(s)" "each is a deliberate hole; read them once" "sudo ufw status numbered"
	else
		line bad "Firewall is off" "every listening program is reachable from the network" "sudo ufw status"
	fi
elif ! have ufw; then
	line bad "No firewall installed (ufw)" "" "pacman -Q ufw"
else
	line look "Firewall state needs root to read" "" "sudo ufw status verbose"
fi


## Listening

	# Ai - only the port and the program, and whether it listens on every
	#      network or just this machine, never an address
if have ss; then
	OPEN="$( { if (( ROOT_OK )); then root ss -H -tulnp; else ss -H -tulnp; fi; } 2>/dev/null | awk '
		{
			addr=$5; n=split(addr, a, ":"); port=a[n]
			host=substr(addr, 1, length(addr)-length(port)-1)
			if (host ~ /^127\./ || host == "[::1]" || host ~ /^\[::ffff:127\./ || host ~ /%lo$/) next
			prog="unknown"
			if (match($0, /users:\(\("[^"]+"/)) { prog=substr($0, RSTART+9, RLENGTH-9); gsub(/"/, "", prog) }
			scope=(host=="0.0.0.0" || host=="*" || host=="[::]") ? "every network" : "one network"
			print $1 " port " port "  " prog "  (" scope ")"
		}' | sort -u)"
	if [[ -z "$OPEN" ]]; then
		line ok "Nothing listens for connections from outside this PC" "" "sudo ss -tulnp"
	else
		COUNT="$(wc -l <<< "$OPEN")"
		line look "$COUNT thing(s) listen beyond this PC (the firewall decides who reaches them)" \
			"each should be something you chose to run" "sudo ss -tulnp"
		while IFS= read -r l; do
			printf '            %s\n' "$l" | tee -a "$OUT"
		done <<< "$OPEN"
	fi
fi


## SSH

if systemctl is-enabled --quiet sshd 2>/dev/null || systemctl is-active --quiet sshd 2>/dev/null; then
	if (( ROOT_OK )); then
		SSHD="$(root sshd -T 2>/dev/null || true)"
		if grep -qi '^passwordauthentication no' <<< "$SSHD"; then
			line ok "Remote login (SSH) is on, keys only" "password guessing cannot work" "sudo sshd -T | grep -i passwordauth"
		else
			line look "Remote login (SSH) is on and accepts passwords" \
				"anyone who can reach the port can guess passwords; keys only is safer" \
				"sudo sshd -T | grep -i passwordauth"
		fi
		grep -qi '^permitrootlogin no' <<< "$SSHD" \
			|| line look "SSH does not forbid logging in as root outright" "" "sudo sshd -T | grep -i permitroot"
	else
		line look "Remote login (SSH) is on; its settings need root to read" "" "sudo sshd -T"
	fi
else
	line ok "Remote login (SSH) is off" "" "systemctl is-enabled sshd"
fi


## Sudo

	# Ai - the admin password is root's, the PIN is yours, so sudo and the
	#      pop up windows have to ask for root, or the PIN changes the system
if (( ROOT_OK )); then
	if root grep -rhsqE '^\s*Defaults\s+rootpw' /etc/sudoers /etc/sudoers.d 2>/dev/null; then
		line ok "sudo asks for the admin password, not your PIN" \
			"knowing your login PIN is not enough to change the system" \
			"sudo grep -r rootpw /etc/sudoers.d"
	else
		line bad "sudo accepts your login password" \
			"the plan wants sudo to ask the separate admin password" \
			"sudo grep -r rootpw /etc/sudoers.d"
	fi
fi

	# Ai - the rules folder is open only to root and polkitd, so as you the
	#      rule is never seen, and that used to read as a wrong setting
if ! (( ROOT_OK )) && have pkexec; then
	line look "Could not read how pop up admin windows ask (needs root)" "" \
		"rebuild verify"
elif root test -f /etc/polkit-1/rules.d/49-admin-is-root.rules; then
	line ok "Pop up admin windows ask for the admin password" \
		"the same rule as sudo, for programs with windows" \
		"sudo cat /etc/polkit-1/rules.d/49-admin-is-root.rules"
elif have pkexec; then
	line bad "Pop up admin windows accept your login password" \
		"the plan wants them to ask the admin password" \
		"sudo ls /etc/polkit-1/rules.d"
fi

if (( ROOT_OK )); then
	NOPASS="$(root grep -rhs 'NOPASSWD' /etc/sudoers /etc/sudoers.d 2>/dev/null | grep -v '^\s*#' || true)"
	if [[ -z "$NOPASS" ]]; then
		line ok "Every admin action asks for your password" "" "sudo grep -r NOPASSWD /etc/sudoers.d"
	elif grep -qE 'NOPASSWD: *ALL' <<< "$NOPASS"; then
		if (( IN_VM )) && root test -f /etc/sudoers.d/99-vm-test; then
			line look "Admin rights need no password while the VM test runs (never on a real PC)" \
				"the hands off test needs it, and it is gone once the run ends; on your real PC this line must not appear" \
				"sudo cat /etc/sudoers.d/99-vm-test"
		else
			line bad "Some account has admin rights with no password at all" \
				"any program you run can take over the whole system silently" \
				"sudo grep -r NOPASSWD /etc/sudoers.d"
		fi
	else
		line look "$(wc -l <<< "$NOPASS") admin command(s) run without a password" \
			"set up on purpose for the health check and similar; each should be narrow" \
			"sudo grep -r NOPASSWD /etc/sudoers.d"
	fi
fi

if grep -qx input < <(id -nG 2>/dev/null | tr ' ' '\n'); then
	line look "Your account is in the input group" \
		"every program you run can read every key you type; only game streaming setups need it" \
		"id -nG"
fi

for g in docker libvirt; do
	if grep -qx "$g" < <(id -nG 2>/dev/null | tr ' ' '\n'); then
		line look "Your account is in the $g group" \
			"every program you run can then do anything root can, without the admin password; leaving it means $g asks" \
			"sudo gpasswd -d \$USER $g"
	fi
done


## Software

if have checkupdates; then
	UPD="$(timeout 90 checkupdates 2>/dev/null | wc -l)"
	if (( UPD == 0 )); then
		line ok "No updates waiting" "" "checkupdates"
	else
		line look "$UPD update(s) waiting" "updates carry security fixes; you start them yourself" "checkupdates"
	fi
fi

	# Ai - the AUR only by name: configs/aur.conf lists every AUR package this
	#      PC may have; NAME-debug comes from the same build, so it counts as NAME
	#      a system that still runs HyDE needs its two, they go with it
AUR_LIST="${AUR_LIST:-$(dirname "$(dirname "$(readlink -f "$0")")")/configs/aur.conf}"
FOREIGN="$(pacman -Qmq 2>/dev/null)"
if [[ ! -f "$AUR_LIST" ]]; then
	line look "The AUR list is missing, so AUR packages can't be checked" \
		"it lives in the rebuild folder, configs/aur.conf" "ls ~/rebuild/configs"
else
	OFF_LIST="$(printf '%s\n' "$FOREIGN" | sed '/^$/d; s/-debug$//' \
		| { if runs_hyde; then grep -vxE 'hyprquery-git|wlogout'; else cat; fi; } | sort -u \
		| comm -23 - <(sed -e 's/#.*//' "$AUR_LIST" | awk 'NF {print $1}' | sort -u))"
	if [[ -z "$OFF_LIST" ]]; then
		line ok "Every AUR package is on the AUR list" \
			"each is trust in its recipe's author, so only named ones come in" \
			"pacman -Qm"
	else
		line look "$(wc -l <<< "$OFF_LIST") AUR package(s) not on the AUR list: $(paste -sd ' ' <<< "$OFF_LIST" | sed 's/ /, /g')" \
			"each is trust in a stranger's recipe; remove it, or add it to configs/aur.conf with its reason" \
			"pacman -Qm"
	fi
fi

FAILED_UNITS="$(systemctl --failed --no-legend --plain 2>/dev/null | awk '{print $1}')"
if [[ -z "$FAILED_UNITS" ]]; then
	line ok "No system service has failed" "" "systemctl --failed"
else
	line bad "Failed system service(s): $(tr '\n' ' ' <<< "$FAILED_UNITS")" "" "systemctl --failed"
fi



#    Privacy


head1 "Privacy: what leaves this PC"


## VPN

if have mullvad; then
	MS="$(timeout 8 mullvad status 2>/dev/null | head -n1 || true)"
	if grep -q '^Connected' <<< "$MS"; then
		line ok "VPN is connected" "" "mullvad status"
	elif (( IN_VM )); then
		line look "VPN is not connected (the VM test has no VPN account, so this is expected here)" "" "mullvad status"
	else
		line bad "VPN is not connected" "your traffic leaves from your own internet address" "mullvad status"
	fi

		# Ai - the answer is the last word, the sentence itself contains "on"
	if grep -qiE ':\s*on\s*$' <<< "$(timeout 8 mullvad auto-connect get 2>/dev/null)"; then
		line ok "VPN connects by itself at startup" "" "mullvad auto-connect get"
	else
		line look "VPN does not connect by itself at startup" "" "mullvad auto-connect get"
	fi

	if grep -qiE ':\s*on\s*$' <<< "$(timeout 8 mullvad lockdown-mode get 2>/dev/null)"; then
		line ok "Lockdown is on: no traffic at all while the VPN is down" "" "mullvad lockdown-mode get"
	else
		line look "Lockdown is off: when the VPN is switched off, traffic goes out bare" \
			"the install leaves this to you; turn it on in the Mullvad app once settled" \
			"mullvad lockdown-mode get"
	fi

	if systemctl is-enabled --quiet mullvad-early-boot-blocking.service 2>/dev/null; then
		line ok "Nothing goes out at start before the VPN is ready" "" "systemctl is-enabled mullvad-early-boot-blocking"
	else
		line look "At start, programs can go out before the VPN is ready" \
			"Mullvad's own start blocker is off; rebuild --only 30-security turns it on" \
			"systemctl is-enabled mullvad-early-boot-blocking"
	fi

	if grep -qi 'block' <<< "$(timeout 8 mullvad dns get 2>/dev/null)"; then
		line ok "VPN blocks ads, trackers and malware at the name lookup" "" "mullvad dns get"
	else
		line look "VPN content blocking is not set" "" "mullvad dns get"
	fi
else
	line bad "No VPN installed" "" "pacman -Q mullvad-vpn"
fi


## DNS

	# Ai - which link answers name lookups, by its name only
if have resolvectl; then
	DNSLINKS="$(timeout 8 resolvectl dns 2>/dev/null | awk -F': ' 'NF>1 && $2!="" {gsub(/^Link [0-9]+ \(|\)$/, "", $1); print $1}' | sort -u | tr '\n' ' ')"
	if grep -qi 'mullvad\|wg' <<< "$DNSLINKS"; then
		line ok "Name lookups go through the VPN link" "what you look up is not shown to your internet provider" "resolvectl dns"
	elif [[ -n "$DNSLINKS" ]]; then
		line look "Name lookups go out through: $DNSLINKS" \
			"with the VPN down, your internet provider sees every site name you look up" \
			"resolvectl dns"
	fi
fi
	# Ai - LLMNR and multicast DNS, by their on or off marks only
if have resolvectl && RSTAT="$(timeout 8 resolvectl status 2> /dev/null)"; then
	if grep -qE '\+LLMNR|\+mDNS' <<< "$RSTAT"; then
		line look "This PC asks for and answers names on the home network" \
			"LLMNR and multicast DNS tell every device there this PC's name, and an LLMNR answer can be faked" \
			"resolvectl status | grep Protocols"
	else
		line ok "No names asked for or answered on the home network" \
			"LLMNR and multicast DNS are off; the tailnet has its own names" \
			"resolvectl status | grep Protocols"
	fi
fi


## Watcher

if pacman -Qq opensnitch > /dev/null 2>&1; then
	if systemctl is-active --quiet opensnitchd 2>/dev/null; then
		line ok "The connection watcher (OpenSnitch) is running" \
			"its window lists every connection by program; open OpenSnitch from the app launcher" \
			"systemctl status opensnitchd"
		if (( ROOT_OK )); then
			RULES_ALL="$(root sh -c 'ls /etc/opensnitchd/rules/*.json 2>/dev/null | wc -l')"
			RULES_HELP="$(root sh -c 'ls /etc/opensnitchd/rules/rebuild-*.json /etc/opensnitchd/rules/0[0-9][0-9]-rebuild-*.json 2>/dev/null | wc -l')"
			if (( RULES_HELP > 0 )); then
				line ok "The system's own helpers go online without asking ($RULES_HELP rules)" \
					"name lookups, clock, network, updates, AUR, Flatpak and the VPN; only your own programs ask" \
					"OpenSnitch window, Rules tab, names starting rebuild-"
			else
				line look "The system's own helpers still ask before going online" \
					"updates, name lookups and Flatpak each raise a question; rebuild --only 85-connections adds rules for them" \
					"ls /etc/opensnitchd/rules"
			fi
			line info "The watcher has $(( RULES_ALL - RULES_HELP )) rule(s) from your own answers" "each says this program may, or may not, connect there" "OpenSnitch window, Rules tab"
			# Ai - two settings: the question window's answer when you don't
			#      answer, a no since 12 December, and the watcher's own for
			#      when no window is open, before you log in, which allows,
			#      so updates, the VPN and the clock work from the start
			if ! grep -qx 'default_action=0' "$HOME/.config/opensnitch/settings.conf" 2>/dev/null; then
				line look "Questions you leave unanswered are allowed" \
					"a program you never answered for gets out; set the default action to deny in OpenSnitch, Preferences" \
					"grep default_action ~/.config/opensnitch/settings.conf"
			elif root grep -q '"DefaultAction": *"allow"' /etc/opensnitchd/default-config.json 2>/dev/null; then
				line ok "Questions you leave unanswered are refused" \
					"before you log in, with no window to ask in, connections are allowed, so updates, the VPN and the clock work" \
					"grep default_action ~/.config/opensnitch/settings.conf"
			else
				line ok "Connections nobody answers for are refused" \
					"before you log in too, so a program without a rule waits until you answer" \
					"sudo grep DefaultAction /etc/opensnitchd/default-config.json"
			fi
		fi
	else
		line bad "The connection watcher (OpenSnitch) is installed but not running" "nothing is being shown or asked" "systemctl status opensnitchd"
	fi
else
	line look "No connection watcher installed" "there is no window showing which program connects where" "rebuild --only 85-connections"
fi

if pacman -Qq gufw > /dev/null 2>&1; then
	line ok "The firewall has a window (Gufw)" "open Firewall Configuration from the app launcher" "pacman -Q gufw"
fi


## Services

	# Ai - search runs only while you use it, so the report never opens it;
	#      it checks that the doorbell on 127.0.0.1:8080 listens
if id -u selfhost > /dev/null 2>&1; then
	if grep -q '127.0.0.1:8080' <<< "$(ss -Hltn 'sport = :8080' 2>/dev/null)"; then
		line ok "Private search waits on 127.0.0.1:8080, under its own account, and starts when you open it" "" "ss -ltn 'sport = :8080'"
	else
		line bad "Private search's doorbell is not listening" "opening http://127.0.0.1:8080 will fail" "rebuild --only 70-docker"
	fi
fi

	# Ai - Odysseus waits the same way, on 7000; its command is there only
	#      when it was chosen
if [[ -x /usr/local/bin/odysseus ]]; then
	if grep -q '127.0.0.1:7000' <<< "$(ss -Hltn 'sport = :7000' 2>/dev/null)"; then
		line ok "Odysseus waits on 127.0.0.1:7000, under its own account, and starts when you open it" "" "ss -ltn 'sport = :7000'"
	else
		line bad "Odysseus's doorbell is not listening" "opening http://127.0.0.1:7000 or typing odysseus will fail" "rebuild --only 70-docker"
	fi
fi

	# Ai - ComfyUI has no doorbell, it runs while its window is open; while it
	#      does, only this PC may reach it
if [[ -x /usr/local/bin/comfyui ]]; then
	if [[ ! -e /var/lib/comfyui/updated || "$(systemctl show -P User comfyui.service 2>/dev/null)" != comfyui ]]; then
		line bad "ComfyUI is only half installed" "typing comfyui will fail" "rebuild --only 70-docker"
	elif [[ -n "$(ss -Hltn 'sport = :8188' 2>/dev/null | awk '$4 != "127.0.0.1:8188"')" ]]; then
		line bad "Something on port 8188 can be reached from outside this PC" "ComfyUI should answer this PC only" "ss -ltnp 'sport = :8188'"
	else
		line ok "ComfyUI is installed under its own account, and runs while its window is open" "" "systemctl status comfyui"
	fi
fi

if have docker && (( ROOT_OK )) && systemctl is-active --quiet docker 2>/dev/null; then
	WIDE="$(root timeout 10 docker ps --format '{{.Names}} {{.Ports}}' 2>/dev/null | grep -E '0\.0\.0\.0:|\[::\]:' | awk '{print $1}' | tr '\n' ' ')"
	TOTAL="$(root timeout 10 docker ps -q 2>/dev/null | wc -l)"
	if [[ -z "$WIDE" ]]; then
		line ok "$TOTAL self hosted service(s) running, none reachable from outside this PC" "" "docker ps"
	else
		line look "Self hosted service(s) open to the network: $WIDE" \
			"fine if you meant to reach them from another device, otherwise they should bind to this PC only" \
			"docker ps"
	fi
fi

	# Ai - 85-connections puts the fence up; without it a hosted container
	#      reaches every device at home
if id -u selfhost > /dev/null 2>&1 || id -u comfyui > /dev/null 2>&1 || have dockerd; then
	if systemctl is-active --quiet rebuild-hosted-fence.service 2>/dev/null; then
		line ok "What you host reaches the internet, not your home network" "" "systemctl status rebuild-hosted-fence"
	else
		line look "What you host can reach every device in your home network" \
			"rebuild --only 85-connections fences it off" "systemctl status rebuild-hosted-fence"
	fi
fi

if have bluetoothctl && grep -q 'Discoverable: yes' < <(timeout 5 bluetoothctl show 2>/dev/null); then
	line look "Bluetooth shows this machine to others" "anything nearby can see its name; it is only needed while you pair from the other side" "bluetoothctl discoverable off"
fi

if systemctl is-active --quiet geoclue 2>/dev/null; then
	line look "A location service (geoclue) is running" "apps can ask it where this PC is" "systemctl status geoclue"
fi

if systemctl is-active --quiet tailscaled 2>/dev/null; then
	line info "Tailscale is running" "your devices reach each other through Tailscale's network; chosen at install" "tailscale status"
		# Ai - see 35-tailnet, Exclude: running is not enough, Mullvad has to
		#      let it past
	if have mullvad-exclude; then
		if grep -qs mullvad-exclusions "/proc/$(systemctl show tailscaled -p MainPID --value 2>/dev/null)/cgroup"; then
			line ok "Mullvad lets Tailscale past" "" "tailscale status"
		else
			line bad "Mullvad holds Tailscale back" \
				"it started before Mullvad's list of exceptions was there, so your devices can't reach this one" \
				"rebuild --only 35-tailnet"
		fi
	fi
	if (( ROOT_OK )); then
		if grep -q '"NetfilterMode": 1' <<< "$(root timeout 8 tailscale debug prefs 2>/dev/null)"; then
			line ok "Gufw decides what your tailnet reaches here" "" "sudo tailscale debug prefs | grep Netfilter"
		else
			line look "Your tailnet gets past Gufw" \
				"every listening program here answers your other devices; rebuild --only 35-tailnet closes that" \
				"sudo tailscale debug prefs | grep Netfilter"
		fi
	fi
fi

	# Ai - 36-away: the start file is asked, not the folder it is made from
if grep -qx 'WANT_AWAY=yes' "$HOME/.install-config" 2> /dev/null; then
	if [[ "$MACHINE" == laptop ]]; then
		if [[ -s "$HOME/.config/rebuild/pc.ssh" ]]; then
			line ok "This laptop knows the PC at home" "pc wakes it and brings its screen here" "pc help"
		else
			line look "This laptop does not know the PC at home yet" "with the PC on, type: pc setup" "pc help"
		fi
	elif (( ROOT_OK )); then
		if ! root test -s /etc/rebuild-door/keys; then
			line look "No laptop may start this PC from away" "none is let in; on the laptop, then here: rebuild --only 36-away" \
				"sudo cat /etc/rebuild-door/keys"
		elif ! grep -qx 'etc/rebuild-door/hostkey.cred' <<< "$(root lsinitcpio /boot/initramfs-linux.img 2> /dev/null)"; then
			line look "This PC can't be started from away" "the door for your PIN is not in its start file; rebuild --only 36-away puts it there" \
				"sudo lsinitcpio /boot/initramfs-linux.img | grep rebuild-door"
		elif ! root /usr/local/bin/chip-check --door-opens; then
			line look "This PC can't be started from away" "the chip no longer opens the door for your PIN; the next start repairs that, or rebuild --only 36-away does" \
				"sudo chip-check --door-opens"
		else
			line ok "This PC can be started from away" "its start file asks your laptop for the PIN, and does nothing else for a visitor" \
				"sudo lsinitcpio /boot/initramfs-linux.img | grep rebuild-door"
		fi
	fi
fi

if systemctl --user is-active --quiet syncthing 2>/dev/null; then
	line info "Syncthing is running" "it sends the folders you shared to your other devices" "systemctl --user status syncthing"
fi

ENABLED="$(systemctl list-unit-files --state=enabled --type=service --no-legend 2>/dev/null | awk '{print $1}' | grep -vc '@\.service$')"
TIMERS="$(systemctl list-timers --all --no-legend 2>/dev/null | wc -l)"
line info "$ENABLED service(s) start with the PC, $TIMERS timer(s) run things on a schedule" \
	"this is the full list of what runs without you asking; read it once" \
	"systemctl list-unit-files --state=enabled ; systemctl list-timers"



#    Sandbox


head1 "Sandbox: what each app can touch"

if have flatpak; then
	APPS="$(flatpak list --app --columns=application 2>/dev/null | grep -v '^Application' | sort -u)"
	NAPPS="$(grep -c . <<< "$APPS" || true)"

	if (( NAPPS > 0 )); then
		line ok "$NAPPS app(s) run sandboxed, as Flatpaks" \
			"each is fenced off from the rest of the system, and its data sits in one folder that is removed with it" \
			"flatpak list --app"

			# Ai - Flathub marks an app verified when its own author publishes it
		ASTREAM=/var/lib/flatpak/appstream/flathub/x86_64/active/appstream.xml.gz
		if [[ -r "$ASTREAM" ]] && have python3; then
			mapfile -t APP_IDS <<< "$APPS"
			UNVER="$(python3 - "$ASTREAM" "${APP_IDS[@]}" << 'PYEOF' 2>/dev/null
import gzip, re, sys
want = set(sys.argv[2:])
text = gzip.open(sys.argv[1], "rt", errors="replace").read()
bad = []
for comp in text.split("<component")[1:]:
    m = re.search(r"<id>([^<]+)</id>", comp)
    if not m:
        continue
    cid = m.group(1).removesuffix(".desktop")
    if cid in want and 'verification::verified">true' not in comp:
        bad.append(cid)
print(" ".join(sorted(set(bad))))
PYEOF
)"
			if [[ -z "${UNVER// /}" ]]; then
				line ok "Every Flatpak app is published by its own author (verified on Flathub)" "" "the blue tick on each app's page at flathub.org"
			else
				line look "Flatpak app(s) not published by their own author: $UNVER" \
					"someone else packaged them; usually fine, but it is one more party to trust" \
					"each app's page at flathub.org"
			fi
		else
			line look "Could not check whether each Flatpak app is published by its own author" \
				"the app catalogue is not downloaded yet; fetch it, then run this again" \
				"sudo flatpak update --appstream"
		fi

			# Ai - a sandbox with the whole home folder inside it is a thin one
		WIDE_FS=""
		while IFS= read -r a; do
			[[ -n "$a" ]] || continue
			if grep -qE '(^|[=;])(host|home)(;|:|$)' < <(flatpak info --show-permissions "$a" 2>/dev/null | grep -E '^filesystems='); then
				WIDE_FS+="$a "
			fi
		done <<< "$APPS"
		if [[ -z "$WIDE_FS" ]]; then
			line ok "No Flatpak app can read your whole home folder" "" "open Flatseal"
		else
			line look "Flatpak app(s) that can read your whole home folder: $WIDE_FS" \
				"their sandbox does not protect your files; narrow it in Flatseal if the app does not need it" \
				"open Flatseal, pick the app, look at Filesystem"
		fi
	else
		line look "No apps are installed as Flatpaks" "nothing runs sandboxed" "flatpak list --app"
	fi

	for pair in "com.github.tchx84.Flatseal|Flatseal|a window to see and change what each Flatpak app may touch" \
		"io.github.flattool.Warehouse|Warehouse|a window to remove a Flatpak app together with all its data"; do
		IFS='|' read -r wid wname wwhat <<< "$pair"
		if grep -qx "$wid" <<< "$APPS"; then
			line ok "$wname is installed" "$wwhat" "open $wname from the app launcher"
		else
			line look "$wname is not installed" "$wwhat" "flatpak install flathub $wid"
		fi
	done
else
	line look "Flatpak is not installed" "no app runs sandboxed" "pacman -Q flatpak"
fi

NATIVE="$(pacman -Qqe 2>/dev/null | wc -l)"
	# Ai - one info line: the Arch way has no sandbox and no clean removal,
	#      and never will, so a gap here could never clear
line info "$NATIVE package(s) are installed the Arch way and run with your full account rights" \
	"this is the system itself plus apps like Steam and the browsers; they can read anything you can, and removing one leaves its settings in your home folder; a Flatpak gets a sandbox and goes cleanly, so prefer one when adding an app (configs/flatpaks.conf)" \
	"pacman -Qe"



#    Recovery


head1 "Recovery: undoing a mistake"


## System snapshots

if have snapper && (( ROOT_OK )); then
	SNAPS="$(root timeout 20 snapper -c root list 2>/dev/null | grep -cE '^\s*[0-9]+' || true)"
	if (( SNAPS > 0 )); then
		line ok "System snapshots exist ($SNAPS)" "a bad update or change can be rolled back" "sudo snapper -c root list"
	else
		line bad "No system snapshots" "there is nothing to roll back to" "sudo snapper -c root list"
	fi
elif ! have snapper; then
	line bad "The snapshot tool (snapper) is not installed" "" "pacman -Q snapper"
fi

if pacman -Qq snap-pac > /dev/null 2>&1; then
	line ok "A snapshot is taken by itself before and after every update" "" "pacman -Q snap-pac"
else
	line bad "Updates do not take a snapshot first" "" "pacman -Q snap-pac"
fi

if systemctl is-enabled --quiet limine-snapper-sync 2>/dev/null; then
	line ok "Snapshots appear in the boot menu" "an unbootable system is recovered by picking an older one at power on" "systemctl status limine-snapper-sync"
else
	line look "Snapshots do not appear in the boot menu" \
		"if the system will not boot, the way back needs the install USB" \
		"systemctl is-enabled limine-snapper-sync"
fi


## Home snapshots

	# Ai - the laptop has no btrbk: Snapper takes its home rewind point a day
	#      its config file is root's alone, so Snapper is asked; it answers
	#      the wheel group, as home's config allows
if [[ "$MACHINE" == laptop ]]; then
	HOME_TL="$(snapper -c home get-config 2> /dev/null | awk '$1 == "TIMELINE_CREATE" { print $NF }')"
	if [[ "$HOME_TL" == yes ]] \
		&& systemctl is-enabled --quiet snapper-timeline.timer 2> /dev/null \
		&& [[ "$(systemctl show -p Persistent --value snapper-timeline.timer 2> /dev/null)" == yes ]]; then
		line ok "Home rewind points are taken by themselves, one a day" \
			"14 days and 8 weeks are kept; Btrfs Assistant brings a file back" "snapper -c home list"
	else
		line look "Home rewind points are not taken by themselves each day" \
			"a deleted or broken file in your home may have no way back; rebuild --only 50-bkp-net sets it up" \
			"snapper -c home get-config"
	fi
elif have btrbk; then
	if systemctl is-enabled --quiet btrbk.timer 2>/dev/null; then
		line ok "Home snapshots run on a schedule" "" "systemctl list-timers btrbk.timer"
	else
		line look "Home snapshots are set up but not scheduled" "" "systemctl is-enabled btrbk.timer"
	fi
else
	line bad "No home snapshots (btrbk is not installed)" \
		"a deleted or broken file in your home has no quick way back" "pacman -Q btrbk"
fi


## Copies

	# Ai - btrbk copies every area to the HDD inside each night, and the drive
	#      you unplug clones that when it is plugged in; both are read from
	#      btrbk's log and the notes beside it, which never wakes the drives
age_words() {
	local s=$1
	if (( s < 3600 )); then printf '%d min' $(( s / 60 ))
	elif (( s < 172800 )); then printf '%d h' $(( s / 3600 ))
	else printf '%d days' $(( s / 86400 )); fi
}

if [[ "$MACHINE" == laptop ]]; then
	line ok "No copies are made on the laptop: your files live on the PC" \
		"the laptop is for reaching the PC; keep what matters there, where the copies are made" ""
elif ! have backup; then
	line look "Nothing copies your files to another drive" \
		"a dead home disk would take them with it; rebuild --only 50-bkp-net sets it up" "command -v backup"
elif ! grep -q '^  target ' /etc/btrbk/btrbk.conf 2> /dev/null; then
	line look "There is no backup drive, so a dead home disk takes your files with it" \
		"with one in the PC, rebuild --only 50-bkp-net copies to it every night" "grep target /etc/btrbk/btrbk.conf"
else
	AREAS="$(backup areas)"
	WRONG="$(backup health)"
	OLDEST="$(awk -F'|' '$2 > m { m = $2 } END { print m + 0 }' <<< "$AREAS")"
	MISSED=""
	while read -r _ a; do
		a="${a##*/}"
		grep -qF "/mnt/backup/$a." /var/log/btrbk.log 2> /dev/null || MISSED+="$a "
	done < <(grep '^  subvolume ' /etc/btrbk/btrbk.conf)
	if [[ -z "$AREAS" ]]; then
		line look "No copy has reached the backup drive yet" "make one now: backup now" "backup"
	elif [[ -n "$WRONG" ]]; then
		line bad "Backups: $(head -n1 <<< "$WRONG")" "your files are fine, but a dead disk would cost you what is newer than the last copy" "backup"
	elif [[ -n "$MISSED" ]]; then
		line look "Never copied to the backup drive yet: ${MISSED% }" "make a copy now: backup now" "backup"
	else
		line ok "Your files and the system are on the backup drive, the oldest part $(age_words "$OLDEST") old" \
			"$(wc -l <<< "$AREAS") areas; a dead disk does not take them with it" "backup"
	fi
	if [[ -s /var/lib/rebuild-backup/outside-ok ]]; then
		read -r OUT_AT _ < /var/lib/rebuild-backup/outside-ok
		line ok "The drive you unplug was renewed $(age_words $(( $(date +%s) - OUT_AT ))) ago" \
			"after 30 days you are reminded to plug it in" "backup"
	else
		line look "No copy lies outside the PC" \
			"a drive you unplug is safe from what hits the PC itself: plug in an empty USB drive and type: backup drive" "backup"
	fi
fi


#    Performance


head1 "Performance: speed and load"


## Boot

if have systemd-analyze; then
	BOOT="$(systemd-analyze time 2>/dev/null | head -n1 | sed 's/^Startup finished in //')"
	if [[ -n "$BOOT" ]]; then
		line info "Startup took: $BOOT" "" "systemd-analyze time"
	else
		line info "Startup time is not known yet, something is still starting" "" "systemd-analyze time"
	fi
		# Ai - device lines are left out, their names are built from disk ids
	SLOW="$(systemd-analyze blame 2>/dev/null | grep -v '\.device$' | head -n 5)"
	if [[ -n "$SLOW" ]]; then
		printf '            slowest five at startup:\n' | tee -a "$OUT"
		while IFS= read -r l; do printf '            %s\n' "$l" | tee -a "$OUT"; done <<< "$SLOW"
		printf '          %scheck systemd-analyze blame%s\n' "$D" "$O"
	fi
fi

	# Ai - how long a disk's unlock unit took this start, in seconds, from
	#      systemd's own clock; empty when it did not run at start
unlock_secs() {
	local a b
	a="$(systemctl show -p InactiveExitTimestampMonotonic --value "$1" 2> /dev/null)"
	b="$(systemctl show -p ActiveEnterTimestampMonotonic --value "$1" 2> /dev/null)"
	[[ "$a" =~ ^[0-9]+$ && "$b" =~ ^[0-9]+$ ]] || return 0
	(( a > 0 && b >= a )) || return 0
	awk -v a="$a" -v b="$b" 'BEGIN { printf "%.1f", (b - a) / 1000000 }'
}

	# Ai - step 8 of the plan: a key file's slot with the light lock, tried
	#      first, opens in well under a second; the slow lock took 5.9 s for
	#      the data disk on your PC in December 2026, and the start waited
T_DATA="$(unlock_secs systemd-cryptsetup@cryptdata.service)"
if [[ -n "$T_DATA" ]]; then
	if awk -v t="$T_DATA" 'BEGIN { exit !(t < 1) }'; then
		line ok "The data disk opened in $T_DATA s at start" "" "systemd-analyze blame"
	else
		line look "The data disk took $T_DATA s to open at start" \
			"the start waits for it; its key file is under the slow lock, or tried after the passphrase's slot" \
			"sudo cryptsetup luksDump <data partition>   (the key file's slot: pbkdf2, preferred)"
	fi
fi

if systemctl is-active --quiet mnt-backup.automount 2> /dev/null; then
	line ok "The backup drive stays locked until a backup reaches for it" \
		"it locks again after 10 idle minutes" "systemctl status mnt-backup.automount"
elif systemctl is-active --quiet systemd-cryptsetup@backup.service 2> /dev/null; then
	T_BKP="$(unlock_secs systemd-cryptsetup@backup.service)"
	line look "The backup drive opens at every start${T_BKP:+ ($T_BKP s)} and stays open" \
		"it only needs to open for a backup" "systemctl status systemd-cryptsetup@backup.service"
fi


## Memory

read -r MT MA < <(awk '/^MemTotal/ {t=$2} /^MemAvailable/ {a=$2} END {printf "%d %d\n", t/1024, a/1024}' /proc/meminfo)
USED=$(( MT - MA ))
line info "Memory in use: $USED MB of $MT MB" "" "free -m"
printf '            largest five right now:\n' | tee -a "$OUT"
ps -eo rss=,comm= --sort=-rss 2>/dev/null | head -n 5 | awk '{printf "            %5d MB  %s\n", $1/1024, $2}' | tee -a "$OUT"
printf '          %scheck ps -eo rss,comm --sort=-rss | head%s\n' "$D" "$O"

if grep -q zram < <(swapon --noheadings 2>/dev/null); then
	line ok "Compressed memory swap (zram) is on" "the PC slows down gently instead of freezing when memory fills" "swapon"
else
	line look "No compressed memory swap" "" "swapon"
fi
	# Ai - two compressors, one behind the other: a third slower once memory is tight
if [[ "$(cat /sys/module/zswap/parameters/enabled 2>/dev/null || true)" == Y ]]; then
	line look "Swap is compressed twice" "zswap is on in front of zram; rebuild --only 10-base switches it off" "cat /sys/module/zswap/parameters/enabled"
fi


## Disk

if grep -q 'compress' < <(findmnt -no OPTIONS / 2>/dev/null); then
	line ok "Disk compression is on for the system" "saves space at almost no speed cost" "findmnt -no OPTIONS /"
else
	line look "Disk compression is off for the system" "" "findmnt -no OPTIONS /"
fi

while read -r mp pct; do
	n="${pct%\%}"
	if (( n >= 90 )); then
		line bad "$mp is $pct full" "btrfs gets slow and fragile when nearly full" "df -h $mp"
	elif (( n >= 75 )); then
		line look "$mp is $pct full" "" "df -h $mp"
	else
		line ok "$mp is $pct full" "" "df -h $mp"
	fi
done < <(df --output=target,pcent / /home 2>/dev/null | tail -n +2 | sort -u)

	# Ai - trim tells the SSD which blocks are free; it gets there only when
	#      every layer passes it on: the disk lets it in, its encryption lets
	#      it through (a choice the installer keeps in the disk's own header),
	#      and btrfs sends it, by itself since kernel 6.2, btrfs(5), or a weekly
	#      fstrim does
	#      someone holding the disk can then see how full it is, never what is
	#      on it; trim on was your call, 7 December 2026
	#      read from /sys and the mount table, no root needed, only names shown
trim_line() {
	local name=$1 what=$2 dm s under="" can max
	[[ -e "/dev/mapper/$name" ]] || return 0
	dm="$(basename "$(readlink -f "/dev/mapper/$name")")"
	for s in "/sys/block/$dm/slaves/"*; do under="${s##*/}"; break; done
	can="$(lsblk -bdno DISC-MAX "/dev/$under" 2> /dev/null | tr -d ' ')"
	max="$(cat "/sys/block/$dm/queue/discard_max_bytes" 2> /dev/null || echo 0)"
	if [[ -z "$under" || "${can:-0}" == 0 ]]; then
		line info "The $what cannot trim" "" "lsblk --discard"
	elif (( max == 0 )); then
		line look "Trim is off on the $what" \
			"its encryption does not let trim through, so the SSD slows and wears sooner" \
			"lsblk --discard"
	elif findmnt -rn -t btrfs -o SOURCE,OPTIONS 2> /dev/null \
		| awk -v d="/dev/mapper/$name" '($1 == d || index($1, d "[") == 1) && $2 ~ /(^|,)discard(=|,|$)/ { f = 1 } END { exit !f }'; then
		line ok "Trim is on for the $what" "btrfs hands freed space back to the SSD as it goes" \
			"lsblk --discard; findmnt -t btrfs -o TARGET,OPTIONS"
	elif systemctl is-enabled --quiet fstrim.timer 2> /dev/null; then
		line ok "Trim is on for the $what, once a week" "" "systemctl list-timers fstrim.timer"
	else
		line look "Trim gets through on the $what, but nothing sends it" \
			"btrfs mounts it without discard and no weekly trim runs" \
			"findmnt -t btrfs -o TARGET,OPTIONS"
	fi
}

trim_line cryptsystem "system disk"
trim_line cryptdata   "data disk"


## Graphics

if (( IN_VM )); then
	line info "Graphics: virtual machine, the real card is not tested here" "" ""
elif grep -q '^nvidia_drm' < <(lsmod 2>/dev/null); then
	if grep -q 'nvidia_drm.modeset=1' /proc/cmdline; then
		line ok "NVIDIA driver is loaded with the setting Wayland needs" "" "cat /proc/cmdline"
	else
		line bad "NVIDIA driver is loaded without modeset" "Wayland desktops flicker or fail to start" "cat /proc/cmdline"
	fi
else
	line info "Graphics driver: $(lspci -k 2>/dev/null | grep -A3 -E 'VGA|3D' | sed -n 's/.*Kernel driver in use: //p' | sort -u | tr '\n' ' ')" "" "lspci -k"
fi

GOV="$(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null || true)"
[[ -n "$GOV" ]] && line info "Processor speed policy: $GOV" "" "cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"


## Errors

ERRS="$(journalctl -b -p err --no-pager -q 2>/dev/null | wc -l)"
if (( ERRS == 0 )); then
	line ok "No errors logged since startup" "" "journalctl -b -p err"
else
	line look "$ERRS error line(s) logged since startup" "many are harmless; the same one repeating is worth a look" "journalctl -b -p err"
fi



#    Desktop


head1 "Desktop: what you log in to"

if systemctl is-enabled --quiet sddm 2>/dev/null; then
	line ok "The login screen (SDDM) starts with the PC" "" "systemctl is-enabled sddm"
else
	line bad "No login screen is set to start" "the PC boots to a text prompt" "systemctl is-enabled sddm"
fi

SESS=""
for f in /usr/share/wayland-sessions/*.desktop /usr/share/xsessions/*.desktop; do
	[[ -f "$f" ]] || continue
	SESS+="$(sed -n 's/^Name=//p' "$f" | head -n1), "
done

if [[ -n "$SESS" ]]; then
	line info "Known to the login screen: ${SESS%, }" "it leaves the bare Hyprland ones out" "ls /usr/share/wayland-sessions"
else
	line bad "No desktop is installed" "" "ls /usr/share/wayland-sessions"
fi

	# Ai - Dream's own parts: its files against the ones in the repo, what the
	#      login screen opens, and while you are in it, whether its services run
DREAM_AT="${XDG_DATA_HOME:-$HOME/.local/share}/dream"
DREAM_SRC="$(dirname "$(readlink -f "$0")")/../dream"
OPENS="$(sed -n 's/^Session=//p' /etc/sddm.conf 2> /dev/null | head -n1)"
if [[ -f /usr/share/wayland-sessions/dream.desktop && -f "$DREAM_AT/shell/shell.qml" ]]; then
	line ok "Dream, your own desktop, is the desktop of this machine" "installed from the folder dream in the repo" "dream check"

	MISSING=""
	for c in qs hyprlock hypridle hyprsunset grim slurp satty cliphist jq kitty; do have "$c" || MISSING+=" $c"; done
	if [[ -z "$MISSING" ]]; then
		line ok "Every program Dream is made of is installed" "" "qs --version"
	else
		line bad "Dream misses programs it needs:$MISSING" "parts of the desktop do nothing without them" "rebuild --only 25-shell"
	fi

	if [[ -f /etc/dconf/profile/dream && -f "$HOME/.config/uwsm/env-dream.d/10-dream.sh" && -f "$HOME/.local/share/systemd/user/dream-shell.service" ]]; then
		line ok "Dream's session is set up: its environment, settings list and services" "" "ls ~/.config/uwsm/env-dream.d"
	else
		line bad "Part of Dream's session is missing" "it would start without its island, or in the wrong colours" "rebuild --only 25-shell"
	fi

	if [[ -d "$DREAM_SRC" ]]; then
		if diff -rq --exclude='*.py' "$DREAM_SRC" "$DREAM_AT" > /dev/null 2>&1; then
			line ok "Dream is as new as the one in the repo" "" "diff -rq ~/rebuild/dream ~/.local/share/dream"
		else
			line look "The repo holds a different Dream than the one installed" "its stage brings it up to date, your own settings stay" "rebuild --only 25-shell"
		fi
	fi

	if [[ "$OPENS" == dream.desktop ]]; then
		line ok "The PC opens Dream by itself after the PIN" "" "grep ^Session= /etc/sddm.conf"
	elif [[ -n "$OPENS" ]]; then
		line bad "The PC opens something else than Dream by itself" "Dream is the only desktop here, so you would see an empty screen" "rebuild --only 60-uprefs"
	else
		line info "The login screen asks for your password" "nothing logs in by itself without an encrypted disk" "grep ^Session= /etc/sddm.conf"
	fi

	if systemctl --user is-active --quiet dream-alone.service 2> /dev/null; then
		DOWN=""
		for u in dream-shell dream-idle dream-clip hyprpolkitagent; do
			systemctl --user is-active --quiet "$u.service" 2> /dev/null || DOWN+=" $u"
		done
		if [[ -z "$DOWN" ]]; then
			line ok "Dream is running, with its lock timer, copy list and password window" "" "systemctl --user status dream-shell"
		else
			line look "Dream is open, but not all of it runs:$DOWN" "logging out and in starts them again" "systemctl --user status 'dream-*'"
		fi
	fi
elif runs_hyde; then
	line look "This system still runs HyDE, from before Dream was the only desktop" "a new install from the stick, keeping your files, brings Dream" "pacman -Qi hyprquery-git"
else
	line bad "Dream, your own desktop, is not installed" "" "rebuild --only 25-shell"
fi

	# Ai - hypridle locks the screen once the PC is left alone; the lock time
	#      is the shortest of its timers whose command locks; Dream writes them
	#      from your settings; a system that still runs HyDE has HyDE's
IDLE_CONF="${XDG_STATE_HOME:-$HOME/.local/state}/dream/hypridle.conf"
IDLE_WHOSE="your own time, from Dream's Settings, Lock and sleep"
if runs_hyde; then
	IDLE_CONF="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hypridle.conf"
	IDLE_WHOSE="HyDE's time"
fi
idle_lock_secs() {
	local conf=$IDLE_CONF
	[[ -r "$conf" ]] || return 0
	awk '
		{ sub(/#.*/, "") }
		/^[[:space:]]*listener[[:space:]]*\{/ { inl = 1; t = 0; lk = 0; next }
		inl && /^[[:space:]]*timeout[[:space:]]*=/ { v = $0; sub(/^[^=]*=/, "", v); t = v + 0 }
		inl && /^[[:space:]]*on-timeout[[:space:]]*=/ { v = tolower($0); sub(/^[^=]*=/, "", v); if (v ~ /lock/ && v !~ /unlock/) lk = 1 }
		inl && /^[[:space:]]*\}/ { if (lk && t > 0 && (min == "" || t < min)) min = t; inl = 0 }
		END { if (min != "") print min }
	' "$conf"
}

idle_words() {
	local s=$1
	if (( s % 60 )); then printf '%d idle seconds' "$s"
	elif (( s == 60 )); then printf '1 idle minute'
	else printf '%d idle minutes' $(( s / 60 )); fi
}

LOCK_S="$(idle_lock_secs)"
LOCK_SEE="grep -B1 'on-timeout.*lock' ${IDLE_CONF/#$HOME/\~}"
if pgrep -u "$UID" -x Hyprland > /dev/null 2>&1; then
	if ! pgrep -u "$UID" -x hypridle > /dev/null 2>&1; then
		line bad "Nothing locks the PC when it is left alone" \
			"hypridle is not running, so the screen stays open to anyone at the keyboard" \
			"pgrep -a hypridle"
	elif [[ -n "$LOCK_S" ]]; then
		line ok "The PC locks itself after $(idle_words "$LOCK_S")" \
			"$IDLE_WHOSE" "$LOCK_SEE"
	else
		line bad "Nothing locks the PC when it is left alone" \
			"hypridle runs, but none of its timers locks the screen" "$LOCK_SEE"
	fi
elif [[ -n "$LOCK_S" ]]; then
	line info "Hyprland is set to lock the PC after $(idle_words "$LOCK_S")" \
		"no Hyprland session is open now, so it was not checked running" "$LOCK_SEE"
fi



#    Versions


	# Ai - Arch changes daily: when something works on one machine and not on the
	#      other, or stopped working, this says what is different
	#      the full list goes into a file of its own beside the report, so two of
	#      them can be compared with  diff
head1 "Versions: what is installed"

PKG_LIST="${REPORT%.txt}-packages.txt"
if pacman -Q > "$PKG_LIST" 2> /dev/null && command -v flatpak > /dev/null; then
	flatpak list --app --columns=application,version 2> /dev/null | sed 's/\t/ /; s/^/flatpak /' >> "$PKG_LIST"
fi
KEYS=""
for p in linux linux-lts nvidia-open-dkms mesa hyprland quickshell kitty flatpak systemd libvirt; do
	V="$(sed -n "s/^$p //p" "$PKG_LIST" 2> /dev/null | head -n1)"
	[[ -n "$V" ]] && KEYS+="$p $V, "
done
line info "$(grep -c . "$PKG_LIST") packages and apps" "${KEYS%, }" "less $PKG_LIST"


#    Summary


head1 "Summary"

SUM="$N_OK as wanted   $N_LOOK to look at   $N_BAD wrong   $N_GAP on the plan, not built yet"

printf '  %s%s%s\n\n' "$G" "$SUM" "$O"
printf '  %s\n\n' "$SUM" >> "$OUT"

cp "$OUT" "$REPORT" 2>/dev/null && printf '  Saved to %s\n' "$REPORT"
printf '  Read it before sharing it.\n\n'

	# Ai - for a caller that wants a verdict, wrong things are the exit code
(( N_BAD == 0 ))
