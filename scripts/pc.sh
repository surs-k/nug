#!/usr/bin/env bash

	# Ai - pc: from this laptop to the PC at home, wherever you are
	#      it asks the PC first; without an answer the Pi at home wakes it;
	#      when the PC started from off, its disk's question comes here and you
	#      type the PIN; then the PC locks, shows its screen here, and takes
	#      your PIN once more, as if you sat there
	#      the road is Tailscale, all of it locked between your own devices;
	#      nothing is open to the internet
	#      36-away installs it as /usr/local/bin/pc
	#      what it knows about your machines is in ~/.config/rebuild, made by
	#      pc setup, and never leaves this laptop

set -uo pipefail

CONF="${XDG_CONFIG_HOME:-$HOME/.config}/rebuild"
SSH_CONF="$CONF/pc.ssh"
KNOWN="$CONF/pc.hosts"
KEY="$CONF/key"
CARRY="$HOME/laptop-key.pub"
MOONLIGHT=com.moonlight_stream.Moonlight
	# Ai - pc off leaves the first one; the PC asking for its PIN after that
	#      turns it into the second: this board does start from off
OFF_NOW="$CONF/switched-off"
OFF_WORKS="$CONF/starts-from-off"


#    Usage


usage() {
	cat << 'EOF'

  pc            turn the PC at home on if it is not, and use it here
  pc shell      a terminal on the PC, also when its screen can't be streamed
  pc sleep      put it to sleep
  pc restart    start it again; its disk then asks for the PIN here
  pc off        shut it down
  pc key        once: a key for this laptop, as a file to bring to the PC
  pc setup      once after that, with the PC on: which one it is

EOF
}


#    Helpers


say() { printf '\n  %s\n' "$*"; }
die() { printf '\n  %s\n\n' "$*" >&2; exit 1; }

	# Ai - opened from the launcher the window would close on the last line; typed
	#      into a terminal of yours it stays open by itself
hold() {
	[[ -t 0 && -t 1 ]] || return 0
	case "$(ps -o comm= -p "$PPID" 2> /dev/null)" in *sh) return 0 ;; esac
	read -rsn 1 -p '  Press a key to close.' _ || true
	printf '\n'
}

go() { ssh -F "$SSH_CONF" "$@"; }

	# Ai - words from the Pi or the PC reach this window as plain letters: a
	#      terminal also obeys commands that are hidden in text
letters() { LC_ALL=C tr -cd '[:print:]\n'; }

	# Ai - the road to the PIN's question takes a few seconds. What you type
	#      before it is there would stand on the screen in plain sight, and go
	#      to the shell if the road broke: so nothing shows from the start, and
	#      what is left over is thrown away
quiet() {
	[[ -t 0 ]] || return 0
	trap 'loud; exit 130' INT TERM
	stty -echo
}
loud() {
	[[ -t 0 ]] || return 0
	while read -rsn 1 -t 0.1 _; do :; done
	stty echo
	trap - INT TERM
}

	# Ai - a name on the tailnet becomes its address there; Tailscale's own
	#      names are off here, they fight Mullvad's (35-tailnet)
at() { tailscale ip -4 "$1" 2> /dev/null | head -n 1; }

need_setup() {
	[[ -s "$SSH_CONF" ]] || die "This laptop does not know the PC yet. With the PC on, type:  pc setup"
	tailscale status > /dev/null 2>&1 || die "Tailscale is off here, and it is the road home. Start it with:  sudo tailscale up"
}

yes() {
	local a
	read -rp "  $1 [Y/n] " a || return 1
	[[ ! "$a" =~ ^[Nn] ]]
}

surely() {   # the same, but Enter means no
	local a
	read -rp "  $1 [y/N] " a || { printf '\n'; return 1; }
	[[ "$a" =~ ^[Yy] ]]
}


#    Reaching it


	# Ai - first over the tailnet, then through the Pi: the second road is for
	#      a PC that runs while its Tailscale does not
