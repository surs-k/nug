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

	# Ai - makepkg's own sudo -k would ask for a password nobody can type
	#      there; your own choice in ~/.makepkg.conf still counts
@test "builds: makepkg installs with the password the run already has" {
	local with='bash -c '\''source "$MAKEPKG_CONF"; echo "with: ${PACMAN_AUTH[*]}"'\'
	run -0 stage "$with"
	shows 'with: sudo'
	echo 'PACMAN_AUTH=(doas)' > "$HOME/.makepkg.conf"
	run -0 stage "$with"
	shows 'with: doas'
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
		"   wlogout       @$(printf 'a%.0s' {1..40})  HyDE needs it" \
		'# old-name       a note, not a name' > "$AUR_LIST"
		# Ai - stand-ins: they write what was asked of them, and build nothing
		#      git answers with the commit in ./head when asked where it is
	printf '#!/usr/bin/env bash\necho "$@" >> "%s/yay-ran"\n' "$PWD" > bin/yay
	printf '#!/usr/bin/env bash\n[[ $1 == clone ]] && mkdir -p "$4"\n[[ "$*" == *rev-parse* ]] && cat "%s/head"\nexit 0\n' "$PWD" > bin/git
	printf '#!/usr/bin/env bash\necho "$@" >> "%s/built"\n' "$PWD" > bin/makepkg
	printf '#!/usr/bin/env bash\nexit 1\n' > bin/pacman
	chmod +x bin/yay bin/git bin/makepkg bin/pacman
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
	run -0 stage 'aur wlogout vscodium-bin || echo refused'
	shows 'refused'
	shows 'vscodium-bin is not on the AUR list'
	[[ ! -e yay-ran ]]
}

@test "aur list: a listed name is built from its pinned recipe, never by yay" {
	aur_setup
	printf 'a%.0s' {1..40} > ./head
	run -0 stage 'aur wlogout && echo done'
	shows 'done'
	[[ -s built && ! -e yay-ran ]]
}

@test "aur list: another recipe than the pinned one is not built" {
	aur_setup
	printf 'b%.0s' {1..40} > ./head
	run -0 stage 'aur wlogout || echo refused'
	shows 'refused'
	[[ ! -e built ]]
}

@test "aur list: a name without a pinned recipe is refused" {
	aur_setup
	run -0 stage 'aur yay-bin || echo refused'
	shows 'yay-bin has no recipe pinned'
	[[ ! -e built && ! -e yay-ran ]]
}

@test "aur list: with no list file, nothing is built" {
	aur_setup
	rm "$AUR_LIST"
	run -0 stage 'aur yay-bin || echo refused'
	shows 'refused'
	[[ ! -e yay-ran ]]
}


#    Laptop


@test "laptop split: a quarter of the disk for the system, 64 to 160 GiB" {
	run -0 stage 'for g in 128 256 400 465 640 931 1863; do printf "%s=%s " "$g" "$(sys_part_gib "$g")"; done'
	shows '128=64 256=64 400=100 465=116 640=160 931=160 1863=160'
}

@test "laptop split: the smallest SSD the laptop takes leaves its files 60 GiB" {
	run -0 stage 'echo "$(( LAPTOP_MIN_GIB - 4 - $(sys_part_gib "$LAPTOP_MIN_GIB") ))"'
	shows '60'
}

@test "machine: pc unless the answers say laptop" {
	run -0 stage 'laptop && echo laptop || echo pc'
	shows 'pc'
	printf 'MACHINE=laptop\n' > "$HOME/.install-config"
	run -0 stage 'laptop && echo laptop || echo pc'
	shows 'laptop'
}

@test "machine: an answer other than pc or laptop stops at once" {
	printf 'MACHINE=desk\n' > "$HOME/.install-config"
	run -1 stage 'echo carried on'
	shows 'has to be pc or laptop'
	hides 'carried on'
}

