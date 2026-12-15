#!/usr/bin/env bats

	# Ai - tests for the helpers every stage leans on: run, try, soft and the
	#      time limit (limited), all from scripts/00-lib.sh
	#      each test runs a tiny stage (stage.sh) in a throwaway home, with no
	#      network and no sudo, so the whole file takes seconds
	#
	#      run them:  bats tests
	#      they also run before each commit that changes the library or the
	#      tests, and on GitHub after every push

	# Ai - the lines for each stage sit in single quotes on purpose: the stage
	#      expands them, not this file
# shellcheck disable=SC2016

bats_require_minimum_version 1.5.0


#    Setup


setup() {
	export HOME="$BATS_TEST_TMPDIR/home"
	export LOGDIR="$BATS_TEST_TMPDIR/logs"
	export NO_COLOR=1
	export OSLOG="$BATS_TEST_TMPDIR/opensnitchd.log"
	export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
	unset REBUILD_AUTO REBUILD_VERBOSE REBUILD_RUN STAGE
	mkdir -p "$HOME" "$BATS_TEST_TMPDIR/bin"
	cd "$BATS_TEST_TMPDIR" || return 1

	LOG="$LOGDIR/stage.log"
	FAILLOG="$LOGDIR/failures.txt"

		# Ai - a command for the time-limit tests: it counts its tries in the
		#      file tries, then exits with the code given for that try, the
		#      last code repeats
		#      flaky 1 1 0   fails twice, then works
	cat > bin/flaky <<'EOF'
#!/usr/bin/env bash
n=$(( $(cat tries 2>/dev/null || echo 0) + 1 ))
echo "$n" > tries
codes=("$@")
exit "${codes[n-1]:-${codes[-1]}}"
EOF

		# Ai - a command for the Ctrl+C tests: it writes its process ID, then
		#      sleeps far longer than a test should take
	cat > bin/sleeping <<'EOF'
#!/usr/bin/env bash
echo "$$" > sleeping.pid
exec sleep 30
EOF

	chmod +x bin/flaky bin/sleeping
}

	# Ai - a test that failed may have left the sleeping command behind
teardown() {
	if [[ -s sleeping.pid ]]; then
		kill "$(<sleeping.pid)" 2>/dev/null || true
	fi
}


#    Helpers


	# Ai - setsid gives the stage no terminal, so the lines the library prints
	#      straight to a terminal land in $output with the rest of the screen
stage() { setsid -w bash "$BATS_TEST_DIRNAME/stage.sh" "$1"; }

	# Ai - starts a stage in the background, waits until its command is
	#      running, then presses Ctrl+C: SIGINT to the stage's whole process
	#      group, as the terminal sends it
	#      env turns SIGINT back on, a background job starts with it off
ctrl_c() {
	local i
	setsid -w env --default-signal=INT \
		bash "$BATS_TEST_DIRNAME/stage.sh" "echo \$\$ > stage.pid; $1" > screen 2>&1 &
	local pid=$!

	for (( i = 0; i < 100; i++ )); do
		[[ -s sleeping.pid ]] && break
		sleep 0.1
	done
	sleep 0.5
	kill -INT -- "-$(<stage.pid)"

	status=0
	wait "$pid" || status=$?
	output="$(<screen)"
}

	# Ai - each check says what it expected and what it found, so a red test
	#      reads on its own
shows() {
	[[ "$output" == *"$1"* ]] && return 0
	printf 'expected on screen: %s\n--- the screen showed:\n%s\n' "$1" "$output"
	return 1
}

hides() {
	[[ "$output" != *"$1"* ]] && return 0
	printf 'expected NOT on screen: %s\n--- the screen showed:\n%s\n' "$1" "$output"
	return 1
}

exited() {
	(( status == $1 )) && return 0
	printf 'expected exit %s, the stage exited %s\n--- the screen showed:\n%s\n' \
		"$1" "$status" "$output"
	return 1
}

