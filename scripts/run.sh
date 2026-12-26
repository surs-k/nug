#!/usr/bin/env bash

set -Eeuo pipefail

STAGE=run

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Order


## Mode

	# Ai - how this run is scoped
	#      plain rebuild resumes, the flags are for after you fix something

MODE=resume
TARGET=""
ONLY=()              # the stages --only was given, one or more
UNTIL=""

while [[ $# -gt 0 ]]; do
	case "$1" in
		--from)  MODE=from;  TARGET="${2:-}"; shift 2 ;;
		--only)  MODE=only;  shift
			while [[ $# -gt 0 && "$1" != -* ]]; do ONLY+=("$1"); shift; done ;;
		--until) UNTIL="${2:-}"; shift 2 ;;
		--retry) MODE=retry; shift ;;
		--all)   MODE=all;   shift ;;
		--list)  MODE=list;  shift ;;
		stash)   exec bash "$SCRIPTS/stash.sh" ;;
		verify)  shift; exec bash "$SCRIPTS/verify.sh" "$@" ;;
		-h|--help)
			cat << 'HELPEOF'

  rebuild                    carry on from the first unfinished stage
  rebuild --from 50-bkp-net  start there and run everything after it
  rebuild --only 30-security just that one stage, or a few, one after the other
  rebuild --until 20-desktop carry on, but stop after that stage
  rebuild --retry            re-run every stage that reported a problem
  rebuild --all              start over from the beginning
  rebuild --list             show what is done and what is not
  rebuild stash              save the system disk's settings before a reinstall
  rebuild verify             report on security, privacy, recovery and speed

  Stages are safe to run again. Package installs skip what is already
  there, and every section checks before it acts, so a rerun costs
  time rather than correctness.

HELPEOF
			exit 0 ;;
		*)
			printf 'Unknown option: %s\n' "$1" >&2
			printf 'Try: rebuild --help\n' >&2
				# Ai - a typing slip is no fault of the install, so the list of
				#      problems is left alone
			STOP_RECORDED=1
			exit 1 ;;
	esac
done


## Stages

	# Ai - run in this order, the marker name always equals the file name
STAGES=(
	10-base
	20-desktop
	25-shell
	30-security
	40-virt
	50-bkp-net
	60-uprefs
	70-docker
	80-remote
	85-connections
	90-health
	35-tailnet
	36-away
)


## About

	# Ai - one line each, printed under the stage name in the big banner
declare -A ABOUT=(
	[10-base]="locale, boot menu, swap, AUR helper"
	[20-desktop]="graphics driver, login screen and what the desktop stands on"
	[25-shell]="Dream, your own desktop"
	[30-security]="Mullvad VPN and the firewall"
	[40-virt]="KVM and the VM network"
	[50-bkp-net]="SSH, snapshots, backups, snapshot boot entries"
	[60-uprefs]="apps, keybinds, monitors"
	[70-docker]="Self hosted services, Ollama, Docker when needed"
	[80-remote]="Sunshine, so the laptop can drive this PC"
	[85-connections]="windows that show and control what connects where"
	[90-health]="health report and alerts"
	[35-tailnet]="Tailscale remote access, off unless chosen"
	[36-away]="starting the PC from away, off unless asked for"
)


## Listing

	# Ai - an early exit, so asking what is done does not print banners at you
if [[ "$MODE" == list ]]; then
	printf '\n'
	for st in "${STAGES[@]}"; do
		if stage_is_done "$st"; then
			printf '  done     %s\n' "$st"
		else
			printf '  pending  %s\n' "$st"
		fi
	done
	printf '\n'
	exit 0
fi


section "Order"


## Old

	# Ai - a system that still runs HyDE is from before Dream was the only
	#      desktop; half of each would be neither, so it is left as it is, and
	#      a new install from the stick, which keeps your files, brings Dream
	#      stash and verify work here all the same, they never get this far
if runs_hyde; then
	flag "This system still runs HyDE, and this version of the scripts only brings Dream."
	printf '\n  Nothing was changed. Install from the stick, keeping your files, to get Dream.\n\n' >&2
	STOP_RECORDED=1
	exit 1
fi


## Depends

	# Ai - what each stage actually needs, rather than just the one before it
	#      the old chain was a straight line, so a failed 40-virt blocked your
	#      apps and your self hosting for no real reason
	#      60-uprefs only needs a desktop, it has nothing to do with VMs
