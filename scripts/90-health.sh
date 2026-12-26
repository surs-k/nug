#!/usr/bin/env bash

set -Eeuo pipefail

source "$(dirname "$(readlink -f "$0")")/00-lib.sh"


#    Check


section "Check"

sudo_keepalive

require_stage 10-base

pac libnotify



#    Checker


section "Checker"

	# Ai - everything on this machine that can fail without telling you
	#      freetube showing an error is not a notification, it is a symptom
	#      this turns silence into a popup you cannot miss

$SUDO tee /usr/local/bin/rebuild-health > /dev/null << 'HEALTHEOF'
#!/usr/bin/env bash

set -uo pipefail

	# Ai - deliberately not set -e
	#      a failing check is the point, it must not abort the run

QUIET=0
[[ "${1:-}" == "--quiet" ]] && QUIET=1

BROKEN=()
IDLE=()
NOTES=()
OK=()

REPORT="$HOME/.rebuild/health.txt"
mkdir -p "$(dirname "$REPORT")"


	# Ai - helpers

pass() { OK+=("$1"); }
fail() { BROKEN+=("$1: $2"); }

	# Ai - worth knowing, nothing to fix here, never a popup
aside() { NOTES+=("$1: $2"); }

	# Ai - a check that needs root asks through the sudo rules 90-health writes
	#      when a rule is missing, sudo says a password is required, and that
	#      is reported once, instead of as two unrelated sounding problems
	#      the answer comes back in ROOT_OUT, not on stdout, because a $( )
	#      is a subshell and a flag set in there never reaches this script
NO_RULE=0
ROOT_OUT=""

has() { [[ "$1" == *"$2"* ]]; }

asroot() {
	local rc=0
	ROOT_OUT="$(sudo -n "$@" 2>&1)" || rc=$?
	if (( rc != 0 )) && has "$ROOT_OUT" "password is required"; then
		NO_RULE=1
		ROOT_OUT=""
		return 1
	fi
	return "$rc"
}

	# Ai - a service you stopped on purpose is not a fault
off()  { IDLE+=("$1: $2"); }

	# Ai - every container that is running right now; without Docker, none
RUNNING=""
	#      asked only when it is awake, or the question would wake it
if command -v docker > /dev/null && systemctl is-active --quiet docker.service; then
	asroot docker ps --format '{{.Names}}' && RUNNING="$ROOT_OUT"
fi

is_up() { [[ $'\n'"$RUNNING"$'\n' == *$'\n'"$1"$'\n'* ]]; }

capture() { "$@" 2>&1 || true; }

	# Ai - the answers from the install, read, never sourced
answer() { sed -n "s/^$1=//p" "$HOME/.install-config" 2>/dev/null | tail -n 1; }

WANT_TS="$(answer WANT_TAILSCALE)"
WANT_ST="$(answer WANT_STACKS)"


	# Ai - vpn
	#      a missing command is a failure, not a pass, these are all things
	#      the install put there and their absence means something ate them

if ! command -v mullvad > /dev/null; then
	fail "Mullvad" "the command is gone, the package was removed"
else
	S="$(capture mullvad status)"
	if has "$S" "Connected"; then pass "Mullvad"
	else fail "Mullvad" "not connected, you are browsing exposed"; fi
fi


	# Ai - tailnet
	#      only a failure when it was chosen, Tailscale is off unless asked for

	#      and not before its stage is done, which comes after this one

if ! command -v tailscale > /dev/null && [[ "$WANT_TS" != yes ]]; then
	:
elif [[ "$WANT_TS" == yes && ! -f "$HOME/.install-state/35-tailnet" ]]; then
	:
elif ! command -v tailscale > /dev/null; then
	fail "Tailscale" "the command is gone, the package was removed"