WAY=""
answers() {
	local w
	for w in pc pc-by-pi; do
		if go "$w" true < /dev/null 2> /dev/null; then WAY=$w; return 0; fi
		[[ "${1:-}" == quick ]] && return 1
	done
	return 1
}

wait_for_it() {   # seconds; a started PC needs its network and Tailscale up
	local end=$(( SECONDS + ${PC_PATIENCE:-$1} ))
	while (( SECONDS < end )); do
		answers quick && return 0
		sleep 2
	done
	answers
}

	# Ai - the door's key comes over a road that is trusted already. A new
	#      install or a rewind gives the door another one, and that can only be
	#      learned while the PC runs, so every visit looks; beside it, so you
	#      do not wait for that
learn_door() {
	local type key _
	read -r type key _ < <(go "${WAY:-pc}" cat /etc/rebuild-door/hostkey.pub < /dev/null 2> /dev/null) || true
	[[ "${type:-}" == ssh-ed25519 && "${key:-}" =~ ^[A-Za-z0-9+/]+=*$ ]] || return 1
	grep -qsxF "pc-door $type $key" "$KNOWN" && return 0
	{ grep -sv '^pc-door ' "$KNOWN" || true; printf 'pc-door %s %s\n' "$type" "$key"; } > "$KNOWN.new" \
		&& mv "$KNOWN.new" "$KNOWN"
}

came_up() {   # 1 when its disk asked for the PIN here
	learn_door 9>&- &
	[[ -e "$OFF_NOW" ]] || return 0
	if (( $1 )); then mv "$OFF_NOW" "$OFF_WORKS"; else rm -f "$OFF_NOW"; fi
}

	# Ai - wake ends with 0 when the PC is on, 3 when its disk asks for the
	#      PIN, 1 without an answer, and SSH with 255 when the Pi is not there
	#      a wrong PIN or a stuck start brings the question back, so this goes
	#      round a few times
bring_up() {
	local rc asked=0 _
	if answers quick; then came_up 0; return 0; fi
	say "The PC does not answer, so the Pi at home wakes it."
	for _ in 1 2 3 4 5; do
		rc=0
		go pi wake < /dev/null 2>&1 | letters || rc=$?
		case "$rc" in
			0)
				say "The PC is on. Waiting for its Tailscale."
				if wait_for_it 45; then came_up "$asked"; return 0; fi ;;
			3)
				asked=1
				quiet
				say "Its disk asks for your PIN. Nothing you type shows, or only stars."
				go pc-door || true
				loud
				say "Looking whether the disk opened."
				if wait_for_it 100; then came_up 1; return 0; fi ;;
			255)
				die "The Pi at home does not answer either. Most often the internet at home is down, or the Pi has no power." ;;
			*)
				die "The PC gave no sign of life. If it was shut down, it may have no power at the socket." ;;
		esac
	done
	die "The PC is reachable at home but does not come up. Try  pc  again in a few minutes."
}


#    Using it


	# Ai - OPEN: the PC could not lock itself when you left, so only a new start
	#      closes it
OPEN=0
stream() {
	local ip said rc=0 end
	if [[ "$WAY" != pc ]]; then
		say "The PC is on. Its Tailscale takes a little longer."
		end=$(( SECONDS + ${PC_PATIENCE:-120} ))
		until answers quick || (( SECONDS >= end )); do sleep 3; done
		[[ "$WAY" == pc ]] || die "The PC runs, but its Tailscale does not, so its screen can't come here. A terminal does:  pc shell"
	fi
	ip="$(at "$(< "$CONF/pc.name")")"
	[[ -n "$ip" ]] || die "The tailnet has no address for the PC. Look at:  tailscale status"
	say "The PC locks and gets its screen ready."
	said="$(go pc remote away < /dev/null 2>&1 | letters)" || die "The PC did not open its screen for you. It says:
  $(tail -n 3 <<< "$said")"
	say "Its screen opens here now, locked. Type your PIN there.
  For touch: Ctrl Alt Shift M, and again for games.
  To leave: Ctrl Alt Shift Q. The PC stays on, unless you shut it down then."
	flatpak run "$MOONLIGHT" stream "$ip" Desktop > /dev/null 2>&1 9>&- || rc=$?
	(( rc == 0 )) || say "Moonlight ended with a fault. If it has never met this PC:  pc setup, at home, does that."
	say "Closing the PC's door again."
	rc=0
	said="$(go pc remote off < /dev/null 2>&1 | letters)" || rc=$?
	case "$rc" in
		0) ;;
		255) WAY=""; say "The PC did not answer. It locks by itself within 2 minutes and closes within 15." ;;
		*) OPEN=1; say "$(tail -n 1 <<< "$said")" ;;
	esac
}

