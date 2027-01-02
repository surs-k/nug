#!/usr/bin/env bats
	# Ai - the Dream desktop: what can be checked without a screen
	#      its lists fit together, every key leads somewhere, every theme can be
	#      read, and nothing of yours is written over
	#      everything runs in a throwaway home, so nothing real is touched

setup() {
	D="$BATS_TEST_DIRNAME/../dream"
	export HOME="$BATS_TEST_TMPDIR/home" DREAM_DIR="$D"
	export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state" XDG_DATA_HOME="$HOME/.local/share"
	unset DCONF_PROFILE DREAM_STAGE HYPRLAND_INSTANCE_SIGNATURE
	mkdir -p "$XDG_CONFIG_HOME/dream" "$BATS_TEST_TMPDIR/bin"
		# Ai - dress tells open terminals to read their colours again, not from a test
	printf '#!/bin/sh\n' > "$BATS_TEST_TMPDIR/bin/pkill"
	chmod +x "$BATS_TEST_TMPDIR/bin/pkill"
	PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

mine() { printf '%s\n' "$1" > "$XDG_CONFIG_HOME/dream/settings.json"; }

looks() { jq -r 'keys_unsorted[]' "$D/shell/looks.json"; }

@test "its lists can be read" {
	jq -e . "$D/keys.json" "$D/hints.json" "$D/shell/defaults.json" "$D/shell/looks.json" > /dev/null
}

@test "no key does two things" {
		# Ai - "SUPER + #" stands for a row of keys: numbers, arrows, the number pad
		#      one program that comes in two ways, each only where it is, is one thing
	run jq -r '[.[] | (.series // "") as $s | (if .needs then .name else .id end) as $n | .keys[] | [(gsub("#"; "#" + $s) | ascii_upcase | split("+") | map(gsub(" "; "")) | sort | join("+")), $n]] | unique | map(.[0]) | group_by(.) | map(select(length > 1)[0]) | .[]' "$D/keys.json"
	[ "$output" = "" ]
}

@test "every key has a name and an id of its own" {
	[ "$(jq '[.[] | select((.name // "") == "" or (.id // "") == "")] | length' "$D/keys.json")" = 0 ]
	[ "$(jq '([.[].id] | length) - ([.[].id] | unique | length)' "$D/keys.json")" = 0 ]
}

@test "a hint says what it needs, one thing or several, and the check gets each" {
	command -v node > /dev/null || skip "node is not here"
	local how
	how="$(sed -n 's/^.*"sh", \.\.\.root\.every\.reduce(\(.*\), \[\])\]$/\1/p' "$D/shell/core/Hints.qml")"
	[ -n "$how" ]
	run node -e "const f = $how; console.log([{id:'a',needs:'x'},{id:'b',needs:['y','z']},{id:'c'}].reduce(f, []).join(' '))"
	[ "$output" = "a x b y b z" ]
}

@test "every hint about a key knows that key" {
	run jq -rn --slurpfile k "$D/keys.json" --slurpfile h "$D/hints.json" '[$k[0][].id] as $ids | [$h[0] | .. | objects | .key? // empty | strings] - $ids | .[]'
	[ "$output" = "" ]
}

@test "every key that opens something finds it" {
	local v bad=""
	while IFS= read -r v; do
		[ -f "$D/shell/island/${v%%.*}.qml" ] || bad+=" $v"
	done < <(jq -r '.[].do | select(startswith("open ")) | .[5:]' "$D/keys.json")
	[ "$bad" = "" ] || { echo "no such view:$bad"; false; }
}

@test "every key that does something finds it" {
	local v bad=""
	while IFS= read -r v; do
		grep -qF "\"$v\": () =>" "$D/shell/core/KeyList.qml" || bad+=" $v"
	done < <(jq -r '.[].do | select(startswith("do ")) | .[3:]' "$D/keys.json")
	[ "$bad" = "" ] || { echo "nothing is called:$bad"; false; }
}

@test "every key that talks to Hyprland is written right" {
	command -v luac > /dev/null || skip "lua is not here"
	local v
	while IFS= read -r v; do
		luac -p - <<< "return ${v//%d/1}" || { echo "$v"; false; }
	done < <(jq -r '.[].do | select(startswith("lua ")) | .[4:]' "$D/keys.json")
}

@test "Hyprland's part is written right" {
	command -v luac > /dev/null || skip "lua is not here"
	luac -p "$D"/hypr/*.lua
	local f
	for f in "$D"/hypr/parts/*.lua; do luac -p "$f"; done
}

@test "a slip in your settings is passed over" {
	command -v lua > /dev/null || skip "lua is not here"
	mine '{ "look": "glass", "windows": 5, "island": { "height": "tall", "gap": 9 }, "clock": { "hours24": true } }'
	run lua -e 'package.path = os.getenv("DREAM_DIR") .. "/hypr/?.lua;" .. package.path
		local m = require("parts.read")
		print(m.set.look.name, m.set.island.height, m.set.island.gap, m.set.clock.hours24, type(m.set.windows))'
	[ "$status" -eq 0 ]
	[ "$output" = "$(jq -r '[.look.name, .island.height, 9, true, "table"] | @tsv' "$D/shell/defaults.json")" ]
}

@test "one key goes to the PC at home and back" {
	command -v lua > /dev/null || skip "lua is not here"
	[ "$(jq -r '.[] | select(.id == "pc") | [.through, .do, .keys[]] | @tsv' "$D/keys.json")" = "$(printf 'true\tlua dream.pc\tSUPER + Tab\tSUPER + SHIFT + Tab')" ]
	run lua -e 'package.path = os.getenv("DREAM_DIR") .. "/hypr/?.lua;" .. package.path
		local at, wins, hear, does = { id = 3, name = "3" }, {}, {}, nil
		dream = { set = { apps = { terminal = "kitty" } }, run = function(c) return c end }
		hl = { on = function(what, f) local b = hear[what] hear[what] = function(...) if b then b(...) end f(...) end end, timer = function(f) f() end, get_active_workspace = function() return at end, get_windows = function() return wins end,
			get_workspace_windows = function() local out = {} for _, w in ipairs(wins) do if w.at == "pc" then out[#out + 1] = w end end return out end,
			dispatch = function(d) print(d) if d:match("^go") then local n = d:sub(4):gsub("^name:", "") at = { id = tonumber(n) or -1337, name = n } hear["workspace.active"](at) end end,
			dsp = { focus = function(o) return "go " .. o.workspace end, exec_cmd = function(c) return "start " .. c end, window = { move = function(o) return "bring " .. o.window .. " to " .. o.workspace end } } }
		require("parts.pc")
		hear["workspace.active"](at)
		dream.pc()                                                    -- nothing is there: go and start it
		wins = { { title = "Desktop - Moonlight", at = "pc" } }
		dream.pc() dream.pc()                                         -- back to 3, and there again
		wins = {} hear["window.close"]()                              -- it ended: back by itself
		wins = { { title = "pc", at = "3", address = "0x1" } }
		dream.pc()                                                    -- on its way somewhere else: it comes along
		wins = { { title = "Desktop - Moonlight", class = "com.moonlight_stream.Moonlight", at = "3", address = "0x2" }, wins[1] }
		dream.pc()                                                    -- its picture is open somewhere else: that comes'
	[ "$status" -eq 0 ]
	[ "$output" = "$(printf '%s\n' 'go name:pc' 'start kitty -e pc' 'go 3' 'go name:pc' 'go 3' 'bring address:0x1 to name:pc' 'bring address:0x2 to name:pc')" ]
}

@test "the island comes out over a window that fills the screen, and says when it is gone again" {
	local f="$DREAM_DIR/shell/island/Island.qml"
	# under such a window it gets no frames: only a new one comes out on top
	grep -q 'onForwardChanged: if (forward && under) { visible = false; anew.restart() }' "$f"
	grep -q 'id: anew; interval: 1; onTriggered: win.visible = true' "$f"
	# bin/loose hears this as "custom"
	grep -q "hl.dsp.event(\"island\")" "$f"
	grep -q 'b"custom"' "$DREAM_DIR/bin/loose"
}

@test "the PC's picture, as it opens, gets what lets a finger through" {
	command -v lua > /dev/null || skip "lua is not here"
	run lua -e 'package.path = os.getenv("DREAM_DIR") .. "/hypr/?.lua;" .. package.path
		local hear = {}
		dream = { root = "/d", set = { apps = {} } }
		hl = { on = function(what, f) local b = hear[what] hear[what] = function(...) if b then b(...) end f(...) end end, timer = function(f) f() end, get_workspace_windows = function() return {} end, get_active_workspace = function() end, dispatch = print, config = function(c) print("arrow away: " .. tostring(c.cursor.invisible)) end,
			dsp = { exec_cmd = function(c) return c end, send_shortcut = function(o) return o.mods .. " " .. o.key .. " to " .. o.window end } }
		require("parts.pc")
		hear["window.open"]({ class = "com.moonlight_stream.Moonlight", title = "Moonlight", address = "0x1" })            -- its own window
		hear["window.open"]({ class = "kitty", title = "x - Moonlight", address = "0x2" })
		hear["window.open"]({ class = "com.moonlight_stream.Moonlight", title = "dream-pc - Moonlight", address = "0x3" })  -- the picture
		hear["window.close"]({ class = "kitty", title = "x" }) hear["window.close"]()
		hear["window.close"]({ class = "com.moonlight_stream.Moonlight", title = "dream-pc - Moonlight" })'
	[ "$status" -eq 0 ]
		# Ai - twice: once would turn it on where it is off
	[ "$output" = "$(printf '%s\n' '/d/bin/loose' 'CTRL ALT SHIFT L to address:0x3' 'CTRL ALT SHIFT L to address:0x3' 'arrow away: false')" ]
}

@test "of a drawing tablet the pen uses what has the shape of the screen" {
	command -v lua > /dev/null || skip "lua is not here"
	mine '{}'
	run lua -e 'package.path = os.getenv("DREAM_DIR") .. "/hypr/?.lua;" .. package.path
		dream = require("parts.read")
		local screen, pen, keys
		local seen = {}
		hl = { on = function() end, config = function() end,
			get_monitor = function() end, get_active_monitor = function() return screen end, get_monitors = function() return { screen } end,
			device = function(d) seen[d.name] = d if d.name == "ugtablet-deco-01-v3-pen" then pen = d elseif d.name:match("^ugtablet.*keyboard$") then keys = d end end }
		require("parts.tablet")
		local function field(w, h, turn)
			screen = w and { width = w, height = h, transform = turn }
			dream.tablet()
			local s, p = pen.active_area_size, pen.active_area_position
			print(("%.1f x %.1f at %.1f %.1f"):format(s[1], s[2], p[1], p[2]))
		end
		field(1920, 1080, 0) field(1920, 1080, 1) field(2560, 1600, 0) field()
		dream.set.tablet.shape = false field(1920, 1080, 0)
		print(keys.name, keys.kb_layout, keys.kb_variant == "")
		-- the other make of the same tablet
		dream.set.tablet.shape = true field(1920, 1080, 0)
		local x = seen["xppen-deco-01-v3-pen"].active_area_size
		print(("%.1f x %.1f"):format(x[1], x[2]), seen["xppen-deco-01-v3-keyboard"].kb_layout)'
	[ "$status" -eq 0 ] || { echo "$output"; false; }
	[ "${lines[0]}" = "254.0 x 142.9 at 0.0 7.9" ]
	[ "${lines[1]}" = "89.3 x 158.8 at 82.4 0.0" ]          # a screen on its side
	[ "${lines[2]}" = "254.0 x 158.8 at 0.0 0.0" ]          # 16 to 10, as the tablet
	[ "${lines[3]}" = "${lines[0]}" ]                       # no screen yet
	[ "${lines[4]}" = "254.0 x 158.8 at 0.0 0.0" ]          # you want all of it
	[ "${lines[5]}" = "$(printf 'ugtablet-deco-01-v3-keyboard\tus\ttrue')" ]
	[ "${lines[7]}" = "$(printf '256.0 x 144.0\tus')" ]
}

@test "a settings file that is no JSON at all still gives a lock screen" {
	mine 'oops {'
	run "$D/bin/dream" look
	[ "$status" -eq 0 ]
	[[ "${lines[0]}" =~ ^#[0-9a-f]{6}$ ]]
}

@test "every theme has its picture and all its colours" {
	local l
	while IFS= read -r l; do
		mine "$(jq -n --arg l "$l" '{ look: { name: $l } }')"
		run "$D/bin/dream" look
		[ "$status" -eq 0 ]
		for i in 0 1 2 3; do [[ "${lines[$i]}" =~ ^#[0-9a-fA-F]{6}$ ]] || { echo "$l, colour $i: ${lines[$i]}"; false; }; done
		[ -f "$D/wallpapers/${lines[6]}" ] || { echo "$l has no picture ${lines[6]}"; false; }
	done < <(looks)
}

@test "words can be read in every theme" {
	command -v lua > /dev/null || skip "lua is not here"
	jq -r 'to_entries[] | [.key, .value.base, .value.text, .value.accent] | @tsv' "$D/shell/looks.json" > "$BATS_TEST_TMPDIR/looks"
	run lua - "$BATS_TEST_TMPDIR/looks" << 'LUA'
local function light(c)
	local sum = 0
	for i, w in ipairs({ 0.2126, 0.7152, 0.0722 }) do
		local v = tonumber(c:sub(2 * i, 2 * i + 1), 16) / 255
		sum = sum + w * (v <= 0.04045 and v / 12.92 or ((v + 0.055) / 1.055) ^ 2.4)
	end
	return sum
end
local function contrast(a, b) local x, y = light(a), light(b) return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05) end
for line in io.lines(arg[1]) do
	local name, base, text, accent = line:match("([^\t]+)\t([^\t]+)\t([^\t]+)\t([^\t]+)")
	-- 7 to 1 for words, 3 to 1 for what is chosen: the numbers of WCAG 2.2
	if contrast(base, text) < 7 then print(name .. ": words too faint") end
	if contrast(base, accent) < 3 then print(name .. ": the accent is too faint") end
end
LUA
	[ "$output" = "" ]
}

@test "other programs get the colours, and nothing is written twice" {
	local l base
	while IFS= read -r l; do
		mine "$(jq -n --arg l "$l" '{ look: { name: $l } }')"
		run "$D/bin/dress"
		[ "$status" -eq 0 ]
		base="$("$D/bin/dream" look | head -n 1)"
		[ -s "$XDG_STATE_HOME/dream/xdg/kdeglobals" ]
		grep -q "BackgroundNormal=$(printf '%d,%d,%d' "0x${base:1:2}" "0x${base:3:2}" "0x${base:5:2}")" "$XDG_STATE_HOME/dream/xdg/kdeglobals"
		grep -qE '^background #[0-9a-f]{6}$' "$XDG_STATE_HOME/dream/kitty/look.conf"
	done < <(looks)
	touch -d '2001-01-01' "$XDG_STATE_HOME/dream/kitty/look.conf"
	"$D/bin/dress"
	[ "$(date -r "$XDG_STATE_HOME/dream/kitty/look.conf" +%Y)" = 2001 ]
}

@test "an example becomes a file of yours, and never replaces one" {
	run "$D/bin/dream" new tile Mine
	[ "$status" -eq 0 ]
	[ -s "$XDG_CONFIG_HOME/dream/tiles/Mine.qml" ]
	echo "my own work" > "$XDG_CONFIG_HOME/dream/tiles/Mine.qml"
	run "$D/bin/dream" new tile Mine
	[ "$status" -ne 0 ]
	[ "$(cat "$XDG_CONFIG_HOME/dream/tiles/Mine.qml")" = "my own work" ]
	"$D/bin/dream" new view Mine
	"$D/bin/dream" new piece Mine
	"$D/bin/dream" new look Mine
	jq -e '.Mine.base' "$XDG_CONFIG_HOME/dream/looks.json"
}

@test "a name can't lead out of the folder" {
	run "$D/bin/dream" new tile ../../escape
	[ "$status" -ne 0 ]
	[ ! -e "$HOME/escape.qml" ]
}

@test "every piece of the shell is written right" {
	command -v qmllint > /dev/null || skip "qmllint is not here"
		# Ai - only mistakes in the writing count: it doesn't know Quickshell's parts
	run bash -c "find '$D/shell' -name '*.qml' -print0 | xargs -0 -n 40 -P 4 qmllint --silent 2>&1 | grep -iE 'syntax|expected token|unexpected token'"
	[ "$output" = "" ]
}

@test "the login screen has every colour it asks for" {
	local k
	while read -r k; do
		grep -q "^$k=" "$D/login/theme.conf" || { echo "missing: $k"; return 1; }
	done < <(grep -oE 'config\.[a-z0-9]+' "$D/login/Main.qml" | sort -u | cut -d. -f2)
	grep -q '^QtVersion=6$' "$D/login/metadata.desktop"
	if command -v qmllint > /dev/null; then run bash -c "qmllint --silent '$D/login/Main.qml' 2>&1 | grep -iE 'syntax|expected token|unexpected token'"; [ "$output" = "" ]; fi
}

@test "a new terminal starts without a stray mark, later output keeps it" {
	command -v zsh > /dev/null && command -v python3 > /dev/null || skip "zsh or python3 is not here"
	touch "$HOME/.zshrc"
	cat > "$BATS_TEST_TMPDIR/ask.py" << 'EOF'
import os, pty, select, sys, time
env = dict(os.environ, DREAM_ZDOTDIR='', ZDOTDIR=sys.argv[1], DREAM_PICTURE='false', TERM='xterm-256color')
pid, fd = pty.fork()
if pid == 0:
	os.execvpe('zsh', ['zsh', '-d', '-i'], env)
def heard(seconds):
	out, end = b'', time.time() + seconds
	while time.time() < end:
		if select.select([fd], [], [], 0.05)[0]:
			try:
				out += os.read(fd, 65536)
			except OSError:
				break
	return out
first = heard(1)
os.write(fd, b'printf left\n')
later = heard(1)
mark = b'\x1b[7m%'
print('first', mark in first, 'later', mark in later)
EOF
	run python3 -I "$BATS_TEST_TMPDIR/ask.py" "$D/bin/terminal/zsh"
	[ "$output" = "first False later True" ]
}

@test "the other programs get a theme only once it is saved" {
		# Ai - a green terminal in the blue theme came from colours sent out while you
		#      only looked at a theme, and from a picker that closed before it saved
	grep -q 'Settings.settled ? worn : ""' "$D/shell/core/Dress.qml"
	grep -q 'Component.onDestruction: finish()' "$D/shell/parts/Browse.qml"
	mine '{ "look": { "name": "Forest dusk" } }'
	"$D/bin/dress"
	local first; first=$(grep '^background ' "$XDG_STATE_HOME/dream/kitty/look.conf")
	mine '{ "look": { "name": "Constellations" } }'
	"$D/bin/dress"
	[ "$first" != "$(grep '^background ' "$XDG_STATE_HOME/dream/kitty/look.conf")" ]
}

@test "a new theme gives the standing terminal a fresh start, but never closes an open one" {
		# Ai - kitty shows letters as filled boxes after it reads its colours again
		#      with no window open; restarting it with one open would close that
	local b="$BATS_TEST_TMPDIR/bin"
	printf '#!/bin/sh\ncase "$*" in *MainPID*) echo 42 ;; *) echo "$*" >> "%s/asked" ;; esac\n' "$BATS_TEST_TMPDIR" > "$b/systemctl"
	printf '#!/bin/sh\ncat "%s/clients"\n' "$BATS_TEST_TMPDIR" > "$b/hyprctl"
	chmod +x "$b/systemctl" "$b/hyprctl"
	export HYPRLAND_INSTANCE_SIGNATURE=a_b_c
	echo '[{"pid": 42}, {"pid": 7}]' > "$BATS_TEST_TMPDIR/clients"
	"$D/bin/dress"
	[ ! -e "$BATS_TEST_TMPDIR/asked" ]
	echo '[{"pid": 7}]' > "$BATS_TEST_TMPDIR/clients"
		# Ai - nothing changed, as after every login: nothing is asked
	"$D/bin/dress"
	[ ! -e "$BATS_TEST_TMPDIR/asked" ]
	mine '{"look": {"name": "Soft pastel"}}'
	"$D/bin/dress"
		# Ai - killed, never stopped: a clean stop ends the shells of other kitties
	grep -q 'kill --kill-whom=main --signal=KILL dream-terminal.service' "$BATS_TEST_TMPDIR/asked"
}

@test "the memory of all programs adds up to what is used" {
	command -v gawk > /dev/null || skip "no gawk"
	local p="$BATS_TEST_TMPDIR/proc" i
	mkdir -p "$p"/{1,2,50,60}
	printf 'cpu 10 0 10 100 0 0 0 0 0 0\n' > "$p/stat"
	printf 'MemTotal: 8000000 kB\nMemFree: 5000000 kB\nMemAvailable: 6000000 kB\n' > "$p/meminfo"
	i=0
	for n in "1 systemd 0 20000" "2 kthreadd 0 0" "50 Hyprland 1 300000" "60 firefox 1 700000"; do
			# shellcheck disable=SC2086  # four words, four arguments
		set -- $n
		printf '%s (%s) S %s 1 1 0 0 0 0 0 0 0 1 1 0 0 20 0 1 0 %s 0 0\n' "$1" "$2" "$3" "$((++i))" > "$p/$1/stat"
			# Ai - what was moved out to swap is not in the memory any more
		printf 'Name: %s\nUid: %s 0 0 0\nRssAnon: %s kB\nVmSwap: 5000 kB\n' "$2" "$UID" "$4" > "$p/$1/status"
		printf '0::/user.slice\n' > "$p/$1/cgroup"
	done
	run timeout 5 sh -c 'DREAM_PROC="$1" LC_ALL=C gawk -f "$2" | head -n 1' _ "$p" "$D/shell/computer/programs.awk"
	echo "$output"
	[ "$(jq '[.all[][6]] | add' <<< "$output")" = 2000000 ]
	[ "$(jq '.all[] | select(.[0] == 2) | .[6]' <<< "$output")" = 980000 ]
}

# a made-up program with the card open: number, name, and what Linux writes about each door
card_user() {
	local p="$BATS_TEST_TMPDIR/proc/$1" n=3 l
	mkdir -p "$p/fd" "$p/fdinfo"
	printf '%s (%s) S 1 1 1 0 0 0 0 0 0 0 0 0 0 0 20 0 1 0 %s 0 0\n' "$1" "$2" "$1" > "$p/stat"
	printf 'Name: %s\nUid: %s 0 0 0\nRssAnon: 1000 kB\n' "$2" "$UID" > "$p/status"
	printf '/user.slice\n' > "$p/cgroup"
	for l in "${@:3}"; do
		ln -sfn /dev/dri/renderD128 "$p/fd/$n"
		printf 'pos: 0\ndrm-driver: x\n%b' "$l" > "$p/fdinfo/$n"
		n=$((n + 1))
	done
}

@test "who uses an Intel or AMD card is counted, each open door once" {
	command -v gawk > /dev/null || skip "no gawk"
	gawk -l filefuncs 'BEGIN { exit }' || skip "this gawk can't look at files"
	local p="$BATS_TEST_TMPDIR/proc" a b
	mkdir -p "$p"
	printf 'cpu 10 0 10 100 0 0 0 0 0 0\n' > "$p/stat"
	printf 'MemTotal: 8000000 kB\nMemFree: 5000000 kB\nMemAvailable: 6000000 kB\n' > "$p/meminfo"
	a='drm-client-id: 7\ndrm-engine-render: 1000 ns\ndrm-engine-video: 5 ns\ndrm-engine-capacity-video: 2\ndrm-memory-vram: 2048 KiB\n'
	b='drm-client-id: 9\ndrm-cycles-rcs: 100\ndrm-total-cycles-rcs: 1000\n'
	card_user 60 game "$a" "$a"             # the same one, open twice
	card_user 70 film "$b"
	card_user 80 notes
	export -f card_user; export BATS_TEST_TMPDIR
		# Ai - the first line tells where the counts stand; then both draw a little, and the second line says how much
	run timeout 10 bash -c 'DREAM_PROC="$1" LC_ALL=C gawk -v card=1 -f "$2" | {
		read -r _
		a=${3/render: 1000/render: 200001000}; card_user 60 game "$a" "$a"
		b=${4/rcs: 100/rcs: 350}; card_user 70 film "${b/total-cycles-rcs: 1000/total-cycles-rcs: 2000}"
		read -r line; echo "$line"; }' _ "$p" "$D/shell/computer/programs.awk" "$a" "$b"
	echo "$output"
	jq -e '.all | map({key: .[2], value: .}) | from_entries
		| .film[10] == 0.25 and (.game[10] > 0.02 and .game[10] < 0.4) and .notes[10] == 0
		and .game[11] == 2048 and .film[11] == 0' <<< "$output"
}

@test "what the computer does is told at the pace asked for" {
	command -v gawk > /dev/null || skip "no gawk"
	local one three
	one=$(LC_ALL=C timeout 3.7 gawk -v every=1 -f "$D/shell/core/load.awk" | tee "$BATS_TEST_TMPDIR/one" | wc -l) || true
	three=$(LC_ALL=C timeout 3.7 gawk -v every=3 -f "$D/shell/core/load.awk" | wc -l) || true
	echo "$one lines and $three"
	[ "$one" -gt "$three" ]
	jq -es 'length > 0' "$BATS_TEST_TMPDIR/one"
}

@test "the brightness follows the day, and has an answer for every minute of it" {
	command -v node > /dev/null || skip "node is not here"
	local day noon
	day="$(sed -n 's/^\treadonly property var day: \(\[\[.*\]\]\) .*$/\1/p' "$D/shell/core/Bright.qml")"
	noon="$(sed -n 's/^\t\(function noon(h) .*\)$/\1/p' "$D/shell/core/Bright.qml")"
	[ -n "$day" ]
	[ -n "$noon" ]
	node -e "const day = $day; $noon
		for (let m = 0; m < 1440; m++) { const v = noon(m / 60); if (!(v >= 0 && v <= 1)) throw m + ': ' + v }
		if (noon(0) !== 0 || noon(12) !== 1 || noon(23.5) !== 0 || !(noon(8) > noon(7)) || !(noon(18) < noon(16))) throw 'not a day'"
}

@test "Mullvad Browser's page is a round size, and its window fits every screen" {
	command -v node > /dev/null || skip "node is not here"
	local size
	size="$(sed -n 's/^\tsize = "\((min(1400,.*\)" })$/\1/p' "$D/hypr/parts/rules.lua")"
	[ -n "$size" ]
	node -e "const { min } = Math, rint = Math.round, [w, h] = '$size'.split(' ')
		for (const [monitor_w, monitor_h, x, y] of [[3440, 1440, 1400, 900], [1920, 1080, 1400, 900], [1280, 800, 1200, 600], [1280, 720, 1200, 500], [1536, 864, 1400, 700], [720, 1280, 600, 900]]) {
			const a = eval(w), b = eval(h) - 86
			if (a !== x || b !== y || a > monitor_w || b + 86 > monitor_h - 32) throw monitor_w + ': ' + a + ' by ' + b
		}"
}

@test "monitors that do not answer are asked again, a laptop's own screen and the laptop's stream are not" {
	local silent
	silent="$(sed -n 's/^\t\(function silent(names, found) .*\)$/\1/p' "$D/shell/core/Bright.qml")"
	[ -n "$silent" ]
	grep -q 'root.missing = root.silent(names, l)' "$D/shell/core/Bright.qml"
	grep -q 'if (root.missing && root.tries < 4 && !soon.running)' "$D/shell/core/Bright.qml"
	command -v node > /dev/null || skip "node is not here"
	node -e "$silent
		const one = [{ name: 'DP-3' }], two = [...one, { name: 'DP-4' }]
		if (!silent(['DP-3', 'DP-4'], [])) throw 'none was found, and nobody asks again'
		if (!silent(['DP-3', 'DP-4'], one)) throw 'one is missing'
		if (silent(['DP-3', 'DP-4'], two)) throw 'both answered'
		if (silent(['eDP-1'], []) || silent(['SUNSHINE'], [])) throw 'there is nothing to ask'
		if (!silent(['eDP-1', 'HDMI-A-1'], [])) throw 'a monitor on a laptop'"
}

@test "a monitor's serial number does not get past the list of monitors" {
	local list
		# shellcheck disable=SC2016  # the backticks are QML's
	list="$(sed -n '/command: \["sh", "-c", `command -v ddcutil/,/`\]/p' "$D/shell/core/Bright.qml" | sed '1s/^[^`]*`//; $s/`\].*$//')"
	[ -n "$list" ]
	cat > "$BATS_TEST_TMPDIR/bin/ddcutil" <<- 'EOF'
		#!/bin/sh
		case "$*" in
			detect*) printf 'Display 1\n   I2C bus:          /dev/i2c-7\n   DRM connector:    card1-DP-3\n   Monitor:          AAA:One:SECRET1\n\nInvalid display\n   I2C bus:          /dev/i2c-9\n   DRM connector:    card1-HDMI-A-1\n\nDisplay 2\n   I2C bus:          /dev/i2c-8\n   DRM connector:    card1-DP-4\n   Monitor:          BBB:Two:SECRET2\n' ;;
			*"--bus 7"*) echo "VCP 10 C 40 100" ;;
			*) echo "Display not found" >&2; exit 1 ;;
		esac
	EOF
	chmod +x "$BATS_TEST_TMPDIR/bin/ddcutil"
	run sh -c "$list"
	echo "$output"
	[ "$status" = 0 ]
	[ "${lines[0]}" = "DP-3 7 VCP 10 C 40 100" ]
	[ "${lines[1]}" = "DP-4 8 " ]
	[ "${#lines[@]}" = 2 ]
}

@test "an update leaves the motion sensor's service running, the desktop is listening to it" {
	run grep -E 'systemctl [a-z-]+ iio-sensor-proxy' "$BATS_TEST_DIRNAME/../scripts/25-shell.sh"
	[ "$status" -eq 0 ]
	[[ "$output" == *"systemctl start "* ]]
	[[ "$output" != *restart* ]]
}

@test "the hinge is heard while the PC's picture takes every shortcut" {
	run grep -E 'hl\.bind\("switch:' "$D/hypr/parts/fold.lua"
	[ "$status" -eq 0 ]
	[[ "$output" == *"dont_inhibit = true"* ]]
}

@test "a laptop you open lights its screen, and its power button does not shut it down" {
	command -v lua > /dev/null || skip "lua is not here"
	run lua - << 'LUA'
		package.path = os.getenv("DREAM_DIR") .. "/hypr/?.lua;" .. package.path
		dream = require("parts.read")
		dream.used_from_away = function() return false end
		dream.read = function(f) return f:match("^/proc") and 'I: Bus=0019\nN: Name="Lid Switch"\nB: SW=1\n' or nil end
		hl = { on = function() end, get_monitors = function() return {} end, dsp = { dpms = function(o) return "screen " .. o.action end },
			bind = function(k, what, o) print(k, what, o.locked, o.dont_inhibit) end }
		require("parts.fold") dream.fold()
LUA
	echo "$output"
	[ "$output" = "$(printf 'switch:off:Lid Switch\tscreen enable\ttrue\ttrue')" ]
		# Ai - the key and the file that takes the button from systemd belong together
	run jq -r '.[] | select(.keys | index("XF86PowerOff")) | [.do, .through, .locked, .needs] | @tsv' "$D/keys.json"
	[ "$output" = "$(printf 'open Power\ttrue\t\t/etc/systemd/logind.conf.d/50-rebuild-power-button.conf')" ]
	grep -qx 'BUTTON=/etc/systemd/logind.conf.d/50-rebuild-power-button.conf' "$D/../scripts/25-shell.sh"
}

@test "a folded laptop: touch, the pen and the hinge are found, a drawing tablet is left alone" {
	command -v lua > /dev/null || skip "lua is not here"
	mine '{ "screens": { "eDP-1": { "turn": 1 }, "DP-3": { "turn": 2 } } }'
	run lua - << 'LUA'
		package.path = os.getenv("DREAM_DIR") .. "/hypr/?.lua;" .. package.path
		dream = require("parts.read")
		hl = { on = function() end, get_monitors = function() return { { name = "DP-3" }, { name = "eDP-1" } } end }
		require("parts.fold")
		local direct, hinges, lids = dream.built_in([[
I: Bus=0018 Vendor=04f3 Product=2817 Version=0100
N: Name="ELAN2514:00 04F3:2817"
B: PROP=2
B: EV=1b

I: Bus=0018 Vendor=04f3 Product=2817 Version=0100
N: Name="ELAN2514:00 04F3:2817 Stylus"
B: PROP=2

I: Bus=0018 Vendor=06cb Product=ce08 Version=0100
N: Name="SYNA329A:00 06CB:CE08 Touchpad"
B: PROP=5

I: Bus=0003 Vendor=28bd Product=0947 Version=0110
N: Name="UGTABLET Deco 01 V3 Pen"
B: PROP=2

I: Bus=0019 Vendor=0000 Product=0000 Version=0000
N: Name="Lid Switch"
B: PROP=0
B: SW=1

I: Bus=0019 Vendor=0000 Product=0000 Version=0000
N: Name="Intel Virtual Switches"
B: PROP=0
B: SW=2
]])
		assert(table.concat(direct, "|") == "elan2514:00-04f3:2817|elan2514:00-04f3:2817-stylus", table.concat(direct, "|"))
		assert(table.concat(hinges, "|") == "Intel Virtual Switches", table.concat(hinges, "|"))
		assert(table.concat(lids, "|") == "Lid Switch", table.concat(lids, "|"))
		assert(#dream.built_in(nil) == 0)
		-- what you chose in Settings stays, and only the laptop's own screen turns on top of it
		assert(dream.stands("eDP-1") == 1 and dream.stands("DP-3") == 2)
		-- so does what stands in your own monitors.lua
		dream.yours = { ["eDP-2"] = { transform = 1 } }
		assert(dream.stands("eDP-2") == 1)
		dream.turned = 3
		assert(dream.stands("eDP-1") == 0 and dream.stands("DP-3") == 2 and dream.stands("HDMI-A-1") == 0)
LUA
	echo "$output"
	[ "$status" = 0 ]
}

@test "the lock screen and the terminal get an answer for all they ask" {
	local l
	for l in '{}' '{ "lock": 5, "windows": "x", "wallpapers": { "gone": [ 1 ] }, "sky": null }' '{ "lock": { "look": "fancy" }, "windows": { "front": "foggy", "each": { "kitty": 3 } } }'; do
		mine "$l"
		run "$D/bin/dream" look
		[ "$status" -eq 0 ]
		[ "${#lines[@]}" -ge 14 ]
		[ "$("$D/bin/dream" look | wc -l)" -eq 15 ]
		[[ "$("$D/bin/dream" look | sed -n 13p)" =~ ^(solid|glass|clear)$ ]]
		[[ "$("$D/bin/dream" look | sed -n 14p)" =~ ^(soft|sky|bare)$ ]]
		[[ "$("$D/bin/dream" look | sed -n 15p)" =~ ^(true|false)$ ]]
	done
	mine '{ "windows": { "each": { "kitty": "glass" } }, "lock": { "look": "bare" }, "look": { "name": "Constellations" } }'
	[ "$("$D/bin/dream" look | sed -n '13,15p' | tr '\n' ' ')" = "glass bare true " ]
}

@test "a removed wallpaper gives way to another, and two that name each other don't hang" {
	local own; own="$(jq -r '.Constellations.wallpaper' "$D/shell/looks.json")"
	mine "$(jq -n --arg o "$own" '{ look: { name: "Constellations" }, wallpapers: { gone: { ($o): "a/b.jpg", "a/b.jpg": "Constellations/night-sky.jpg" } } }')"
	[ "$("$D/bin/dream" look | sed -n 7p)" = "Constellations/night-sky.jpg" ]
	mine "$(jq -n --arg o "$own" '{ look: { name: "Constellations" }, wallpapers: { gone: { ($o): "" } } }')"
	[ "$("$D/bin/dream" look | sed -n 7p)" = "" ]
	mine "$(jq -n --arg o "$own" '{ look: { name: "Constellations" }, wallpapers: { gone: { ($o): "a/b.jpg", "a/b.jpg": $o } } }')"
	run timeout 5 "$D/bin/dream" look
	[ "$status" -eq 0 ]
	[ "$("$D/bin/dream" look | wc -l)" -eq 15 ]
}

@test "every look of the lock screen is written whole, with and without a picture" {
	local how paper conf="$XDG_STATE_HOME/dream/hyprlock.conf"
	printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/bin/hyprlock"
	printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/bin/pgrep"
	chmod +x "$BATS_TEST_TMPDIR/bin/hyprlock" "$BATS_TEST_TMPDIR/bin/pgrep"
	for how in soft sky bare strange; do for paper in "" /nowhere/x.jpg; do
		mine "$(jq -n --arg h "$how" --arg p "$paper" '{ look: { name: "Constellations", wallpaper: $p }, lock: { look: $h } }')"
		rm -f "$conf"
		DREAM_STAGE=1 run "$D/bin/dream" lock now
		[ "$status" -eq 0 ]
		[ "$(grep -c '^input-field {$' "$conf")" = 1 ]
		[ "$(grep -c '^background {$' "$conf")" = 1 ]
		[ "$(grep -c '^general {$' "$conf")" = 1 ]
		[ "$(grep -c '{$' "$conf")" = "$(grep -c '^}$' "$conf")" ]
		[ "$(grep -c 'rgba()' "$conf")" = 0 ]
		if [ "$paper" = "" ]; then grep -qE '^	path = .+\.jpg$' "$conf"; else grep -qE '^	path = $' "$conf"; fi
	done; done
}

@test "of the stars on the lock screen only what is just that is taken" {
	local conf="$XDG_STATE_HOME/dream/hyprlock.conf"
	printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/bin/hyprlock"
	printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/bin/pgrep"
	chmod +x "$BATS_TEST_TMPDIR/bin/hyprlock" "$BATS_TEST_TMPDIR/bin/pgrep"
	mkdir -p "$XDG_STATE_HOME/dream"
	cat > "$XDG_STATE_HOME/dream/stars" << 'STARS'
DP-1 -120 300 18 star2
HDMI-A-1 5 -7 22 sun0
DP-1 1 2 3 ../../../etc/passwd
DP-1 1 2 3 star9
DP 1 2 3 star1; exec = touch /tmp/x
DP-1 1 2 99999 star1

DP-1 $(id) 2 3 star1
STARS
	mine '{ "look": { "name": "Constellations" }, "lock": { "look": "sky" } }'
	DREAM_STAGE=1 "$D/bin/dream" lock now
	[ "$(grep -c '^image {$' "$conf")" = 2 ]
	[ "$(grep -cE 'passwd|exec|id\)' "$conf")" = 0 ]
		# Ai - a theme without that sky has none
	mine '{ "look": { "name": "Soft pastel" }, "lock": { "look": "sky" } }'
	DREAM_STAGE=1 "$D/bin/dream" lock now
	[ "$(grep -c '^image {$' "$conf")" = 0 ]
	local i; for i in $(seq 1 600); do echo "DP-1 $i 2 3 star1"; done > "$XDG_STATE_HOME/dream/stars"
	mine '{ "look": { "name": "Constellations" }, "lock": { "look": "bare" } }'
	DREAM_STAGE=1 "$D/bin/dream" lock now
	[ "$(grep -c '^image {$' "$conf")" = 400 ]
}

@test "on, off and words are set from the terminal as what they are" {
	local got="$BATS_TEST_TMPDIR/got"
	cat > "$BATS_TEST_TMPDIR/bin/qs" << QS
#!/bin/sh
for a; do :; done
printf '%s' "\$a" > "$got"
QS
	chmod +x "$BATS_TEST_TMPDIR/bin/qs"
	"$D/bin/dream" set windows.adapt false; [ "$(jq -c . "$got")" = false ]
	"$D/bin/dream" set windows.adapt true;  [ "$(jq -c . "$got")" = true ]
	"$D/bin/dream" set windows.gap 9;       [ "$(jq -c . "$got")" = 9 ]
	"$D/bin/dream" set look.name "Soft pastel"; [ "$(jq -c . "$got")" = '"Soft pastel"' ]
	"$D/bin/dream" set look.name '"Glass night"'; [ "$(jq -c . "$got")" = '"Glass night"' ]
	"$D/bin/dream" set island.right '["a","b"]'; [ "$(jq -c . "$got")" = '["a","b"]' ]
}

@test "an update leaves removed pictures away, and nothing else" {
	local at="$BATS_TEST_TMPDIR/new"
	mkdir -p "$at/wallpapers/A" "$at/wallpapers/B"; touch "$at/keep" "$at/wallpapers/A/one.jpg" "$at/wallpapers/A/two.jpg" "$at/wallpapers/B/three.jpg"
	eval "$(sed -n '/^removed() {$/,/^}$/p' "$D/../scripts/25-shell.sh")"
		# Ai - the stage's own name for your folder
	export MINE="$XDG_CONFIG_HOME/dream"
	run removed
	[ "$output" = "" ]
	mine '{ "wallpapers": { "gone": { "A/one.jpg": "A/two.jpg", "../keep": "", "A/..": "", "/etc/hostname": "", "B": "", "A/x/y": "" } } }'
	run removed
	[ "$output" = "A/one.jpg" ]
	mine '{ "wallpapers": 7 }'; run removed; [ "$status" -eq 0 ]; [ "$output" = "" ]
	mine 'no JSON'; run removed; [ "$status" -eq 0 ]; [ "$output" = "" ]
}

@test "what you can try one by one are settings that exist" {
	local v
	while IFS= read -r v; do
		jq -e --arg p "$v" 'getpath($p | split(".")) != null' "$D/shell/defaults.json" > /dev/null || { echo "no setting $v"; false; }
	done < <(grep -oE 'pick\("[^"]+", "[a-z]+\.[a-zA-Z.]+"' "$D/shell/core/Trying.qml" | grep -oE '"[a-z]+\.[a-zA-Z.]+"$' | tr -d '"')
	[ "$(grep -cE 'pick\("' "$D/shell/core/Trying.qml")" -ge 8 ]
}

@test "every picture of a star is there, in both sizes where two are asked for" {
	local i f
	for i in 0 1 2 3 4 5 6; do for f in star sun ray; do [ -s "$D/shell/sky/$f$i.png" ] || { echo "no $f$i"; false; }; done; done
	for f in dust loose dash; do [ -s "$D/shell/sky/$f.png" ] && [ -s "$D/shell/sky/$f@2x.png" ]; done
}

@test "a new Bluetooth device gets its yes, only while it pairs, and headphones their sound" {
	local f="$DREAM_DIR/shell/core/Bt.qml"
	grep -q '"bluetoothctl", "--agent", "KeyboardDisplay"' "$f"
	# nobody answers while you only look, so nothing else can pair meanwhile
	grep -q 'running: root.on && root.trying !== null && root.pairing$' "$f"
	# what asks by itself is told no, and only a line of its own is a question
	grep -q '/^.*(?:Accept pairing|Authorize service .*/m, () => write("no' "$f"
	run ! grep -E '\[/[^^].*agent' "$f"
	# asked of BlueZ itself: Quickshell's connect() does nothing when the line is there already
	grep -q '"org.bluez", root.trying?.dbusPath ?? "/", "org.bluez.Device1", "Connect"' "$f"
	grep -q 'if (root.trying.paired) .*root.reach()' "$f"
	grep -q '^pac .*bluez-utils' "$BATS_TEST_DIRNAME/../scripts/20-desktop.sh"
}

@test "the pen is a mouse where a window holds the pointer, and a pen elsewhere" {
	command -v python3 > /dev/null || skip "python is not here"
	cat > "$BATS_TEST_TMPDIR/pen.py" <<'PY'
import importlib.machinery, importlib.util, sys
sys.dont_write_bytecode = True
load = importlib.machinery.SourceFileLoader("pen", sys.argv[1])
pen = importlib.util.module_from_spec(importlib.util.spec_from_loader("pen", load))
load.exec_module(pen)
class Mouse:
    way, clicks = [0, 0], []
    def move(self, x, y): self.way = [self.way[0] + x, self.way[1] + y]; world.moved(x, y)
    def click(self, b, d): self.clicks = [*self.clicks, (b, d)]
class World:
    spot, locked, clock, edge, window = [500, 500], False, 1.0, 9999, "game"
    def moved(self, x, y):
        if not self.locked: self.spot = [min(self.edge, self.spot[0] + x), self.spot[1] + y]
world, mouse, grabs = World(), Mouse(), []
pen.pointer = lambda: world.spot[:]
pen.window = lambda: world.window
pen.picture = lambda: world.window == "picture"
pen.time.monotonic = lambda: world.clock
pen.time.sleep = lambda s: None
pen.ask = lambda fd, what, size: bytearray(20) + (100).to_bytes(4, "little")
pen.fcntl.ioctl = lambda fd, what, on: grabs.append(on)
p = pen.Pen(0, mouse)
p.at = [5000, 5000]
def go(steps, x, y):                    # a tenth of a millimetre each, 100 a second
    for _ in range(steps):
        world.clock += 0.01
        p.at = [p.at[0] + 10 * x, p.at[1] + 10 * y]
        if not p.held and not world.locked: world.spot = [min(world.edge, world.spot[0] + 7 * x), world.spot[1] + 7 * y]
        p.frame()
p.key(pen.PEN, 1); go(60, 1, 0)
print("free:", p.held, mouse.way)
world.locked = True; go(60, 1, 0)
print("held:", p.held, mouse.way[0] > 0, mouse.way[1])
p.key(pen.TIP, 1); p.key(pen.TIP, 0); p.key(pen.LOWER, 1); p.key(pen.LOWER, 0)
print("clicks:", mouse.clicks)
mouse.clicks = []; p.key(pen.UPPER, 1); p.key(pen.TIP, 1); p.key(pen.UPPER, 0); p.key(pen.TIP, 0)
p.key(pen.PEN, 0); p.key(pen.RUBBER, 1); p.key(pen.RUBBER, 0); p.key(pen.PEN, 1); p.frame()
print("the upper button is left too, and one click with the tip:", mouse.clicks)
before = mouse.way[:]; p.key(pen.PEN, 0); p.at = [9000, 9000]; p.key(pen.PEN, 1); p.frame()
print("set down elsewhere, moved by:", [mouse.way[i] - before[i] for i in (0, 1)])
world.locked = False; go(80, 1, 1)
print("free again:", p.held, grabs)
world.locked = True; go(80, 1, 1); held = p.held
def moved(): return [mouse.way[i] - before[i] for i in (0, 1)]
go(9, 0, 0); p.pass_on(); before = mouse.way[:]; mouse.clicks = []
for d in (1, -1):                       # the hand slips half a millimetre with every tap
    go(2, d, 0); p.key(pen.TIP, 1); go(5, d, d); p.key(pen.TIP, 0); go(5, d, 0); world.clock += 1
    p.key(pen.PEN, 0); world.clock += 0.3; p.at = [p.at[0] + 300, p.at[1]]; p.key(pen.PEN, 1); p.frame(); world.clock += 1
print("two taps turn the view by:", moved(), len(mouse.clicks))
p.key(pen.TIP, 1); go(40, 1, 0); world.clock += 1; p.pass_on(); p.key(pen.TIP, 0); world.clock += 1
print("pressed and moved on:", 40 < moved()[0] < 64)
before = mouse.way[:]; go(3, 1, 0); early = moved()[0]; world.clock += 0.06; wait = p.pass_on()
print("a slow movement comes a moment later, but whole:", early, moved()[0] in (4, 5), wait)
p.key(pen.PEN, 0); world.locked = False; world.window = "drawing"; mouse.clicks = []
p.key(pen.PEN, 1); p.key(pen.TIP, 1); go(20, 1, 0); p.key(pen.TIP, 0)
print("the game ended while it was lifted, then a stroke:", held, p.held, mouse.clicks)
world.edge = world.spot[0]; grabs.clear(); mouse.way = [0, 0]; go(200, 1, 0)
print("against the edge of the screen:", p.held, mouse.way, len(grabs))
p.key(pen.PEN, 0); world.clock += 3; world.window, world.edge = "picture", 9999; p.key(pen.PEN, 1); mouse.way = [0, 0]; go(90, 1, 0)
print("in the PC's picture, its pointer free:", p.held, mouse.way[0] > 0)
p.key(pen.PEN, 0); world.clock += 3; p.key(pen.PEN, 1); go(90, 1, 0); held = p.held; world.window = "drawing"; go(90, 1, 1)
print("lifted and back, then another window:", held, p.held)
PY
	run env XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/none" python3 -B "$BATS_TEST_TMPDIR/pen.py" "$DREAM_DIR/bin/pen"
	[ "$status" -eq 0 ]
	[ "${lines[0]}" = "free: False [0, 0]" ]
	[ "${lines[1]}" = "held: True True 0" ]
	[ "${lines[2]}" = "clicks: [(272, 1), (272, 0), (273, 1), (273, 0)]" ]
	[ "${lines[3]}" = "the upper button is left too, and one click with the tip: [(272, 1), (272, 0), (272, 1), (272, 0)]" ]
	[ "${lines[4]}" = "set down elsewhere, moved by: [0, 0]" ]
	[ "${lines[5]}" = "free again: False [1, 0]" ]
	[ "${lines[6]}" = "two taps turn the view by: [0, 0] 4" ]
	[ "${lines[7]}" = "pressed and moved on: True" ]
	[ "${lines[8]}" = "a slow movement comes a moment later, but whole: 0 True None" ]
	[ "${lines[9]}" = "the game ended while it was lifted, then a stroke: True False []" ]
	[ "${lines[10]}" = "against the edge of the screen: False [0, 0] 2" ]       # one look, and never again there
	[ "${lines[11]}" = "in the PC's picture, its pointer free: True True" ]
	[ "${lines[12]}" = "lifted and back, then another window: True False" ]
	# you turned it off: it stays a pen
	mkdir -p "$BATS_TEST_TMPDIR/off/dream"
	echo '{ "tablet": { "games": false } }' > "$BATS_TEST_TMPDIR/off/dream/settings.json"
	run env XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/off" python3 -B "$BATS_TEST_TMPDIR/pen.py" "$DREAM_DIR/bin/pen"
	[ "${lines[1]}" = "held: False False 0" ]
	[ "${lines[11]}" = "in the PC's picture, its pointer free: False False" ]
}

@test "the PC's picture lets go of the pointer while nothing moves, and holds it again for a mouse, not for a finger" {
	command -v python3 > /dev/null || skip "python is not here"
	cat > "$BATS_TEST_TMPDIR/loose.py" <<'PY'
import importlib.machinery, importlib.util, json, os, socket, sys, threading, time
sys.dont_write_bytecode = True
load = importlib.machinery.SourceFileLoader("loose", sys.argv[1])
loose = importlib.util.module_from_spec(importlib.util.spec_from_loader("loose", load))
load.exec_module(loose)
real = loose.neighbour("pen")
os.environ.update(XDG_RUNTIME_DIR=sys.argv[2], HYPRLAND_INSTANCE_SIGNATURE="x")
os.makedirs(sys.argv[2] + "/hypr/x")
talk = socket.socket(socket.AF_UNIX); talk.bind(sys.argv[2] + "/hypr/x/.socket2.sock"); talk.listen()
loose.SOON = (0.05,)
hand, ear = socket.socketpair()
class World:
    did, here, screens, above, spot, windows = [], True, 1, 0, [5, 5], ["com.moonlight_stream.Moonlight"]
class Mouse:
    def __init__(self): World.did.append("lets go"); self.sock = self
    def send(self, *a): pass
    def recv(self, n): return b"x"
    def close(self): pass
class Pen:
    Mouse = Mouse
    def picture(): return World.here
    def pointer(): return World.spot[:]
    def window(): return "0xab"
    def hyprland(what):
        if what.startswith(b"eval"):
            World.did.append("holds" if b'address:0xab' in what else "arrow away" if b"invisible = true" in what else "arrow there" if b"invisible = false" in what else "?")
        return json.dumps([{}] * World.screens if what == b"j/monitors" else {"s": {"levels": {"2": [{}], "3": [{}] * World.above}}} if what == b"j/layers" else [{"class": c} for c in World.windows]).encode()
class Rest:
    sock = ear
    def news(self): return ear.recv(1) == b"r"
loose.neighbour, loose.Rest = lambda name: Pen, Rest
runs = threading.Thread(target=loose.main); runs.start()
news, _ = talk.accept()
def after(said, what=b"", rest=b""):
    World.did.clear()
    if what: news.sendall(what)
    if rest: hand.sendall(rest)
    time.sleep(0.25); print(said + ":", ", ".join(World.did) or "nothing")
after("opens")
after("at rest", rest=b"r")
after("a finger", rest=b"m")
after("at rest again", rest=b"r")
World.spot = [9, 5]; after("a mouse", rest=b"m")
after("more of it", rest=b"m")
after("it rests", rest=b"r")
after("a title changes", b"windowtitlev2>>1,2\n")
World.here = False; after("another window", b"activewindowv2>>2\n"); World.here = True
after("you come back", b"activewindow>>x,y\nactivewindowv2>>1\n")
after("the settings are read anew", b"configreloaded>>\n")
World.above = 1; after("the launcher above", b"custom>>island\n"); World.above = 0
World.screens = 2; after("two screens", b"monitoradded>>x\n"); World.screens = 1
after("one again", b"monitorremoved>>x\n")
loose.main(); print("a second one leaves at once")
World.did.clear(); World.windows = []; news.sendall(b"closewindow>>1\n"); runs.join(3); print("ends with the picture:", not runs.is_alive(), *World.did)
real.hyprland = lambda what: json.dumps({"class": "com.moonlight_stream.Moonlight", "title": World.title}).encode()
for World.title in ("pc - Moonlight", "Moonlight"): print(World.title + ":", real.picture())
PY
	run timeout 20 python3 -B "$BATS_TEST_TMPDIR/loose.py" "$DREAM_DIR/bin/loose" "$BATS_TEST_TMPDIR/r"
	echo "$output"
	[ "$status" -eq 0 ]
	[ "$output" = "$(printf '%s\n' 'opens: arrow away' 'at rest: lets go' 'a finger: nothing' 'at rest again: nothing' 'a mouse: holds' 'more of it: nothing' 'it rests: lets go' 'a title changes: nothing' \
		'another window: arrow there' 'you come back: arrow away, lets go' 'the settings are read anew: arrow away, lets go' 'the launcher above: arrow there' 'two screens: nothing' 'one again: arrow away, lets go' 'a second one leaves at once' \
		'ends with the picture: True arrow there' 'pc - Moonlight: True' 'Moonlight: False')" ]
}

@test "the PC's picture hears from the desktop itself when nothing moves" {
	command -v python3 > /dev/null || skip "python is not here"
	cat > "$BATS_TEST_TMPDIR/rest.py" <<'PY'
import importlib.machinery, importlib.util, os, socket, struct, sys, threading
load = importlib.machinery.SourceFileLoader("loose", sys.argv[1])
loose = importlib.util.module_from_spec(importlib.util.spec_from_loader("loose", load))
load.exec_module(loose)
os.environ.update(XDG_RUNTIME_DIR=sys.argv[2], WAYLAND_DISPLAY="w")
desk = socket.socket(socket.AF_UNIX); desk.bind(sys.argv[2] + "/w"); desk.listen()
def says(who, what, body=b""): return struct.pack("<II", who, 8 + len(body) << 16 | what) + body
def there(number, name):
    b = name + b"\0"; return says(2, 0, struct.pack("<II", number, len(b)) + b + b"\0" * (-len(b) % 4) + struct.pack("<I", 9))
def run():
    c, _ = desk.accept(); c.recv(999)
    whole = there(1, b"wl_seat") + there(2, b"ext_idle_notifier_v1") + says(3, 0, b"\0" * 4)
    c.sendall(whole[:21]); c.sendall(whole[21:])
    asked = b""
    while struct.pack("<III", 6, loose.STILL, 4) not in asked: asked += c.recv(999)
    c.sendall(says(6, 0)); go.wait(3); c.sendall(says(6, 1)); c.close()
go = threading.Event(); threading.Thread(target=run).start()
rest = loose.Rest(); print(rest.news()); go.set(); print(rest.news())
try: rest.news()
except ConnectionError: print("the desktop is gone")
PY
	run timeout 20 python3 -B "$BATS_TEST_TMPDIR/rest.py" "$DREAM_DIR/bin/loose" "$BATS_TEST_TMPDIR"
	echo "$output"
	[ "$output" = "$(printf '%s\n' True False 'the desktop is gone')" ]
}

@test "of a drawing tablet only the pen may be read, never a keyboard" {
	local r
	r="$(grep '^SUBSYSTEM=="input".*SYSTEMD_USER_WANTS' "$BATS_TEST_DIRNAME/../scripts/25-shell.sh")"
	[[ "$r" == *'ENV{ID_INPUT_TABLET}=="1"'*'ENV{ID_INPUT_KEYBOARD}!="1"'*'TAG+="uaccess"'* ]]
	grep -q '^PrivateNetwork=yes' "$DREAM_DIR/session/dream-pen.service"
}

@test "Hyprland itself can read its settings" {
	command -v Hyprland > /dev/null || skip "Hyprland is not here"
	mkdir -m 700 "$BATS_TEST_TMPDIR/run"
	XDG_RUNTIME_DIR="$BATS_TEST_TMPDIR/run" run Hyprland --verify-config -c "$DREAM_DIR/hypr/hyprland.lua"
	[ "$status" -eq 0 ]
	[[ "$output" == *"config ok"* ]]
}

@test "the buttons at the side of a mouse do their own thing, and only those" {
	command -v lua > /dev/null || skip "lua is not here"
	mine '{ "ownKeys": [{ "name": "Copy", "do": "keys CTRL + C", "keys": ["side:3"] }, { "name": "Eleven", "do": "sh true", "keys": ["SHIFT + side:11"] }] }'
	cat > "$BATS_TEST_TMPDIR/side.lua" <<'L'
		package.path = os.getenv("DREAM_DIR") .. "/hypr/?.lua;" .. package.path
		dream = require("parts.read")
		local any any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
		local there, again, screens, on = {}, nil, {}, {}
		hl = { on = function(e, f) on[e] = f end, get_monitors = function() return screens end, unbind = function() print("anew") end, get_devices = function() return there end, define_submap = function() end, timer = function(f) again = f end,
			dsp = setmetatable({ send_shortcut = function(s) return "sends " .. s.mods .. " " .. s.key end }, { __index = any }),
			bind = function(k, d, o) if o.device then print(k, type(d) == "string" and d or "-", o.device.inclusive, table.concat(o.device.list, " ")) end end }
		require("parts.keys")
		dream.keys()
		-- no clock without a screen: "Hyprland --verify-config" crashes on one
		on["config.reloaded"]() assert(not again)
		screens = { {} } on["config.reloaded"]()
		there = { { type = "keyboard", name = "plain-keyboard" }, { type = "pointer", name = "naga-pro-mouse" }, { type = "keyboard", name = "naga-pro-keyboard" } }
		again() again()
L
	run lua "$BATS_TEST_TMPDIR/side.lua"
	[ "$status" -eq 0 ]
	# nothing without the mouse, once anew when it comes, and never the plain keyboard
	[ "$output" = $'anew\nanew\ncode:12\tsends CTRL C\ttrue\tnaga-pro-keyboard\nSHIFT + code:20\t-\ttrue\tnaga-pro-keyboard' ]
}
