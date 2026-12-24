#!/usr/bin/env bash
	# Ai - backup: your copies, in one command
	#
	#      backup          how old each copy is
	#      backup now      make a copy now
	#      backup check    compare 20 of your files with their copy
	#      backup drive    set up a drive that you unplug, or renew it
	#
	#      btrbk makes the copies, every night and when you say now; this
	#      only starts it, says how it went, and never touches a copy itself
	#      record, tell and plugged are for systemd, see 50-bkp-net.sh
set -uo pipefail

STATE="${BACKUP_STATE:-/var/lib/rebuild-backup}"
LOG="${BACKUP_LOG:-/var/log/btrbk.log}"
LIB="${BACKUP_LIB:-/usr/local/lib/rebuild}"
RUNDIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"
OUTSIDE_DAYS=30

say() { printf '  %s\n' "$*"; }


#    Read


	# Ai - the newest copy of each area that arrived whole, from btrbk's own
	#      log, so asking never wakes the backup drive
	#      one line per area: its name, and the time btrbk gave the copy
	#      $1 is where the copies went, /mnt/backup unless said otherwise
newest_copies() {
	awk -v at="${1:-/mnt/backup}/" '
		$2 == "send-receive" && $3 == "success" && index($4, at) == 1 {
			name = substr($4, length(at) + 1)
			if (match(name, /\.[0-9]+T[0-9]+(_[0-9]+)?$/) == 0) next
			stamp = substr(name, RSTART + 1, 13)
			area = substr(name, 1, RSTART - 1)
			if (stamp > seen[area]) seen[area] = stamp
		}
		END { for (a in seen) print a, seen[a] }' "$LOG" 2> /dev/null | sort
}

	# Ai - btrbk's YYYYMMDDTHHMM as seconds
stamp_s() { date -d "${1:0:4}-${1:4:2}-${1:6:2} ${1:9:2}:${1:11:2}" +%s 2> /dev/null; }

age_words() {
	local s=$1
	if (( s < 120 )); then printf 'just now'
	elif (( s < 7200 )); then printf '%d minutes ago' $(( s / 60 ))
	elif (( s < 172800 )); then printf '%d hours ago' $(( s / 3600 ))
	else printf '%d days ago' $(( s / 86400 )); fi
}

area_name() {
	case "$1" in
		@home)     printf 'Your files' ;;
		@ai)       printf 'AI models' ;;
		@docker)   printf 'Docker' ;;
		@vms)      printf 'VMs' ;;
		modding)   printf 'Mods' ;;
		@services) printf 'Search and Odysseus' ;;
		@)         printf 'The system' ;;
		*)         printf '%s' "$1" ;;
	esac
}

	# Ai - how the last run ended, for you, the health check and the report:
	#      ok, failed or running, and when; nothing when none was noted yet
	#      from before this file existed, btrbk's log says it
last_run() {
	local when how
	if [[ -s "$STATE/last" ]]; then
		cat "$STATE/last"
		return
	fi
	read -r when how < <(awk '$2 == "finished" { w = $1; h = $3 } END { print w, h }' "$LOG" 2> /dev/null)
	[[ -n "${how:-}" ]] || return 0
	[[ "$how" == success ]] && how=ok || how=failed
	printf '%s %s\n' "$(date -d "$when" +%s 2> /dev/null || echo 0)" "$how"
}


#    Commands


cmd_status() {
	local area stamp when how now any=0
	now="$(date +%s)"
	printf '\n'
	while read -r area stamp; do
		any=1
		printf '  %-20s %s\n' "$(area_name "$area")" "$(age_words $(( now - $(stamp_s "$stamp") )))"
	done < <(newest_copies)
	(( any )) || say "No copy on the backup drive yet."
	read -r when how < <(last_run)
	case "${how:-}" in
		failed)  printf '\n'; say "The last run did not finish, $(age_words $(( now - when ))). Try: backup now" ;;
		running) printf '\n'; say "A copy is being made right now." ;;
	esac
	if [[ -s "$STATE/outside" ]]; then
		read -r when how < "$STATE/outside"
		printf '\n  %-20s %s\n' "The unplugged drive" "$(outside_words "$when" "$how" "$now")"
	fi
	printf '\n'
}

outside_words() {
	local when=$1 how=$2 now=$3
	case "$how" in
		ok)      printf '%s' "$(age_words $(( now - when )))" ;;
		running) printf 'copying, leave it plugged in' ;;
		new)     printf 'set up, no copy yet' ;;
		*)       printf 'the last copy did not finish, plug it in again' ;;
	esac
}

	# Ai - starts the same service the night does; a rule in polkit lets you
	#      start it without the admin password, and nothing else
