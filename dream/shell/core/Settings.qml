pragma Singleton

// Every choice the desktop knows, in one place.
//   defaults.json                      what it ships with; an update replaces it
//   ~/.config/dream/settings.json      only what you changed; the Settings
//                                      window writes it, and so can you
// Saving either file by hand works at once, nothing needs a restart.

import QtQml
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io

Singleton {
	id: root

	readonly property string user: Quickshell.env("HOME")
	readonly property string dir: (Quickshell.env("XDG_CONFIG_HOME") || user + "/.config") + "/dream"
	readonly property string state: (Quickshell.env("XDG_STATE_HOME") || user + "/.local/state") + "/dream"
	readonly property var home: all.home ?? {}

	readonly property var shipped: parse(base.text(), "defaults.json") ?? {}
	property var mine: parse(file.text(), "settings.json") ?? {}
	property bool typo: false              // your file can't be read; the Settings window says so, and nothing is overwritten
	readonly property var all: merge(shipped, mine)

	readonly property var look: all.look ?? {}
	readonly property var island: all.island ?? {}
	readonly property var sides: all.sides ?? {}
	readonly property var light: all.light ?? {}
	readonly property var night: all.night ?? {}
	readonly property var input: all.input ?? {}
	readonly property var updates: all.updates ?? {}
	readonly property var speed: all.speed ?? {}
	readonly property var terminal: all.terminal ?? {}
	readonly property var sky: all.sky ?? {}
	readonly property var clock: all.clock ?? {}
	readonly property var launcher: all.launcher ?? {}
	readonly property var notifications: all.notifications ?? {}
	readonly property var windows: all.windows ?? {}
	readonly property var away: all.away ?? {}
	readonly property var lock: all.lock ?? {}
	readonly property var apps: all.apps ?? {}
	readonly property var keys: all.keys ?? {}

	function plain(v) { return v !== null && typeof v === "object" && !Array.isArray(v) }

	// your things over what ships. A value of the wrong kind, words where a number
	// belongs, is passed over, so a slip in your file can't take the desktop down
	function merge(a, b) {
		const out = Object.assign({}, a)
		for (const k in b) {
			const was = a?.[k], now = b[k]
			if (plain(was) && plain(now)) out[k] = merge(was, now)
			else if (was === undefined || was === null || (now !== null && typeof was === typeof now && Array.isArray(was) === Array.isArray(now) && !plain(was))) out[k] = now
		}
		return out
	}

	function dig(obj, path) {
		let v = obj
		for (const k of path.split(".")) v = v?.[k]
		return v
	}
	function get(path) { return dig(all, path) }
	function changed(path) { return dig(mine, path) !== undefined }
	function original(path) { return dig(shipped, path) }

	// set("island.height", 34) keeps the change; a value equal to the shipped one
	// is taken out again, so your file holds only what differs
	function set(path, value) {
		const keys = path.split("."), last = keys.pop()
		const next = JSON.parse(JSON.stringify(mine))
		let at = next
		for (const k of keys) { if (!plain(at[k])) at[k] = {}; at = at[k] }
		if (value === undefined || JSON.stringify(value) === JSON.stringify(dig(shipped, path))) delete at[last]
		else at[last] = value
		mine = prune(next)
		saveSoon.restart()
	}
	function reset(path) { set(path, undefined) }
	function hurry() { if (saveSoon.running) { saveSoon.stop(); saveSoon.triggered() } }      // for what you want to see at once

	// things you made yourself: ~/.config/dream/island/*.qml, tiles/*.qml and side/*.qml
	property list<string> own: []
	function ownView(name) { return own.includes("island/" + name) }
	function ownPiece(name) { return own.includes("side/" + name) }
	function ownTile(name) { return own.includes("tiles/" + name) }

	function time(d) {
		const s = clock.seconds ? ":ss" : ""
		return clock.hours24 ? Qt.formatDateTime(d, "HH:mm" + s) : Qt.formatDateTime(d, "h:mm" + s + " AP").replace(/ ?[AP]M$/i, "")
	}

	signal saved()                         // your file is on the disk, or you changed it yourself

	// while you leaf through themes the desktop shows one that is not in the file yet.
	// Whoever reads the file (bin/dress) has to wait until it is
	property string written: "{}"          // "look" as it stands in the file
	property string sent: "{}"
	readonly property bool settled: JSON.stringify(mine.look ?? {}) === written

	function prune(o) {
		for (const k in o) if (plain(o[k])) { prune(o[k]); if (Object.keys(o[k]).length === 0) delete o[k] }
		return o
	}

	function parse(text, what) {
		if (text.trim() === "") return {}
		try { const v = JSON.parse(text); if (plain(v)) return v; throw new Error("it has to start with {") }
		catch (e) { console.warn(what + ": " + e.message); return null }
	}

	FileView { id: base; path: Qt.resolvedUrl("../defaults.json"); blockLoading: true }
	FileView {
		id: file
		path: root.dir + "/settings.json"
		blockLoading: true
		watchChanges: true
		printErrors: false
		atomicWrites: true
		onFileChanged: reload()
		onLoaded: {
			const v = root.parse(text(), "settings.json")
			root.typo = v === null
			if (v && !saveSoon.running) { root.mine = v; root.written = JSON.stringify(v.look ?? {}) }
			root.saved()
		}
		onSaved: { root.written = root.sent; root.saved() }
	}
	// your own tiles, views and pieces: a new one is there at once, and so is
	// every change you save in one
	Process {
		id: seek
		running: true
		command: ["sh", "-c", 'cd "$1" 2> /dev/null || mkdir -p "$1" && cd "$1" && mkdir -p tiles island side && find tiles island side -maxdepth 1 -name "*.qml" -size +0', "sh", root.dir]
		stdout: StdioCollector { onStreamFinished: { root.own = text.split("\n").filter(f => f).map(f => f.slice(0, -4)).sort(); folders.active = true } }
	}
	Instantiator {
		id: folders
		active: false
		model: ["tiles", "island", "side"]
		FolderListModel {
			required property string modelData
			folder: "file://" + root.dir + "/" + modelData
			nameFilters: ["*.qml"]
			showDirs: false
			onCountChanged: again.restart()
		}
	}
	Timer { id: again; interval: 150; onTriggered: seek.running = true }
	Instantiator {
		model: root.own
		FileView {
			required property string modelData
			path: root.dir + "/" + modelData + ".qml"
			preload: false
			printErrors: false
			watchChanges: true
			onFileChanged: fresh.restart()
		}
	}
	Timer { id: fresh; interval: 200; onTriggered: Quickshell.reload(false) }
	Timer {
		id: saveSoon
		interval: 250
		onTriggered: if (!root.typo) { root.sent = JSON.stringify(root.mine.look ?? {}); file.setText(JSON.stringify(root.mine, null, "\t") + "\n") }
	}
}