declare -A DEPENDS=(
	[10-base]=""
	[20-desktop]="10-base"
	[25-shell]="20-desktop"
	[30-security]="10-base"
	[40-virt]="30-security"
	[50-bkp-net]="30-security"
	[60-uprefs]="20-desktop"
	[70-docker]="20-desktop 30-security"
	[80-remote]="20-desktop 30-security"
	[85-connections]="20-desktop 30-security"
	[90-health]="10-base"
	[35-tailnet]="30-security"
	[36-away]="35-tailnet 50-bkp-net"
)


## Reboots

	# Ai - only one reboot in the whole run
	#      40-virt used to force a second one purely for libvirt and kvm group
	#      membership, but groups are only needed when you actually use
	#      virt-manager, not by any later stage, so it applies at next login
	# Ai - the restart waits for 25-shell, right after, or the login screen
	#      would have no desktop to open; the note that it is still due holds
	#      this start's own number, so it is gone by itself after any restart,
	#      and stays true when the run is stopped in between
declare -A REBOOT=(
	[20-desktop]="the desktop and the graphics driver only load after a restart"
)
REBOOT_DUE="$MARKERS/.reboot-due"
BOOT_NOW=/proc/sys/kernel/random/boot_id

reboot_due() { [[ -f "$REBOOT_DUE" ]] && cmp -s "$REBOOT_DUE" "$BOOT_NOW"; }

	# Ai - true while 25-shell is still going to run right after 20-desktop
shell_next() {
	! stage_is_done 25-shell && [[ "$UNTIL" != 20-desktop ]] || return 1
	[[ "$MODE" != only ]] || only 25-shell
}



#    Scope


section "Scope"

	# Ai - markers are what make a stage get skipped, so changing scope means
	#      clearing the ones in range, which is the rm -f you were typing by hand

clear_marker() { rm -f "$MARKERS/$1"; }

valid_stage() {
	local st
	for st in "${STAGES[@]}"; do
		[[ "$st" == "$1" ]] && return 0
	done
	return 1
}

	# Ai - a typing slip here is no fault of the install either
slip() { printf '%s\n' "$1" >&2; STOP_RECORDED=1; exit 1; }

	# Ai - whether --only named this stage
only() {
	local one
	for one in "${ONLY[@]}"; do [[ "$one" == "$1" ]] && return 0; done
	return 1
}

