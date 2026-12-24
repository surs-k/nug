pragma Singleton

// Emoji and symbols: the lists in shell/data, the ones you use most, and putting
// one where you write.

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	// { signs: [[sign, name, all words, the name in small letters]], groups: [{ name, icon, from }], liked: { sign: place } }; read when first needed
	property var books: ({})
	function book(kind) {
		if (books[kind]) return books[kind]
		const signs = [], groups = [], liked = {}
		for (const l of (kind === "emoji" ? emoji : symbols).text().split("\n")) {
			if (l === "" || l.startsWith("# ")) continue
			const p = l.split("\t")
			if (l.startsWith("* ")) l.split(" ").forEach((e, i) => liked[e] = i)
			else if (l.startsWith("= ")) groups.push({ name: p[0].slice(2), icon: p[1], from: signs.length })
			else { const name = Apps.clean(p[1]).replace(/,/g, ""); signs.push([p[0], p[1], " " + name + " " + Apps.clean(p[2]), name]) }
		}
		return books[kind] = { signs: signs, groups: groups, liked: liked }
	}
	FileView { id: emoji; path: Quickshell.shellDir + "/data/emoji.txt"; preload: false; blockLoading: true }
	FileView { id: symbols; path: Quickshell.shellDir + "/data/symbols.txt"; preload: false; blockLoading: true }

	// ---- the ones you use --------------------------------------------------------
	property var used: ({})                // { emoji: { "😀": [times, last day] }, symbols: … }
	readonly property int today: Math.floor(Date.now() / 864e5)
	function worth(kind, sign) { const u = used[kind]?.[sign]; return u ? u[0] * Math.pow(0.97, Math.max(0, today - u[1])) : 0 }
	function often(kind, most) {
		const mine = Object.keys(used[kind] ?? {}).sort((a, b) => worth(kind, b) - worth(kind, a)).slice(0, most), all = book(kind).signs
		return mine.map(s => all.find(e => e[0] === s)).filter(e => e)
	}

	// every word you typed has to begin one of its words; whole words count more, and the name most
	function find(kind, text) {
		const q = Apps.clean(text.trim()), parts = q.split(/\s+/), out = [], met = {}, liked = book(kind).liked
		book(kind).signs.forEach((e, i) => {
			const words = e[2], name = e[3]
			if (met[e[0]] || !(e[0] === text.trim() || parts.every(p => words.includes(" " + p)))) return
			met[e[0]] = true
			const fit = name === q ? 50 : name.startsWith(q + " ") ? 42 : (" " + name + " ").includes(" " + q + " ") ? 36 : name.startsWith(q) ? 34
				: (words + " ").includes(" " + q + " ") ? 28 : (" " + name).includes(" " + q) ? 25 : 0
			out.push([fit + (liked[e[0]] ? 20 - liked[e[0]] * 0.3 : 0) + Math.min(40, worth(kind, e[0]) * 8) - i / 1e4, e])
		})
		return out.sort((a, b) => b[0] - a[0]).map(o => o[1])
	}

	// ---- into the window you write in ---------------------------------------------------
	// It is always copied. If a window was in use it is also typed there; programs of the
	// old kind (X11) mix up signs typed this way, so for them copying has to do.
	function put(kind, sign) {
		const w = Wins.now, type = typing && w !== null && w.lastIpcObject?.xwayland !== true
		const mine = Object.assign({}, used), of = Object.assign({}, mine[kind])
		of[sign] = [Math.round(worth(kind, sign) * 100) / 100 + 1, today]
		mine[kind] = of
		used = mine
		store.setText(JSON.stringify(used) + "\n")
		Quickshell.clipboardText = sign
		Ui.close()
		if (type) { write.sign = sign; write.restart() } else Ui.tell("Word", { icon: "content_copy", text: sign + "  Copied" })
	}
	Timer { id: write; property string sign; interval: 90; onTriggered: Quickshell.execDetached(["wtype", "--", sign]) }
	property bool typing: false
	Process { running: true; command: ["sh", "-c", "command -v wtype"]; onExited: code => root.typing = code === 0 }

	FileView {
		id: store
		path: Settings.state + "/signs.json"
		blockLoading: true
		printErrors: false
		onLoaded: { try { root.used = JSON.parse(text() || "{}") } catch (e) {} }
	}
}
