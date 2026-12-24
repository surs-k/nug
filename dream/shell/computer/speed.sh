#!/bin/bash
# How fast the internet is: download, upload and delay, over the connection you use
# now, so through the VPN when it is on. Started by core/Speed.qml, only when you ask
# for it. It says what it finds as lines of JSON: speeds in kbit/s, the delay in ms.
export LC_ALL=C
site=https://speed.cloudflare.com
say() { printf '%s\n' "$1"; }
stop() { say "{\"trouble\":\"$1\"}"; exit 0; }
exec {nap}<> <(:)
nap() { read -rt "$1" -u $nap; }                         # waits without starting a program
now() { t=${EPOCHREALTIME/[.,]/}; }

curl=0 zero=''
over() { trap '' TERM INT HUP; ((curl)) && kill $curl 2>/dev/null; [[ $zero ]] && rm -f "$zero"; }
trap 'exit 1' TERM INT HUP
trap over EXIT

# Six connections at once, some seconds long, so one slow one does not count for the
# whole. What gets through is read four times a second from Linux's own count of the
# program. The first second and a half, when a connection is still finding its speed, is
# left out, and what came in the rest of the time is the answer.
# measure down|up COUNTER SECONDS MEGABYTES ARGUMENTS...
measure() {
	local name=$1 count=$2 most=$(($3 * 1000000)) room=$(($4 * 1000000)) begun code n i pipe io=0 times=() bytes=() from0=-1
	shift 4; speed='' why=''
	exec {pipe}< <(exec curl -sf --http1.1 --parallel --parallel-immediate --parallel-max 6 --connect-timeout 6 -o /dev/null -w '%{stderr}%{http_code}\n' "$@" 2>&1)
	curl=$!; now; begun=$t
	while nap 0.25; [[ -r /proc/$curl/io ]]; do
		now; n=0
		while read -r code n; do [[ $code == "$count:" ]] && break; done < /proc/$curl/io 2>/dev/null
		((n < io)) && break; io=$n
		if ((io < 1000000)); then                             # nothing yet: it waits for the test server
			((${#times[@]} == 0 && t - begun > 8000000)) && break
			continue
		fi
		((${#times[@]})) || begun=$t
		times+=("$t") bytes+=("$io"); i=$((${#times[@]} - 1)); n=$((i > 4 ? i - 4 : 0))
		((i)) && say "{\"live\":$(((io - bytes[n]) * 8000 / (t - times[n]))),\"part\":\"$name\",\"way\":$(((t - begun) * 100 / most > 100 ? 100 : (t - begun) * 100 / most))}"
		((from0 < 0 && t - begun >= 1500000)) && from0=$i
		((t - begun > most || io > room)) && break
	done
	((curl)) && kill $curl 2>/dev/null; curl=0
	while read -rt 0.2 -u $pipe code; do [[ $code == 4[02][39] ]] && why=refused; done
	exec {pipe}<&-
	# a very fast line is done before the start is over: then its last second counts
	i=$((${#times[@]} - 1)); ((from0 < 0 || from0 > i - 3)) && from0=$((i - 4))
	if ((from0 >= 0)) && [[ ! $why ]]; then speed=$(((bytes[i] - bytes[from0]) * 8000 / (times[i] - times[from0]))); return 0; fi
	why=${why:-silent}; return 1
}

# OpenSnitch asks you before curl may reach a new place, and holds it until you answer.
# So the first try has a lot of time, and after a moment it says what it waits for
held=''
curl -so /dev/null -m 60 --connect-timeout 60 -r 0-0 "$site/" & curl=$!
for ((i = 0; i < 260; i++)); do
	[[ -r /proc/$curl/io ]] || break
	((i == 10)) && pidof -q opensnitchd && { held=held; say '{"waiting":true}'; }
	nap 0.25
done
wait $curl || { curl=0; stop "${held:-offline}"; }
curl=0; say '{"waiting":false}'

# how long a small thing takes there and back: from the first word of a new connection to
# the answer. Asked of curl too, so there is one program to allow, not two
delay=$(curl -s --http1.1 -m 5 -r 0-0 -H 'Connection: close' -w '%{stderr}%{time_connect} %{time_namelookup}\n' -o /dev/null "$site/?n=[1-5]" 2>&1 |
	awk 'NF == 2 && $1 > $2 { print ($1 - $2) * 1000 }' | sort -n | awk '{ d[NR] = $1 } END { if (NR) printf "%.0f", d[int((NR + 1) / 2)] }')

measure down wchar 5 300 "$site/__down?bytes=25000000&n=[1-60]" || stop "$why"
say "{\"part\":\"down\",\"speed\":$speed${delay:+,\"delay\":$delay}}"

	# Ai - nothing of yours is sent: the file is a hole, it holds only zeros
zero=$(mktemp -p "${XDG_RUNTIME_DIR:-/tmp}" dream-speed.XXXXXX) || stop silent
truncate -s 25M "$zero" || stop silent
send=(); for n in {1..40}; do send+=(-T "$zero" "$site/__up?n=$n"); done
if measure up rchar 4 150 -X POST -H 'Expect:' "${send[@]}"; then say "{\"part\":\"up\",\"speed\":$speed}"; fi
say '{"done":true}'
