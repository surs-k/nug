pragma Singleton

// Pictures and recordings of the screen.
//   part()    drag an area or click a window; the screen stands still meanwhile.
//             The same key again takes the whole screen
//   screen()  the screen you are on        all()  every screen
//   words()   copies the words in an area, read by tesseract
//   record()  records an area, a window or a screen until you call it again
// Pictures go to ~/Screenshots and recordings to ~/Recordings (Settings, "shots"),
// and into the clipboard. The island shows the new one for a moment.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

Singleton {
	id: root

	property bool busy: false              // picking or taking one: notifications wait
	readonly property var own: Settings.all.shots ?? {}
	function place(p) { return p.startsWith("~") ? Settings.user + p.slice(1) : p }
	readonly property string pictures: place(own.folder || "~/Screenshots")
	readonly property string films: place(own.recordings || "~/Recordings")

	function part() { begin({ for: "part", still: true, icon: "screenshot_region", hint: "Drag an area or click a window", more: "Same key again: whole screen" }) }
	function words() { begin({ for: "words", still: true, icon: "text_select_start", hint: "Drag over the words", more: "Esc cancels" }) }
	function screen() { begin({ for: "take", what: () => ["-o", Ui.here().name] }) }
	function all() { begin({ for: "take", what: () => [] }) }

	// ---- first the island makes room -------------------------------------------
	property var job: null
	function begin(what) {
		if (busy) { if (slurp.running && job.for === what.for && what.for !== "words") { job.whole = true; slurp.signal(15) } return }
		const wait = Ui.open !== "" || Ui.flash !== "" || Ui.notice !== ""
		busy = true
		job = what
		Ui.close()
		Ui.flash = ""
		room.interval = wait ? 60 + 280 * Look.pace : 1
		room.start()
	}
	Timer { id: room; onTriggered: { if (root.job.film) root.roll(""); else if (root.job.for === "take") root.take(root.job.what()); else root.pick() } }
	function end() { still = false; busy = false; job = null }

	// ---- picking an area -----------------------------------------------------------
	property bool still: false             // every screen shows the moment you pressed the key
	property int standing: 0
	function pick() {
		standing = 0
		Hypr.run('function() hl.layer_rule({ name = "picking", match = { namespace = "selection" }, no_anim = true }) end')          // or its veil would still fade in the picture
		if (job.still) { still = true; late.start() }
		boxes.running = true
	}
	Timer { id: late; interval: 400; onTriggered: root.ready() }          // a screen that cannot stand still does not stop you
	function stands() { standing++; if (standing >= Quickshell.screens.length) ready() }
	property string found: ""
	function ready() {
		if (!busy || slurp.running || found === "" || (still && late.running && standing < Quickshell.screens.length)) return
		late.stop()
		// not through a pipe: then the same key again would end the sh around it, and slurp stayed on top of everything
		slurp.exec(["sh", "-c", 'exec slurp -d -w 2 -F "$2" -b "$3" -c "$4" -s "$5" -B "$6" << E\n$1\nE', "sh", found, Look.font, hex("#000000", 0.42), hex(Look.accent, 1), hex("#000000", 0), hex("#000000", 0)])
		found = ""
		hint.start()
	}
	Timer { id: hint; interval: 60; onTriggered: if (slurp.running) Ui.tell("Word", { pick: true, icon: root.job.icon, text: root.job.hint, more: root.job.more }, 120000) }
	function hex(c, a) { const q = Qt.color(c), two = v => ("0" + Math.round(v * 255).toString(16)).slice(-2); return "#" + two(q.r) + two(q.g) + two(q.b) + two(a) }

	Process {                              // the windows you can see, then the screens
		id: boxes
		command: ["sh", "-c", "hyprctl -j monitors; echo '#'; hyprctl -j clients; echo '#'; hyprctl -j locked"]
		stdout: StdioCollector {
			onStreamFinished: {
				let out = []
				try {
					const [shows, windows, lock] = text.split("\n#\n").map(t => JSON.parse(t))
					if (lock.locked) { late.stop(); root.end(); return }          // nothing to pick on a locked screen
					const spaces = [].concat(...shows.map(s => [s.activeWorkspace.id, s.specialWorkspace?.id || null]))
					const full = windows.filter(w => w.fullscreen > 0).map(w => w.workspace.id)          // one that fills its workspace hides the others
					out = windows.filter(w => w.mapped && !w.hidden && (w.pinned || (spaces.includes(w.workspace.id) && (w.fullscreen > 0 || !full.includes(w.workspace.id))))).map(w => `${w.at[0]},${w.at[1]} ${w.size[0]}x${w.size[1]}`)
						.concat(shows.map(s => { const flip = s.transform % 2 === 1, w = Math.round((flip ? s.height : s.width) / s.scale), h = Math.round((flip ? s.width : s.height) / s.scale); return `${s.x},${s.y} ${w}x${h}` }))
				} catch (e) { console.warn("windows:", e.message) }
				root.found = out.join("\n") || "0,0 1x1"
				root.ready()
			}
		}
	}
	Process {
		id: slurp
		stdout: StdioCollector { id: area }
		onExited: code => {
			hint.stop()
			if (Ui.flashed.pick) Ui.flash = ""
			const at = area.text.trim()
			root.job.at = /^-?\d+,-?\d+ \d+x\d+$/.test(at) && !/ 1x1$/.test(at) ? at : ""
			if (!root.job.whole && (code !== 0 || !root.job.at)) { root.end(); return }
			settle.interval = root.job.whole || root.meets(root.job.at) ? 60 + 280 * Look.pace : 60
			settle.start()
		}
	}
	function meets(at) {                   // is the island in there? Then its hint has to be gone first
		const [x, y, w, h] = at.split(/[ ,x]/).map(Number)
		return Quickshell.screens.some(s => { const top = Settings.island.side === "bottom" ? s.y + s.height - 60 : s.y; return x < s.x + s.width && x + w > s.x && y < top + 60 && y + h > top })
	}
	Timer { id: settle; onTriggered: { const j = root.job; if (j.for === "words") root.read(j.at); else if (j.for === "film") root.roll(j.whole ? "" : j.at); else root.take(j.whole ? ["-o", Ui.here().name] : ["-g", j.at]) } }

	Variants {
		model: root.still ? Quickshell.screens : []
		PanelWindow {
			id: pane
			required property var modelData
			screen: modelData
			anchors { top: true; bottom: true; left: true; right: true }
			exclusionMode: ExclusionMode.Ignore
			color: "transparent"
			mask: nothing
			Region { id: nothing }
			HoverHandler { cursorShape: Qt.BlankCursor }
			WlrLayershell.namespace: "dream-still"
			WlrLayershell.layer: WlrLayer.Overlay
			ScreencopyView { anchors.fill: parent; captureSource: pane.modelData; onHasContentChanged: if (hasContent) root.stands() }
		}
	}

	// ---- taking it -------------------------------------------------------------------
	function name() { return Qt.formatDateTime(new Date(), "yyyy-MM-dd HH.mm.ss") }
	function take(what) {
		snap.exec(["sh", "-c", `mkdir -p "$1" && f=$1/$2.png && n=2 && while [ -e "$f" ]; do f="$1/$2 $n.png"; n=$((n + 1)); done && shift 2 && grim "$@" "$f" || exit 1
			printf '%s\\n' "$f"; od -An -N8 -j16 --endian=big -tu4 "$f"
			wl-copy -t image/png < "$f" > /dev/null 2>&1`, "sh", pictures, name(), ...what])
	}
	Process {
		id: snap
		stdout: StdioCollector { id: made }
		onExited: code => {
			root.end()
			const l = made.text.split("\n"), size = (l[1] ?? "").trim().split(/\s+/)
			if (code !== 0) Ui.tell("Word", { icon: "error", text: "The picture could not be saved", more: "Is the disk full?", tone: "bad" }, 5000)
			else root.show({ file: l[0], about: size[0] + " × " + size[1] })
		}
	}
	function show(what) { Ui.tell("Shot", what, what.video ? 8000 : 5000) }

	// ---- reading words -----------------------------------------------------------------
	function read(at) {
		ocr.exec(["sh", "-c", `command -v tesseract > /dev/null || exit 3
			l=$(tesseract --list-langs 2> /dev/null | tail -n +2 | grep -vx osd | head -n 4 | paste -sd+)
			t=$(grim -s 3 -g "$1" - | tesseract stdin stdout -l "\${l:-eng}" --psm 6 2> /dev/null) || exit 1
			t=$(printf '%s' "$t" | sed 's/[[:space:]]*$//' | cat -s)
			[ -n "$t" ] && printf '%s' "$t" | wl-copy > /dev/null 2>&1; printf '%s' "$t"`, "sh", at])
	}
	Process {
		id: ocr
		stdout: StdioCollector { id: said }
		onExited: code => {
			root.end()
			const t = said.text.trim(), n = t === "" ? 0 : t.split(/\s+/).length
			if (code === 3) Ui.tell("Word", { icon: "error", text: "Reading words needs the program tesseract", tone: "warn" }, 5000)
			else if (n === 0) Ui.tell("Word", { icon: "search_off", text: "No words found there" }, 3000)
			else Ui.tell("Word", { icon: "content_copy", text: n === 1 ? "1 word copied" : n + " words copied", more: t.replace(/\s+/g, " ") }, 4000)
		}
	}

	// ---- what you can do with one ----------------------------------------------------------
	function copy(file) { Quickshell.execDetached(["sh", "-c", 'case $1 in *.png) wl-copy -t image/png < "$1" ;; *) printf "file://%s" "$2" | wl-copy -t text/uri-list ;; esac', "sh", file, link(file)]); Ui.tell("Word", { icon: "content_copy", text: "Copied" }) }
	function link(file) { return encodeURI(file).replace(/'/g, "%27").replace(/#/g, "%23").replace(/\?/g, "%3F") }
	function open(file) { Ui.flash = ""; Apps.run(["xdg-open", file], "open") }
	function edit(file) { Ui.flash = ""; Apps.run(["satty", "-f", file, "-o", file.replace(/\.png$/, " edited.png"), "--copy-command", "wl-copy"], "satty") }
	function folder(file) {                // with the file marked, if the file manager can do that
		Ui.flash = ""
		Apps.run(["sh", "-c", `gdbus call --session --timeout 5 --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 --method org.freedesktop.FileManager1.ShowItems "['file://$2']" "" > /dev/null 2>&1 || exec xdg-open "$1"`, "sh", file.replace(/\/[^/]*$/, ""), link(file)], "folder")
	}
	function remove(file) { Quickshell.execDetached(["gio", "trash", "--", file]); Ui.tell("Word", { icon: "delete", text: "Moved to the trash" }) }

	// ---- recording ---------------------------------------------------------------------------
	// gpu-screen-recorder does it on the graphics card, and on the processor where the card
	// cannot, as in a virtual machine: without being told so it stopped at once. It lives on its own, so a
	// restart of the desktop does not end it; a note in the runtime folder says which one it is.
	property bool recording: false
	property date since                    // when it began
	property string time: ""               // "0:42" while it runs
	property string film: ""               // the file it writes
	property int pid: 0
	property bool asked: false             // you just started one; it is not running yet
	readonly property string notes: Quickshell.env("XDG_RUNTIME_DIR") + "/dream"

	function record(all) {
		if (recording) { stop(); return }
		if (!busy) has.start = all === true
		if (busy) begin({ for: "film" }); else has.running = true
	}
	Process {
		id: has
		property bool start: false
		command: ["sh", "-c", "command -v gpu-screen-recorder"]
		onExited: code => {
			if (code !== 0) Ui.tell("Word", { icon: "error", text: "Recording needs the program gpu-screen-recorder", tone: "warn" }, 5000)
			else if (start) root.begin({ for: "take", film: true })
			else root.begin({ for: "film", icon: "screen_record", hint: "Drag an area or click a window", more: "Same key again: whole screen" })
		}
	}
	function roll(at) {                    // at is "x,y wxh", or empty for the screen you are on
		const box = at.match(/^(-?\d+),(-?\d+) (\d+)x(\d+)$/), file = films + "/" + name() + ".mp4", now = Date.now()
		const what = box ? ["-w", "region", "-region", (box[3] & ~1) + "x" + (box[4] & ~1) + (box[1] < 0 ? "" : "+") + box[1] + (box[2] < 0 ? "" : "+") + box[2]] : ["-w", Ui.here().name]
		Apps.run(["sh", "-c", 'mkdir -p "$1" "$2" && printf "%s\\n%s\\n%s\\n" "$$" "$3" "$4" > "$2/recording" && shift 4 && exec env --default-signal=INT gpu-screen-recorder "$@" > /dev/null 2>&1', "sh",
			films, notes, file, String(now), ...what, "-f", "60", "-cursor", "yes", "-fallback-cpu-encoding", "yes", ...(own.sound === false ? [] : ["-a", "default_output"]), "-o", file], "recording")
		end()
		asked = true
		film = file
		since = new Date(now)
		watch.running = true
	}
	function stop() { if (pid > 0) Quickshell.execDetached(["kill", "-INT", String(pid)]) }
	Process {                              // waits, without doing anything, until the recorder ends; also after a restart
		id: watch
		running: true
		command: ["sh", "-c", `f=$1/recording; for i in 1 2 3 4 5 6 7 8 9 10; do [ -s "$f" ] && break; [ "$i" = 1 ] && [ "$2" = first ] && exit 1; sleep 0.1; done
			{ read -r pid; read -r file; read -r at; } < "$f" || exit 1
			for i in 1 2 3 4 5 6 7 8 9 10 11; do      # sh and env run under this number first, for a moment
				case $(cat "/proc/$pid/comm" 2> /dev/null) in gpu-screen-reco*) break ;; sh|env|perl|start) sleep 0.1 ;; *) i=11 ;; esac
				[ "$i" = 11 ] && { rm -f "$f"; exit 1; }
			done
			printf '%s\n%s\n%s\n' "$pid" "$at" "$file"; tail --pid="$pid" -f /dev/null; kill -0 "$pid" 2> /dev/null || rm -f "$f"`, "sh", root.notes, root.asked ? "" : "first"]
		stdout: SplitParser {
			property var got: []
			onRead: l => {
				got.push(l)
				if (got.length < 3) return
				root.pid = Number(got[0]); root.since = new Date(Number(got[1])); root.film = got[2]; got = []
				root.recording = true
				root.asked = false
				beat.go()
			}
		}
		onExited: {
			if (!root.recording && !root.asked) return          // nothing was running when the desktop started
			root.recording = false
			root.asked = false
			root.pid = 0
			root.time = ""
			const s = Math.round((Date.now() - root.since) / 1000)
			look.of = root.film
			look.exec(["sh", "-c", `[ -s "$1" ] || exit 1; rm -f "$2"/recording-*.png; p=$2/recording-$3.png
				ffmpeg -nostdin -v error -y -i "$1" -frames:v 1 -vf scale=432:-2 "$p" > /dev/null 2>&1 || p=
				d=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$1" 2> /dev/null); printf '%s\n%s\n%s\n' "$p" "\${d:-$4}" "$(stat -c %s "$1")"`, "sh", root.film, root.notes, String(Date.now()), String(s)])
		}
	}
	Timer { id: beat; onTriggered: go(); function go() { if (!root.recording) return; const ms = Date.now() - root.since; root.time = root.length(ms / 1000); interval = 1005 - ms % 1000; restart() } }
	function length(s) { const t = Math.max(0, Math.floor(s)), two = n => String(n).padStart(2, "0"); return t >= 3600 ? Math.floor(t / 3600) + ":" + two(Math.floor(t / 60) % 60) + ":" + two(t % 60) : Math.floor(t / 60) + ":" + two(t % 60) }
	Process {
		id: look
		property string of
		stdout: StdioCollector { id: facts }
		onExited: code => {
			const f = facts.text.split("\n"), mb = Number(f[2]) / 1e6, about = code === 0 ? root.length(Number(f[1])) + ", " + (mb < 10 ? Math.max(0.1, mb).toFixed(1) : Math.round(mb)) + " MB" : ""
			const what = { file: of, video: true, picture: f[0], about: about }
			if (code !== 0) Notices.say({ key: "film", name: "Screen recording", glyph: "screen_record", title: "The recording did not work", text: "The recorder stopped by itself and saved nothing.", stays: true })
			else if (Ui.open === "") root.show(what)
			else Notices.say({ key: "film", name: "Screen recording", glyph: "screen_record", title: "Recording saved", text: about, run: () => root.open(of), actions: [{ text: "Open folder", run: () => root.folder(of) }] })
		}
	}
}