case "$MODE" in

	all)
		for st in "${STAGES[@]}"; do clear_marker "$st"; done
		note "starting over, every stage will run" ;;

	from)
		valid_stage "$TARGET" || slip "Not a stage: $TARGET"
		HIT=0
		for st in "${STAGES[@]}"; do
			[[ "$st" == "$TARGET" ]] && HIT=1
			(( HIT )) && clear_marker "$st"
		done
		note "starting at $TARGET and running everything after it" ;;

	only)
			# Ai - every name is looked at before anything is unmarked, so a slip
			#      in the last one changes nothing
		(( ${#ONLY[@]} )) || slip "Which stage? Their names:  rebuild --list"
		for st in "${ONLY[@]}"; do
			valid_stage "$st" || slip "Not a stage: $st"
		done
			# Ai - the other stages keep their marks as they are; the run
			#      loop passes over them, so one that never ran still shows as
			#      pending and the next plain rebuild does it
		for st in "${ONLY[@]}"; do clear_marker "$st"; done
		note "running only ${ONLY[*]}" ;;

	retry)
			# Ai - notes are not problems, so they never make a stage run again
		BAD="$(grep -v '^aside' "$FAILLOG" 2>/dev/null | cut -f2 | awk '{print $1}' | sort -u || true)"
		if [[ -z "${BAD//[[:space:]]/}" ]]; then
			printf '\n  Nothing reported a problem. Nothing to retry.\n\n'
			exit 0
		fi
		for st in $BAD; do
			valid_stage "$st" && { clear_marker "$st"; note "will retry $st"; }
		done
		: > "$FAILLOG" ;;

esac

	# Ai - --until stops the run after that stage, the ones after it wait for
	#      a later run; the VM test uses it to prove one step without the rest
if [[ -n "$UNTIL" ]]; then
	valid_stage "$UNTIL" || slip "Not a stage: $UNTIL"
	note "stopping after $UNTIL"
fi



#    Answers


section "Answers"


## Fresh

	# Ai - only the problems of the stages about to run again make way, the
	#      ones from stages already done stay on the list
ABOUT_TO_RUN=()
for st in "${STAGES[@]}"; do
	[[ "$MODE" == only ]] && ! only "$st" && continue
	if ! stage_is_done "$st"; then ABOUT_TO_RUN+=("$st"); fi
	[[ -n "$UNTIL" && "$st" == "$UNTIL" ]] && break
done
roll_failures "${ABOUT_TO_RUN[@]}"

roll_todos


## Network

	# Ai - three stages failing one after another because the network is down
	#      is a bad way to find out the network is down

if ! routed; then
	printf '\n  %sNo route out. Nothing here can download anything.%s\n\n' "$C_FAIL" "$C_OFF" >&2
	printf '  Check:  nmcli device status\n' >&2
	printf '          mullvad status\n' >&2
	printf '          ip route\n\n' >&2
	exit 1
fi

if ! resolves; then
	printf '\n  %sRouting works but DNS does not.%s\n\n' "$C_FAIL" "$C_OFF" >&2
	printf '  Check:  resolvectl status\n' >&2
	printf '          mullvad status\n' >&2
	printf '          mullvad dns get\n\n' >&2
	exit 1
fi

	# Ai - every question for every remaining stage is asked here, once
	#      after this block the run is hands off until a reboot or the end


## Sudo

sudo_keepalive


## Ask

STACK_ALL="searxng,odysseus,portainer,invidious,comfyui,jellyfin"

	# Ai - everything this prints goes to the terminal, not to stdout, because
	#      the caller captures stdout to get the answer back
pick_stacks() {
	local reply t bad out parts

	while true; do
		act_line "Available services. All of them run on this PC only,"
		act_line "reachable from this machine and nowhere else."
		act_line ""
		act_line "  searxng     private search engine, replaces Google;"
		act_line "              starts when you open it, under its own account"
		act_line "  odysseus    AI workspace with your own local models;"
		act_line "              brings searxng, same account, same doorbell"
		act_line "  portainer   web dashboard for managing Docker"
		act_line "  invidious   private YouTube backend, feeds FreeTube"
		act_line "  comfyui     AI image generation on your NVIDIA card, several GB;"
		act_line "              runs while its window is open, under its own account"
		act_line "  jellyfin    your own library of shows and films"
		act_line ""
		act_line "  all         every one of them"
		act_line "  none        skip self hosting"
		act_line ""
		act_line "Portainer, invidious and jellyfin run on Docker, which runs as root."
		act_line ""

		reply="$(ask 'Which ones, comma separated' 'searxng,odysseus')"
		reply="${reply// /}"

		case "$reply" in
			all|ALL)   printf '%s' "$STACK_ALL"; return 0 ;;
			none|NONE) printf 'none';            return 0 ;;
		esac

		bad=0
		out=""
		IFS=',' read -ra parts <<< "$reply"

		for t in "${parts[@]}"; do
			case "$t" in
				searxng|odysseus|portainer|invidious|comfyui|jellyfin)
					out="${out:+$out,}$t" ;;
				"") ;;
				*)
					act_line "Not a service: $t"
					bad=1 ;;
			esac
		done

		if (( bad == 0 )) && [[ -n "$out" ]]; then
			printf '%s' "$out"
			return 0
		fi

		act_line "Try again."
		act_line ""
	done
}


	# Ai - each answer is checked on its own rather than behind one flag
	#      a single ANSWERED gate meant any question added later was skipped
	#      forever on a machine that had already answered the earlier ones
need() { [[ -z "${!1:-}" ]]; }

	# Ai - every question starts with an arrow line gap, and the one after the
	#      long service list gets the bigger gap
NEXT_GAP=small

gap() {
	act_next "$NEXT_GAP"
	NEXT_GAP=small
}

## Old answers

	# Ai - answers to questions that are gone
if grep -qsE '^WANT_(HYDE|DREAM|DESKTOPS|CHAOTIC_REMOVE)=' "$CONFIG"; then
	sed -i -E '/^WANT_(HYDE|DREAM|DESKTOPS|CHAOTIC_REMOVE)=/d' "$CONFIG"
fi


## Laptop

	# Ai - the laptop hosts nothing, your call 20 December 2026: no self
	#      hosted services, no local AI, no Sunshine and no second browser for
	#      local services; it reaches the PC's over the tailnet instead
	#      set on every run, so an answer edited to yes can't turn one on