@test "disk pick: with no installer stick, nothing counts as the stick" {
	run -0 stage 'echo "[$(boot_medium)]"'
	shows '[]'
}


#    Stops, stages and logins


@test "stop_with: prints why, lists it and ends the script" {
	run stage 'stop_with "the SSD is too small"; echo AFTER'
	exited 1
	shows "the SSD is too small"
	hides AFTER
	grep -q "the SSD is too small" "$FAILLOG"
}

	# Ai - a stand-in Mullvad: it says what the file mullvad.txt holds, and
	#      sudo just runs what it is given
mullvad_says() {
	printf '%s\n' "$1" > mullvad.txt
	printf '#!/usr/bin/env bash\ncat "%s/mullvad.txt"\n' "$PWD" > bin/mullvad
	printf '#!/usr/bin/env bash\n[[ "$1" == -n ]] && shift\nexec "$@"\n' > bin/sudo
	chmod +x bin/mullvad bin/sudo
}

@test "Mullvad: an account on a device that still counts is logged in" {
	mullvad_says 'Mullvad account:    hidden'
	run stage 'mullvad_logged_in && echo YES || echo NO'
	shows YES
}

@test "Mullvad: a removed device is not logged in, though it names the account" {
	mullvad_says $'The current device has been revoked\nMullvad account:    hidden'
	run stage 'mullvad_logged_in && echo YES || echo NO'
	shows NO
}

@test "Mullvad: an answer that names no account is not logged in" {
	mullvad_says 'Error: Management RPC server or client error'
	run stage 'mullvad_logged_in && echo YES || echo NO'
	shows NO
}

@test "says and lacks: a command that fails is never a yes" {
	run stage 'says one echo one && echo A1; says two echo one || echo B2
		lacks two echo one && echo C3; lacks two false || echo D4; says "" false || echo E5'
	shows A1; shows B2; shows C3; shows D4; shows E5
}

