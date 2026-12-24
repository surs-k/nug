#!/usr/bin/env bash

	# Ai - run-end
	#      takes away the OpenSnitch rules that let one run of rebuild download
	#      without asking, see run_guard in 00-lib.sh
	#      run_guard installs it as /usr/local/libexec/rebuild-run-end, root's
	#      own copy, and the unit that watches the run starts it when the run
	#      ends, however it ends
	#      OpenSnitch forgets a rule when it sees its file go; when its log
	#      does not say so it has stopped watching the folder (1.7.2 can, see
	#      os_settle), and it is started again so the rule is really gone

set -u

LOG="${OSLOG:-/var/log/opensnitchd.log}"
RULES="${OSRULES:-/etc/opensnitchd/rules}"

from="$(stat -c %s "$LOG" 2> /dev/null || echo 0)"
last=""

for name in 000-rebuild-run-docker 000-rebuild-run-here 000-rebuild-run; do
	[[ -e "$RULES/$name.json" ]] || continue
	rm -f "${RULES:?}/${name:?}.json"
	last="$name"
done

[[ -n "$last" ]] || exit 0
systemctl is-active --quiet opensnitchd || exit 0

for _ in 1 2 3 4 5 6 7 8; do
	if grep -qaF "Rule deleted $last.json" <<< "$(tail -c "+$(( from + 1 ))" "$LOG" 2> /dev/null | tr -d '\0')"; then
		exit 0
	fi
	sleep 0.25
done

exec systemctl --no-block try-restart opensnitchd