if laptop; then
	for k in WANT_DOCKER WANT_OLLAMA WANT_SUNSHINE WANT_LIBREWOLF; do
		[[ "${!k:-}" == no ]] || save_cfg "$k" no
	done
	[[ "${WANT_STACKS:-}" == none ]] || save_cfg WANT_STACKS none
	# shellcheck disable=SC2034  # read by need below, by name
	WANT_DOCKER=no WANT_OLLAMA=no WANT_SUNSHINE=no WANT_LIBREWOLF=no WANT_STACKS=none
fi

TAILNET_DEFAULT=n
	# Ai - the laptop's default was yes; Tailscale gets past Gufw and breaks
	#      Mullvad's DNS until slice 4 step 4's fix is proven, so for now it
	#      waits on both machines, Claude's default, taken 21 December 2026
	#      bash ~/rebuild/scripts/run.sh --only 35-tailnet turns it on later

	# Ai - turned down at install and asked for by name now: ask again, or the
	#      stage would only repeat that it is off
	#      a VM installed hands-off asks nothing, so it says how instead
if [[ "$MODE" == only ]] && only 35-tailnet && [[ "${WANT_TAILSCALE:-}" == no ]]; then
	if auto; then
		note "Tailscale was turned down at install. To have it:  sed -i 's/^WANT_TAILSCALE=.*/WANT_TAILSCALE=yes/' ~/.install-config  then this again"
	else
		WANT_TAILSCALE=""
		TAILNET_DEFAULT=y
	fi
fi

	# Ai - starting the PC from away changes the start file, so no question at
	#      install offers it; asking for it by name is the answer
if [[ "$MODE" == only ]] && only 36-away && [[ "${WANT_AWAY:-no}" != yes ]]; then
	WANT_AWAY=yes
	save_cfg WANT_AWAY yes
fi

	# Ai - Sunshine the same way: a PC VM installed with it turned down gets it
	#      by  rebuild --from 80-remote, which also puts its door in Gufw's
	#      list (85-connections, so not --only); never on the laptop, which
	#      set it no above
if [[ "$MODE" == from && "$TARGET" == 80-remote && "${WANT_SUNSHINE:-}" == no ]] && ! laptop; then
	if auto; then
		note "Sunshine was turned down at install. To have it:  sed -i 's/^WANT_SUNSHINE=.*/WANT_SUNSHINE=yes/' ~/.install-config  then this again"
	else
		WANT_SUNSHINE=""
	fi
fi

if need WANT_DOCKER || need WANT_STACKS \
	|| need WANT_TAILSCALE || need WANT_OLLAMA \
	|| need WANT_SUNSHINE || need WANT_LIBREWOLF || need WANT_WATCH; then

	action "Answer a few questions. Press enter to take each default.

Nothing installs until you are through them."


	## Hosting

	if need WANT_DOCKER; then
		gap
		if yesno "Set up self hosted services" y; then
			save_cfg WANT_DOCKER yes
			act_next
			STACKS="$(pick_stacks)"
			save_cfg WANT_STACKS "$STACKS"
			act_line "Chosen: $STACKS"
			NEXT_GAP=big
		else
			save_cfg WANT_DOCKER no
			save_cfg WANT_STACKS none
		fi
	fi


	## Tailnet

		# Ai - why Tailscale is off by default: top of 35-tailnet.sh
	if need WANT_TAILSCALE; then
		gap
		if yesno "Set up Tailscale remote access now" "$TAILNET_DEFAULT"; then
			save_cfg WANT_TAILSCALE yes
		else
			save_cfg WANT_TAILSCALE no
		fi
	fi


	## Ollama

	if need WANT_OLLAMA; then
		gap
		if yesno "Install Ollama for local AI models" y; then
			save_cfg WANT_OLLAMA yes
		else
			save_cfg WANT_OLLAMA no
		fi
	fi


	## Sunshine

	if need WANT_SUNSHINE; then
		gap
		if yesno "Set up Sunshine so the laptop can drive this PC" y; then
			save_cfg WANT_SUNSHINE yes
		else
			save_cfg WANT_SUNSHINE no
		fi
	fi


	## Librewolf

	if need WANT_LIBREWOLF; then
		gap
		if yesno "Install LibreWolf as a second browser for local services" y; then
			save_cfg WANT_LIBREWOLF yes
		else
			save_cfg WANT_LIBREWOLF no
		fi
	fi


	## Watch

	if need WANT_WATCH; then
		gap
		act_line "OpenSnitch shows which program connects to what, and asks"
		act_line "the first time a program reaches out. Gufw is a window for"
		act_line "the firewall. Both are for seeing and learning."
		act_line ""
		if yesno "Install the connection watcher and the firewall window" y; then
			save_cfg WANT_WATCH yes
		else
			save_cfg WANT_WATCH no
		fi
	fi


	act_close
	note "Saved. Only questions without an answer are asked."
	note "Edit $CONFIG to change any answer."
	printf '\n'

