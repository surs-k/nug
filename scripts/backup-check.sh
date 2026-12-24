#!/usr/bin/env bash
	# Ai - backup-check: proves the newest home copy on the backup drive
	#      reads back the same as your files, without copying anything out
	#
	#      sudo backup-check            on an installed system
	#      sudo bash ~/rebuild/scripts/backup-check.sh   on today's PC
	#
	#      it picks files that have not changed since that copy was made, by
	#      the time the file system itself keeps (ctime, which no copy tool
	#      can set back), so a file edited today is not a false alarm
	#      it compares their checksums and prints counts only, never names
set -uo pipefail

BACKUP="${BACKUP_DIR:-/mnt/backup}"
LIVE="${LIVE_HOME:-/home}"
FILES="${CHECK_FILES:-20}"

line() { printf '  %-5s %s\n' "$1" "$2"; }

if [[ $EUID != 0 && -z "${BACKUP_DIR:-}" ]]; then
	exec sudo "$0" "$@"
fi

	# Ai - how it went is written down, for the health check and a notification;
	#      a stand-in folder in a test leaves no note
	#      stopped halfway it leaves none either, that says nothing
how=failed
trap 'how=""; exit 143' INT TERM HUP
trap '[[ -z "$how" || -n "${BACKUP_DIR:-}" || ! -x /usr/local/bin/backup ]] || /usr/local/bin/backup record check "$how"' EXIT

	# Ai - the drive mounts itself when it is opened, and locks again after
ls "$BACKUP" > /dev/null 2>&1
if [[ -z "${BACKUP_DIR:-}" ]] && ! findmnt -n "$BACKUP" > /dev/null; then
	line look "No backup drive at $BACKUP"
	exit 1
fi

	# Ai - btrbk names each copy after its subvolume and the time it was
	#      taken: @home.YYYYMMDDTHHMM
newest="$(find "$BACKUP" -maxdepth 1 -name '@home.[0-9]*T[0-9]*' -printf '%f\n' 2> /dev/null | sort | tail -n1)"
if [[ -z "$newest" ]]; then
	line look "No home copy on the backup drive"
	exit 1
fi
stamp="${newest#@home.}"
taken="$(date -d "${stamp:0:4}-${stamp:4:2}-${stamp:6:2} ${stamp:9:2}:${stamp:11:2}" +%s 2> /dev/null || true)"
[[ -n "$taken" ]] || { line look "Could not read the time of copy $newest"; exit 1; }
age_h=$(( ($(date +%s) - taken) / 3600 ))
if (( age_h > 48 )); then
	line look "The newest home copy is $(( age_h / 24 )) days old"
else
	line ok "The newest home copy is $age_h hours old"
fi

	# Ai - btrbk keeps the same moment on the system's disk as well; compared with
	#      that, a file you renamed, changed or deleted since can't look lost
older=(! -newerct "@$(( taken - 120 ))")
SNAP="${SNAP_DIR-/mnt/data-root/.btrbk}"
if [[ -n "$SNAP" && -d "$SNAP/$newest" ]]; then
	LIVE="$SNAP/$newest"
	older=()
fi

	# Ai - without it, against your files as they are now:
	#      a sample of files two minutes older than the copy, whose time is
	#      to the minute, not empty
	#      and under 64 MB so the check stays quick; each one has to be in the
	#      copy with the same checksum
same=0 differ=0 missing=0 n=0
while IFS= read -r -d '' f; do
	rel="${f#"$LIVE"/}"
	copy="$BACKUP/$newest/$rel"
	n=$(( n + 1 ))
	if [[ ! -f "$copy" ]]; then
		missing=$(( missing + 1 ))
	elif [[ "$(b2sum < "$f")" == "$(b2sum < "$copy")" ]]; then
		same=$(( same + 1 ))
	else
		differ=$(( differ + 1 ))
	fi
done < <(find "$LIVE" -xdev -type f -size +0 -size -64M "${older[@]}" -print0 2> /dev/null \
	| shuf -z -n "$FILES")

if (( n == 0 )); then
	line look "No files old enough to compare"
	exit 1
elif (( same == n )); then
	line ok "$same of $n files read back the same from the copy"
	how=ok
	exit 0
else
	line look "$same of $n read back the same; $differ differ, $missing missing from the copy"
	exit 1
fi