rest() {   # suspend, reboot or poweroff
	go "$WAY" systemctl "$1" < /dev/null
}

untried() { say "Nobody has tried yet whether the Pi can start this PC from off. Do that while you are at home."; }

shut_down() {
	learn_door || true
	rest poweroff || { say "The PC did not say that it shuts down. Look with:  pc off"; return 1; }
	: > "$OFF_NOW"
	say "It shuts down. Type  pc  to start it again."
}

	# Ai - a PC that is on its way down still answers for a while; it is up again
	#      only when it answers with another start's number
restart_it() {
	local was now end
	learn_door || true
	was="$(this_start)"
	rest reboot || die "The PC did not start again."
	say "It starts again. That takes a minute or two."
	end=$(( SECONDS + 120 ))
	while (( SECONDS < end )); do
		sleep 3
		now="$(this_start)"
		[[ -n "$now" && "$now" == "$was" ]] || break
	done
	bring_up && say "The PC is up."
}

this_start() { go "$WAY" cat /proc/sys/kernel/random/boot_id < /dev/null 2> /dev/null; }


#    Setup


	# Ai - your own machines that are on the tailnet now, by name, no phones
peers() {
	tailscale status --json 2> /dev/null \
		| jq -r '.Peer[]? | select(.OS == "linux" and .Online) | .DNSName | split(".")[0] | select(test("^[a-z0-9-]+$"))' | sort -u
}