else
	S="$(capture tailscale status)"
		# Ai - caught in Mullvad's block it says "unexpected state: NoState" or
		#      "logged out", and that it can't reach its server
	if has "$S" "Logged out" || has "$S" "logged out" || has "$S" "stopped" || has "$S" "unexpected state" \
		|| has "$S" "Unable to connect to the Tailscale" || [[ -z "${S//[[:space:]]/}" ]]; then
		fail "Tailscale" "down, your devices cannot reach each other; to try: sudo systemctl restart tailscaled"
	else
		pass "Tailscale"
	fi
fi


	# Ai - containers stuck restarting
	#      you are not in the docker group, so this asks through one sudo rule
	#      that allows exactly this listing and nothing else
	#      it used to ask as you, got permission denied, and called that text a
	#      container stuck in a restart loop

if command -v docker > /dev/null && systemctl is-active --quiet docker.service; then
	if asroot docker ps -a --filter status=restarting --format '{{.Names}}'; then
		S="$ROOT_OUT"
		if [[ -n "${S//[[:space:]]/}" ]]; then
			fail "Containers" "stuck in a restart loop: ${S//$'\n'/ }"
		else
			pass "Containers"
		fi
	elif (( ! NO_RULE )); then
		fail "Containers" "Docker did not answer: ${ROOT_OUT:-no output}"
	fi
fi


	# Ai - invidious, the one that youtube actively breaks
	#      two questions, is it running at all, and can it still reach YouTube
	#      the stats page answers without YouTube, the video needs it
	#      the video is the first one ever uploaded, it is not going anywhere

if (( NO_RULE )); then
	:

elif ! is_up invidious; then
	has "$WANT_ST" "invidious" && off "Invidious" "stopped, start it with: stack up invidious"

elif has "$WANT_ST" "invidious" || has "$WANT_ST" "all"; then
	CODE="$(capture curl -s -o /dev/null -w '%{http_code}' --max-time 10 \
		http://127.0.0.1:3000/api/v1/stats)"
	if [[ "$CODE" != 200 ]]; then
		fail "Invidious" "not answering, try: sudo docker restart invidious"
	else
		CODE="$(capture curl -s -o /dev/null -w '%{http_code}' --max-time 30 \
			http://127.0.0.1:3000/api/v1/videos/jNQXAC9IVRw)"
		if [[ "$CODE" == 200 ]]; then
			pass "Invidious"
		else
				# Ai - YouTube blocks VPN addresses, which is not a fault on this PC
			aside "Invidious" "YouTube is refusing this VPN address, mullvad reconnect may help"
		fi
	fi
fi


	# Ai - searxng runs only while you use it, so this never opens it, which
	#      would start it; it checks the doorbell on 127.0.0.1:8080 listens

if has "$WANT_ST" "searxng" || has "$WANT_ST" "all"; then
	if has "$(capture ss -Hltn 'sport = :8080')" "127.0.0.1:8080"; then
		pass "SearXNG"
	else
		fail "SearXNG" "nothing listens on 127.0.0.1:8080, try: rebuild --only 70-docker"
	fi
fi


	# Ai - Odysseus runs only while you use it too; its doorbell is 7000

if has "$WANT_ST" "odysseus" || has "$WANT_ST" "all"; then
	if has "$(capture ss -Hltn 'sport = :7000')" "127.0.0.1:7000"; then
		pass "Odysseus"
	else
		fail "Odysseus" "nothing listens on 127.0.0.1:7000, try: rebuild --only 70-docker"
	fi
fi


	# Ai - backups actually ran
	#      the laptop makes no copies; its home rewind points are Snapper's,
	#      one a day, so the newest of those is what it checks

if [[ "$(answer MACHINE)" == laptop ]]; then
	NEWEST="$(capture snapper -c home --csvout --no-headers list --columns date | awk -F, '$1 ~ /^[0-9]/ { d = $1 } END { print d }')"
	NEWEST_S="$(date -d "$NEWEST" +%s 2> /dev/null || true)"
	if [[ -z "$NEWEST" || -z "$NEWEST_S" ]]; then
		fail "Home rewind" "no rewind point of your home yet"
	else
		AGE=$(( ( $(date +%s) - NEWEST_S ) / 86400 ))
		if (( AGE <= 2 )); then pass "Home rewind"
		else fail "Home rewind" "the newest rewind point of your home is $AGE days old"; fi
	fi
