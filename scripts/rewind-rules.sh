#!/usr/bin/env bash

	# Ai - rewind-rules
	#      gives each new rewind point you make the number cleanup rule, so the
	#      oldest go by themselves: 10 kept for the system, 20 to 40 for home
	#      Btrfs Assistant's New makes one with no rule (snapper create -d, its
	#      Snapper.h), and snapper never deletes one without a rule
	#      runs as root a moment after a rewind point appears, and before
	#      snapper's daily cleanup; 50-bkp-net installs it as
	#      /usr/local/bin/rewind-rules with its watcher
	#      only points newer than the newest it has seen get the rule, so one
	#      you keep for good (Btrfs Assistant, right-click, Remove cleanup
	#      algorithm) stays kept
	#      a snapper plugin can't do this, snapper refuses to be called from
	#      its own plugins (man snapper, PLUGINS)

set -uo pipefail

STATE=${REWIND_RULES_STATE:-/var/lib/rewind-rules}
mkdir -p "$STATE"

for c in root home; do
	[[ -f "/etc/snapper/configs/$c" ]] || continue
	last="$(cat "$STATE/$c" 2> /dev/null)"
	newest="$last"
	list="$(snapper --iso --csvout -c "$c" list --columns number,type,cleanup,date 2> /dev/null)" || continue
	while IFS=, read -r n type cleanup date; do
		if [[ ! "$n" =~ ^[0-9]+$ ]] || (( n == 0 )); then continue; fi
		[[ "$date" > "$newest" ]] && newest="$date"
		[[ "$type" == single && -z "$cleanup" && "$date" > "$last" ]] || continue
		snapper -c "$c" modify -c number "$n" && printf '%s %s: kept among the newest, then deleted\n' "$c" "$n"
	done <<< "$list"
	printf '%s' "$newest" > "$STATE/$c"
done