pick() {   # question, names; prints the one chosen
	local q=$1 n i=1; shift
	for n in "$@"; do printf '    %d  %s\n' "$i" "$n" >&2; i=$(( i + 1 )); done
	while true; do
		read -rp "  $q " n || return 1
		[[ "$n" =~ ^[0-9]+$ ]] && (( n >= 1 && n <= $# )) && { printf '%s' "${!n}"; return 0; }
		printf '  Type one of the numbers.\n' >&2
	done
}

	# Ai - BatchMode: SSH itself never asks anything here, not even the login on
	#      the Pi on the way to the PC. Without it a Pi in the wrong hands could
	#      refuse the key and ask "PIN:" in its own words, and get it (found in
	#      review, 25 December 2026). The disk's question is not SSH's: it comes
	#      through, locked, from the PC itself
	#      the two roads that lead through the Pi get 30 seconds for all of it,
	#      first in the file, since SSH takes the first value it finds
write_conf() {   # the PC's name, your name there, the Pi's name or nothing
	mkdir -p "$CONF"
	chmod 700 "$CONF"
	printf '%s\n' "$1" > "$CONF/pc.name"
	cat > "$SSH_CONF" << EOF
# written by: pc setup
Host pc-door pc-by-pi
	ConnectTimeout 30

Host *
	BatchMode yes
	IdentityFile $KEY
	IdentitiesOnly yes
	UserKnownHostsFile $KNOWN
	StrictHostKeyChecking yes
	ConnectTimeout 6
	ServerAliveInterval 5
	ServerAliveCountMax 6
	LogLevel ERROR

Host pc
	User $2
	HostKeyAlias pc
	ProxyCommand sh -c 'exec tailscale nc "\$(tailscale ip -4 $1)" 22'

Host pi
	User pi
	HostKeyAlias pi
	ProxyCommand sh -c 'exec tailscale nc "\$(tailscale ip -4 ${3:-pi})" 22'

Host pc-by-pi
	User $2
	HostKeyAlias pc
	ProxyCommand ssh -F $SSH_CONF pi ssh 2>/dev/null

Host pc-door
	User root
	HostKeyAlias pc-door
	RequestTTY force
	ProxyCommand ssh -F $SSH_CONF pi door 2>/dev/null
EOF
	chmod 600 "$SSH_CONF"
}

	# Ai - a key of its own for the way home: no passphrase, since pc has to
	#      work by itself; it lies on this laptop's locked disk, and a lost
	#      laptop is thrown off the tailnet from your phone
	#      its public half is a file in plain sight, to carry over on a stick;
	#      that half is no secret
make_key() {
	mkdir -p "$CONF"
	chmod 700 "$CONF"
	if [[ ! -f "$KEY" ]]; then
		ssh-keygen -q -t ed25519 -N '' -C '' -f "$KEY" || die "The key could not be made."
	fi
	install -m 644 "$KEY.pub" "$CARRY"
}

bring_it() {
	local key
	read -r _ key _ < "$KEY.pub"
	printf '  Copy the file  %s  from your home folder onto a stick.\n' "${CARRY##*/}"
	printf '  Plug it into the PC, open it there once in Files, then on the PC:\n\n    rebuild --only 36-away\n\n'
	printf '  It asks whether to let this laptop in. Its key ends in  %s\n\n' "${key: -6}"
}

	# Ai - Moonlight shows four digits, and Sunshine takes them only on its own
	#      page on the PC, so this once somebody sits there; "remote pair" opens
	#      that page
	#      Moonlight gets the address, since the PC's name leads nowhere here
paired() { flatpak run "$MOONLIGHT" list "$1" > /dev/null 2>&1; }

meet() {
	local ip said pin
	ip="$(at "$(< "$CONF/pc.name")")"
	[[ -n "$ip" ]] || return 0
	if ! flatpak info "$MOONLIGHT" > /dev/null 2>&1; then
		say "Moonlight is not on this laptop, so the PC's screen can't come here. It comes with:  rebuild --only 60-uprefs"
		return 0
	fi
	if ! said="$(go pc remote pair < /dev/null 2>&1 | letters)"; then
		say "There will be a terminal from away, but no picture yet. The PC says:
  $(tail -n 1 <<< "$said")"
		return 0
	fi
	if paired "$ip"; then
		say "Moonlight knows the PC already."
	else
		say "Moonlight gets to know the PC. Its window opens and closes by itself."
			# Ai - both ends get the same four digits from here: this road to
			#      the PC is already safe, so nobody has to carry them over
		pin="$(shuf -i 1000-9999 -n 1)"
		go pc remote pair "$pin" < /dev/null 2> /dev/null | {
			while read -r line; do
				if [[ "$line" == ready ]]; then
					timeout -k 2 70 flatpak run --die-with-parent "$MOONLIGHT" pair "$ip" --pin "$pin" > /dev/null 2>&1 &
				fi
			done
				# Ai - it stays open after that; asked nicely, it writes down
				#      what it learned before it goes
			pkill -xf "moonlight pair $ip --pin $pin" || true
			wait
		} || true
		if paired "$ip"; then
			say "Moonlight and the PC know each other now."
		else
			say "Moonlight and the PC don't know each other yet. To try again:  pc setup"
		fi
	fi
	go pc remote off < /dev/null > /dev/null 2>&1 || true
}

	# Ai - a setup that does not come to its end leaves what worked before: you
	#      may be far from home when you try
set_aside() { local f; for f in "$SSH_CONF" "$KNOWN" "$CONF/pc.name"; do rm -f "$f.was"; [[ ! -f "$f" ]] || mv "$f" "$f.was"; done; }
put_back() { local f; for f in "$SSH_CONF" "$KNOWN" "$CONF/pc.name"; do rm -f "$f"; [[ ! -f "$f.was" ]] || mv "$f.was" "$f"; done; }

setup() {
	local -a all
	local pc me pi=''
	command -v tailscale > /dev/null || die "Tailscale comes first:  rebuild --only 35-tailnet"
	tailscale status > /dev/null 2>&1 || die "Tailscale is off here. Start it with:  sudo tailscale up"
	mapfile -t all < <(peers)
	(( ${#all[@]} > 0 )) || die "No other computer is on your tailnet yet. On the PC:  rebuild --only 35-tailnet"

	[[ -f "$KEY" ]] || make_key

	say "Which one is the PC?"
	pc="$(pick "Its number:" "${all[@]}")" || die "Nothing changed."
	read -rp "  Your name there [$USER]: " me || die "Nothing changed."
	me="${me:-$USER}"
	[[ "$me" =~ ^[a-z_][a-z0-9_-]*$ ]] || die "That is not a user name."
		# Ai - a Pi whose card was written again may be called pi-1
	pi="$(printf '%s\n' "${all[@]}" | grep -xE 'pi(-[0-9]+)?' | tail -n 1 || true)"

		# Ai - Tailscale has made sure these two are who they say, so the first
		#      look at their keys can be trusted; from then on they must match
	set_aside
	trap put_back EXIT
	write_conf "$pc" "$me" "$pi"
	: > "$KNOWN"
	go -o StrictHostKeyChecking=accept-new pc true < /dev/null \
		|| { make_key; say "The PC does not let this laptop in. Is it on? If it is, it needs this laptop's key."; bring_it; exit 1; }
	trap - EXIT
	rm -f "$CARRY" "$CONF"/*.was
	say "The PC lets you in."

	if learn_door; then
		say "Its door for the PIN is known here."
	else
		say "The PC has no door for the PIN yet. On the PC:  rebuild --only 36-away, then here:  pc setup"
	fi

	if [[ -z "$pi" ]]; then
		say "No Pi on your tailnet yet, so the PC can't be woken; while it is on you reach it."
	elif go -o StrictHostKeyChecking=accept-new pi wake < /dev/null 2>&1 | letters; then
		say "The Pi reaches the PC."
	else
		say "The Pi does not let this laptop in, or did not find the PC. Its card is made with:  bash ~/rebuild/scripts/pi.sh write"
	fi
	meet
	say "Done. Type  pc  to use the PC from here.
  Try it at home first: with the PC asleep, shut down, and after its plug was out."
}


#    Main


case "${1:-}" in
	"")
		need_setup; trap hold EXIT
			# Ai - one at a time: the end of the first would switch off the second
		exec 9> "$CONF/running"
		flock -n 9 || die "pc is still open in another window here. Leave that one first: Ctrl Alt Shift Q."
		bring_up && stream
		if (( OPEN )); then
			if yes "Start it again now? Then its disk asks for the PIN."; then rest reboot && say "It starts again. Type  pc  to use it."; fi
		elif [[ -n "$WAY" ]]; then
				# Ai - asked by you, 31 December 2026: off instead of sleep. Enter
				#      keeps it on, so leaving alone never turns it off
			[[ -e "$OFF_WORKS" ]] || untried
			if surely "Shut the PC down?"; then shut_down; else say "The PC stays on, locked."; fi
		fi ;;
	shell)   need_setup; bring_up && go -t "$WAY" ;;
	sleep)   need_setup; answers || die "The PC does not answer; it may sleep already."; rest suspend && say "It sleeps." ;;
	restart) need_setup; answers || die "The PC does not answer."; restart_it ;;
	off)
		need_setup; answers || die "The PC does not answer; it may be off already."
		if [[ -e "$OFF_WORKS" ]]; then
			say "Only the Pi can start it again from away."
		else
			untried
		fi
		if yes "Shut it down?"; then shut_down; fi ;;
	key)     make_key; printf '\n'; bring_it; printf '  After that, with the PC on, here:  pc setup\n\n' ;;
	setup)   setup ;;
	-h|--help|help) usage ;;
	*)       usage >&2; exit 2 ;;
esac