else
	note "Every question already has an answer in $CONFIG"
fi


## Mullvad

	# Ai - asked at the start of the run after the desktop reboot, with the
	#      sudo password, so 30-security never stops the run to ask
	#      held in memory only and handed to 30-security alone, never written
	#      anywhere; the other stages build AUR packages, whose scripts could
	#      read it from their environment
	#      not asked before the reboot, the reboot would wipe it from memory
	# Ai - a stash carries the login over, so there is nothing to ask
if ! auto && stage_is_done 20-desktop && ! reboot_due && [[ " ${ABOUT_TO_RUN[*]} " == *" 30-security "* ]] && ! mullvad_logged_in \
	&& ! stashed mullvad/device.json; then
	action "Mullvad needs your account number. It is kept in memory only."
	MULLVAD_ACCT="$(secret 'Mullvad account number')"
	act_close
fi




#    Running


section "Running"

run_guard

DID=0

BROKEN=""

	# Ai - tells a stage it runs under run.sh, which prints the todo list
	#      itself at the end instead of the stage printing it
export REBUILD_RUN=1

	# Ai - position in the run order, for the banner
stage_number() {
	local st n=0 at='?'
	for st in "${STAGES[@]}"; do
		n=$(( n + 1 ))
		if [[ "$st" == "$1" ]]; then at=$n; fi
	done
	printf '%s of %s' "$at" "$n"
}

	# Ai - a stage is blocked when anything it depends on failed, directly or
	#      further back up the chain
blocked_by() {
	local stage=$1 dep
	for dep in ${DEPENDS[$stage]:-}; do
		if contains " $BROKEN " " $dep "; then
			printf '%s' "$dep"
			return 0
		fi
		local up
		up="$(blocked_by "$dep")" && { printf '%s' "$up"; return 0; }
	done
	return 1
}

	# Ai - ends the run: by itself in the VM test, with you at the keyboard
	#      otherwise
restart_now() {
	local why=$1
	show_failures all
	LISTED=1
	show_todos
		# Ai - the VM test restarts itself, its service carries on after
	if auto; then
		note "hands off mode, restarting now"
		$SUDO systemctl reboot
			# Ai - 75 tells vm-guest.sh this is a restart, not the end
			#      and it is not a failure, so it is kept off the problem list
		STOP_RECORDED=1
		exit 75
	fi
	if ! stage_is_done 25-shell; then
		action "Reboot now.

Why   $why

Dream is not in yet, so don't log in on the login screen after the
restart: press CTRL + ALT + F3, log in there and run:   rebuild"
	else
		action "Reboot now.

Why   $why

After the restart, log in to Dream, open a terminal with SUPER + T and
run:   rebuild"
	fi
	exit 0
}

PREV=""

