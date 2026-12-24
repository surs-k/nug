#!/usr/bin/env bats
	# Ai - what backup says about the copies, what btrbk is told to copy, and
	#      the numbers of kept files after a reinstall; btrbk's log and the
	#      notes are stand-ins

setup() {
	HERE="$BATS_TEST_DIRNAME/.."
	export BACKUP_STATE="$BATS_TEST_TMPDIR/state" BACKUP_LOG="$BATS_TEST_TMPDIR/btrbk.log"
	export XDG_STATE_HOME="$BATS_TEST_TMPDIR/told" XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run"
	mkdir -p "$BACKUP_STATE" "$XDG_RUNTIME_DIR" "$BATS_TEST_TMPDIR/bin"
	printf '#!/bin/sh\necho inactive\n' > "$BATS_TEST_TMPDIR/bin/systemctl"
	printf '#!/bin/sh\necho "$@" >> "%s"\n' "$BATS_TEST_TMPDIR/shown" > "$BATS_TEST_TMPDIR/bin/notify-send"
	chmod +x "$BATS_TEST_TMPDIR/bin/"*
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
	NOW="$(date +%s)"
	T="$(date -d "@$(( NOW - 7200 ))" +%Y%m%dT%H%M)"
	cat > "$BACKUP_LOG" <<-LOG
		x send-receive success /mnt/backup/@home.20260101T0000 /mnt/data-root/.btrbk/@home.20260101T0000 - -
		x send-receive success /mnt/backup/@home.$T /mnt/data-root/.btrbk/@home.$T - -
		x send-receive starting /mnt/backup/@ai.$T /mnt/data-root/.btrbk/@ai.$T - -
		x send-receive ERROR /mnt/backup/@ai.$T /mnt/data-root/.btrbk/@ai.$T - -
	LOG
}

@test "only copies that arrived whole count, and the newest of them" {
	run bash "$HERE/scripts/backup.sh" areas
	[ "${#lines[@]}" -eq 1 ]
	[[ "${lines[0]}" =~ ^"Your files|"7[12][0-9][0-9]$ ]]
}

@test "health: quiet after a good night, says so after a bad or a missing one" {
	echo "$NOW ok" > "$BACKUP_STATE/last"
	[ -z "$(bash "$HERE/scripts/backup.sh" health)" ]
	echo "$NOW failed" > "$BACKUP_STATE/last"
	[[ "$(bash "$HERE/scripts/backup.sh" health)" == *"did not finish"* ]]
	echo "$(( NOW - 5 * 86400 )) ok" > "$BACKUP_STATE/last"
	[[ "$(bash "$HERE/scripts/backup.sh" health)" == *"no copy for 5 days"* ]]
}

@test "health: without a note, btrbk's own last word counts" {
	echo "$(date -Iseconds) finished partial - - - -" >> "$BACKUP_LOG"
	[[ "$(bash "$HERE/scripts/backup.sh" health)" == *"did not finish"* ]]
	echo "$(date -Iseconds) finished success - - - -" >> "$BACKUP_LOG"
	[ -z "$(bash "$HERE/scripts/backup.sh" health)" ]
}

@test "health: the unplugged drive is asked for after 30 days, not before" {
	echo "$NOW ok" > "$BACKUP_STATE/last"
	echo "$(( NOW - 29 * 86400 )) ok" > "$BACKUP_STATE/outside-ok"
	[ -z "$(bash "$HERE/scripts/backup.sh" health)" ]
	echo "$(( NOW - 31 * 86400 )) ok" > "$BACKUP_STATE/outside-ok"
	[[ "$(bash "$HERE/scripts/backup.sh" health)" == *"31 days ago"* ]]
}

@test "health: the monthly test speaks when it failed or stopped running" {
	echo "$NOW ok" > "$BACKUP_STATE/last"
	echo "$NOW ok" > "$BACKUP_STATE/check"
	[ -z "$(bash "$HERE/scripts/backup.sh" health)" ]
	echo "$(( NOW - 46 * 86400 )) ok" > "$BACKUP_STATE/check"
	[[ "$(bash "$HERE/scripts/backup.sh" health)" == *"last tested 46 days ago"* ]]
	echo "$NOW failed" > "$BACKUP_STATE/check"
	[[ "$(bash "$HERE/scripts/backup.sh" health)" == *"could not read your files back"* ]]
	bash "$HERE/scripts/backup.sh" tell
	bash "$HERE/scripts/backup.sh" tell
	[ "$(grep -c "backup test failed" "$BATS_TEST_TMPDIR/shown")" -eq 1 ]
}

@test "a bad night is said once, a good one only when you asked" {
	echo "$NOW ok" > "$BACKUP_STATE/last"
	bash "$HERE/scripts/backup.sh" tell
	[ ! -e "$BATS_TEST_TMPDIR/shown" ]
	echo "$(( NOW + 1 )) failed" > "$BACKUP_STATE/last"
	bash "$HERE/scripts/backup.sh" tell
	bash "$HERE/scripts/backup.sh" tell
	[ "$(grep -c 'did not finish' "$BATS_TEST_TMPDIR/shown")" -eq 1 ]
	touch "$XDG_RUNTIME_DIR/rebuild-backup-asked"
	echo "$(( NOW + 2 )) ok" > "$BACKUP_STATE/last"
	bash "$HERE/scripts/backup.sh" tell
	grep -q 'Backup done' "$BATS_TEST_TMPDIR/shown"
	[ ! -e "$XDG_RUNTIME_DIR/rebuild-backup-asked" ]
}

@test "btrbk copies the system only where there is a second drive, and always the newest" {
	# shellcheck disable=SC1090
	source <(sed -n '/^btrbk_conf() {/,/^}/p' "$HERE/scripts/00-lib.sh")
	run btrbk_conf yes @home @services
	[[ "$output" == *"target_preserve_min        latest"* ]]
	[[ "$output" == *"volume /mnt/system-root"* ]]
	[ "$(grep -c 'target /mnt/backup' <<< "$output")" -eq 2 ]
	[[ "$output" == *"subvolume @services"* ]]
	run btrbk_conf no @home
	[[ "$output" != *"target /mnt/backup"* && "$output" != *system-root* ]]
}

@test "kept files get the new account's numbers, others keep theirs" {
	run python3 -I - "$HERE/scripts/renumber.py" <<-'PY'
	import importlib.util, sys
	s = importlib.util.spec_from_file_location("r", sys.argv[1]); r = importlib.util.module_from_spec(s); s.loader.exec_module(r)
	f = lambda n: r.new_id(n, 954, 165536, 952, 231072)
	assert f(954) == 952 and f(165536) == 231072 and f(166512) == 232048 and f(231071) == 296607
	assert f(0) == 0 and f(1000) == 1000 and f(231072) == 231072
	PY
	[ "$status" -eq 0 ]
}

@test "a place is added once, and the ones that are there stay" {
	F="$BATS_TEST_TMPDIR/places.xbel"
	printf '<?xml version="1.0"?><xbel><bookmark href="file:///home/x"><title>Home</title></bookmark></xbel>' > "$F"
	python3 -I "$HERE/scripts/places.py" "$F" "file:///mnt/backup|Backup drive|drive-harddisk"
	python3 -I "$HERE/scripts/places.py" "$F" "file:///mnt/backup|Backup drive|drive-harddisk"
	[ "$(grep -o '<bookmark ' "$F" | wc -l)" -eq 2 ]
	grep -q '<title>Home</title>' "$F"
}