elif command -v backup > /dev/null; then
		# Ai - how the last copy ended, not only that one ran: in October 21
		#      nights in a row ended half done and this said all was well
	WRONG="$(backup health)"
	if [[ -z "$WRONG" ]]; then pass "Backups"
	else
		while IFS= read -r w; do fail "Backups" "$w"; done <<< "$WRONG"
	fi
else
	fail "Backups" "the backup command is gone, try: rebuild --only 50-bkp-net"
fi


	# Ai - snapshots exist

	# Ai - the output has to contain an actual snapshot number, an error
	#      message is also non empty and would otherwise read as success

if ! command -v snapper > /dev/null; then
	fail "Snapshots" "snapper is gone"
else
	if asroot snapper -c root list --columns number; then
		N="$ROOT_OUT"
		if [[ "$N" =~ [0-9] ]]; then pass "Snapshots"
		else fail "Snapshots" "no root snapshots found"; fi
	elif (( ! NO_RULE )); then
		fail "Snapshots" "snapper did not answer: ${ROOT_OUT:-no output}"
	fi
fi


	# Ai - the esp fills up with a kernel per snapshot entry

USE="$(capture df --output=pcent /boot)"
USE="${USE//[^0-9]/}"
if [[ -n "$USE" ]] && (( USE > 85 )); then
	fail "Boot disk" "${USE}% full, snapshot boot entries will stop being made"
else
	pass "Boot disk"
fi


	# Ai - root disk

USE="$(capture df --output=pcent /)"
USE="${USE//[^0-9]/}"
if [[ -n "$USE" ]] && (( USE > 90 )); then
	fail "Root disk" "${USE}% full"
else
	pass "Root disk"
fi


	# Ai - boot menu still starts on its own
	#      the same check the install used, first failing reason is reported

	# Ai - the menu is rewritten in two steps: limine-snapper-sync writes its
	#      own shape, then limine-header-fix reshapes and seals it a second
	#      later; snapper's cleanup does that 10 minutes after boot, when this
	#      check first runs too, and in the VM on 8 December 2026 the check
	#      read the half-done menu and warned about a seal that was fine
	#      so a failing check looks again every 5 seconds for up to 90, the
	#      way rewind-check waits for the sync, and for up to 15 minutes while
	#      a package update runs, since the seal's hook renews the
	#      fingerprints only once the update ends
MENU_WAIT="${HEALTH_MENU_WAIT:-90}"
MENU_WAIT_UPDATE="${HEALTH_MENU_WAIT_UPDATE:-900}"

menu_check() { S="$(/usr/local/bin/limine-header-fix --check 2>&1)"; }

if [[ ! -x /usr/local/bin/limine-header-fix ]]; then
	fail "Boot menu" "limine-header-fix is gone, rerun: rebuild --only 10-base"
else
	MENU_OK=0
	WAITED=0
	while :; do
		if menu_check; then
			MENU_OK=1
			break
		fi
		if (( WAITED >= MENU_WAIT )) \
			&& { [[ ! -e /var/lib/pacman/db.lck ]] || (( WAITED >= MENU_WAIT_UPDATE )); }; then
			break
		fi
		if (( WAITED == 0 && QUIET == 0 )); then
			printf 'Boot menu looks wrong, looking again for up to %s seconds, longer while an update runs\n' "$MENU_WAIT"
		fi
		sleep 5
		WAITED=$(( WAITED + 5 ))
	done

	if (( MENU_OK )); then
		pass "Boot menu"
	else
		R=""
		while IFS= read -r L; do
			if has "$L" "FAIL"; then
				R="${L#*FAIL}"
				R="${R#"${R%%[![:space:]]*}"}"
				break
			fi
		done <<< "$S"
		fail "Boot menu" "${R:-would not start on its own}"
	fi
