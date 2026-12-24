#!/usr/bin/env bash

	# Ai - Rebuild v7.4 shared library
	#      every stage sources this as its first action
	#      nothing here installs a package or writes to a disk


set -Eeuo pipefail


#    Guard


## Punct

for _f in "$0" "${BASH_SOURCE[0]}"; do
	if LC_ALL=C.UTF-8 grep -nP '[\x{201C}\x{201D}\x{2018}\x{2019}\x{2014}\x{2013}]' "$_f"; then
		printf 'Smart punctuation in %s\n' "$_f" >&2
		exit 1
	fi
done
unset _f


## Shell

[[ -n "${BASH_VERSINFO:-}" ]] || { printf 'Run with bash\n' >&2; exit 1; }



#    Paths


## Repo

	# Ai - every script sits in scripts, one level below the repo
	#      SCRIPTS is that folder, REPO is the repo itself, where configs,
	#      stacks and guides live, and the stage is the file name
SCRIPTS="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"

# shellcheck disable=SC2034  # read where this file is sourced
REPO="$(dirname "$SCRIPTS")"

STAGE="${STAGE:-$(basename "$0" .sh)}"


## Root

SUDO=""
[[ $EUID -ne 0 ]] && SUDO="sudo"



#    Logging


## File

LOGDIR="${LOGDIR:-$HOME/.rebuild/logs}"
mkdir -p "$LOGDIR"

LOG="$LOGDIR/$STAGE.log"

	# Ai - fd 3 is the log
	#      stdout stays a real terminal so prompts and progress bars survive
exec 3>>"$LOG"

printf '\n===== %s  %s =====\n' "$STAGE" "$(date -Is)" >&3


## Failures

	# Ai - every failure lands here, from any path, and stays there
	#      this file is what gets printed at the end of a stage and at the end of
	#      the whole run, including when a stage dies part way through
FAILLOG="$LOGDIR/failures.txt"
FAILHIST="$LOGDIR/failures-history.txt"

	# Ai - run.sh rolls this over before the stages start
	#      it used to accumulate forever, so problems fixed weeks ago kept
	#      reappearing in the summary with nothing to say they were old
	# Ai - given the stages about to run: a line stays only when it belongs to
	#      a numbered stage that is not one of them, a stage already done, so
	#      a problem from before the restart is still told at the end
	#      every other line, from the stash or an older run, moves to the
	#      history; 25-shell is a stage only where the run installs Dream, a
	#      line from  desktop add dream  belongs to no run
roll_failures() {
	local keep gone own=0
	with_dream && own=1
	if [[ -s "$FAILLOG" ]]; then
			# shellcheck disable=SC2016  # expanded by awk
		local pick='{ split($2, w, " "); k = w[1] ~ /^[0-9][0-9]-/ && (own || w[1] != "25-shell") && !index(run, " " w[1] " ") }'
		keep="$(awk -F'\t' -v own="$own" -v run=" $* " "$pick k" "$FAILLOG")"
		gone="$(awk -F'\t' -v own="$own" -v run=" $* " "$pick !k" "$FAILLOG")"
		if [[ -n "$gone" ]]; then
			printf '\n===== %s =====\n%s\n' "$(date -Is)" "$gone" >> "$FAILHIST"
		fi
		printf '%s' "${keep:+$keep$'\n'}" > "$FAILLOG"
	fi
}

touch "$FAILLOG"


## Later

	# Ai - anything you have to do by hand that did not hold the run up
	#      a YOUR TURN block printed mid stage scrolled past before it was
	#      read, so these are kept and printed as the very last thing
TODOLOG="$LOGDIR/todo.txt"

touch "$TODOLOG"

roll_todos() { : > "$TODOLOG"; }

todo() {
	{
		printf '=== %s\n' "$STAGE"
		printf '%s\n' "$*"
	} >> "$TODOLOG"
	printf 'LATER: %s\n' "$*" >&3
}

	# Ai - the tag is what separates "skipped this, carried on" from
	#      "this is where the script stopped"
	# Ai - always one line: a command that failed can be written over several
record_fail() {
	printf '%s\t%-12s %s\n' "${2:-soft}" "$STAGE" "${1//$'\n'/ }" >> "$FAILLOG"
}


## Colour

	# Ai - colour never carries meaning on its own, it is always paired with a
	#      word in brackets
	#      roughly one in twelve men has red green colour blindness, and red
	#      green is exactly the fail/ok pairing a terminal reaches for first
	#      NO_COLOR, a dumb terminal, or piping to a file all turn it off
	#      orange is a problem the run carried on past, red is one that stopped it

if [[ -t 1 && -z "${NO_COLOR:-}" && "${TERM:-dumb}" != dumb ]]; then
	C_OK=$'\033[32m'
	C_WARN=$'\033[38;5;208m'
	C_FAIL=$'\033[31m'
	C_HEAD=$'\033[1;36m'
	C_ACT=$'\033[1;35m'
	C_DIM=$'\033[2m'
	C_BIG=$'\033[1;96m'
	C_OFF=$'\033[0m'
else
	C_OK=''; C_WARN=''; C_FAIL=''; C_HEAD=''; C_ACT=''; C_DIM=''; C_BIG=''; C_OFF=''
fi


## Action

	# Ai - anything that needs you to do something by hand
	#      deliberately a different shape and colour from every other block, so
	#      it registers from the corner of your eye without being read
	# Ai - the question block goes straight to the terminal, so it still shows
	#      when a caller is capturing stdout
	#      with no terminal at all, as in the VM test service, it goes to stderr
	#      fd 4 is that channel, opened once, a path is not used because a
	#      service's stderr cannot be opened again by name
{ exec 4> /dev/tty; } 2>/dev/null || exec 4>&2

ACT_IS_OPEN=0
ACT_LINES=0

act_open() {
	(( ACT_IS_OPEN )) && return 0
	ACT_IS_OPEN=1
	ACT_LINES=0

	printf '\n' >&4
	printf '%s>>>>>>>>>>>>>>>>>  YOUR TURN  >>>>>>>>>>>>>>>>>%s\n' "$C_ACT" "$C_OFF" >&4
	printf '%s>>%s\n' "$C_ACT" "$C_OFF" >&4
}

act_rule() {
	printf '%s>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>%s\n' "$C_ACT" "$C_OFF" >&4
}

	# Ai - one blank marker line, room inside a single subject
act_gap() {
	printf '%s>>%s\n' "$C_ACT" "$C_OFF" >&4
}

	# Ai - between two short subjects: blank, arrow line, blank
	#      nothing when no block is open, a fresh block header is gap enough
act_split() {
	(( ACT_IS_OPEN )) || return 0
	act_gap
	act_rule
	act_gap
}

	# Ai - after a long subject, the same with one more blank for extra room
act_break() {
	(( ACT_IS_OPEN )) || return 0
	act_gap
	act_rule
	act_gap
	act_gap
}

	# Ai - the start of the next subject: a gap inside an open block, or a new
	#      block when none is open, pass big after a long subject
act_next() {
	if (( ! ACT_IS_OPEN )); then
		act_open
	elif [[ "${1:-small}" == big ]]; then
		act_break
	else
		act_split
	fi
}

	# Ai - no automatic rules, spacing is placed deliberately or not at all
act_line() {
	printf '%s>>%s  %s\n' "$C_ACT" "$C_OFF" "$*" >&4
}

	# Ai - anything piped in gets wrapped, so a disk listing stays inside the
	#      block instead of sitting outside it as loose text
act_feed() {
	local line
	while IFS= read -r line; do
		printf '%s>>%s  %s\n' "$C_ACT" "$C_OFF" "$line" >&4
	done
}

act_close() {
	(( ACT_IS_OPEN )) || return 0
	ACT_IS_OPEN=0

	printf '%s>>%s\n' "$C_ACT" "$C_OFF" >&4
	printf '%s>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>%s\n' "$C_ACT" "$C_OFF" >&4
	printf '\n' >&4
}

	# Ai - the first line should always be an instruction, not context
	#      act_text only prints, every gap around it is placed by the caller
act_text() {
	local line

	act_open

	while IFS= read -r line; do
		act_line "$line"
		ACT_LINES=$(( ACT_LINES + 1 ))
	done <<< "$*"

	printf 'ACTION NEEDED: %s\n' "$*" >&3
}

	# Ai - the same, with a small gap before it when it follows another one
action() {
	if (( ACT_IS_OPEN && ACT_LINES > 0 )); then
		act_split
	fi

	act_text "$@"
}

## Todos

	# Ai - one block, one gap per item, the file path last so it can be
	#      found again after the screen has moved on
show_todos() {
	local line

	[[ -s "$TODOLOG" ]] || return 0

	act_open
	act_line "Finish these by hand. None of them held the run up."

	while IFS= read -r line; do
		if [[ "$line" == "=== "* ]]; then
			act_break
		else
			act_line "$line"
		fi
	done < "$TODOLOG"

	act_gap
	act_line "kept at  $TODOLOG"
	act_close
}


## Say

say()  { act_close; printf '%s\n'   "$*"; printf '%s\n'   "$*" >&3; }

note() { act_close; printf '  %s\n' "$*"; printf '  %s\n' "$*" >&3; }

pass() {
	act_close
	printf '  %s[ok]%s   %s\n' "$C_OK" "$C_OFF" "$*"
	printf 'OK %s\n' "$*" >&3
}

info() {
	act_close
	printf '  %s[info]%s %s\n' "$C_DIM" "$C_OFF" "$*"
	printf 'INFO %s\n' "$*" >&3
}

flag() {
	act_close
	printf '  %s[warn]%s %s\n' "$C_WARN" "$C_OFF" "$*" >&2
	printf 'WARN %s\n' "$*" >&3
	record_fail "$*"
}

	# Ai - worth knowing, but nothing on this PC is broken: an outside service
	#      refusing this VPN address, or a choice you made showing its effect
	#      listed apart from the problems, and never a reason to retry
aside() {
	act_close
	printf '  %s[note]%s %s\n' "$C_DIM" "$C_OFF" "$*" >&2
	printf 'NOTE %s\n' "$*" >&3
	record_fail "$*" aside
}

blank() { printf '                                                            \r'; }



#    Progress


## Count

STEPS="$(grep -c '^#    ' "$0" 2>/dev/null || true)"
STEPS="${STEPS:-0}"
STEP=0


## Banner

	# Ai - the section name is kept, so a failure can say where it happened
SECTION=""

section() {
	act_close
	STEP=$((STEP + 1))
	SECTION="$1"
	printf '\n'
	printf '%s========================================%s\n' "$C_HEAD" "$C_OFF"
	printf '%s %-28s %2s / %-2s%s\n' "$C_HEAD" "$1" "$STEP" "$STEPS" "$C_OFF"
	printf '%s========================================%s\n' "$C_HEAD" "$C_OFF"
	printf '\n'
	printf '\n--- %s ---\n' "$1" >&3
}


