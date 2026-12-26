#!/usr/bin/env bats
	# Ai - tests for rebuild-update, the helper 10-base.sh writes: it brings the
	#      scripts up to date and says how what changed gets onto this machine
	#      it runs on a small repo of its own here, never on yours

REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"

git_quiet() { git -c user.name=test -c user.email=test@localhost -c init.defaultBranch=installer -c commit.gpgsign=false "$@" > /dev/null 2>&1; }

setup() {
	export HOME="$BATS_TEST_TMPDIR/home"
	export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_SYSTEM=/dev/null
	mkdir -p "$HOME"
	awk "/tee \/usr\/local\/bin\/rebuild-update/ { on = 1; next } on && /^EOF\$/ { exit } on" "$REPO/scripts/10-base.sh" > "$HOME/update"
	SRC="$BATS_TEST_TMPDIR/src"
	mkdir -p "$SRC/scripts" "$SRC/dream" "$SRC/configs"
	sed -n '/^STAGES=(/,/^)/p' "$REPO/scripts/run.sh" > "$SRC/scripts/run.sh"
	touch "$SRC/dream/x" "$SRC/configs/aur.conf" "$SRC/configs/zshrc" "$SRC"/scripts/{00-lib,10-base,30-security,36-away,40-virt,70-docker,backup,pc}.sh
	git_quiet -C "$SRC" init
	git_quiet -C "$SRC" add .
	git_quiet -C "$SRC" commit -m one
	git_quiet clone "$SRC" "$HOME/rebuild"
}

	# Ai - these files change where the scripts come from
change() {
	local f
	for f in "$@"; do echo more >> "$SRC/$f"; done
	git_quiet -C "$SRC" commit -am two
}

@test "update: what changed is one command, in the order the stages run" {
	printf 'MACHINE=pc\nWANT_AWAY=yes\n' > "$HOME/.install-config"
	change scripts/pc.sh scripts/backup.sh configs/aur.conf scripts/30-security.sh scripts/10-base.sh
	run bash "$HOME/update"
	echo "$output"
	[ "$status" = 0 ]
	[[ "$output" == *"  rebuild --only 10-base 30-security 50-bkp-net 60-uprefs 36-away"* ]]
}

@test "update: what this machine left out is not named" {
	printf 'MACHINE=laptop\nWANT_DOCKER=no\n' > "$HOME/.install-config"
	change scripts/40-virt.sh scripts/70-docker.sh scripts/36-away.sh scripts/30-security.sh
	run bash "$HOME/update"
	echo "$output"
	[[ "$output" == *"  rebuild --only 30-security" ]]
}

@test "update: a change that reaches no stage says so" {
	change configs/zshrc
	run bash "$HOME/update"
	echo "$output"
	[[ "$output" == *"No stage changed."* ]]
	change scripts/00-lib.sh
	run bash "$HOME/update"
	[[ "$output" == *"Only the part all stages share changed"* ]]
}

@test "update: your own edits are set aside, not lost" {
	echo mine >> "$HOME/rebuild/configs/aur.conf"
	change scripts/30-security.sh
	run bash "$HOME/update"
	echo "$output"
	[ "$status" = 0 ]
	[[ "$output" == *"Your own edits are kept"* ]]
	[ "$(git -C "$HOME/rebuild" stash list | wc -l)" = 1 ]
	git -C "$HOME/rebuild" stash show -p | grep -q '^+mine'
}
