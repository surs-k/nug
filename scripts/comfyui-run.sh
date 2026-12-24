#!/usr/bin/env bash

	# Ai - comfyui-run
	#      what comfyui.service runs, as the comfyui account: the update when
	#      the last one is over a week old, then ComfyUI, and the way back
	#      when the new version won't start
	#      installed by 70-docker as /usr/local/libexec/rebuild-comfyui, the
	#      person's own command is comfyui
	#
	#        install VERSION nvidia|cpu   comfy-cli at VERSION, then ComfyUI
	#        serve                        update when due, then run ComfyUI
	#        previous                     swap with the version from before

set -euo pipefail


#    Places


BASE="${COMFY_BASE:-/var/lib/comfyui}"
SHARE="${COMFY_SHARE:-/home/ai/comfyui}"

	# Ai - in BASE, all on one disk, so a move between them is instant:
	#        ComfyUI     the version in use: program, its Python, its nodes
	#        aside       a copy from before an update that is not proven yet
	#        previous    the version before the last update that did start
	#        aside.part, broken, old   leftovers, cleared at every start
	#      aside being there is the whole memory of a half done update: if the
	#      power goes at any moment, the next start puts it back
APP="$BASE/ComfyUI"
COMFY="$BASE/bin/comfy"

ADDRESS=127.0.0.1
PORT=8188

	# Ai - days between updates, and before a failed one is tried again
UPDATE_DAYS=7
RETRY_DAYS=1

	# Ai - seconds a start may take; the first after an update compiles the
	#      program anew and reads every node
START_LIMIT=600

	# Ai - nothing here reports home, asks a question, or uses the person's
	#      Python; comfy-cli's own switch is thrown as well, in install
export HOME="$BASE"
export COMFY_NO_TELEMETRY=1 DO_NOT_TRACK=1 HF_HUB_DISABLE_TELEMETRY=1
export PIP_DISABLE_PIP_VERSION_CHECK=1 PIP_NO_INPUT=1 GIT_TERMINAL_PROMPT=0 PYTHONUNBUFFERED=1
export UV_TOOL_DIR="$BASE/tools" UV_TOOL_BIN_DIR="$BASE/bin" UV_PYTHON_INSTALL_DIR="$BASE/python"
export UV_PYTHON_PREFERENCE=only-managed UV_NO_PROGRESS=1



#    Helpers


	# Ai - said twice: in the journal, and as the service's status line, which
	#      the comfyui command shows in its window
say() {
	printf '%s\n' "$*"
	[[ -z "${NOTIFY_SOCKET:-}" ]] || systemd-notify --status="$*" || true
}

	# Ai - older FILE DAYS: true when FILE is that old, or not there
older() { [[ ! -e "$1" || -n "$(find "$1" -maxdepth 0 -mmin "+$(( $2 * 24 * 60 ))")" ]]; }

due() { older "$BASE/updated" "$UPDATE_DAYS" && older "$BASE/tried" "$RETRY_DAYS"; }

version() { sed -n 's/^__version__ = "\(.*\)"$/\1/p' "$1/comfyui_version.py" 2> /dev/null || true; }

	# Ai - ComfyUI opens its port last, once its program and every node are read,
	#      so an open port is a start that worked; the page is not asked for:
	#      that would go past the connection watcher, and after a question about
	#      curl left unanswered it says no until the next restart, which would
	#      pass for a broken update (seen in the VM, 23 December 2026)
listening() { [[ -n "$(ss -Hltn "sport = :$PORT")" ]]; }

	# Ai - long work runs beside this script, not in front of it: bash hears a
	#      stop only between two commands, and an update is one long command
CHILD=""
work() {
	local rc=0
	"$@" &
	CHILD=$!
	wait "$CHILD" || rc=$?
	CHILD=""
	return "$rc"
}

stop_child() {
	[[ -n "$CHILD" ]] || return 0
	kill -TERM "$CHILD" 2> /dev/null || true
	wait "$CHILD" 2> /dev/null || true
	CHILD=""
}

	# Ai - what a killed update left running, pip for one, goes with the
	#      service: KillMode=mixed in comfyui.service
stopped() {
	trap '' TERM INT
	stop_child
	exit 0
}



#    The way back