## Stage

	# Ai - the start of every stage, letters five rows tall across a full width
	#      band, so a stage can be found by eye while scrolling back
	#      X is a filled cell and a dot an empty one, the solid block is put in
	#      at print time so this file stays plain ASCII
	#      the block characters exist in the console font too, so this also
	#      shows on the text console before the desktop is installed

BIG_FULL=$'\xe2\x96\x88'
BIG_LOW=$'\xe2\x96\x84'
BIG_HIGH=$'\xe2\x96\x80'

declare -A BIG=(
	[A]='.XXX.|X...X|XXXXX|X...X|X...X'
	[B]='XXXX.|X...X|XXXX.|X...X|XXXX.'
	[C]='.XXXX|X....|X....|X....|.XXXX'
	[D]='XXXX.|X...X|X...X|X...X|XXXX.'
	[E]='XXXXX|X....|XXXX.|X....|XXXXX'
	[F]='XXXXX|X....|XXXX.|X....|X....'
	[G]='.XXXX|X....|X..XX|X...X|.XXXX'
	[H]='X...X|X...X|XXXXX|X...X|X...X'
	[I]='XXX|.X.|.X.|.X.|XXX'
	[J]='..XXX|....X|....X|X...X|.XXX.'
	[K]='X...X|X..X.|XXX..|X..X.|X...X'
	[L]='X....|X....|X....|X....|XXXXX'
	[M]='X...X|XX.XX|X.X.X|X...X|X...X'
	[N]='X...X|XX..X|X.X.X|X..XX|X...X'
	[O]='.XXX.|X...X|X...X|X...X|.XXX.'
	[P]='XXXX.|X...X|XXXX.|X....|X....'
	[Q]='.XXX.|X...X|X.X.X|X..X.|.XX.X'
	[R]='XXXX.|X...X|XXXX.|X..X.|X...X'
	[S]='.XXXX|X....|.XXX.|....X|XXXX.'
	[T]='XXXXX|..X..|..X..|..X..|..X..'
	[U]='X...X|X...X|X...X|X...X|.XXX.'
	[V]='X...X|X...X|X...X|.X.X.|..X..'
	[W]='X...X|X...X|X.X.X|XX.XX|X...X'
	[X]='X...X|.X.X.|..X..|.X.X.|X...X'
	[Y]='X...X|.X.X.|..X..|..X..|..X..'
	[Z]='XXXXX|...X.|..X..|.X...|XXXXX'
	[0]='.XXX.|X..XX|X.X.X|XX..X|.XXX.'
	[1]='.X.|XX.|.X.|.X.|XXX'
	[2]='XXXX.|....X|.XXX.|X....|XXXXX'
	[3]='XXXX.|....X|.XXX.|....X|XXXX.'
	[4]='X...X|X...X|XXXXX|....X|....X'
	[5]='XXXXX|X....|XXXX.|....X|XXXX.'
	[6]='.XXX.|X....|XXXX.|X...X|.XXX.'
	[7]='XXXXX|....X|...X.|..X..|..X..'
	[8]='.XXX.|X...X|.XXX.|X...X|.XXX.'
	[9]='.XXX.|X...X|.XXXX|....X|.XXX.'
	[dash]='....|....|XXXX|....|....'
	[sp]='...|...|...|...|...'
)

BIG_ROWS=()
BIG_WIDTH=0

