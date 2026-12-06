#!/usr/bin/env bash

	# Ai - rewind-check
	#      is the newest rewind point in the boot menu? quiet when it is
	#      runs as root after every update and once a day, 50-bkp-net installs
	#      it as /usr/local/bin/rewind-check with its hook, timer and notice
	#      a missing entry leaves a note in /run/rewind-check/missing, and your
	#      own desktop session turns that note into a notification

set -uo pipefail

MENU=/boot/limine.conf
NOTE_DIR=/run/rewind-check
NOTE="$NOTE_DIR/missing"
WAIT=${REWIND_WAIT:-90}

newest_point() {
	snapper -c root --csvout list --columns number,date 2> /dev/null \
		| awk -F, 'NR > 1 && $1 ~ /^[0-9]+$/ && $1 != 0 { n = $1; d = $2 } END { if (n) print n "," d }'
}

	# Ai - snapshot entries are three slashes deep and start with their number
in_menu() {
	grep -Eq "^[[:space:]]*///$1([^0-9]|$)" "$MENU"
}

mkdir -p "$NOTE_DIR"
chmod 755 "$NOTE_DIR"

	# Ai - rewind-check --test-notice shows the notification once, so you can
	#      see what it looks like, and touches nothing in the boot menu
if [[ "${1:-}" == --test-notice ]]; then
	printf 'This is a test. Your rewind points are fine.\n' > "$NOTE.tmp"
	chmod 644 "$NOTE.tmp"
	mv -f "$NOTE.tmp" "$NOTE"
	sleep 10
	rm -f "$NOTE"
	exit 0
fi

point="$(newest_point)"

if [[ -z "$point" ]]; then
	printf 'rewind-check: no rewind points to look for\n'
	rm -f "$NOTE"
	exit 0
fi

num="${point%%,*}"
when="${point#*,}"

	# Ai - the sync watcher adds the entry a few seconds after the snapshot,
	#      so a check right after an update waits for it before warning
for (( i = 0; i < WAIT; i += 5 )); do
	if in_menu "$num"; then
		printf 'rewind-check: newest rewind point %s is in the boot menu\n' "$num"
		rm -f "$NOTE"
		exit 0
	fi
	sleep 5
done

printf 'rewind-check: newest rewind point %s (%s) is missing from the boot menu\n' "$num" "$when" >&2

	# Ai - written whole and then moved into place, so the notice reads a
	#      finished file, and a fresh write each time shows the notice again
printf 'Rewind point %s from %s is not in the boot menu. Run: sudo limine-snapper-sync\n' \
	"$num" "$when" > "$NOTE.tmp"
chmod 644 "$NOTE.tmp"
mv -f "$NOTE.tmp" "$NOTE"

exit 1