for s in "${STAGES[@]}"; do

	if [[ -n "$UNTIL" && "$PREV" == "$UNTIL" ]]; then
		note "stopped after $UNTIL, as asked: $s and the stages after it did not run"
		break
	fi
	PREV=$s

	[[ "$MODE" == only ]] && ! only "$s" && continue

	if stage_is_done "$s"; then
		printf '  %s[ok]%s   %s already done\n' "$C_OK" "$C_OFF" "$s"
		continue
	fi

	BLOCKER="$(blocked_by "$s")" && {
		printf '  %s[skip]%s %s needs %s, which failed\n' \
			"$C_DIM" "$C_OFF" "$s" "$BLOCKER"
		record_fail "$s skipped, $BLOCKER failed first"
		continue
	}

	SH="$SCRIPTS/$s.sh"

	if [[ ! -f "$SH" ]]; then
		flag "$s.sh is missing, skipping"
		continue
	fi

		# Ai - the big banner, so each stage start can be found while scrolling
	stage_banner "$s" "${ABOUT[$s]:-}" "stage $(stage_number "$s")   $(date +%H:%M)"

	RC=0
	if [[ "$s" == 30-security ]]; then
		MULLVAD_ACCT="${MULLVAD_ACCT:-}" bash "$SH" || RC=$?
		unset MULLVAD_ACCT
	else
		bash "$SH" || RC=$?
	fi

		# Ai - Ctrl+C in a stage means stop, not carry on with the next one
	if (( RC == 130 )); then
		printf '\n  Stopped in %s. Carry on with:   rebuild\n\n' "$s"
		STOP_RECORDED=1
		exit 130
	fi

	if (( RC == 0 )); then
		DID=$(( DID + 1 ))
	else
			# Ai - carry on with anything that does not depend on this
		BROKEN="$BROKEN $s"

		printf '\n'
		printf '  %s[FAIL]%s %s stopped.\n' "$C_FAIL" "$C_OFF" "$s"
		printf '  log  %s/%s.log\n' "$LOGDIR" "$s"
		printf '  Carrying on with whatever does not depend on it.\n'
		printf '\n'
			# Ai - the restart the driver needs comes all the same, and the
			#      next run tries Dream again
		if [[ "$s" == 25-shell ]] && reboot_due; then
			restart_now "${REBOOT[20-desktop]}"
		fi
		continue
	fi

	if [[ -n "${REBOOT[$s]:-}" ]]; then
		if shell_next; then
			cat "$BOOT_NOW" > "$REBOOT_DUE"
			note "the restart comes after Dream is in"
		else
			restart_now "${REBOOT[$s]}"
		fi
	fi

		# Ai - the one 20-desktop left for after Dream
	if [[ "$s" == 25-shell ]] && reboot_due; then
		restart_now "${REBOOT[20-desktop]}"
	fi
done



#    End


section "End"

if (( DID == 0 )); then
	printf '  Nothing left to do.\n\n'
else
	printf '  Finished %s stage(s).\n\n' "$DID"
fi

if [[ -n "$UNTIL" ]]; then
	printf '  Stopped after %s, as asked. For the rest:   rebuild\n\n' "$UNTIL"
fi

if [[ -n "${BROKEN//[[:space:]]/}" ]]; then
	printf '  These did not finish: %s\n\n' "$BROKEN"
	printf '  Everything that could still run, did.\n'
	printf '  Fix what you can, then:   rebuild\n\n'
else
	printf '  See what was set up and what still needs you:\n\n'
	printf '    rebuild verify\n\n'
	printf '  Reboot once more to land on a settled system.\n\n'
fi

	# Ai - the last thing on screen is what still needs attention
show_failures all
LISTED=1

RETRY="$(grep -v '^aside' "$FAILLOG" 2>/dev/null | cut -f2 | awk '{print $1}' | sort -u | tr '\n' ' ' || true)"

if [[ -n "${RETRY//[[:space:]]/}" ]]; then
	printf '  To have another go at just those:  rebuild --retry\n\n' >&2
fi

	# Ai - packages from the old install that are not here, the ones you
	#      added by hand, as a list you can pick from
	#      without HyDE's own parts, which nothing here uses any more, and
	#      without what Dream took over (25-shell)
HYDE_PARTS='awww|blueman|dunst|gst-plugin-pipewire|hyprquery-git|kvantum|kvantum-qt5|luarocks|network-manager-applet|nwg-displays|nwg-look|pamixer|qt5ct|qt5-.*|qt6ct|rofi|starship|swaync|udiskie|waybar|wlogout'
DREAM_DOES='wluma|wluma-debug|ddcutil-service|ddcutil-service-debug'
if stashed packages.txt; then
	MISSING="$(comm -23 <($SUDO sort "$STASH/packages.txt") <(pacman -Qqe | sort) | { grep -vxE "$HYDE_PARTS|$DREAM_DOES" || true; } | tr '\n' ' ')"
	if [[ -n "${MISSING// /}" ]]; then
		todo "Packages from your last install that are not here now:
$MISSING
Install the ones you still want:  yay -S name"
	fi
fi

	# Ai - the very last thing, after the problems, so it is what you see
show_todos

	# Ai - a stage that did not finish makes the whole run a failed one, for
	#      whatever started it; it used to end as if all was well, and a VM
	#      test with a stopped stage said exit 0 (21 December 2026)
if [[ -n "${BROKEN//[[:space:]]/}" ]]; then
	STOP_RECORDED=1
	exit 1
fi
