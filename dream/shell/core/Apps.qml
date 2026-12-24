pragma Singleton

// The programs on this PC: finding them, starting them, and remembering
// which ones you use, so those come first.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	readonly property var every: [...DesktopEntries.applications.values].filter(a => !a.noDisplay).sort((a, b) => a.name.localeCompare(b.name))
	readonly property var hidden: Settings.launcher.hidden ?? []
	readonly property var list: every.filter(a => !hidden.includes(a.id))
	function hide(app) { if (!hidden.includes(app.id)) Settings.set("launcher.hidden", [...hidden, app.id]) }
	function unhide(app) { Settings.set("launcher.hidden", hidden.filter(id => id !== app.id)) }

	// ---- the ones you use ------------------------------------------------------
	property var used: ({})                // { "org.kde.dolphin": [times, last day] }
	readonly property int today: Math.floor(Date.now() / 864e5)
	// often and lately counts most; a program not used for weeks sinks again.
	// One you never started but gave a key counts a little.
	function worth(id) {
		const u = used[id]
		return (u ? u[0] * Math.pow(0.97, Math.max(0, today - u[1])) : 0) + (keyed[id] ?? 0)
	}
	readonly property var keyed: {
		const out = {}, does = KeyList.all.filter(k => k.group === "Programs").map(k => k.does.startsWith("app ") ? Settings.apps[k.does.slice(4)] : k.does.replace(/^\S+ /, ""))
		does.forEach((c, i) => { const a = every.find(a => starts(a, c)); if (a && !out[a.id]) out[a.id] = 0.9 - i * 0.05 })
		return out
	}
	readonly property var usual: [...list].sort((a, b) => worth(b.id) - worth(a.id) || a.name.localeCompare(b.name))

	// is this the program a command starts? "flatpak run org.x.Y", "kitty -1", "~/bin/x"
	function starts(app, command) {
		const w = (command ?? "").split(" ").filter(s => s && !s.startsWith("-")), tail = s => s.split("/").pop()
		return w.length > 0 && (w.includes(app.id) || (w[0] !== "flatpak" && tail(w[0]) === tail(app.command[0] ?? "")))
	}
	// the programs chosen in Settings are also found by what they are for
	readonly property var roles: ({ terminal: "Terminal", files: "Files", browser: "Web browser", editor: "Text editor" })
	readonly property var roleOf: { const o = {}; for (const r in roles) { const a = every.find(a => starts(a, Settings.apps[r])); if (a && !o[a.id]) o[a.id] = roles[r] } return o }

	// ---- finding -----------------------------------------------------------------
	function clean(s) { return (s ?? "").toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "") }

	// how well a name fits what you typed: 0 is no fit
	function fit(name, q) {
		const n = clean(name)
		if (n === "" || q === "") return 0
		if (n === q) return 100
		if (n.startsWith(q)) return 90 - Math.min(24, n.length - q.length) / 2
		const words = n.split(/[\s\-_./,()]+/).filter(w => w)
		if (words.some(w => w.startsWith(q))) return 75 - Math.min(20, n.length - q.length) / 4
		const parts = q.split(/\s+/)
		if (parts.length > 1 && parts.every(p => words.some(w => w.startsWith(p)))) return 72
		if (q.length > 1 && words.map(w => w.charAt(0)).join("").startsWith(q)) return 65
		if (q.length > 1 && n.includes(q)) return q.length > 3 ? 55 : 25
		if (q.length < 3) return 0
		if (q.length > 3 && [n, ...words].some(w => slip(w, q))) return 50 - Math.min(20, Math.abs(n.length - q.length)) / 4
		// letters in the right order, close together: "frfx" finds Firefox
		let at = -1, gaps = 0
		for (const c of q) { const i = n.indexOf(c, at + 1); if (i < 0) return 0; if (at >= 0) gaps += i - at - 1; at = i }
		return n.charAt(0) === q.charAt(0) && gaps <= q.length ? 35 - gaps : 0
	}
	// the same word with a letter wrong, missing, too many, or two swapped
	function slip(word, q) {
		const most = q.length > 7 ? 2 : 1
		if (word.length < q.length - most || word.charAt(0) !== q.charAt(0) && word.charAt(1) !== q.charAt(0) && word.charAt(0) !== q.charAt(1)) return false
		const w = word.slice(0, q.length + most)
		let two = [], one = Array.from({ length: w.length + 1 }, (_, j) => j)
		for (let i = 1; i <= q.length; i++) {
			const row = [i]
			for (let j = 1; j <= w.length; j++) {
				const same = q[i - 1] === w[j - 1]
				row[j] = Math.min(one[j] + 1, row[j - 1] + 1, one[j - 1] + (same ? 0 : 1))
				if (i > 1 && j > 1 && q[i - 1] === w[j - 2] && q[i - 2] === w[j - 1]) row[j] = Math.min(row[j], two[j - 2] + 1)
			}
			two = one; one = row
		}
		// what is left of the word does not count: you may still be typing it
		return Math.min(...one.slice(Math.max(0, q.length - most))) <= most
	}
	// every program that fits: [how well, the program, what it is]
	readonly property var book: every.map(a => ({ app: a, role: roleOf[a.id] ?? "", kind: a.genericName, words: a.keywords.map(k => clean(k)), about: clean(a.comment) }))
	function rank(text) {
		const q = clean(text.trim()), out = []
		if (q === "") return out
		for (const b of book) {
			let s = fit(b.app.name, q), what = b.role || b.kind
			if (s < 95) s = Math.max(s, fit(b.role, q) * 0.99)
			if (s < 60) {
				s = Math.max(s, fit(b.app.genericName, q) * 0.8, fit(b.app.id.split(".").pop(), q) * 0.7)
				if (b.words.includes(q)) s = Math.max(s, 58)
				else if (q.length > 1 && b.words.some(w => w.startsWith(q))) s = Math.max(s, 50)
				else if (q.length > 3 && b.about.includes(q)) s = Math.max(s, 30)
			}
			if (s <= 0) continue
			if (hidden.includes(b.app.id)) out.push([s * 0.4, b.app, "Hidden from the list"])
			else out.push([s + Math.min(20, Math.log2(1 + worth(b.app.id)) * 6), b.app, what === b.app.name ? "" : what])
		}
		return out.sort((x, y) => y[0] - x[0] || x[1].name.localeCompare(y[1].name))
	}
	function find(text) { return text.trim() === "" ? usual : rank(text).map(r => r[1]) }

	// ---- starting ------------------------------------------------------------------
	function count(app) {
		const next = Object.assign({}, used)
		next[app.id] = [Math.round((worth(app.id) - (keyed[app.id] ?? 0)) * 100) / 100 + 1, today]
		used = next
		store.setText(JSON.stringify(used) + "\n")
	}
	function start(app) {
		count(app)
		run(app.runInTerminal ? [...(Settings.apps.terminal || "kitty").split(" "), "-e", ...app.command] : app.command, app.id, app.workingDirectory)
	}
	// one of the program's own extra actions, such as "New private window"
	function act(app, action) { count(app); run(action.command, app.id, app.workingDirectory) }

	// each program gets a place of its own, so it lives on when the desktop restarts
	// bin/start sees to that, and to the terminal that stands ready
	function run(command, name, folder) {
		Quickshell.execDetached({ command: [Quickshell.shellDir + "/../bin/start", (name || command[0]).split("/").pop(), ...command], workingDirectory: folder || Settings.user })
	}
	// a line as you would type it; only one with signs a shell reads goes through a shell
	function shell(line, name) {
		const words = line.replace(/^\s*exec\s+/, "").trim()
		run(/[;&|<>`$(){}'"\\*?~#\n]|^\w+=/.test(words) ? ["sh", "-c", line] : words.split(/\s+/), name || words.split(" ")[0])
	}

	// the launcher's picture, small and always ready, so it is there at once
	readonly property string picture: Look.wallpaper === "" ? "" : Papers.url(Look.wallpaper.slice(7))
	Image { source: Settings.launcher.picture ? root.picture : ""; sourceSize.height: 560; asynchronous: true }

	FileView {
		id: store
		path: Settings.state + "/used.json"
		blockLoading: true
		printErrors: false
		onLoaded: { try { root.used = JSON.parse(text() || "{}") } catch (e) {} }
	}
	Process { running: true; command: ["mkdir", "-p", Settings.state, Settings.dir] }
}