@test "problem list: only the stages about to run move to the history" {
	mkdir -p "$LOGDIR"
	printf 'soft\t10-base      old\nsoft\t20-desktop   keep\nsoft\tstash        old\npiece of an old line\n' > "$FAILLOG"
	run stage 'roll_failures 10-base 30-security'
	exited 0
	grep -q keep "$FAILLOG"
	run ! grep -qE 'old|piece' "$FAILLOG"
	grep -q old "$LOGDIR"/*hist*
}

@test "firewall rule: the run's own rule goes first and names web ports only" {
	command -v jq > /dev/null || skip "no jq"
	run stage 'op_both "$(op_env REBUILD_NET word)" "$(op_ports "^(80|443)$")"'
	shows '"operand":"process.env.REBUILD_NET"'
	shows '"operand":"dest.port"'
}

	# Ai - stand-ins for the parts of OpenSnitch the check uses: systemctl
	#      says it runs and notes a restart; the rule itself is not written
watcher() {
	printf '#!/usr/bin/env bash\n[[ "$1" == -n ]] && shift\nexec "$@"\n' > bin/sudo
	printf '#!/usr/bin/env bash\necho "$*" >> systemctl.txt\n' > bin/systemctl
	chmod +x bin/sudo bin/systemctl
	: > systemctl.txt
	: > "$OSLOG"
}

@test "firewall rules: one the watcher took is left at that" {
	watcher
	echo "Ruleset changed due to new.json, reloading ..." >> "$OSLOG"
	run stage 'SUDO=sudo; OS_LAST=new; os_settle'
	exited 0
	run ! grep -q restart systemctl.txt
}

@test "firewall rules: one the watcher missed makes it start again" {
	watcher
	echo "Ruleset changed due to other.json, reloading ..." >> "$OSLOG"
	run stage 'SUDO=sudo; OS_LAST=new; os_settle'
	exited 0
	grep -q 'restart opensnitchd' systemctl.txt
}

@test "problem list: a problem told over several lines takes one" {
	run stage $'record_fail "one\ntwo\nthree"'
	exited 0
	[ "$(wc -l < "$FAILLOG")" -eq 1 ]
	grep -q 'one two three' "$FAILLOG"
}


#    Long installers


@test "capped: a command that ends in time keeps its own exit code" {
	run stage 'SUDO=; rc=0; capped 20 bash -c "exit 7" || rc=$?; echo "code $rc"'
	shows "code 7"
	hides FAIL
	[ ! -s "$FAILLOG" ]
}

@test "capped: past the limit the command and all it started are stopped" {
	cat > bin/installer <<'IN'
#!/usr/bin/env bash
sleeping &
wait
IN
	chmod +x bin/installer
	run stage 'SUDO=; rc=0; capped 2 installer || rc=$?; echo "code $rc"'
	shows "code 124"
	hides FAIL
	[ ! -s "$FAILLOG" ]
	[ -s sleeping.pid ]
	run ! grep -q '^State:[[:space:]]*[^Z[:space:]]' "/proc/$(<sleeping.pid)/status"
}


#    End of a run


@test "end of a run: the rules go, and a watcher that missed it starts again" {
	watcher
	mkdir rules; touch rules/000-rebuild-run.json rules/000-rebuild-run-docker.json rules/mine.json
	OSRULES="$PWD/rules" run bash "$BATS_TEST_DIRNAME/../scripts/run-end.sh"
	exited 0
	[ "$(ls rules)" = mine.json ]
	grep -q 'try-restart opensnitchd' systemctl.txt
}

@test "end of a run: with no rule there, nothing is touched" {
	watcher
	mkdir rules; touch rules/mine.json
	OSRULES="$PWD/rules" run bash "$BATS_TEST_DIRNAME/../scripts/run-end.sh"
	exited 0
	run ! grep -q restart systemctl.txt
}


#    Your Hyprland files around HyDE's installer

	# Ai - put_back gives back what you had the minute before, and nothing
	#      older; hyde below stands in for the installer

@test "hypr: what HyDE overwrites or deletes goes back, what it adds stays" {
	mkdir -p "$HOME/.config/hypr/lock"
	echo mine > "$HOME/.config/hypr/hyprland.lua"
	echo mine > "$HOME/.config/hypr/lock/own layout.conf"
	run stage 'hypr_keep
		echo hyde > "$HYPR/hyprland.lua"; rm "$HYPR/lock/own layout.conf"; echo hyde > "$HYPR/new.lua"
		hypr_put_back'
	[ "$status" -eq 0 ]
	shows "changed 2 of your Hyprland files"
	[ "$(<"$HOME/.config/hypr/hyprland.lua")" = mine ]
	[ "$(<"$HOME/.config/hypr/lock/own layout.conf")" = mine ]
	[ "$(<"$HOME/.config/hypr/new.lua")" = hyde ]
	[ ! -e "$HOME/.rebuild/hypr-before" ]
	hides FAIL
}

@test "hypr: a first install has nothing to keep, and nothing goes wrong" {
	run stage 'hypr_keep; mkdir -p "$HYPR"; echo hyde > "$HYPR/a"; hypr_put_back; echo "end $?"'
	shows "end 0"
	hides "your versions were put back"
	[ "$(<"$HOME/.config/hypr/a")" = hyde ]
	[ ! -s "$FAILLOG" ]
}

@test "hypr: HyDE's own file, never touched by you, takes HyDE's newer one" {
	run stage 'hypr_keep; mkdir -p "$HYPR"; echo hyde-1 > "$HYPR/shader"; echo hyde-1 > "$HYPR/b"; hypr_put_back
		echo edited > "$HYPR/b"
		hypr_keep; hypr_put_back
		hypr_keep; echo hyde-2 > "$HYPR/shader"; echo hyde-2 > "$HYPR/b"; hypr_put_back'
	shows "changed 1 of your Hyprland files"
	[ "$(<"$HOME/.config/hypr/shader")" = hyde-2 ]
	[ "$(<"$HOME/.config/hypr/b")" = edited ]
	hides FAIL
}

@test "hypr: stopped half way, your files go back on the way out" {
	mkdir -p "$HOME/.config/hypr"
	echo mine > "$HOME/.config/hypr/a"
	ctrl_c 'hypr_keep; echo hyde > "$HYPR/a"; sleeping'
	[ "$status" -eq 130 ]
	[ "$(<"$HOME/.config/hypr/a")" = mine ]
	[ ! -e "$HOME/.rebuild/hypr-before" ]
}

@test "hypr: after a power cut your files go back, and later edits are kept beside" {
	mkdir -p "$HOME/.config/hypr"
	echo mine > "$HOME/.config/hypr/a"
	run stage 'hypr_keep; echo hyde > "$HYPR/a"; kill -KILL $$'
	echo later > "$HOME/.config/hypr/b"
	run stage 'hypr_keep; echo hyde > "$HYPR/a"; hypr_put_back'
	[ "$(<"$HOME/.config/hypr/a")" = mine ]
	[ "$(cat "$HOME"/.rebuild/hypr-2*/b)" = later ]
}

