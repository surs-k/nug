pragma Singleton

// One line of help at the top of a new terminal, now and then.
// The list is hints.json. This part counts what you use, picks the next hint
// and writes it to ~/.local/state/dream/hint, ready to be shown; the terminal
// (bin/terminal/hint.py) only reads that line, so a hint costs no time.
// What you use often is never hinted at, unless the hint is about something
// beyond the key ("beyond"), and one you saw three times rests.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	readonly property var every: { try { return JSON.parse(list.text() || "[]") } catch (e) { console.warn("hints.json:", e.message); return [] } }
	property var lacks: null               // the ids whose program is not here; null until that is known
	property var book: ({ used: {}, shown: {}, last: 0 })     // { id: [how many times, on which day] }
	property bool read: false
	property string now: ""                // the id that is written down
	readonly property int today: Math.floor(Date.now() / 864e5)

	// ---- what you use --------------------------------------------------------
	function use(does) {
		const k = KeyList.all.find(k => k.does === does)
		if (!k || !every.some(h => h.key === k.id)) return
		const [n, day] = book.used[k.id] ?? [0, 0]
		note("used", k.id, [n + 1, today])
		if (often(k.id) && every.some(h => h.id === now && h.key === k.id && !h.beyond)) write()
	}
	function often(key) { const u = book.used[key]; return !!u && u[0] >= 3 && today - u[1] < 60 }
	function note(what, id, value) {
		const next = JSON.parse(JSON.stringify(book))
		next[what][id] = value
		book = next
		keep.restart()
	}
	Connections { target: Ui; function onOpenChanged() { if (Ui.open) root.use("open " + Ui.open + (Ui.page ? "." + Ui.page : "")) } }
	Connections { target: KeyList; function onActed(name) { root.use("do " + name) } }

	// ---- the next one ----------------------------------------------------------
	function key(h) { const k = KeyList.find(h.key), c = k?.keys.find(c => !/^(SUPER|ALT|CTRL)$/.test(c)) ?? k?.keys[0]; return c ? KeyList.pretty(c, k.series).join(" ") : "" }
	function pick() {
		const can = every.filter(h => !lacks.includes(h.id) && (!h.key || (key(h) !== "" && (h.beyond || !often(h.key)))))
		const seen = h => book.shown[h.id] ?? [0, 0], fresh = can.filter(h => seen(h)[0] % 3 !== 0 || seen(h)[0] === 0 || today - seen(h)[1] > 45)
		// the ones seen least come first, in the order of the list
		return least(fresh, h => seen(h)[0]) ?? least(can, h => seen(h)[1])
	}
	function least(these, by) { return these.reduce((a, h) => a === null || by(h) < by(a) ? h : a, null) }
	// "sometimes": the first terminal of a day, and later ones when two hours have passed
	function from() {
		const how = Settings.terminal.hints
		if (how === "always") return 0
		if (how === "never") return 99999999999
		const last = new Date(book.last * 1000), dawn = new Date(last)
		dawn.setHours(24 + 4, 0, 0, 0)
		return Math.floor(Math.min(book.last + 7200, dawn.getTime() / 1000))
	}
	function paint(colour) { const c = Qt.color(colour); return "\x1b[38;2;" + [c.r, c.g, c.b].map(v => Math.round(v * 255)).join(";") + "m" }
	function write() {
		if (!read || lacks === null) return
		const h = pick()
		if (!h) return
		const what = h.key ? key(h) : h.run
		now = h.id
		// when, how many letters wide, and the line itself
		file.setText(from() + " " + (what.length + 2 + h.say.length) + "\n"
			+ paint(Look.accentText) + what + "  " + paint(Look.mix(Look.base, Look.text, Look.dark ? 0.62 : 0.74)) + h.say + "\x1b[0m\n")
	}
	readonly property string cares: JSON.stringify([Settings.terminal.hints, Settings.keys, Look.accentText.toString(), Look.text.toString(), Look.base.toString()])
	onCaresChanged: soon.restart()
	Timer { id: soon; interval: 600; onTriggered: root.write() }

	// the terminal writes "used" and the moment into the file when it has shown it
	function look() {
		const m = /^used (\d+)/.exec(file.text())
		if (!m) return
		if (now) { const next = JSON.parse(JSON.stringify(book)); next.shown[now] = [(next.shown[now]?.[0] ?? 0) + 1, today]; next.last = Number(m[1]); book = next; keep.restart() }
		write()
	}
	FileView { id: list; path: Quickshell.shellDir + "/../hints.json"; blockLoading: true }
	FileView {
		id: file
		path: Settings.state + "/hint"
		watchChanges: true
		printErrors: false
		atomicWrites: false
		blockWrites: true
		onFileChanged: reload()
		onLoaded: root.look()
	}
	FileView {
		id: store
		path: Settings.state + "/hints.json"
		printErrors: false
		onLoaded: { try { root.book = Object.assign({ used: {}, shown: {}, last: 0 }, JSON.parse(text())) } catch (e) {} root.read = true; root.write() }
		onLoadFailed: { root.read = true; root.write() }
	}
	Timer { id: keep; interval: 800; onTriggered: store.setText(JSON.stringify(root.book) + "\n") }

	// what is on this computer: a name is a command, anything with a / is a file
	Process {
		running: true
		command: ["sh", "-c", `
			while [ $# -gt 1 ]; do
				case $2 in
					zsh) case $SHELL in */zsh) [ -d "\${ZDOTDIR:-$HOME/.config/zsh}/conf.d/hyde" ] ;; *) false ;; esac ;;
					"~"*) [ -e "$HOME\${2#"~"}" ] ;;
					*/*) [ -e "$2" ] ;;
					*) command -v "$2" > /dev/null ;;
				esac || echo "$1"
				shift 2
			done`, "sh", ...root.every.reduce((all, h) => all.concat(...(h.zsh ? ["zsh"] : []).concat(h.needs ?? []).map(n => [h.id, n])), [])]
		stdout: StdioCollector { onStreamFinished: { root.lacks = text.split("\n").filter(l => l); root.write() } }
	}
}