big_render() {
	local text=${1^^} ch i n
	local -a rows=('' '' '' '' '') cells

	for (( i = 0; i < ${#text}; i++ )); do
		ch=${text:i:1}
		case "$ch" in
			[A-Z0-9]) ;;
			-) ch=dash ;;
			*) ch=sp ;;
		esac
		IFS='|' read -r -a cells <<< "${BIG[$ch]:-${BIG[sp]}}"
		for n in 0 1 2 3 4; do
			rows[n]+="${cells[n]}."
		done
	done

	BIG_ROWS=()
	BIG_WIDTH=$(( ${#rows[0]} - 1 ))
	for n in 0 1 2 3 4; do
		ch=${rows[n]%.}
		ch=${ch//X/$BIG_FULL}
		BIG_ROWS+=("${ch//./ }")
	done
}

	# Ai - the real width when there is a terminal to ask, 80 when there is not
term_cols() {
	local r c
	if read -r r c < <( { stty size < /dev/tty; } 2>/dev/null || true) \
		&& [[ "$c" =~ ^[0-9]+$ ]] && (( c > 20 )); then
		printf '%s' "$c"
	else
		printf '80'
	fi
}

stage_banner() {
	local name=$1 about=${2:-} where=${3:-}
	local cols bar row

	act_close

	cols="$(term_cols)"
	cols=$(( cols - 1 ))
	printf -v bar '%*s' "$cols" ''

	big_render "$name"

	printf '\n\n%s%s%s\n\n' "$C_BIG" "${bar// /$BIG_LOW}" "$C_OFF"

		# Ai - the tall letters already say the name, the line under them only
		#      says what the stage does and where it sits
		#      too narrow for the letters, the name takes their place instead
	if (( BIG_WIDTH + 4 <= cols )); then
		for row in "${BIG_ROWS[@]}"; do
			printf '  %s%s%s\n' "$C_BIG" "$row" "$C_OFF"
		done
		printf '\n'
	else
		printf '  %s%s%s\n\n' "$C_BIG" "${name^^}" "$C_OFF"
	fi

	printf '  %s' "$about"
	[[ -n "$where" ]] && printf '   %s%s%s' "$C_DIM" "$where" "$C_OFF"
	printf '\n'

	printf '%s%s%s\n\n' "$C_BIG" "${bar// /$BIG_HIGH}" "$C_OFF"

	printf '\n##### STAGE %s  %s  %s #####\n' "$name" "$about" "$(date -Is)" >&3
}



#    Running


## Verbose

VERBOSE="${REBUILD_VERBOSE:-0}"


## Why

	# Ai - the last helper that failed writes down what it was doing here
	#      a stop otherwise reaches the error trap as a bare return line, which
	#      is how the summary ended up saying only: return "$rc"
WHY=""


## Spin

	# Ai - a process and everything it started, the process itself last
tree_pids() {
	local child
	while read -r child; do
		tree_pids "$child"
	done < <(pgrep -P "$1" || true)
	printf '%s\n' "$1"
}

	# Ai - after Ctrl+C: 2 seconds for the command to stop by itself, then
	#      it and everything it started get TERM
	#      the list is read before anything is stopped, a stopped parent
	#      hands its children on and the trail to them is lost
stop_tree() {
	local pid=$1 n
	local -a tree

	for (( n = 0; n < 20; n++ )); do
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.1
	done

	mapfile -t tree < <(tree_pids "$pid")
	kill -TERM "${tree[@]}" 2>/dev/null || true
	wait "$pid" 2>/dev/null || true
}

	# Ai - capped SECONDS COMMAND: runs it in front, with the keyboard and the
	#      screen, for a long installer that asks questions of its own
	#      past the limit it and everything it started are stopped, root's
	#      parts too; timeout alone stops only the first one, and what hung
	#      or was still installing would go on beside the next try
	#      gives 124 then, as timeout does
capped() {
	local limit=$1 dir watch rc=0
	shift
	dir="$(mktemp -d)"
	(
		trap - ERR INT
		set +e
		for (( n = 0; n < limit; n++ )); do
			kill -0 "$$" 2> /dev/null || exit 0
			sleep 1
		done
		: > "$dir/late"
		mapfile -t tree < <(tree_pids "$(< "$dir/pid")")
		$SUDO kill -TERM "${tree[@]}" 2> /dev/null
		for (( n = 0; n < 30; n++ )); do
			left=0
				# Ai - one that is dead but not yet cleared away is gone too
			for p in "${tree[@]}"; do
				[[ -d "/proc/$p" ]] && ! grep -q '^State:[[:space:]]*Z' "/proc/$p/status" 2> /dev/null && left=1
			done
			(( left )) || exit 0
			sleep 1
		done
		$SUDO kill -KILL "${tree[@]}" 2> /dev/null
	) &
	watch=$!
		# shellcheck disable=SC2016  # expanded by the bash it starts
	bash -c 'echo "$$" > "$1"; shift; exec "$@"' _ "$dir/pid" "$@" || rc=$?
	if [[ -e "$dir/late" ]]; then
		wait "$watch" 2> /dev/null || true
		rc=124
	else
		local -a tree
		mapfile -t tree < <(tree_pids "$watch")
		kill -TERM "${tree[@]}" 2> /dev/null || true
		wait "$watch" 2> /dev/null || true
	fi
	rm -f "${dir:?}/pid" "${dir:?}/late"
	rmdir "$dir" 2> /dev/null || true
	return "$rc"
}

	# Ai - the spinner line itself, output goes to the log
	#      a spinner alone cannot tell you whether this is a minute or ten,
	#      the count can
	#      Ctrl+C reaches the command too, but a command started in the
	#      background begins with Ctrl+C switched off, so a plain one ran on
	#      after the stage was gone and nothing was written down; the spinner
	#      now catches Ctrl+C, stops the command and all it started, and
	#      stops the stage with exit 130, which its summary reads as Ctrl+C
spin() {
	local label=$1; shift
	local frames="|/-\\" i=0 pid start=$SECONDS rc=0 stopped=0 old_int

	old_int="$(trap -p INT)"
	trap 'stopped=1' INT

	"$@" >&3 2>&1 &
	pid=$!
	while kill -0 "$pid" 2>/dev/null && (( ! stopped )); do
		printf '\r  [%s]    %s   %ss' \
			"${frames:i++%4:1}" "$label" "$(( SECONDS - start ))"
		sleep 0.2
	done
	if (( stopped )); then
		stop_tree "$pid"
	else
		wait "$pid" || rc=$?
	fi
	eval "${old_int:-trap - INT}"
	ELAPSED=$(( SECONDS - start ))
	printf '\r'
	blank

		# Ai - the same way out as the time limit: exit 130 in the stage
		#      itself, inside a ( subshell ) the same signal again
	if (( stopped )); then
		(( BASHPID == $$ )) && exit 130
		kill -INT "$BASHPID"
		return 130
	fi

	return "$rc"
}


## Quiet

	# Ai - run hides output and shows one spinner line
	#      never give run an interactive command, it has no terminal
run() {
	act_close
	local label=$1; shift
	local rc=0 ELAPSED=0

	WHY=""
	printf 'RUN %s\n' "$*" >&3

	if [[ "$VERBOSE" == 1 ]]; then
		printf '  ..     %s\n' "$label"
		"$@" || rc=$?
	else
		spin "$label" "$@" || rc=$?
	fi

	if (( rc == 0 )); then
		if (( ELAPSED > 10 )); then
			printf '  %s[ok]%s   %s   %s%ss%s\n' \
				"$C_OK" "$C_OFF" "$label" "$C_DIM" "$ELAPSED" "$C_OFF"
		else
			printf '  %s[ok]%s   %s\n' "$C_OK" "$C_OFF" "$label"
		fi
	else
		printf '  %s[FAIL]%s %s   exit %s\n' "$C_FAIL" "$C_OFF" "$label" "$rc" >&2
		printf 'FAILED %s exit %s\n' "$*" "$rc" >&3

			# Ai - put the error on screen
			#      a path to a log file is not a message, it is homework
		printf '\n  what it actually said:\n\n' >&2
		tail -n 15 "$LOG" 2>/dev/null | sed 's/^/    /' >&2 || true
		printf '\n  full log  %s\n\n' "$LOG" >&2

		WHY="$label failed, exit $rc"
	fi

	return "$rc"
}


## Try

	# Ai - the same spinner, but a failure is one dim line and no log dump
	#      for a step that has another way to go when this one does not work
	#      a silent build looked like a hang, this shows it is still going
try() {
	local label=$1; shift
	local rc=0 ELAPSED=0

	printf 'TRY %s\n' "$*" >&3

	if [[ "$VERBOSE" == 1 ]]; then
		printf '  ..     %s\n' "$label"
		"$@" || rc=$?
	else
		spin "$label" "$@" || rc=$?
	fi

	if (( rc == 0 )); then
		printf '  %s[ok]%s   %s\n' "$C_OK" "$C_OFF" "$label"
	else
		printf '  %s..%s     %s did not work, trying another way\n' "$C_DIM" "$C_OFF" "$label"
		printf 'TRY FAILED %s exit %s\n' "$*" "$rc" >&3
	fi

	return "$rc"
}


## Soft

	# Ai - same as run but a failure is advisory
soft() {
	local label=$1; shift
	if ! run "$label" "$@"; then
		flag "$label did not succeed, continuing"
		WHY=""
	fi
}


## Stall

	# Ai - a download that stops moving never ends by itself: on 4 Dec a
	#      vscodium build sat two hours on one, and the VM test waited with it
	#      a transfer under 1 KB a second for a whole minute is cut off
	#      git reads the two values below, curl takes them as flags, and the
	#      curl inside makepkg gets them from a makepkg.conf made for the run
	#      pacman has its own stall rule and is left alone
STALL_BYTES=1024
STALL_SECS=60
export GIT_HTTP_LOW_SPEED_LIMIT=$STALL_BYTES GIT_HTTP_LOW_SPEED_TIME=$STALL_SECS
CURL_LIMITS=(--connect-timeout 30 --speed-limit "$STALL_BYTES" --speed-time "$STALL_SECS")

	# Ai - pointed at another file, makepkg skips its usual extras, so this
	#      one loads them itself, then swaps only the web download lines
	#      curl's own retries are left out, limited below does the retrying
	#      yay and HyDE's installer call makepkg too, and they pass this on
	#      makepkg 7.1 installs with sudo -k, which asks for the admin password
	#      again though the run already has it, and under limited's timeout
	#      nothing reaches the keyboard, so the laptop's install hung there on
	#      22 December; plain sudo uses the password given at the start
	#      the test VMs never ask for a password, so they never showed it
MAKEPKG_CONF="$(cd "$LOGDIR" && pwd)/makepkg.conf"
export MAKEPKG_CONF
cat > "$MAKEPKG_CONF" <<EOF
source /etc/makepkg.conf
for _c in /etc/makepkg.conf.d/*.conf; do
	if [[ -r \$_c ]]; then source "\$_c"; fi
done
if [[ -r \${XDG_CONFIG_HOME:-\$HOME/.config}/pacman/makepkg.conf ]]; then
	source "\${XDG_CONFIG_HOME:-\$HOME/.config}/pacman/makepkg.conf"
elif [[ -r \$HOME/.makepkg.conf ]]; then
	source "\$HOME/.makepkg.conf"
fi
_a=()
for _d in "\${DLAGENTS[@]}"; do
	case \$_d in
		http::*|https::*)
			_a+=("\${_d%%::*}::/usr/bin/curl -qgb \"\" -fLC - ${CURL_LIMITS[*]} -o %o %u") ;;
		*)
			_a+=("\$_d") ;;
	esac
done
DLAGENTS=("\${_a[@]}")
unset _a _c _d
if (( ! \${#PACMAN_AUTH[@]} )); then PACMAN_AUTH=(sudo); fi
EOF


## Limited

	# Ai - every download and AUR build gets a ceiling and three tries
	#      the stall rule above catches a download that stops moving, the
	#      ceiling catches anything that runs far past its usual time
	#      per try: download 10 minutes, pull (Flatpak, Docker) 20, build 30
	#      a failed try waits 30 seconds, then 2 minutes, before the next
	#      LIMIT_TRIES=1 in front keeps the ceiling but tries once, for a
	#      caller that already has its own next step, like another name
	#      each retry is one line on screen, naming what stopped and why
	#      timeout cannot run a shell function, so this goes inside them
	#      usage: limited download|pull|build name command...
LIMIT_WAITS=(30 120)

	# Ai - an answer that trying again cannot change ends the tries at once,
	#      with its reason on screen: the firewall said no, the name or address
	#      is gone, a login is wanted, or a download limit was reached
	#      anything else, a timeout, a dropped line, a busy server, keeps its
	#      three tries: that is the chance a real hiccup gets
	#      only what was written during this try is read: the command's own
	#      words land in the stage log when run or soft started it
	#      OpenSnitch writes its no into its own log, which anyone may read,
	#      while the program only sees silence until it gives up waiting
	#      (15 December: 30 s a try in the VM, an unanswered question)
	#      usage: dead_end log-size firewall-log-size, both from before the try
OSLOG=${OSLOG:-/var/log/opensnitchd.log}

log_size() { stat -c %s "$1" 2> /dev/null || echo 0; }

dead_end() {
	local said denied
	said="$(tail -c +"$(( $1 + 1 ))" "${LOG:-/dev/null}" 2> /dev/null || true)"

	if [[ -r "$OSLOG" ]]; then
		denied="$(tail -c +"$(( $2 + 1 ))" "$OSLOG" 2> /dev/null | sed 's/\x1b\[[0-9;]*m//g' \
			| grep -aoE "Added new rule: deny if process\.path is '[^']+'" | tail -n 1 \
			| sed -E "s/.* is '([^']+)'$/\1/" || true)"
		if [[ -n "$denied" ]]; then
			printf 'was refused by the firewall (OpenSnitch said no to %s)' "$denied"
			return 0
		fi
	fi

	if contains "$said" "toomanyrequests"; then
		printf 'hit the download limit'
	elif contains "$said" "manifest unknown" || contains "$said" "not found: manifest" \
		|| contains "$said" "returned error: 404"; then
		printf 'asked for a name or address that does not exist'
	elif contains "$said" "unauthorized" || contains "$said" "denied: requested access" \
		|| contains "$said" "returned error: 401" || contains "$said" "returned error: 403"; then
		printf 'was refused: it needs a login, or it is not public'
	else
		return 1
	fi
}

limited() {
	local kind=$1 what=$2; shift 2
	local tries=${LIMIT_TRIES:-3}
	local ceiling n rc pid why stopped old_int from osfrom dead

	case "$kind" in
		download) ceiling=10m ;;
		pull)     ceiling=20m ;;
		build)    ceiling=30m ;;
		*)
			printf 'limited: unknown kind %s\n' "$kind" >&2
			return 2 ;;
	esac

		# Ai - timeout runs in its own process group, so it can stop the
		#      whole build, curl and all, but the terminal's Ctrl+C no longer
		#      reaches it, so Ctrl+C is passed on by hand and then stops the
		#      stage as it always did
		#      it is passed on as TERM: a command started in the background
		#      begins with Ctrl+C switched off, and timeout keeps it off
	old_int="$(trap -p INT)"

	for (( n = 1; n <= tries; n++ )); do
		rc=0
		stopped=0
		from="$(log_size "${LOG:-}")"
		osfrom="$(log_size "$OSLOG")"
		timeout --kill-after=30s "$ceiling" "$@" &
		pid=$!
		trap 'stopped=1; kill -TERM "$pid" 2>/dev/null' INT
		wait "$pid" || rc=$?
		while kill -0 "$pid" 2>/dev/null; do
			wait "$pid" || rc=$?
		done
		eval "${old_int:-trap - INT}"

			# Ai - in the stage itself, exit 130 is how its summary knows it
			#      was Ctrl+C; inside a ( subshell ), dying of the same signal
			#      makes the stage around it stop the way it always did
		if (( stopped )); then
			(( BASHPID == $$ )) && exit 130
			kill -INT "$BASHPID"
			return 130
		fi

		(( rc == 0 )) && return 0

		case "$rc" in
			124|137) why="ran past its $ceiling limit" ;;
			*)       why="stopped with exit $rc" ;;
		esac
		dead="$(dead_end "$from" "$osfrom" || true)"
		[[ -z "$dead" ]] || why="$dead"
		printf 'LIMITED %s %s, try %s of %s: %s\n' "$what" "$why" "$n" "$tries" "$*" >&3

		if [[ -n "$dead" ]]; then
			printf '\r  %s[info]%s %s %s, trying again would not change that\n' \
				"$C_DIM" "$C_OFF" "$what" "$why" >&4
			return "$rc"
		fi

		(( n == tries )) && break

		printf '\r  %s[info]%s %s %s, try %s of %s, again in %ss\n' \
			"$C_DIM" "$C_OFF" "$what" "$why" "$n" "$tries" "${LIMIT_WAITS[n-1]:-120}" >&4
		sleep "${LIMIT_WAITS[n-1]:-120}"
	done

	if (( tries > 1 )); then
		printf '\r  %s[info]%s %s %s, gave up after %s tries\n' \
			"$C_DIM" "$C_OFF" "$what" "$why" "$tries" >&4
	fi
	return "$rc"
}


## Report

	# Ai - printed at the end of every stage and again at the end of the run
	#      duplicates are collapsed, because re-running a stage appends again
	#      each kind of problem gets its own banner in its own colour, so the
	#      orange block and the red block read apart at a glance
fail_block() {
	local colour=$1 title=$2 body=$3

	[[ -n "${body//[[:space:]]/}" ]] || return 0

	printf '\n' >&2
	printf '%s========================================%s\n' "$colour" "$C_OFF" >&2
	printf '%s %s%s\n' "$colour" "$title" "$C_OFF" >&2
	printf '%s========================================%s\n\n' "$colour" "$C_OFF" >&2
	printf '%s\n' "$body" | sed 's/^/    /' >&2
}

show_failures() {
	local scope=${1:-all}
	local raw softs stops asides where=""

	[[ -s "$FAILLOG" ]] || return 0

	if [[ "$scope" == stage ]]; then
		raw="$(grep -P "\t$STAGE " "$FAILLOG" 2>/dev/null | awk '!seen[$0]++' || true)"
		where="   $STAGE"
	else
		raw="$(awk '!seen[$0]++' "$FAILLOG" 2>/dev/null || true)"
	fi

	[[ -n "${raw//[[:space:]]/}" ]] || return 0

	softs="$(printf '%s\n' "$raw" | sed -n 's/^soft\t//p' || true)"
	stops="$(printf '%s\n' "$raw" | sed -n 's/^stop\t//p' || true)"
	asides="$(printf '%s\n' "$raw" | sed -n 's/^aside\t//p' || true)"

	fail_block "$C_WARN" "SKIPPED, THE RUN CARRIED ON$where" "$softs"
	fail_block "$C_FAIL" "STOPPED THE SCRIPT$where" "$stops"

	if [[ -n "${asides//[[:space:]]/}" ]]; then
		printf '\n  %sWORTH KNOWING, nothing is broken%s\n\n' "$C_HEAD" "$C_OFF" >&2
		printf '%s\n' "$asides" | sed 's/^/    /' >&2
	fi

	printf '\n  full list  %s\n\n' "$FAILLOG" >&2
}


## Refresh

	# Ai - never called on a schedule, only when an install has already failed
	#      -Sy on its own is the thing that causes partial upgrades, so the
	#      refresh has to be a full -Syu or it makes the system worse
	#      a kernel upgrade mid run removes the running kernel's modules, which
	#      breaks anything that loads one until a reboot, so that gets flagged

refresh_db() {
	local before after

	before="$(pacman -Q linux 2>/dev/null || true)"

	$SUDO pacman -Syu --noconfirm 2> >(tee -a "$LOG" >&2) \
		|| flag "database refresh did not finish cleanly"

	after="$(pacman -Q linux 2>/dev/null || true)"

	if [[ -n "$before" && "$before" != "$after" ]]; then
		flag "the kernel was upgraded during this run"
		flag "reboot before continuing, module loading will fail until you do"
	fi
}


## Pacman

	# Ai - stderr is copied into the log while stdout stays a terminal
	#      the progress bar needs a real terminal, the error needs to be findable
pac() {
	local start=$SECONDS from

	printf '\n  packages   %s\n\n' "$*"
	printf 'pacman -S %s\n' "$*" >&3

		# Ai - two packages that cannot live together: pacman itself says no
		#      under --noconfirm and removes nothing, so its refusal is the
		#      guard; a refresh would not change it, so there is no second try
	from="$(log_size "$LOG")"
	if $SUDO pacman -S --needed --noconfirm "$@" 2> >(tee -a "$LOG" >&2); then
		printf '\n  done in %ss\n' "$(( SECONDS - start ))"
		return 0
	fi
	sleep 0.3
	if grep -qE 'unresolvable package conflicts|are in conflict' <<< "$(tail -c "+$(( from + 1 ))" "$LOG" 2> /dev/null)"; then
		WHY="installing $* would have replaced something already here, pacman said no"
		flag "$WHY"
		return 1
	fi

		# Ai - every mirror answering 404 for one filename means the local
		#      database is older than the mirrors, not that the network is down
		#      retrying the same request cannot fix that, only a refresh can

		# Ai - only the retry is announced here, the list gets a line only if
		#      the retry fails too, a problem that fixed itself is not one
	info "install failed, refreshing the database once and trying again"

	refresh_db

	$SUDO pacman -S --needed --noconfirm "$@" 2> >(tee -a "$LOG" >&2)
}


## Aur

	# Ai - the AUR only by name: configs/aur.conf lists every AUR package this
	#      PC may have, and nothing else gets built
	#      a NAME-debug package is made by the same build, so it counts as NAME
AUR_LIST="${AUR_LIST:-$REPO/configs/aur.conf}"

aur_listed() {
	[[ -f "$AUR_LIST" ]] || return 1
	awk -v n="${1%-debug}" '!/^[[:space:]]*(#|$)/ && $1 == n { f = 1 } END { exit !f }' "$AUR_LIST"
}

	# Ai - the recipe a name is pinned to, the @ word on its line
aur_pin() {
	awk -v n="$1" '!/^[[:space:]]*(#|$)/ && $1 == n && $2 ~ /^@[0-9a-f]{40}$/ { print substr($2, 2); exit }' "$AUR_LIST"
}

	# Ai - and the commit of its source, for a -git package: the src: word
aur_src() {
	awk -v n="$1" '!/^[[:space:]]*(#|$)/ && $1 == n && $3 ~ /^src:[0-9a-f]{40}$/ { print substr($3, 5); exit }' "$AUR_LIST"
}

	# Ai - a -git recipe takes whatever its project holds that day; this writes
	#      the commit into it, and refuses when that did not work
aur_hold() {   # recipe's folder, name
	local src
	[[ "$2" == *-git ]] || return 0
	src="$(aur_src "$2")"
	if [[ -z "$src" ]]; then
		printf '%s has no src: commit in configs/aur.conf\n' "$2" >&2
		return 1
	fi
	sed -i -E "s|(git\+[^\"'# ]+)([\"'])|\1#commit=$src\2|" "$1/PKGBUILD"
	grep -q "#commit=$src" "$1/PKGBUILD" && return 0
	printf '%s: its source could not be held to the commit in configs/aur.conf\n' "$2" >&2
	return 1
}

	# Ai - some makers sign what they publish; makepkg wants their key and does
	#      not fetch it. The recipe names it by its full fingerprint, so any key
	#      server will do, and it stays in the build's own folder
aur_keys() {   # recipe's folder
	local -a keys
	mapfile -t keys < <(awk '$1 == "validpgpkeys" && $3 ~ /^[0-9A-F]{40}$/ { print $3 }' "$1/.SRCINFO" 2> /dev/null || true)
	(( ${#keys[@]} )) || return 0
	gpg --batch -q --keyserver hkps://keyserver.ubuntu.com --recv-keys "${keys[@]}" \
		|| gpg --batch -q --keyserver hkps://keys.openpgp.org --recv-keys "${keys[@]}"
}

	# Ai - builds that recipe and no newer one. The commit names every file in the
	#      recipe, and the recipe names the fingerprint of what it downloads, so a
	#      stranger who takes over a package can't reach an install
	#      what a build needs comes from Arch's own repos, never from the AUR
	#      on the disk, not in /tmp: that is memory, and Claude's app alone needs
	#      more than 1 GB of it
aur_build() {
	local p=$1 pin=$2 dir rc=0
	mkdir -p "$HOME/.cache/rebuild"
	rm -rf "$HOME/.cache/rebuild"/aur.*
	dir="$(mktemp -d "$HOME/.cache/rebuild/aur.XXXXXX")"
	mkdir -m 700 "$dir/gpg"
	limited download "$p" git clone -q "https://aur.archlinux.org/$p.git" "$dir/$p" \
		&& git -C "$dir/$p" -c advice.detachedHead=false checkout -q "$pin" \
		&& [[ "$(git -C "$dir/$p" rev-parse HEAD)" == "$pin" ]] \
		&& aur_hold "$dir/$p" "$p" \
		&& ( export GNUPGHOME="$dir/gpg"; aur_keys "$dir/$p" \
			&& cd "$dir/$p" && limited build "$p" makepkg -si --needed --noconfirm --rmdeps --cleanbuild ) || rc=$?
	gpgconf --homedir "$dir/gpg" --kill all 2> /dev/null || true
	rm -rf "${dir:?}"
	return "$rc"
}

aur() {
	local p pin rc
	for p in "$@"; do
		if ! aur_listed "$p"; then
			WHY="$p is not on the AUR list, configs/aur.conf, so it was not built"
			flag "$WHY"
			return 1
		fi
		if [[ -z "$(aur_pin "$p")" ]]; then
			WHY="$p has no recipe pinned in configs/aur.conf, so it was not built"
			flag "$WHY"
			return 1
		fi
	done

	for p in "$@"; do
			# Ai - one that is there stays as it is; updates are yay's, and it asks you
		if installed "$p"; then note "$p already installed"; continue; fi
		pin="$(aur_pin "$p")"
		printf '\n  aur build  %s, recipe %s\n\n' "$p" "${pin:0:10}"
		printf 'aur build %s %s\n' "$p" "$pin" >&3
		rc=0
		WHY=""
		aur_build "$p" "$pin" 2> >(tee -a "$LOG" >&2) || rc=$?
		if (( rc )); then
			WHY="building $p from the AUR failed, exit $rc"
			return "$rc"
		fi
	done
}


## Flatpak

	# Ai - configs/flatpaks.conf as plain lines, id|name|machine, one app a
	#      line; comments, blank lines and the spaces around each part gone;
	#      machine is pc, laptop, or empty for both
flat_list() {
	local fid fname _ where
	while IFS='|' read -r fid fname _ where || [[ -n "$fid" ]]; do
		fid="${fid//[[:space:]]/}"
		fname="${fname#"${fname%%[![:space:]]*}"}"
		fname="${fname%"${fname##*[![:space:]]}"}"
		where="${where//[[:space:]]/}"
		[[ -n "$fid" && "$fid" != \#* ]] || continue
		printf '%s|%s|%s\n' "$fid" "$fname" "$where"
	done < "$1"
}

flat() {
	printf '\n  flatpak    %s\n\n' "$*"
	printf 'flatpak install %s\n' "$*" >&3
	limited pull "$*" $SUDO flatpak install -y --noninteractive flathub "$@" 2> >(tee -a "$LOG" >&2)
}


## Present

installed() { pacman -Qq "$1" &>/dev/null; }



#    State


## Markers

MARKERS="$HOME/.install-state"
mkdir -p "$MARKERS"

	# Ai - marker name always equals the file name, no hand typed strings
stage_done()    { touch "$MARKERS/${1:-$STAGE}"; }

stage_is_done() { [[ -f "$MARKERS/${1:-$STAGE}" ]]; }

	# Ai - what rebuild stash saved from the old system disk, kept in your
	#      home on the data disk, root only, a stage puts its part back when
	#      it finds it here
STASH="$HOME/.rebuild/stash"

stashed() { $SUDO test -e "$STASH/$1"; }

	# Ai - some parts go back once only: weeks later the stash still lies
	#      there, and rerunning a stage would bring back a VM you deleted
	#      the mark means: this system has them; rebuild stash sets it for what
	#      it copies from the running system, the installer takes it away when
	#      it makes a new one
waiting()  { stashed "$1" && ! stashed ".back-$1"; }
put_back() { $SUDO touch "$STASH/.back-$1"; }

	# Ai - your Hyprland files around HyDE's installer, which overwrites some
	#      a copy is taken right before it runs, so what goes back is what you
	#      had that minute; the stash's copy could be weeks older and went
	#      over newer edits (third review, 21 December 2026)
	#      Ctrl+C puts them back too, on the way out; a copy that is still there
	#      means a power cut half way: that one is yours and goes back, and
	#      what is there now is kept beside it, you may have edited it since
	#      an empty one means you had no such files yet
HYPR_OUT=0
HYPR="$HOME/.config/hypr"
HYPR_BEFORE="$HOME/.rebuild/hypr-before"
HYPR_SUMS="$HOME/.rebuild/hypr-from-hyde.sums"

hypr_sums() {
	[[ -d "$1" ]] || return 0
	( cd "$1" && find . -type f -print0 | sort -z | xargs -0r sha256sum )
}

hypr_keep() {
	local now
	install -d "${HYPR_BEFORE%/*}"
	if [[ -n "$(ls -A "$HYPR_BEFORE" 2> /dev/null)" && -d "$HYPR" ]]; then
		now="$HOME/.rebuild/hypr-$(date +%F-%H%M%S)"
		cp -a "$HYPR" "$now"
		aside "HyDE's installer was cut off last time: your Hyprland files from before it go back, the ones there now are kept in $now"
	elif [[ ! -d "$HYPR_BEFORE" && -d "$HYPR" ]]; then
		rm -rf "${HYPR_BEFORE:?}.new"
		cp -a "$HYPR" "$HYPR_BEFORE.new"
		mv -T "$HYPR_BEFORE.new" "$HYPR_BEFORE"
	else
		install -d "$HYPR_BEFORE"
	fi
	HYPR_OUT=1
}

	# Ai - a file still exactly as HyDE wrote it is HyDE's, not yours, and its
	#      newer one stays; which those are is written down here every time
hypr_put_back() {
	local f sum count=0 hyde now
	install -d "${HYPR_SUMS%/*}"
	hyde="$(cat "$HYPR_SUMS" 2> /dev/null || true)"
	now="$(hypr_sums "$HYPR")"
	{
		grep -vxFf <(hypr_sums "$HYPR_BEFORE") <<< "$now" || true
		grep -xFf <(printf '%s' "$hyde") <<< "$now" || true
	} | sort -u > "$HYPR_SUMS.new"
	mv "$HYPR_SUMS.new" "$HYPR_SUMS"
	[[ -d "$HYPR_BEFORE" ]] || return 0

	while IFS= read -r -d '' f; do
		cmp -s "$HYPR_BEFORE/$f" "$HYPR/$f" && continue
		if [[ -f "$HYPR/$f" ]]; then
			sum="$(cd "$HYPR_BEFORE" && sha256sum "./$f")"
			grep -qxF -- "$sum" <<< "$hyde" && continue
		fi
		install -d "$(dirname "$HYPR/$f")"
		cp -a --remove-destination "$HYPR_BEFORE/$f" "$HYPR/$f"
		printf 'put back: %s\n' "$f" >&3
		count=$(( count + 1 ))
	done < <(find "$HYPR_BEFORE" \( -type f -o -type l \) -printf '%P\0')

	rm -rf "${HYPR_BEFORE:?}"
	HYPR_OUT=0
	if (( count )); then
		aside "HyDE changed $count of your Hyprland files, your versions were put back"
	else
		note "HyDE left your Hyprland files alone"
	fi
}

	# Ai - logged in means Mullvad names an account and the device still
	#      counts: one removed on Mullvad's website still names the account,
	#      but its tunnel never comes up again
mullvad_logged_in() {
	command -v mullvad > /dev/null || return 1
	local st
	st="$(capture $SUDO mullvad account get)"
	contains "$st" "Mullvad account:" && ! contains "$st" "has been revoked"
}

	# Ai - OpenSnitch rules: one JSON file each, in the folder the watcher
	#      reads by itself; what they are for is told in 85-connections
OSRULES=/etc/opensnitchd/rules
OSRULES_DATE=2026-11-30T00:00:00Z

op_path()  { jq -nc --arg d "$1" '{type:"simple", operand:"process.path",        sensitive:false, data:$d}'; }
op_paths() { jq -nc --arg d "$1" '{type:"regexp", operand:"process.path",        sensitive:false, data:$d}'; }
op_under() { jq -nc --arg d "$1" '{type:"simple", operand:"process.parent.path", sensitive:false, data:$d}'; }
op_port()  { jq -nc --arg d "$1" '{type:"simple", operand:"dest.port",           sensitive:false, data:$d}'; }
op_ports() { jq -nc --arg d "$1" '{type:"regexp", operand:"dest.port",           sensitive:false, data:$d}'; }
op_user()  { jq -nc --arg d "$1" '{type:"simple", operand:"user.id",             sensitive:false, data:$d}'; }
op_ips()   { jq -nc --arg d "$1" '{type:"regexp", operand:"dest.ip",             sensitive:false, data:$d}'; }
op_env()   { jq -nc --arg n "$1" --arg d "$2" '{type:"simple", operand:("process.env." + $n), sensitive:false, data:$d}'; }
op_both()  { jq -nc --argjson a "$1" --argjson b "$2" '{type:"list", operand:"list", sensitive:false, data:"", list:[$a, $b]}'; }
op_all()   { jq -nc '{type:"list", operand:"list", sensitive:false, data:"", list:$ARGS.positional}' --jsonargs "$@"; }

os_rule() {   # allow or deny, rule name, what it is in plain words, what it matches, true to go before every no
	local action=$1 name=$2 what=$3 op=$4 first=${5:-false} tmp mode=0644 how=allowed
	[[ "$first" == true ]] && mode=0600
	[[ "$action" == deny ]] && how=refused
	tmp=$(mktemp)
	jq -n --arg name "$name" --arg what "$what" --arg date "$OSRULES_DATE" --argjson op "$op" --argjson first "$first" \
		--arg action "$action" --arg how "$how" '{
		created: $date, updated: $date, name: $name,
		description: ($what + ", " + $how + " by the rebuild install"),
		enabled: true, precedence: $first, nolog: false,
		action: $action, duration: "always", operator: $op}' > "$tmp"
	if ! $SUDO cmp -s "$tmp" "$OSRULES/$name.json"; then
		[[ -n "$OS_LAST" ]] || OS_FROM="$($SUDO stat -c %s "$OSLOG" 2> /dev/null || echo 0)"
		OS_LAST="$name"
			# Ai - a rule that is there is written over in place: install takes
			#      the old file away first, and OpenSnitch, seeing it go,
			#      deletes whatever has that name, the new one too (loader.go,
			#      deleteRule in 1.7.2; seen in the VM, 23 December 2026)
		if $SUDO test -f "$OSRULES/$name.json"; then
			$SUDO cp --no-preserve=all "$tmp" "$OSRULES/$name.json"
			$SUDO chmod "$mode" "$OSRULES/$name.json"
		else
			$SUDO install -D -m "$mode" -o root -g root "$tmp" "$OSRULES/$name.json"
		fi
	fi
	rm -f "$tmp"
}
os_allow() { os_rule allow "$@"; }
os_deny()  { os_rule deny "$@"; }

	# Ai - OpenSnitch 1.7.2 can start without watching its rules folder: at
	#      start it loads its rules twice, and when the second time comes
	#      before the first watch has ended, no new one begins (loader.go,
	#      Reload; seen in the VM on 20 December 2026), so a new rule goes
	#      unread until the next start
	#      its log names each rule it takes, so when the last one written is
	#      not named within 4 seconds it is started again, and reads them all
OS_LAST=""
OS_FROM=0
os_settle() {
	local last=$OS_LAST
	OS_LAST=""
	[[ -n "$last" ]] || return 0
	systemctl is-active --quiet opensnitchd 2> /dev/null || return 0
	for _ in 1 2 3 4 5 6 7 8; do
		if grep -qaF "due to $last.json" <<< "$($SUDO tail -c "+$(( OS_FROM + 1 ))" "$OSLOG" 2> /dev/null | tr -d '\0')"; then
			return 0
		fi
		sleep 0.5
	done
	soft "start OpenSnitch again, it missed new rules" $SUDO systemctl restart opensnitchd
}

os_allow_tailnet() {
	os_allow rebuild-tailnet "Tailscale: reaches your own devices" "$(op_path /usr/bin/tailscaled)"
}

	# Ai - ComfyUI fetches itself, its nodes and models with several programs,
	#      Python, git and curl, so the rule holds to its account, which runs
	#      nothing else, to https, and to 8188, ComfyUI's own page, which
	#      70-docker looks at: the watcher asks about 127.0.0.1 too
	#      from your account the same programs still ask; 70-docker needs it
	#      before its first download
	# Ai - why each of the three, see 85-connections, Rules
# shellcheck disable=SC2034  # 85-connections uses it
HOSTED_RULES=(rebuild-hosted-images rebuild-hosted-traffic rebuild-hosted-doorbell)
os_allow_hosted() {
	os_allow rebuild-hosted-images "Hosted services: Podman fetches their images and updates, only as selfhost and only over https" \
		"$(op_all "$(op_path /usr/bin/podman)" "$(op_user "$(id -u selfhost)")" "$(op_port 443)")"
	os_allow rebuild-hosted-traffic "Hosted services: search and Odysseus go online through Podman's network helper, pasta" \
		"$(op_paths '^/usr/bin/pas(st|ta)(\.avx2)?$')"
	os_allow rebuild-hosted-doorbell "Hosted services: systemd hands your visit on to search or Odysseus, on this machine only" \
		"$(op_both "$(op_path /usr/lib/systemd/systemd-socket-proxyd)" "$(op_ips '^(127\.[0-9.]+|::1)$')")"
}

os_allow_comfyui() {
	os_allow rebuild-comfyui "ComfyUI: fetches itself, its nodes and models, only as comfyui and only over https" \
		"$(op_both "$(op_user "$(id -u comfyui)")" "$(op_ports '^(443|8188)$')")"
}

	# Ai - does the boot menu start on its own, and does its seal match
	#      a new snapshot, every pacman run makes two, is worked into the menu
	#      in the background: menu first, seal a moment later, and a check in
	#      that moment called a good menu bad, longer on a USB disk (seen in
	#      the VM, 21 December 2026), so it looks again for up to 30 seconds
MENU_AGAIN=5
menu_starts() {
	local n
	for n in 1 2 3 4 5 6 7; do
		$SUDO /usr/local/bin/limine-header-fix --check && return 0
		(( n == 7 )) || sleep "$MENU_AGAIN"
	done
	return 1
}

	# Ai - for checks: what a command prints holds this, or lacks it, without
	#      a file in between; a command that fails is never a yes
says()  { local want=$1 out; shift; out="$("$@" 2> /dev/null)" || return 1; grep -qE -- "$want" <<< "$out"; }
lacks() { local want=$1 out; shift; out="$("$@" 2> /dev/null)" || return 1; ! grep -qE -- "$want" <<< "$out"; }

	# Ai - your groups as the system has them now, not as this login got them
in_group()     { says "(^| )$1( |\$)" id -nG "$USERNAME"; }
not_in_group() { lacks "(^| )$1( |\$)" id -nG "$USERNAME"; }

require_stage() {
	[[ -f "$MARKERS/$1" ]] || { printf 'Run %s first\n' "$1" >&2; exit 1; }
}


#    Config


## Defaults

	# Ai - HOSTNAME is also a bash variable, so it is set here and only
	#      overwritten by the config file, never by the environment
HOSTNAME="CHANGEME"
USERNAME="CHANGEME"
# shellcheck disable=SC2034  # read where this file is sourced
KEYMAP="colemak"
# shellcheck disable=SC2034  # read where this file is sourced
TIMEZONE="America/New_York"
# shellcheck disable=SC2034  # read where this file is sourced
LOCALE="en_US.UTF-8"
RETRY_LIMIT=10
# shellcheck disable=SC2034  # read where this file is sourced
TUNNEL_MTU=1420

	# Ai - seconds the boot menu shows before starting on its own
	#      three while the nested menu was unproven, one now that it has started
	#      Linux on its own on the real machine
	#      an arrow key still stops the count, it is just a smaller window
# shellcheck disable=SC2034  # read where this file is sourced
LIMINE_TIMEOUT=1

	# Ai - which machine the install is for, your call 20 December 2026
	#      pc      the desktop: a system disk and a data disk, and self hosting
	#      laptop  one external SSD holds both parts, and nothing is hosted
	#      iso.sh asks and saves it; every later stage reads it from the config
MACHINE="pc"


## Load

CONFIG="$HOME/.install-config"

	# Ai - AUTO is the hands off mode the VM test uses
	#      every question takes its default or its saved answer, nothing waits
	#      on a keyboard, and the run reboots by itself
	#      it erases disks without asking, so it refuses to start on real hardware
AUTO=0
AUTO_PASS="vm-spare-passphrase-7731"
	# Ai - the VM test PIN is digits only, so it types the same on any
	#      keyboard layout, the VM console uses colemak
# shellcheck disable=SC2034  # read where this file is sourced
AUTO_PIN="13572468"
# shellcheck disable=SC2034  # read where this file is sourced
AUTO_ADMIN="rebuild vm admin test"
AUTO_SYSTEM_DISK="/dev/vda"
AUTO_DATA_DISK="/dev/vdb"
	# Ai - the laptop test's one disk is on USB, as the real external SSD is
AUTO_LAPTOP_DISK="/dev/sda"

# shellcheck source=/dev/null  # the answers file is made at install time
[[ -f "$CONFIG" ]] && source "$CONFIG"

[[ "${REBUILD_AUTO:-0}" == 1 ]] && AUTO=1

if [[ "$AUTO" == 1 ]] && ! systemd-detect-virt --quiet --vm; then
	printf 'Hands off mode only runs inside a virtual machine. Stopping.\n' >&2
	exit 1
fi

auto() { [[ "$AUTO" == 1 ]]; }

if [[ "$MACHINE" != pc && "$MACHINE" != laptop ]]; then
	printf 'MACHINE in %s is %s; it has to be pc or laptop. Stopping.\n' "$CONFIG" "$MACHINE" >&2
	exit 1
fi

laptop() { [[ "$MACHINE" == laptop ]]; }

export USERNAME


## Desktop

	# Ai - which desktop the install brings, your call 23 December 2026:
	#      Dream, your own (dream/, 25-shell), HyDE (20-desktop), or both
	#      run.sh asks once and saves it as WANT_HYDE and WANT_DREAM
	#      an install from before the question has HyDE, so it counts as HyDE
	#      without being asked: its own files say so, or answers to questions
	#      that were always asked, or a desktop stage that is done
	#      an answer that is there always wins, also over a kept home that
	#      still holds HyDE's files
if [[ -z "${WANT_HYDE:-}" ]] && {
	[[ -f "${XDG_DATA_HOME:-$HOME/.local/share}/hypr/hyde.lua" || -n "${WANT_CHAOTIC_REMOVE:-}${WANT_DESKTOPS:-}" ]] \
		|| stage_is_done 20-desktop
}; then
	WANT_HYDE=yes
	WANT_DREAM="${WANT_DREAM:-no}"
fi

with_hyde()  { [[ "${WANT_HYDE:-yes}" != no ]]; }
with_dream() { [[ "${WANT_DREAM:-no}" == yes ]]; }

	# Ai - no answer yet, or one that leaves the machine without a desktop
	#      Dream taken off again where another one was added is an answer:
	#      the desktop command keeps a list of what each brought
DESKTOP_LISTS="${DESKTOP_LISTS:-/var/lib/rebuild/desktops}"
desktop_unasked() {
	[[ -z "${WANT_HYDE:-}" ]] \
		|| { ! with_hyde && ! with_dream && ! compgen -G "$DESKTOP_LISTS/*.pkgs" > /dev/null; }
}

	# Ai - which session opens by itself after the PIN: the one that opened so
	#      far, if it is still there, or Dream, or HyDE's own through uwsm
	#      a bare Hyprland is nobody's desktop, so without HyDE it never counts
	#      as the one that opened so far
WAYLAND_SESSIONS=/usr/share/wayland-sessions
X_SESSIONS=/usr/share/xsessions
login_session() {   # the session so far, as sddm.conf names it, or nothing
	local was=${1:-}
	if [[ -n "$was" && ( -f "$WAYLAND_SESSIONS/$was" || -f "$X_SESSIONS/$was" ) ]] \
		&& { with_hyde || [[ "$was" != hyprland* ]]; }; then
		printf '%s' "$was"
	elif with_dream && [[ -f "$WAYLAND_SESSIONS/dream.desktop" ]]; then
		printf 'dream.desktop'
	elif with_hyde && [[ -f "$WAYLAND_SESSIONS/hyprland-uwsm.desktop" ]]; then
		printf 'hyprland-uwsm.desktop'
	else
		return 1
	fi
}


## Save

	# Ai - never save a password, a passphrase or an account number here
save_cfg() {
	local k=$1 v=$2
	touch "$CONFIG"
	chmod 600 "$CONFIG"
	sed -i "/^$k=/d" "$CONFIG"
	printf '%s=%q\n' "$k" "$v" >> "$CONFIG"
}



#    Text


## Match

	# Ai - capture then match
	#      a pipeline into grep -q can take SIGPIPE and return 141 under pipefail
contains() { [[ "$1" == *"$2"* ]]; }


## Capture

	# Ai - capture returns the error text when a command fails or is missing
	#      so a non empty result does NOT mean success, and treating it as a
	#      value is how an error string ended up in a docker env file
capture() { "$@" 2>&1 || true; }


## Tailnet

	# Ai - empty unless there is a real tailnet address, checked by shape
tailnet_ip() {
	command -v tailscale > /dev/null 2>&1 || return 1

	local ip
	ip="$(tailscale ip -4 2>/dev/null || true)"
	ip="${ip//[[:space:]]/}"

	[[ "$ip" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]] || return 1

	printf '%s' "$ip"
}



#    Asking


## Line

	# Ai - the prompt itself gets the marker, so a question never appears as a
	#      bare line with nothing saying it is still your turn
act_prompt() { printf '%s>>%s  %s' "$C_ACT" "$C_OFF" "$*"; }

ask() {
	local prompt=$1 default=${2:-} reply
	if auto; then
		[[ -n "$default" ]] || { printf 'No saved answer for: %s\n' "$prompt" >&2; exit 1; }
		printf '%s' "$default"
		return 0
	fi
	if [[ -n "$default" ]]; then
		read -rp "$(act_prompt "$prompt [$default]: ")" reply < /dev/tty
		printf '%s' "${reply:-$default}"
	else
		read -rp "$(act_prompt "$prompt: ")" reply < /dev/tty
		printf '%s' "$reply"
	fi
}


## Yes

	# Ai - the capital letter is the default, that is the whole convention
yesno() {
	local prompt=$1 default=${2:-n} hint reply

	if auto; then
		[[ "$default" == [yY]* ]]
		return
	fi

	if [[ "$default" == [yY]* ]]; then
		hint="(Y/n)"
	else
		hint="(y/N)"
	fi

	read -rp "$(act_prompt "$prompt $hint: ")" reply < /dev/tty

	reply="${reply:-$default}"

	[[ "$reply" == [yY]* ]]
}


## Which desktop

	# Ai - one question, three answers, saved as two; the first letter is enough
ask_desktop() {
	local reply
	act_line "Which desktop do you want on this machine?"
	act_line ""
	act_line "  dream   your own: everything grows out of the time at the top"
	act_line "  hyde    HyDE, a finished desktop made by others"
	act_line "  both    side by side on the login screen, Dream opens by itself"
	act_line ""
	while true; do
		reply="$(ask 'Dream, HyDE or both' dream)"
		case "${reply,,}" in
			d|dream) WANT_HYDE=no  WANT_DREAM=yes ;;
			h|hyde)  WANT_HYDE=yes WANT_DREAM=no ;;
			b|both)  WANT_HYDE=yes WANT_DREAM=yes ;;
			*)       act_line "Type dream, hyde or both."; continue ;;
		esac
		break
	done
	save_cfg WANT_HYDE "$WANT_HYDE"
	save_cfg WANT_DREAM "$WANT_DREAM"
}


## Confirm

	# Ai - YES in capitals says yes, anything else returns false so the caller
	#      can ask again instead of ending the whole run
confirmed() {
	local reply
	auto && return 0
	read -rp "$(act_prompt "${1:-Type YES to continue}: ")" reply < /dev/tty
	[[ "$reply" == YES ]]
}


## Secret

secret() {
	local prompt=$1 reply
	if auto; then
		printf '%s' "$AUTO_PASS"
		return 0
	fi
	read -rsp "$(act_prompt "$prompt: ")" reply < /dev/tty
	printf '\n' > /dev/tty
	printf '%s' "$reply"
}


## Twice

	# Ai - every password is typed twice, a typo you cannot see is a reinstall
secret_twice() {
	local label=$1 a b
	while true; do
		a="$(secret "$label")"
		b="$(secret "$label again")"

		if [[ -z "$a" ]]; then
			act_line "Empty, type it again."
			continue
		fi

		if [[ "$a" == "$b" ]]; then
			printf '%s' "$a"
			return 0
		fi

		act_line "Those did not match, type it again."
	done
}



#    Helpers


## Online

	# Ai - a slow ping in a VM is almost never the internet
	#      ping resolves AAAA first and then sits waiting on an ipv6 route that
	#      does not exist, so ipv4 is forced and every probe gets a deadline
	#      routing and name resolution are tested separately, because they break
	#      for different reasons and need different fixes

PING_HOSTS=(1.1.1.1 9.9.9.9 8.8.8.8)

DNS_HOST="${DNS_HOST:-archlinux.org}"

routed() {
	local h
	for h in "${PING_HOSTS[@]}"; do
		ping -4 -c1 -W2 "$h" &> /dev/null && return 0
	done
	return 1
}

resolves() { getent ahostsv4 "$DNS_HOST" &> /dev/null; }

online() {
	if ! routed; then
		printf '  no route out, check the network adapter\n' >&2
		return 1
	fi

	if ! resolves; then
		printf '  routing works but DNS does not, check /etc/resolv.conf\n' >&2
		return 1
	fi

	return 0
}


## Retry

retry() {
	local attempt=1 reply
	until "$@"; do
		if (( attempt >= RETRY_LIMIT )); then
			printf '\n  failed %s times:\n    %s\n' "$RETRY_LIMIT" "$*" >&2
			auto && exit 1
			read -rp "  Continue anyway? YES or NO: " reply < /dev/tty
			[[ "$reply" == YES ]] && return 0
			exit 1
		fi
		printf '  attempt %s failed, retrying\n' "$attempt" >&2
		attempt=$(( attempt + 1 ))
		sleep 2
	done
}


## Wait

wait_for() {
	local tries=$1; shift
	local n=0
	until "$@"; do
		n=$((n + 1))
		if (( n >= tries )); then
			printf '  timeout after %ss: %s\n' "$tries" "$*" >&2
			printf 'TIMEOUT after %ss waiting for: %s\n' "$tries" "$*" >&3
			WHY="gave up after ${tries}s waiting for: $*"
			return 1
		fi
		sleep 1
	done
}


## Sudo

KEEPALIVE_PID=""

sudo_keepalive() {
	[[ -n "$SUDO" ]] || return 0
		# Ai - asked only when sudo really needs it, so the block never asks
		#      for a password that is not then read
		#      the VM test has a no password rule, written by iso.sh in hands
		#      off mode; an everyday VM installed that way keeps hands off mode
		#      but not the rule, so there it asks like any other run, once, at
		#      the start, and the loop below keeps it for the whole run
	if ! sudo -n true 2> /dev/null; then
		if auto && ! { : < /dev/tty; } 2> /dev/null; then
			printf 'Hands off mode needs sudo without a password\n' >&2
			exit 1
		fi
		action "Type your admin password, the long one. Asked once, here, for the whole run."
			# Ai - the prompt carries the block marker, so it reads as part of the block
			#      sudo asks for root's password here, the admin one, so the
			#      prompt names no account
		if ! sudo -v -p "$(act_prompt 'Admin password: ')"; then
			act_close
			printf 'No admin password, so the run stops here.\n' >&2
			exit 1
		fi
		act_close
	fi
	(
		while true; do
			sudo -n true 2>/dev/null || true
			sleep 50
			kill -0 "$$" 2>/dev/null || exit 0
		done
	) &
	KEEPALIVE_PID=$!
}



## Guard

	# Ai - two things that stopped a second run of rebuild in the VM on
	#      20 December 2026, both on a machine nobody was sitting at:
	#      HyDE's idle timer put it to sleep mid install, and OpenSnitch asked
	#      about git, got no answer, and refused HyDE's theme downloads
	#      so while a run lasts, sleep is blocked, the screen still dims and
	#      locks, and the programs this run started go online without asking,
	#      to web ports only; they are known by a random word made for this
	#      run, which everything it starts carries along
	#      both belong to a small unit that watches this run and takes them
	#      away when it ends, however it ends (run-end.sh); after a power cut
	#      the next start removes the rule before OpenSnitch reads it
GUARD_UNIT=rebuild-run
GUARD_RULE=000-rebuild-run
GUARD_END=/usr/local/libexec/rebuild-run-end
GUARD_BOOT=/etc/tmpfiles.d/rebuild-run.conf

run_guard() {
	command -v systemd-run > /dev/null && command -v systemd-inhibit > /dev/null || return 0
	$SUDO systemctl stop "$GUARD_UNIT.service" 2> /dev/null || true
	run "install the end-of-run tidy" $SUDO install -D -m 755 -o root -g root "$SCRIPTS/run-end.sh" "$GUARD_END"
	soft "keep the machine awake while this runs" $SUDO systemd-run --quiet --collect \
		--unit="$GUARD_UNIT" --property=Type=exec --property="ExecStopPost=$GUARD_END" \
		systemd-inhibit --what=sleep --mode=block --who=rebuild --why="rebuild is installing" \
		tail --pid="$$" -f /dev/null

		# Ai - no unit, no rule: nothing would take it away again
	systemctl is-active --quiet "$GUARD_UNIT.service" || return 0
	command -v jq > /dev/null && systemctl is-active --quiet opensnitchd 2> /dev/null || return 0

	if [[ ! -f "$GUARD_BOOT" ]]; then
		printf 'r! %s/%s*.json\n' "$OSRULES" "$GUARD_RULE" | $SUDO tee "$GUARD_BOOT" > /dev/null
	fi
	REBUILD_NET="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"
	export REBUILD_NET

		# Ai - Docker's service fetches the images, and carries no word, so it
		#      gets a rule of its own for as long as the run lasts
	if [[ -x /usr/bin/dockerd ]]; then
		os_allow "$GUARD_RULE-docker" "This run of rebuild: Docker's image downloads, until it ends" \
			"$(op_both "$(op_path /usr/bin/dockerd)" "$(op_port 443)")" true
	fi
		# Ai - the word is new each time, so this replaces a rule that an
		#      earlier run could not take away
	os_allow "$GUARD_RULE" "This run of rebuild: its own downloads, until it ends" \
		"$(op_both "$(op_env REBUILD_NET "$REBUILD_NET")" "$(op_ports '^(80|443)$')")" true
		# Ai - and to this machine itself, where the stages look whether search
		#      or Odysseus opens; that question went unanswered on a second
		#      run, and the stage called a working search broken
	os_allow "$GUARD_RULE-here" "This run of rebuild: looking at its own services, until it ends" \
		"$(op_both "$(op_env REBUILD_NET "$REBUILD_NET")" "$(op_ips '^(127\.[0-9.]+|::1)$')")" true
	os_settle
	note "OpenSnitch lets this run's own downloads through until it ends"
}



#    Disks


## Suffix

partsuffix() { [[ "$1" =~ [0-9]$ ]] && printf p || printf ''; }


## Name

partname() { printf '%s%s%s' "$1" "$(partsuffix "$1")" "$2"; }


## Medium

	# Ai - the disk the installer itself started from, empty if none
	#      erasing it mid install pulls the floor out from under the install,
	#      and on the laptop the disk to install onto is a USB disk as well
	#      archiso mounts its medium at bootmnt, but a USB start with enough
	#      memory copies itself there and lets the stick go, so then the stick
	#      is found by what it holds: the Arch ISO's own file system and name,
	#      ARCH_ on Arch's own, DREAMOS_ on the stick stick.sh builds
	#      a part, or Ventoy's mapped device, is followed down to its disk
boot_medium() {
	local src
	src="$(findmnt -no SOURCE /run/archiso/bootmnt 2> /dev/null || true)"
	if [[ "$src" != /dev/* && -d /run/archiso ]]; then
		src="$(lsblk -rpno NAME,FSTYPE,LABEL 2> /dev/null | awk '$2 == "iso9660" && $3 ~ /^(ARCH|DREAMOS)_/ && !n++ { print $1 }' || true)"
	fi
	[[ "$src" == /dev/* ]] || return 0
	lsblk -rsno NAME,TYPE "$src" 2> /dev/null | awk '($2 == "disk" || $2 == "rom") && !n++ { printf "%s", $1 }' || true
}


## Disk names

	# Ai - the names of a disk's parts, comma separated; this installer
	#      names them EFI, cryptsystem and cryptdata, the backup drive's is
	#      backup, so the names say what a disk is better than its size
disk_labels() {
	local l
	l="$(lsblk -rno PARTLABEL "$1" 2> /dev/null || true)"
	awk 'NF' <<< "$l" | paste -sd, - || true
}

	# Ai - a disk with a part named backup holds your backup copies, and the
	#      installer never erases it, as the system disk or the data disk;
	#      on the PC it is as big as the data disk, so size can't tell them apart
holds_backup() {
	local l
	l="$(lsblk -rno PARTLABEL "$1" 2> /dev/null || true)"
	grep -qx backup <<< "$l"
}

	# Ai - a part named cryptdata on any disk here: an earlier install's
	#      files, so keeping them is the answer Enter gives
has_kept_files() {
	local l
	l="$(lsblk -rno PARTLABEL 2> /dev/null || true)"
	grep -qx cryptdata <<< "$l"
}


## Wi-Fi

	# Ai - the drivers the live system's Wi-Fi cards run on, one per line
live_wifi_modules() {
	local d
	for d in /sys/class/net/*; do
		[[ -d "$d/wireless" ]] || continue
		basename "$(readlink -f "$d/device/driver/module" 2> /dev/null)" 2> /dev/null || true
	done
}

	# Ai - what a new system needs beyond Arch's firmware for those drivers:
	#      Broadcom's wl is built for each kernel, so it needs both kernels'
	#      headers; every other driver Arch ships in the kernel itself
wifi_extra_pkgs() {
	local m
	for m in "$@"; do
		case "$m" in
			wl) printf '%s\n' broadcom-wl-dkms linux-headers linux-lts-headers ;;
		esac
	done | sort -u
}


## Split

	# Ai - the laptop's one disk holds the system part and the data part
	#      the system part is a quarter of the disk, at least 64 GiB, so
	#      rewind points and apps have room, and at most 160 GiB, the rest is
	#      for your files; on a 500 GB SSD that is 116 GiB system, 345 data
	#      under 128 GiB the data part would be too small, so the disk is refused
# shellcheck disable=SC2034  # read where this file is sourced
LAPTOP_MIN_GIB=128

sys_part_gib() {
	local disk_gib=$1 q
	q=$(( disk_gib / 4 ))
	(( q < 64 )) && q=64
	(( q > 160 )) && q=160
	printf '%s' "$q"
}


## Pick

pick_disk() {
	local prompt=$1 dev
	if auto; then
		case "$prompt" in
			System*) printf '%s' "$AUTO_SYSTEM_DISK" ;;
			Disk*)   printf '%s' "$AUTO_LAPTOP_DISK" ;;
			*)       printf '%s' "$AUTO_DATA_DISK" ;;
		esac
		return 0
	fi
	while true; do
		read -rp "$(act_prompt "$prompt")" dev < /dev/tty || { printf 'No input\n' >&2; exit 1; }
		[[ "$dev" == /dev/* ]] || dev="/dev/$dev"
		if [[ ! -b "$dev" ]]; then
			printf '  not a block device: %s\n' "$dev" >&2
		elif [[ "$(lsblk -dno TYPE "$dev")" != disk ]]; then
			printf '  not a whole disk: %s\n' "$dev" >&2
		elif [[ "$(lsblk -dno NAME "$dev")" == "$(boot_medium)" ]]; then
			printf '  that is the USB stick this installer runs from: %s\n' "$dev" >&2
		else
			printf '%s' "$dev"
			return 0
		fi
	done
}


## Fstab

	# Ai - genfstab pins every btrfs mount by id as well as by name
	#      only the / line matters, a restore swaps in a new subvolume under the
	#      name @ with a new id, and a snapshot boot mounts another id again
	#      so / keeps the name alone, the other mounts never move
fstab_root_by_name() {
	local f=$1 old new
	old="$(cat "$f")"
	new="$(awk 'BEGIN { OFS = "\t" }
		$1 !~ /^#/ && $2 == "/" && $3 == "btrfs" {
			gsub(/,subvolid=[0-9]+/, "", $4)
			gsub(/subvolid=[0-9]+,/, "", $4)
		}
		{ print }' "$f")"
	[[ "$new" == "$old" ]] && return 0
	printf '%s\n' "$new" | $SUDO tee "$f" > /dev/null
}

fstab_root_named() {
	local r
	r="$(awk '$1 !~ /^#/ && $2 == "/"' "$1")"
	[[ -n "$r" ]] && ! contains "$r" "subvolid="
}

	# Ai - then every btrfs mount by name: bringing back all of home swaps
	#      @home for a copy as a system restore swaps @, and Btrfs Assistant
	#      warns before any restore while a line of fstab names an id
	#      (System::isSubvolidInFstab, which looks for "subvolid" anywhere)
	#      a line with a name drops its id; the top of a disk, id 5 alone,
	#      becomes subvol=/, which mounts the same top (btrfs(5), subvol)
	#      a line with another id and no name is left, and fstab_all_named
	#      then says so
fstab_by_name() {
	local f=$1 old new
	old="$(cat "$f")"
	new="$(awk 'BEGIN { OFS = "\t" }
		$1 !~ /^#/ && $3 == "btrfs" && $4 ~ /(^|,)subvolid=/ {
			n = split($4, o, ",")
			named = 0
			for (i = 1; i <= n; i++) if (o[i] ~ /^subvol=/) named = 1
			s = ""
			for (i = 1; i <= n; i++) {
				if (o[i] ~ /^subvolid=/) {
					if (named) continue
					if (o[i] == "subvolid=5") o[i] = "subvol=/"
				}
				s = (s == "") ? o[i] : s "," o[i]
			}
			$4 = s
		}
		{ print }' "$f")"
	[[ "$new" == "$old" ]] && return 0
	printf '%s\n' "$new" | $SUDO tee "$f" > /dev/null
}

fstab_all_named() {
	! awk '$1 !~ /^#/ && /subvolid/ { f = 1 } END { exit !f }' "$1"
}


## Require

require_disk() {
	[[ -b "$1" ]] || { printf 'Not a block device: %s\n' "$1" >&2; exit 1; }
}


## Key slots

	# Ai - a key file is 4 KB of random bytes, far more than the disk's own
	#      key, so the slow lock that guards a typed passphrase adds nothing to
	#      it, cryptsetup(8) says as much, and costs seconds at every start
	#      pbkdf2 at 1000 rounds, the lowest cryptsetup takes, opens it at once
# shellcheck disable=SC2034  # read where this file is sourced
LIGHT_LOCK=(--pbkdf pbkdf2 --pbkdf-force-iterations 1000)

	# Ai - the slot a key file opens, from cryptsetup's own words, empty if none
key_slot() {
	$SUDO cryptsetup open --test-passphrase -v --key-file "$2" "$1" 2>&1 \
		| sed -n 's/^Key slot \([0-9]*\) unlocked.*/\1/p'
}

	# Ai - the slots are tried one after another, the passphrase's first, so
	#      a light slot alone still waits on the slow one; this marks it to be
	#      tried before the others
prefer_slot() {
	$SUDO cryptsetup config --priority prefer --key-slot "$2" "$1"
}

	# Ai - a slot's lock and its turn, "pbkdf2 preferred" once both are done
	#      read from the printed dump, the installer's live ISO has no jq
slot_lock() {
	$SUDO cryptsetup luksDump "$1" 2> /dev/null | awk -v s="$2" '
		/^Keyslots:/            { in_slots = 1; next }
		in_slots && /^[^ \t]/   { in_slots = 0 }
		in_slots && /^  [0-9]+: / { mine = ($1 == s ":"); next }
		mine && $1 == "PBKDF:"    { kdf = $2 }
		mine && $1 == "Priority:" { prio = $2 }
		END { if (kdf != "") print kdf, prio }'
}

	# Ai - true when the key file's own slot is light and tried first
key_is_light() {
	local slot
	slot="$(key_slot "$1" "$2")"
	[[ -n "$slot" && "$(slot_lock "$1" "$slot")" == "pbkdf2 preferred" ]]
}



#    Verify


## State

FAILED=0

	# Ai - set once a stop is in the failure list, so it is never listed twice
STOP_RECORDED=0
LISTED=0


## Check

check() {
	local label=$1; shift
	if "$@" >&3 2>&1; then
		printf '  %s[ok]%s   %s\n' "$C_OK" "$C_OFF" "$label"
	else
		printf '  %s[FAIL]%s could not confirm: %s\n' "$C_FAIL" "$C_OFF" "$label" >&2
		record_fail "could not confirm: $label"
		FAILED=1
	fi
}


## Warn

warn() {
	local label=$1; shift
	if "$@" >&3 2>&1; then
		printf '  %s[ok]%s   %s\n' "$C_OK" "$C_OFF" "$label"
	else
		printf '  %s[warn]%s could not confirm: %s\n' "$C_WARN" "$C_OFF" "$label" >&2
		record_fail "could not confirm: $label"
	fi
}


## Done

verify_done() {
	if (( FAILED == 0 )); then
		printf '\n  all checks passed\n\n'
	else
		printf '\n  verification failed\n  log %s\n\n' "$LOG" >&2
		exit 1
	fi
}



#    Traps


## Numbers

	# Ai - a Mullvad account number is the whole login, and these logs may be sent
	#      to someone who helps. The number is never written on purpose; should a
	#      program ever repeat it, it is blacked out before the stage is over
	#      16 digits standing alone, in one piece or in fours
	#      written into the same file, so what still writes to it goes on
hide_numbers() {
		# Ai - a colour right before it ends in a letter, so that counts too
	local f t re='(^|[^0-9A-Za-z]|'$'\e''\[[0-9;]*m)[0-9]{4}([ -]?[0-9]{4}){3}($|[^0-9A-Za-z])'
	for f in "$LOGDIR"/*; do
		[[ -f "$f" && -w "$f" ]] || continue
		grep -qaE "$re" "$f" || continue
		t="$(mktemp "$f.XXXXXX")" || continue
		sed -E ":a; s/$re/\\1[number hidden]\\3/; ta" "$f" > "$t" && cat "$t" > "$f"
		rm -f "$t"
	done
}


## Exit

cleanup() {
		# Ai - captured first, before anything below can clobber it
	local rc=$?

	if [[ -n "$KEEPALIVE_PID" ]]; then
		kill "$KEEPALIVE_PID" 2>/dev/null || true
	fi

		# Ai - this runs whether the stage finished or died, which is the whole
		#      point, a stage that stops half way still has to tell you what
		#      went wrong before it stopped
	act_close

		# Ai - stopped while HyDE's installer had your Hyprland files
	if (( HYPR_OUT )); then hypr_put_back || true; fi

		# Ai - a deliberate exit never passes through the error trap first, so the
		#      stop is written down here, before the stage summary is printed
	if (( rc != 0 && STOP_RECORDED == 0 )); then
		STOP_RECORDED=1
		if (( FAILED )); then
			record_fail "stopped at Verify, a check listed above failed" stop
		elif (( rc == 130 )); then
			record_fail "stopped in ${SECTION:-setup}, interrupted with Ctrl+C" stop
		else
			record_fail "stopped in ${SECTION:-setup}, the reason is printed just above the stop" stop
		fi
	fi

		# Ai - run.sh prints the full list itself as its last word, repeating its
		#      own part here would push that list up the screen
	if [[ "$STAGE" != run ]] || (( rc != 0 && ! LISTED )); then
		show_failures stage
	fi

	if [[ "$STAGE" != run && -z "${REBUILD_RUN:-}" ]]; then
		show_todos
	fi

	hide_numbers || true

	return "$rc"
}

trap cleanup EXIT


## Error

	# Ai - a stop with a reason: said on screen and kept for the list
	#      a bare exit only leaves "the reason is printed just above"
stop_with() {
	act_close
	printf '\n  STOPPED  %s, in %s\n\n' "$1" "${SECTION:-setup}" >&2
	record_fail "$1, in ${SECTION:-setup}" stop
	STOP_RECORDED=1
	exit 1
}

	# Ai - every failure path shows the error, not only the ones inside run()
	#      only the first stop is written down, anything after it is fallout
on_err() {
	local rc=$?
	local what="$BASH_COMMAND"
	local where="${SECTION:-setup}"

	(( STOP_RECORDED )) && return "$rc"

	case "$what" in
		exit*)
				# Ai - the exit handler already wrote this one down
			return "$rc" ;;
		return*)
				# Ai - a helper that failed has already put its output on screen,
				#      only the name of the step is missing
			STOP_RECORDED=1
			what="${WHY:-a step failed with exit $rc}"
			printf '\n  STOPPED  %s, in %s\n\n' "$what" "$where" >&2
			record_fail "$what, in $where" stop
			return "$rc" ;;
	esac

	STOP_RECORDED=1

	printf '\n  FAIL %s line %s, in %s\n' "${BASH_SOURCE[1]##*/}" "${BASH_LINENO[0]}" "$where" >&2
	printf '  cmd  %s\n' "$what" >&2

	printf '\n  what it actually said:\n\n' >&2
	tail -n 15 "$LOG" 2>/dev/null | sed 's/^/    /' >&2 || true
	printf '\n  full log  %s\n\n' "$LOG" >&2

	record_fail "$what, in $where" stop

	return "$rc"
}

trap on_err ERR


#    Copies


	# Ai - btrbk's settings, printed; written fresh by every run of the
	#      install, so an area that joined later is copied too
	#      $1 yes when there is a backup drive, then the data disk's areas
	#      the undo points on your disks: 14 days and 8 weeks of your files;
	#      of the system only the newest, which the next copy builds on,
	#      because Snapper keeps the system's own
	#      on the backup drive the newest is always kept, or a second copy on
	#      one day, made with Back up now, would never be sent there
btrbk_conf() {
	local drive=$1 a
	shift
	printf '%s\n' \
		'# rebuild managed: written fresh by rebuild, changes here do not stay' \
		'transaction_log            /var/log/btrbk.log' \
		'lockfile                   /var/lock/btrbk.lock' \
		'timestamp_format           long' '' \
		'snapshot_preserve_min      2d' \
		'snapshot_preserve          14d 8w' '' \
		'target_preserve_min        latest' \
		'target_preserve            20d 10w 6m' '' \
		'snapshot_dir               .btrbk' '' \
		'volume /mnt/data-root'
	[[ "$drive" != yes ]] || printf '  target /mnt/backup\n'
	for a in "$@"; do printf '  subvolume %s\n' "$a"; done
		# Ai - without a second drive a copy of the system on its own disk
		#      would add nothing to Snapper's
	[[ "$drive" == yes ]] || return 0
	printf '%s\n' '' \
		'volume /mnt/system-root' \
		'  snapshot_preserve_min    latest' \
		'  snapshot_preserve        no' \
		'  target /mnt/backup' \
		'  subvolume @'
}

	# Ai - puts it in place, with every area that is on the data disk today
write_btrbk_conf() {
	local a areas=() drive=no tmp
	for a in @home @ai @docker @vms @games/modding @services; do
		$SUDO test -d "/mnt/data-root/$a" && areas+=("$a")
	done
	awk '$1 !~ /^#/ && $2 == "/mnt/backup" { f = 1 } END { exit !f }' /etc/fstab && drive=yes
	tmp="$(mktemp)"
	btrbk_conf "$drive" "${areas[@]}" > "$tmp"
	if [[ -f /etc/btrbk/btrbk.conf ]] && ! grep -q 'rebuild managed' /etc/btrbk/btrbk.conf; then
		$SUDO cp /etc/btrbk/btrbk.conf /etc/btrbk/btrbk.conf.bak-rebuild
	fi
	$SUDO install -D -m 644 -o root -g root "$tmp" /etc/btrbk/btrbk.conf
	rm -f "$tmp"
}