@test "hypr: a power cut in a first install leaves HyDE's files HyDE's" {
	run stage 'hypr_keep; mkdir -p "$HYPR"; echo half > "$HYPR/a"; echo hyde-1 > "$HYPR/b"; kill -KILL $$'
	run stage 'hypr_keep; echo whole > "$HYPR/a"; hypr_put_back
		hypr_keep; echo hyde-2 > "$HYPR/b"; hypr_put_back'
	hides "your versions were put back"
	[ "$(<"$HOME/.config/hypr/a")" = whole ]
	[ "$(<"$HOME/.config/hypr/b")" = hyde-2 ]
}

@test "end of run.sh: what it listed itself is not listed again" {
	run stage 'STAGE=run; record_fail "85 skipped"; LISTED=1; STOP_RECORDED=1; exit 1'
	hides "85 skipped"
	run stage 'STAGE=run; record_fail "85 skipped"; STOP_RECORDED=1; exit 1'
	shows "85 skipped"
}

@test "logs: a number like Mullvad's is blacked out when a stage ends, also when it failed" {
	run stage 'printf "got 1111222233334444 and 1111 2222 3333 4444 1111-2222-3333-4444\n12345678901234567 a1111222233334444f 2026-12-23\n" >&3; false'
	local log; log="$(echo logs/stage*.log)"
	run -1 grep -E '1111 ?-?2222[ -]?3333[^4]?4444( |$)' "$log"
	[[ "$(grep -o 'number hidden' "$log" | wc -l)" == 3 ]]
	grep -q '^12345678901234567 a1111222233334444f 2026-12-23$' "$log"
}

@test "stash marks: a part waits until it is back, and only when it is there" {
	run stage 'SUDO=; mkdir -p "$STASH/libvirt"
		waiting libvirt && echo waits; waiting other || echo "no other"
		put_back libvirt; waiting libvirt || echo "back now"'
	shows waits
	shows "no other"
	shows "back now"
}

@test "health: a new terminal says it once, in one line" {
	export XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run"; mkdir -p "$XDG_RUNTIME_DIR"
	sed -n "/^cat > \"\$SNIP\" << 'EOF'/,/^EOF/p" "$BATS_TEST_DIRNAME/../scripts/90-health.sh" | sed '1d;$d' > "$BATS_TEST_TMPDIR/greet.sh"
	[ -s "$BATS_TEST_TMPDIR/greet.sh" ]
	[ -z "$(bash "$BATS_TEST_TMPDIR/greet.sh")" ]
	printf '3 things need fixing' > "$XDG_RUNTIME_DIR/rebuild-health"
	[ "$(bash "$BATS_TEST_TMPDIR/greet.sh" | grep -c .)" = 1 ]
	[ -z "$(bash "$BATS_TEST_TMPDIR/greet.sh")" ]
}