logged() {
	grep -qF -- "$1" "$LOG" && return 0
	printf 'expected in the stage log: %s\n--- the log had:\n' "$1"
	cat "$LOG"
	return 1
}

	# Ai - failures.txt holds one line per problem: soft (skipped, carried on),
	#      stop (stopped the stage) or aside, a tab, the stage, the message
listed() {
	awk -F'\t' -v kind="$1" -v text="$2" \
		'$1 == kind && index($2, text) { found = 1 } END { exit !found }' \
		"$FAILLOG" && return 0
	printf 'expected a %s line in failures.txt: %s\n--- it had:\n' "$1" "$2"
	cat "$FAILLOG"
	return 1
}

nothing_listed() {
	[[ ! -s "$FAILLOG" ]] && return 0
	printf 'expected failures.txt to be empty, it had:\n'
	cat "$FAILLOG"
	return 1
}

tried() {
	local n=0
	[[ -s tries ]] && n="$(<tries)"
	(( n == $1 )) && return 0
	printf 'expected %s tries, the command ran %s times\n' "$1" "$n"
	return 1
}

	# Ai - the command must be gone once the stage has stopped, a stopped
	#      stage must not leave a download running
stopped_sleeping() {
	local i pid
	pid="$(<sleeping.pid)"
	for (( i = 0; i < 30; i++ )); do
		kill -0 "$pid" 2>/dev/null || return 0
		sleep 0.1
	done
	printf 'the command was still running 3 seconds after the stage stopped\n'
	return 1
}


#    run


@test "run: a step that works shows [ok]" {
	run -0 stage 'run "Say hello" true'
	shows '[ok]   Say hello'
	logged 'RUN true'
	nothing_listed
}

@test "run: the step's own output goes to the log, not the screen" {
	run -0 stage 'hello() { echo "hello $(( 6 * 7 ))"; }; run "Say hello" hello'
	hides 'hello 42'
	logged 'hello 42'
}

@test "run: a step that fails stops the stage and shows what it said" {
	run -3 stage 'broken() { echo "it broke: $(( 6 * 7 ))"; return 3; }
		run "Break it" broken
		echo not-reached'
	shows '[FAIL] Break it   exit 3'
	shows 'what it actually said'
	shows 'it broke: 42'
	shows 'STOPPED  Break it failed, exit 3'
	shows 'STOPPED THE SCRIPT'
	hides 'not-reached'
	listed stop 'Break it failed, exit 3'
}

@test "run: Ctrl+C stops the stage, and the command with it" {
	ctrl_c 'run "Wait" sleeping; echo not-reached'
	exited 130
	stopped_sleeping
	hides 'not-reached'
	shows 'interrupted with Ctrl+C'
	listed stop 'interrupted with Ctrl+C'
}


#    try


@test "try: a way that works shows [ok]" {
	run -0 stage 'try "First way" true'
	shows '[ok]   First way'
	logged 'TRY true'
}

@test "try: a way that fails is one quiet line, and the stage goes on" {
	run -0 stage 'try "First way" false || echo took-the-other-way'
	shows 'First way did not work, trying another way'
	shows 'took-the-other-way'
	hides 'what it actually said'
	hides 'FAIL'
	logged 'TRY FAILED false exit 1'
	nothing_listed
}


#    soft


@test "soft: a step that works shows [ok] and lists nothing" {
	run -0 stage 'soft "Optional" true'
	shows '[ok]   Optional'
	nothing_listed
}

@test "soft: a step that fails is listed as skipped, and the stage goes on" {
	run -0 stage 'soft "Optional" false; echo carried-on'
	shows '[FAIL] Optional   exit 1'
	shows '[warn] Optional did not succeed, continuing'
	shows 'carried-on'
	shows 'SKIPPED, THE RUN CARRIED ON'
	hides 'STOPPED'
	listed soft 'Optional did not succeed, continuing'
}

@test "soft: Ctrl+C stops the stage, it does not carry on" {
	ctrl_c 'soft "Optional" sleeping; echo carried-on'
	exited 130
	stopped_sleeping
	hides 'carried-on'
	listed stop 'interrupted with Ctrl+C'
}


#    Time limit


@test "time limit: a command that works the first time runs once" {
	run -0 stage 'limited download thing flaky 0'
	hides 'try 1 of'
	tried 1
}