fi


	# Ai - anything systemd gave up on

S="$(capture systemctl --failed --no-legend --plain)"
if [[ -n "${S//[[:space:]]/}" ]]; then
	COUNT="$(printf '%s\n' "$S" | grep -c . )"
	fail "Services" "$COUNT failed unit(s), run: systemctl --failed"
else
	pass "Services"
fi


	# Ai - one problem, not two, when the root checks could not ask at all

if (( NO_RULE )); then
	fail "Health check" "cannot ask as root, its sudo rule is missing, rerun: rebuild --only 90-health"
fi


	# Ai - a computer that is switching off has stopped half of this already
	#      a check at that moment only finds false alarms, so it says nothing

if [[ "$(systemctl is-system-running 2>/dev/null)" == stopping ]]; then
	(( QUIET )) || printf 'The computer is shutting down, nothing checked.\n'
	exit 0
fi


	# Ai - report
	#      least serious first, so the lines that need you sit at the bottom

{
	printf 'Rebuild health  %s\n\n' "$(date '+%Y-%m-%d %H:%M')"
	for o in "${OK[@]}";     do printf '  ok      %s\n' "$o"; done
	for i in "${IDLE[@]}";   do printf '  off     %s\n' "$i"; done
	for n in "${NOTES[@]}";  do printf '  note    %s\n' "$n"; done
	for b in "${BROKEN[@]}"; do printf '  BROKEN  %s\n' "$b"; done
} > "$REPORT"

if (( QUIET == 0 )); then
	cat "$REPORT"
fi


	# Ai - one line for the next terminal that opens, in a place that is empty
	#      after a restart, so an old alarm never outlives what it was about