cmd_now() {
	touch "$RUNDIR/rebuild-backup-asked"
	say "Copying. This can take a while, and you can keep working."
	if systemctl start --no-ask-password btrbk.service; then
		say "Done."
		cmd_status
	else
		say "It did not finish. What happened: journalctl -u btrbk.service -e"
		return 1
	fi
}


	# Ai - for the health check and the report: what is wrong, one line each,
	#      or nothing; a copy being made right now is never late
cmd_health() {
	local when how days now
	now="$(date +%s)"
	read -r when how < <(last_run)
	if [[ -z "${how:-}" ]]; then
		printf 'no copy was ever made, type: backup now\n'
	elif [[ "$(systemctl is-active btrbk.service 2> /dev/null)" != activating ]]; then
		if [[ "$how" != ok ]]; then
			printf 'the last copy did not finish, type: backup now\n'
		elif (( days = (now - when) / 86400, days > 2 )); then
			printf 'no copy for %d days, type: backup now\n' "$days"
		fi
	fi
	if [[ -s "$STATE/check" ]]; then
		read -r when how < "$STATE/check"
		if [[ "$how" != ok ]]; then
			printf 'the monthly test could not read your files back from the copy, type: backup check\n'
		elif (( days = (now - when) / 86400, days > 45 )); then
			printf 'the copy was last tested %d days ago, type: backup check\n' "$days"
		fi
	fi
	if [[ -s "$STATE/outside-ok" ]]; then
		read -r when _ < "$STATE/outside-ok"
		days=$(( (now - when) / 86400 ))
		(( days <= OUTSIDE_DAYS )) \
			|| printf 'the unplugged drive was last renewed %d days ago, plug it in\n' "$days"
	fi
}


#    Systemd


	# Ai - run as root when btrbk ends, however it ended: finished, stopped
	#      half way or never able to start; systemd says how in SERVICE_RESULT
cmd_record() {
	local how=failed
	case "${2:-${SERVICE_RESULT:-}}" in success|ok) how=ok ;; running) how=running ;; new) how=new ;; esac
	install -d -m 755 "$STATE"
	printf '%s %s\n' "$(date +%s)" "$how" > "$STATE/.$1"
	mv -f "$STATE/.$1" "$STATE/$1"
	[[ "$how" != ok ]] || cp "$STATE/$1" "$STATE/$1-ok"
}

	# Ai - run as you, whenever one of those notes changes and once at login,
	#      so a night that failed is said in the morning too; each note is
	#      said once, and a good night says nothing unless you asked for it
cmd_tell() {
	local f when how told="${XDG_STATE_HOME:-$HOME/.local/state}/rebuild-backup"
	mkdir -p "$told"
	for f in last outside check; do
		[[ -s "$STATE/$f" ]] || continue
		cmp -s "$STATE/$f" "$told/$f" && continue
		cp "$STATE/$f" "$told/$f"
		read -r when how < "$STATE/$f"
		case "$f:$how" in
			last:failed)
				notify -u critical "The backup did not finish" "Your files are fine. Open a terminal and type: backup now" ;;
			last:ok)
				[[ -e "$RUNDIR/rebuild-backup-asked" ]] && notify "Backup done" "Everything is on the backup drive." ;;
			check:failed)
				notify -u critical "The backup test failed" "Files could not be read back from the copy. Open a terminal and type: backup check" ;;
			outside:running) notify "Copying to the unplugged drive" "Leave it plugged in until I say so." ;;
			outside:ok)      notify "The copy is done" "The drive is locked. Unplug it and put it away." ;;
			outside:failed)  notify -u critical "The unplugged drive has no new copy" "Plug it out and in once more. What was on it is still there." ;;
		esac
		[[ "$f:$how" == last:running ]] || [[ "$f" != last ]] || rm -f "$RUNDIR/rebuild-backup-asked"
	done
	return 0
}
notify() { command -v notify-send > /dev/null && notify-send -a Backup -i drive-harddisk "$@"; }


if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	case "${1:-status}" in
		status)  cmd_status ;;
		now)     cmd_now ;;
		check)   exec /usr/local/bin/backup-check ;;
		drive)   exec bash "$LIB/outside.sh" drive ;;
		record)  cmd_record "${2:-last}" "${3:-}" ;;
		tell)    cmd_tell ;;
		plugged) exec bash "$LIB/outside.sh" plugged ;;
		areas)   # Ai - for the report: each area and the age of its copy in seconds
			while read -r area stamp; do
				printf '%s|%s\n' "$(area_name "$area")" "$(( $(date +%s) - $(stamp_s "$stamp") ))"
			done < <(newest_copies) ;;
		health)  cmd_health ;;
		*) sed -n '3,7s/^\t# \{0,1\} */  /p' "$0"; exit 1 ;;
	esac
fi