#    Whole stages


@test "every settings file and command a stage checks at its end is also made by the installer" {
		# Ai - on 23 December a commit cut Idle and Zoom out of 60-uprefs; their
		#      checks stayed, and nothing noticed until a laptop was installed
		#      a path counts as made when it stands outside the check lines too
	local s f bad=""
	for s in "$BATS_TEST_DIRNAME"/../scripts/[0-9]*.sh; do
		while IFS= read -r f; do
			grep -hvE '^[^#]*\b(check|warn) +"|^\s*#' "$BATS_TEST_DIRNAME"/../scripts/[0-9]*.sh | grep -qF -- "$f" || bad+="${s##*/}: $f"$'\n'
		done < <(grep -hE '^[^#]*\bcheck +"' "$s" | grep -oE '/(usr/local/(bin|lib|libexec)|etc/systemd)/[A-Za-z0-9_./@-]+[A-Za-z0-9]' | sort -u)
	done
	printf '%s' "$bad"
	[ -z "$bad" ]
}

@test "no stage lost or gained a part without tests/sections.txt saying so" {
	local s
	for s in "$BATS_TEST_DIRNAME"/../scripts/[0-9]*.sh; do
		sed -nE 's/^section "([^"]+)".*/\1/p' "$s" | sed "s|^|${s##*/}: |"
	done > now
	diff <(grep -v '^#' "$BATS_TEST_DIRNAME/sections.txt") now
}

@test "an update names the stage for every script a stage puts on the machine" {
	local s f list bad=""
	list="$(sed -n '/^while IFS= read -r f; do/,/^	esac/p' "$BATS_TEST_DIRNAME/../scripts/10-base.sh" | sed -n '/case "\$f" in/,/esac/p')"
	[ -n "$list" ]
	# shellcheck disable=SC2030,SC2031,SC2043  # the list may say continue, which needs a loop
	while read -r f; do
		grep -hE "(install|tee|cp|sed) .*(REPO/scripts|SCRIPTS)/$f" "$BATS_TEST_DIRNAME"/../scripts/[1-9]*.sh | grep -q . || continue
		s="$(f="scripts/$f"; SHARED=0 DREAM=0 st=""; for _ in 1; do eval "$list"; done; echo "$SHARED$DREAM$st")"
		[[ "$s" != 00 ]] || bad+="$f "
	done < <(grep -hoE '(\$REPO/scripts|\$SCRIPTS)/[a-z-]+\.sh' "$BATS_TEST_DIRNAME"/../scripts/[1-9]*.sh | sed 's|.*/||' | sort -u)
	echo "no stage named for: $bad"
	[ -z "$bad" ]
}

@test "aur list: a -git recipe is held to the source commit on its line, or not built" {
	aur_setup
	printf 'a%.0s' {1..40} > ./head
	mkdir r; printf 'source=("$n::git+$url.git")\n' > r/PKGBUILD
	printf 'q-git  @%s  src:%s  why\nbare-git  @%s  why\n' "$(<./head)" "$(printf 'c%.0s' {1..40})" "$(<./head)" >> "$AUR_LIST"
	run -0 stage 'aur_hold r q-git && echo held; aur bare-git || echo refused'
	shows 'held'
	shows 'refused'
	grep -q '.git#commit=cccccccccc' r/PKGBUILD
	[[ ! -e built ]]
}

@test "logs: a number right after a colour is hidden as well" {
	mkdir -p "$LOGDIR"
	printf '\e[1m1234567890123456\e[0m end\nplain 1234 5678 9012 3456\n' > "$LOGDIR/x.log"
	run -0 stage 'hide_numbers'
	run -1 grep -E '[0-9]{4}' "$LOGDIR/x.log"
}