put_back() {
	[[ -d "$BASE/aside" ]] || return 0
	rm -rf "$BASE/broken"
	[[ ! -e "$APP" ]] || mv -T "$APP" "$BASE/broken"
	mv -T "$BASE/aside" "$APP"
	rm -rf "$BASE/broken"
}

	# Ai - only now does the older version make room for the one before this
	#      update: until ComfyUI had started there were two ways back
proven() {
	[[ -d "$BASE/aside" ]] || return 0
	rm -rf "$BASE/old"
	[[ ! -d "$BASE/previous" ]] || mv -T "$BASE/previous" "$BASE/old"
	mv -T "$BASE/aside" "$BASE/previous"
	touch "$BASE/updated"
	rm -rf "$BASE/old"
}

heal() {
	if [[ -d "$BASE/aside" ]]; then
		say "The last update was cut short, putting back the version from before"
		put_back
	fi
	rm -rf "$BASE/aside.part" "$BASE/broken" "$BASE/old"
}

	# Ai - a swap, so a slip is undone by doing it again; the week starts anew,
	#      or the next opening would bring the broken version straight back
previous() {
	heal
	if [[ ! -d "$BASE/previous" ]]; then
		say "There is no earlier version yet"
		return 1
	fi
	mv --exchange -T "$APP" "$BASE/previous"
	touch "$BASE/updated"
	say "Back to ComfyUI $(version "$APP")"
}



#    Install


	# Ai - ComfyUI's README names Python 3.12 to 3.14; uv brings 3.13, in this
	#      account's folder, so Arch moving to a newer Python breaks nothing
PYTHON=3.13

install_cli() {
	[[ "$("$COMFY" --version 2> /dev/null || true)" != "$1" ]] || return 0
	uv tool install --force --python "$PYTHON" "comfy-cli==$1"
	"$COMFY" --skip-prompt tracking disable
}

	# Ai - cu130, since ComfyUI asks for it or newer on cards from the 20
	#      series on, and comfy-cli's own fallback is older
install() {
	local how=(--nvidia --cuda-version 13.0)
	[[ "$2" == cpu ]] && how=(--cpu)

	cd "$BASE"
	install_cli "$1"
	heal

		# Ai - updated is written last, so an install that was cut short starts
		#      over; what pip had already downloaded is still in its cache
	if [[ -e "$BASE/updated" ]]; then
		echo "ComfyUI $(version "$APP") is already installed"
	else
		rm -rf "$APP"
		"$COMFY" --skip-prompt --workspace="$APP" install --version latest "${how[@]}"
			# Ai - comfy-cli goes on when the node manager would not install
		"$APP/.venv/bin/python" -c 'import sys, torch, importlib.util as u; sys.exit(not u.find_spec("comfyui_manager"))'
		touch "$BASE/updated"
	fi
	rm -rf "$BASE/.cache/pip" "$BASE/.cache/uv"
}



#    Update


	# Ai - node packs come in two kinds: one from ComfyUI's registry has a
	#      .tracking file and is moved to a version, one cloned with git is
	#      pulled; comfy-cli's outdated names what is behind in two seconds
	#      cm-cli's own word all is not used: it also moves ComfyUI to its
	#      unreleased code, and skips the registry's packs until ComfyUI-Manager
	#      has read the whole registry (cm-cli 4.2, tried in the VM)
	#      a pack that won't update keeps its version and stops nothing
registry_packs() {   # name@version for each one behind, from outdated's words
	local name latest
	jq -r '.data.packs[]? | select(.outdated == true) | "\(.name) \(.latest)"' \
		| while read -r name latest; do
			[[ ! -e "$APP/custom_nodes/$name/.tracking" ]] || printf '%s@%s\n' "$name" "$latest"
		done
}

	# Ai - a clone goes by its folder's name, or by its registry name once
	#      ComfyUI-Manager has read the registry, so cm-cli is given both and
	#      passes over the one it does not know