@test "time limit: a command that fails twice gets a third try" {
	run -0 stage 'limited download thing flaky 1 1 0'
	shows 'thing stopped with exit 1, try 1 of 3, again in 0s'
	shows 'thing stopped with exit 1, try 2 of 3, again in 0s'
	hides 'gave up'
	logged 'LIMITED thing stopped with exit 1, try 2 of 3: flaky 1 1 0'
	tried 3
}

@test "time limit: after three failed tries it gives up, with the command's exit code" {
	run -0 stage 'limited download thing flaky 7 || echo "gave back $?"'
	shows 'thing stopped with exit 7, gave up after 3 tries'
	shows 'gave back 7'
	tried 3
}

@test "time limit: LIMIT_TRIES=1 tries once, for a caller with its own next step" {
	run -0 stage 'LIMIT_TRIES=1 limited download thing flaky 1 || echo "gave back $?"'
	shows 'gave back 1'
	hides 'try 1 of'
	hides 'gave up'
	logged 'LIMITED thing stopped with exit 1, try 1 of 1'
	tried 1
}

@test "time limit: timeout's exit codes read as running past 10, 20 or 30 minutes" {
	run -0 stage '
		LIMIT_TRIES=1 limited download thing flaky 124 || true
		LIMIT_TRIES=1 limited pull thing flaky 124 || true
		LIMIT_TRIES=1 limited build thing flaky 137 || true'
	logged 'LIMITED thing ran past its 10m limit, try 1 of 1'
	logged 'LIMITED thing ran past its 20m limit, try 1 of 1'
	logged 'LIMITED thing ran past its 30m limit, try 1 of 1'
}

@test "time limit: an answer trying again cannot change ends the tries at once" {
	cat > bin/gone <<'EOF'
#!/usr/bin/env bash
echo $(( $(cat tries 2>/dev/null || echo 0) + 1 )) > tries
echo 'Error: reading manifest latest in ghcr.io/x/y: manifest unknown' >&2
exit 125
EOF
	chmod +x bin/gone
	run -0 stage 'soft "download y" limited pull y gone; echo "carried on"'
	shows 'y asked for a name or address that does not exist, trying again would not change that'
	hides 'again in'
	hides 'gave up'
	shows 'carried on'
	logged 'LIMITED y asked for a name or address that does not exist, try 1 of 3: gone'
	tried 1
}

@test "time limit: the firewall's no ends the tries at once, naming the program" {
	echo '[2026-12-15 06:30:00]  IMP  Added new rule: deny if process.path is '"'"'/usr/bin/old'"'" > "$OSLOG"
	cat > bin/blocked <<'EOF'
#!/usr/bin/env bash
echo $(( $(cat tries 2>/dev/null || echo 0) + 1 )) > tries
printf '[2026-12-15 06:37:38]  \033[1mIMP\033[0m  Added new rule: \033[31mdeny\033[0m if process.path is '"'"'/usr/bin/podman'"'"'\n' >> "$OSLOG"
echo 'dial tcp: i/o timeout' >&2
exit 125
EOF
	chmod +x bin/blocked
	run -0 stage 'soft "download y" limited pull y blocked'
	shows 'y was refused by the firewall (OpenSnitch said no to /usr/bin/podman), trying again would not change that'
	hides 'again in'
	tried 1
}

@test "time limit: an old no in the firewall's log does not count" {
	echo '[2026-12-15 06:30:00]  IMP  Added new rule: deny if process.path is '"'"'/usr/bin/podman'"'" > "$OSLOG"
	cat > bin/timesout <<'EOF'
#!/usr/bin/env bash
echo $(( $(cat tries 2>/dev/null || echo 0) + 1 )) > tries
echo 'dial tcp: i/o timeout' >&2
exit 125
EOF
	chmod +x bin/timesout
	run -0 stage 'soft "download y" limited pull y timesout'
	shows 'y stopped with exit 125, try 2 of 3, again in 0s'
	shows 'y stopped with exit 125, gave up after 3 tries'
	hides 'firewall'
	tried 3
}