if [[ -d "${XDG_RUNTIME_DIR:-}" ]]; then
	if (( ! QUIET || ${#BROKEN[@]} == 0 )); then rm -f "$XDG_RUNTIME_DIR/rebuild-health"       # you are reading it already
	elif (( ${#BROKEN[@]} == 1 )); then printf '%s needs fixing' "${BROKEN[0]%%:*}" > "$XDG_RUNTIME_DIR/rebuild-health"
	else printf '%s things need fixing' "${#BROKEN[@]}" > "$XDG_RUNTIME_DIR/rebuild-health"
	fi
fi


	# Ai - shout

if (( ${#BROKEN[@]} > 0 )); then

		# Ai - one popup per problem, never several stacked into one wall of
		#      text, and never more than three at once
	if command -v notify-send > /dev/null; then
		SHOWN=0
		for b in "${BROKEN[@]}"; do
			(( SHOWN >= 3 )) && break
				# Ai - -t 0 means it stays until dismissed
			notify-send -u critical -t 0 "${b%%:*} needs fixing" "${b#*: }" 2>/dev/null || true
			SHOWN=$(( SHOWN + 1 ))
		done

		if (( ${#BROKEN[@]} > SHOWN )); then
			notify-send -u critical -t 0 "More to fix" \
				"$(( ${#BROKEN[@]} - SHOWN )) more, run rebuild-health" 2>/dev/null || true
		fi
	fi

		# Ai - the next terminal says it too, in case the popup was missed
	exit 1
fi

exit 0
HEALTHEOF

$SUDO chmod 755 /usr/local/bin/rebuild-health



#    Sudoers


section "Sudoers"

	# Ai - ahead of the timer on purpose: enabling the timer can run the check
	#      at once, and before these rules exist every root check fails, which
	#      is where no root snapshots found and could not ask Docker came from

	# Ai - two read only listings without a password, nothing else is granted
	#      snapper for the snapshot check, docker for the restart loop check
	#      the file is proven with visudo before it is put in place, a broken
	#      file in sudoers.d stops sudo working for everything

SUDO_TMP="$(mktemp)"

cat > "$SUDO_TMP" << EOF
$USERNAME ALL=(root) NOPASSWD: /usr/bin/snapper -c root list --columns number
$USERNAME ALL=(root) NOPASSWD: /usr/bin/docker ps -a --filter status\=restarting --format {{.Names}}
$USERNAME ALL=(root) NOPASSWD: /usr/bin/docker ps --format {{.Names}}
EOF

run "validate sudoers" $SUDO visudo -c -f "$SUDO_TMP"

$SUDO install -m 440 -o root -g root "$SUDO_TMP" /etc/sudoers.d/20-rebuild-health

rm -f "$SUDO_TMP"



#    Schedule


section "Schedule"

mkdir -p "$HOME/.config/systemd/user"

cat > "$HOME/.config/systemd/user/rebuild-health.service" << 'EOF'
[Unit]
Description=Check the things that fail silently

[Service]
Type=oneshot
ExecStart=/usr/local/bin/rebuild-health --quiet
EOF

cat > "$HOME/.config/systemd/user/rebuild-health.timer" << 'EOF'
[Unit]
Description=Daily health check

[Timer]
OnBootSec=10min
OnUnitActiveSec=12h
Persistent=true

[Install]
WantedBy=timers.target
EOF

run "reload user systemd" systemctl --user daemon-reload

run "enable health timer" systemctl --user enable --now rebuild-health.timer



#    Greeting


section "Greeting"

	# Ai - if the last check found something, say so when a terminal opens
	#      a popup can be missed, a login cannot

SNIP="$HOME/.config/rebuild-health.sh"

cat > "$SNIP" << 'EOF'
	# Ai - rebuild health greeting: one line, in one terminal, for each check
	#      that found something
if [[ -s "${XDG_RUNTIME_DIR:-/nowhere}/rebuild-health" ]]; then
	printf '\n  %s, see: rebuild-health\n\n' "$(< "$XDG_RUNTIME_DIR/rebuild-health")"
	: > "$XDG_RUNTIME_DIR/rebuild-health"
fi
EOF

for rc in "$HOME/.bashrc" "$HOME/.zshrc"; do
	[[ -f "$rc" ]] || continue
	if grep -q 'rebuild-health.sh' "$rc"; then
		note "greeting already in $(basename "$rc")"
	else
		# shellcheck disable=SC2016  # $HOME is for the shell that reads this line later
		printf '\n[[ -f "$HOME/.config/rebuild-health.sh" ]] && source "$HOME/.config/rebuild-health.sh"\n' >> "$rc"
		note "greeting added to $(basename "$rc")"
	fi
done



#    Verify


section "Verify"

check "checker installed"  test -x /usr/local/bin/rebuild-health
check "timer enabled"      systemctl --user is-enabled --quiet rebuild-health.timer
check "greeting snippet"   test -f "$SNIP"
check "sudoers valid"      $SUDO visudo -c -f /etc/sudoers.d/20-rebuild-health
check "notify-send"        command -v notify-send

verify_done

stage_done



#    End


section "End"

printf '  Health checks installed.\n\n'
printf '  Runs every 12 hours and at boot.\n'
printf '  A popup appears when something breaks, and the\n'
printf '  next terminal you open says it in one line.\n\n'
	# Ai - on a reinstall Mullvad's settings came back, lockdown with them
if ! grep -qiE ':\s*on\s*$' <<< "$(capture timeout 8 mullvad lockdown-mode get)"; then
	printf '  Lockdown mode is left off. Turn it on in the Mullvad app\n'
	printf '  once your settings are done.\n\n'
fi
printf '  Check any time with:\n\n'
printf '    rebuild-health\n\n'


## First

	# Ai - the first report on a fresh machine
	#      anything it calls broken goes into the summary by name, instead of
	#      one line saying the first run did not succeed
HEALTH_NOW="$(capture /usr/local/bin/rebuild-health)"

printf '%s\n' "$HEALTH_NOW"

while IFS= read -r l; do
	if contains "$l" "BROKEN"; then
		flag "health: ${l#*BROKEN  }"
	elif contains "$l" "  note    "; then
		aside "health: ${l#*note    }"
	fi
done <<< "$HEALTH_NOW"