git_packs() {
	local d
	for d in "$APP"/custom_nodes/*/; do
		[[ -e "$d/.git" ]] || continue
		basename "$d"
		sed -n '/^\[project\]/,/^\[/s/^name *= *"\(.*\)"/\L\1/p' "$d/pyproject.toml" 2> /dev/null || true
	done
}

update_nodes() {
	local behind=() clones=() cm=("$APP/.venv/bin/cm-cli")
	export COMFYUI_PATH="$APP"
	mapfile -t behind < <("$COMFY" --skip-prompt --json --workspace="$APP" outdated 2> /dev/null | registry_packs)
	mapfile -t clones < <(git_packs)
	(( ${#behind[@]} + ${#clones[@]} )) || return 0

	say "Updating your node packs"
	if (( ${#behind[@]} )); then
		work timeout 20m "${cm[@]}" install --user-directory "$SHARE/user" "${behind[@]}" || true
	fi
	if (( ${#clones[@]} )); then
		work timeout 20m "${cm[@]}" update --user-directory "$SHARE/user" "${clones[@]}" || true
	fi
}

update() {
	say "Setting ComfyUI $(version "$APP") aside"
	rm -rf "$APP/temp"
		# Ai - on btrfs the copy shares its data with the original, so it is
		#      quick and takes almost no room
	work cp -a --reflink=auto "$APP" "$BASE/aside.part" || return 1
	mv -T "$BASE/aside.part" "$BASE/aside"
	touch "$BASE/tried"

	update_nodes
	say "Updating ComfyUI to its newest stable release, this can take some minutes"
	work timeout 40m "$COMFY" --skip-prompt --workspace="$APP" update comfy --version latest || return 1
	work timeout 10m "$APP/.venv/bin/python" -m pip install -r "$APP/manager_requirements.txt" || return 1
	rm -rf "$BASE/.cache/pip"
}

	# Ai - asked of the very place the update comes from; without internet
	#      the version you have opens at once, and the next opening asks again
reachable() { timeout 15 git -C "$APP" ls-remote -q origin HEAD > /dev/null 2>&1; }



#    Serve


	# Ai - the folders are the person's (70-docker); the database stays with
	#      the program, since a newer version changes it and the older one
	#      could not read it after going back
start() {
	local extra=()
	read -ra extra <<< "${COMFY_ARGS:-}"
	mkdir -p "$APP/user"
	cp -R --update=none "$APP/models/." "$SHARE/models/" 2> /dev/null || true
	cd "$APP"
	"$APP/.venv/bin/python" main.py --listen "$ADDRESS" --port "$PORT" \
		--disable-auto-launch --enable-manager \
		--models-directory "$SHARE/models" --input-directory "$SHARE/input" \
		--output-directory "$SHARE/output" --user-directory "$SHARE/user" \
		--database-url "sqlite:///$APP/user/comfyui.db" "${extra[@]}" &
	CHILD=$!
	cd "$BASE"
}

	# Ai - one that quits, or is not there in time, has not started
started() {
	local end=$(( SECONDS + START_LIMIT ))
	while (( SECONDS < end )); do
		kill -0 "$CHILD" 2> /dev/null || return 1
		listening && return 0
		sleep 1 &
		wait $! || true
	done
	return 1
}

serve() {
	local was new note=""
	trap stopped TERM INT

		# Ai - looked at first, or its no would pass for a broken update
	if listening; then
		say "Something else already uses port $PORT; close it, then open ComfyUI again"
		return 1
	fi

	heal
	if due && reachable; then
		was="$(version "$APP")"
		if update; then
			new="$(version "$APP")"
			note=", updated today"
			[[ "$new" == "$was" ]] || note=", updated today from $was"
		else
			put_back
			note="; the update did not go through, it is tried again tomorrow"
		fi
	fi

	say "Starting ComfyUI $(version "$APP")"
	start
	if ! started; then
		stop_child
		if [[ ! -d "$BASE/aside" ]]; then
			say "ComfyUI $(version "$APP") did not start"
			return 1
		fi
		say "ComfyUI $new did not start, putting back $was"
		put_back
		note="; $new did not start, so the version from before is back"
		start
		if ! started; then
			stop_child
			say "ComfyUI $was did not start either"
			return 1
		fi
	fi
	proven

	printf 'Ready\n'
	[[ -z "${NOTIFY_SOCKET:-}" ]] \
		|| systemd-notify --ready --status="ComfyUI $(version "$APP")$note"
	wait "$CHILD"
}



#    Main


	# Ai - the tests read this file for its functions alone
if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	case "${1:-}" in
		install)  install "${2:?comfy-cli version}" "${3:?nvidia or cpu}" ;;
		serve)    serve ;;
		previous) previous ;;
		*)        echo "usage: $0 install VERSION nvidia|cpu | serve | previous" >&2; exit 2 ;;
	esac
fi