@test "time limit: an unknown kind is refused and nothing runs" {
	run -0 stage 'limited fetch thing flaky 0 || echo "gave back $?"'
	shows 'limited: unknown kind fetch'
	shows 'gave back 2'
	tried 0
}

@test "time limit: Ctrl+C stops the stage, and the command with it" {
	ctrl_c 'limited download thing sleeping'
	exited 130
	stopped_sleeping
	listed stop 'interrupted with Ctrl+C'
}

@test "time limit: Ctrl+C inside run stops the stage, and the command with it" {
	ctrl_c 'run "Get thing" limited download thing sleeping'
	exited 130
	stopped_sleeping
	listed stop 'interrupted with Ctrl+C'
}


#    Fstab

	# Ai - every btrfs mount by name, for restores and Btrfs Assistant's check
	#      the lines are made up, with no real disk IDs

@test "fstab by name: a named line drops its id, the top becomes subvol=/" {
	printf '%s\n' \
		'# / was on /dev/x' \
		'UUID=aaaa / btrfs rw,compress=zstd:1,subvolid=256,subvol=/@ 0 0' \
		'UUID=bbbb /home btrfs rw,noatime,subvolid=257,subvol=/@home 0 0' \
		'UUID=bbbb /mnt/data-root btrfs subvolid=5,noatime,nofail 0 0' \
		'UUID=cccc /boot vfat rw,fmask=0022 0 2' > fstab
	run -0 stage 'SUDO=""; fstab_by_name fstab; fstab_all_named fstab && echo "all named"'
	shows 'all named'
	grep -q 'compress=zstd:1,subvol=/@[[:space:]]' fstab
	grep -q 'noatime,subvol=/@home[[:space:]]' fstab
	grep -q 'subvol=/,noatime,nofail' fstab
	grep -q '^# / was on /dev/x$' fstab
	grep -q 'fmask=0022' fstab
}

@test "fstab by name: an id with no name stays, and the check says so" {
	printf '%s\n' 'UUID=bbbb /mnt/odd btrfs subvolid=300,noatime 0 0' > fstab
	run -0 stage 'SUDO=""; fstab_by_name fstab; fstab_all_named fstab || echo "still an id"'
	shows 'still an id'
	grep -q 'subvolid=300' fstab
}


#    AUR list


aur_setup() {
	export AUR_LIST="$BATS_TEST_TMPDIR/aur.conf"
	printf '%s\n' \
		'# AUR packages this PC may have' \
		'' \
		'yay-bin          installs from the AUR' \
		'   wlogout       HyDE needs it' \
		'# old-name       a note, not a name' > "$AUR_LIST"
		# Ai - a stand-in yay: it writes what it was asked to build, and builds nothing
	printf '#!/usr/bin/env bash\necho "$@" >> yay-ran\n' > bin/yay
	chmod +x bin/yay
}

@test "aur list: a listed name and its -debug pass; notes and reasons don't count" {
	aur_setup
	run -0 stage 'aur_listed yay-bin && aur_listed yay-bin-debug && aur_listed wlogout && echo listed
		aur_listed old-name || echo "note skipped"
		aur_listed installs || echo "reason skipped"
		aur_listed vscodium-bin || echo "other refused"'
	shows 'listed'
	shows 'note skipped'
	shows 'reason skipped'
	shows 'other refused'
}

@test "aur list: a name not on the list is refused, and yay never runs" {
	aur_setup
	run -0 stage 'aur yay-bin vscodium-bin || echo refused'
	shows 'refused'
	shows 'vscodium-bin is not on the AUR list'
	[[ ! -e yay-ran ]]
}

@test "aur list: a listed name goes on to yay" {
	aur_setup
	run -0 stage 'aur yay-bin && echo built'
	shows 'built'
	grep -q 'yay-bin' yay-ran
}

@test "aur list: with no list file, nothing is built" {
	aur_setup
	rm "$AUR_LIST"
	run -0 stage 'aur yay-bin || echo refused'
	shows 'refused'
	[[ ! -e yay-ran ]]
}
