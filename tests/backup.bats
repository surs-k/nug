#!/usr/bin/env bats
	# Ai - what backup says about the copies, what btrbk is told to copy, and
	#      the numbers of kept files after a reinstall; btrbk's log and the
	#      notes are stand-ins

bats_require_minimum_version 1.5.0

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

@test "a copy that was cut off, or is being made, does not stop the backup stage" {
	# shellcheck disable=SC1090
	source <(sed -n '/^copying() {/p;/^btrbk_reads() {/,/^}/p' "$HERE/scripts/50-bkp-net.sh")
		# shellcheck disable=SC2034  # the functions above say it
	SUDO=""
	mkdir -p "$BATS_TEST_TMPDIR/cut/in"
	cd "$BATS_TEST_TMPDIR/cut" || return 1
		# Ai - btrbk as it is: half of a copy is a fault to run, clean takes it away
	printf '%s\n' '#!/usr/bin/env bash' 'echo "$*" >> calls' \
		'case "$*" in *clean) rm -f half ;; *"-n run") [[ ! -e half ]] || exit 10 ;; esac' > in/btrbk
	printf '%s\n' '#!/usr/bin/env bash' 'cat state' > in/systemctl
	chmod +x in/*
	PATH="$PWD/in:$PATH"

	echo inactive > state; touch half
	run -10 btrbk -q -n run
	btrbk_reads

		# Ai - never tidied up while a copy is being made, that half is needed
	echo activating > state; touch half; : > calls
	btrbk_reads
	[ -e half ]
	run ! grep -q clean calls
}

@test "a stash deletes only its own install's older system copy" {
	local part hdd="$BATS_TEST_TMPDIR/hdd" d
	part="$(sed -n '/older copy goes only once the new one is whole/,/^\t\t\tdone </p' "$BATS_TEST_DIRNAME/../scripts/stash.sh" | sed "s|/mnt/backup|$hdd|g")"
	[ -n "$part" ]
	for d in A-1 A-2 B-1 C-none; do mkdir -p "$hdd/old-system-$d/id"; done
	echo A | tee "$hdd/old-system-A-1/id/me" "$hdd/old-system-A-2/id/me" > /dev/null
	echo B > "$hdd/old-system-B-1/id/me"
	mkdir -p "$BATS_TEST_TMPDIR/id"; echo A > "$BATS_TEST_TMPDIR/id/me"
	run bash -c '
		cd "$1" || exit
		btrfs() { echo "GONE ${3##*/}" >&2; }
		note() { echo "KEPT ${*##*/}"; }
		SUDO= OLDSYS=old-system-A-2 INSTALL_ID=/id/me
		cmp() { command cmp "$1" "$2" "$PWD$3"; }
		eval "$2"' _ "$BATS_TEST_TMPDIR" "$part"
	echo "$output"
	[ "$(sort <<< "$output")" = "GONE old-system-A-1
KEPT old-system-B-1
KEPT old-system-C-none" ]
}
