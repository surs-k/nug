pragma Singleton

// Notifications. This is the one place they arrive. It keeps the last 100,
// newest first, and decides what the island shows. A program is one of:
//   important   comes out even when it is quiet, and stays until you click it
//   normal      comes out for a few seconds, then waits in the list
//   silent      goes straight to the list
// You choose that in Settings. Anything urgent, and a backup that failed, is
// always important. An error stays until you click it, whoever sends it.
//
// The desktop's own parts speak here too, and can change what they said:
//   Notices.say({ key: "timer", name: "Timer", glyph: "timer", title: "Time is up",
//                 level: "important", actions: [{ text: "5 more minutes", run: () => … }] })

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Notifications

Singleton {
	id: root

	property var list: []                  // newest first, each one a Note (see the end of this file)
	readonly property int count: list.length
	readonly property int unseen: list.reduce((n, note) => n + (note.fresh ? 1 : 0), 0)      // came since you last looked: the sign beside the time

	// ---- how much a program may say ------------------------------------------
	readonly property var choices: Settings.notifications.apps ?? {}
	readonly property var meaning: ({
		important: "They come out even when it is quiet, and stay until you click them.",
		normal: "They come out for " + Settings.notifications.seconds + " seconds, then wait in the list.",
		silent: "They go straight to the list."
	})
	property var known: []                 // names of the programs that have sent something, for Settings
	function levelOf(name) {
		const k = Object.keys(choices).find(k => k.toLowerCase() === name.toLowerCase())
		return ["important", "normal", "silent"].includes(choices[k]) ? choices[k] : "normal"
	}
	function setLevel(name, to) {
		const next = Object.assign({}, choices), was = Settings.original("notifications.apps")?.[name] ?? "normal"
		if (to === was) delete next[name]; else next[name] = to
		Settings.set("notifications.apps", next)
	}
	// right after you log in the programs' names and pictures are not known yet
	readonly property bool knows: DesktopEntries.applications.values.length > 0
	onKnowsChanged: Qt.callLater(() => { for (const n of list) if (n.from) { read(n); remember(n.name) } })
	function remember(name) {
		if (!knows || known.includes(name) || known.length >= 200) return
		known = known.concat([name]).sort((a, b) => a.localeCompare(b))
		names.setText(JSON.stringify(known) + "\n")
	}
	FileView {
		id: names
		path: Settings.state + "/notified.json"
		blockLoading: true
		printErrors: false
		onLoaded: { try { root.known = JSON.parse(text() || "[]") } catch (e) {} }
	}

	// ---- when only important ones come out -------------------------------------
	readonly property bool filled: {       // a film or a game has the whole screen you are on
		const w = Hyprland.focusedWorkspace
		return (w?.hasFullscreen ?? false) && [...w.toplevels.values].some(t => t.wayland?.fullscreen)
	}
	readonly property bool calm: Modes.quiet || Modes.game || (Settings.notifications.quietInFullscreen && filled)
	property var back: []                  // held back meanwhile
	onCalmChanged: {
		if (calm) { leave(); return }
		const came = back.filter(n => n.fresh && list.includes(n)), rest = came.filter(n => !n.stays).length
		back = []
		line = line.concat(came.filter(n => n.stays))
		choose()
		if (rest > 0) Ui.tell("Word", { icon: "notifications", text: rest === 1 ? "1 notification came in" : rest + " notifications came in", run: () => Ui.show("Home", "notices") }, 4000)
	}

	// ---- in the island ---------------------------------------------------------
	// The newest comes out. A normal one goes when its time is up, one that stays
	// comes back then, until you click it. The others are "2 more".
	property var line: []                  // still want to be shown, in the order they came
	property var now: null                 // the one in the island
	readonly property int more: Math.max(0, line.length - 1)
	property bool held: false              // the pointer rests on it: it waits, and nothing takes its place
	property bool touched: false           // it did, so it may leave soon after
	readonly property bool shown: now !== null && !Shots.busy && Ui.open === "" && Ui.flash === ""
	Binding { target: Ui; property: "notice"; value: root.now !== null && !Shots.busy ? "Notice" : "" }          // never in a picture of the screen
	property real since: 0
	onHeldChanged: { if (held) touched = true; else choose() }
	onShownChanged: {
		if (shown) since = Date.now()
		// you opened something while it was there: you have seen it
		else if (now && !now.stays && Ui.open !== "" && Date.now() - since > 1500) Qt.callLater(leave)
	}
	function choose(landed) {
		const here = now !== null && line.includes(now)
		if (here && held) return
		if (!here) line = line.filter(n => n.stays || Date.now() - n.at < 60000)          // what waited longer than that is no news
		const next = line[line.length - 1] ?? null
		if (next === now) return
		if (here && shown) {               // each one gets a moment, so a burst of them does not flicker by
			const left = (now.stays && !next.stays ? Settings.notifications.seconds * 1000 : 1200) - (Date.now() - since)
			if (left > 0) { later.interval = left; later.restart(); return }
		}
		// over an empty starry desktop it comes as a shooting star, and the island opens where that goes out
		if (next && !here && !landed && next.level !== "important") {
			if (later.running) return
			if (Sky.meteor(Ui.here())) { later.interval = 400 * Look.pace; later.restart(); return }
		}
		if (next && Ui.open === "") Ui.screen = Ui.here()
		touched = false
		since = Date.now()
		now = next
		if (over.running) over.restart()
	}
	Timer { id: later; onTriggered: root.choose(true) }
	Timer {
		id: over
		running: root.shown && !root.now.stays && !root.held
		interval: root.touched ? 1500 : Math.max(1, Settings.notifications.seconds) * 1000
		onTriggered: root.leave()
	}
	function leave() {                     // the time is up for the normal ones: they wait in the list
		const gone = line.filter(n => !n.stays)
		line = line.filter(n => n.stays)
		for (const n of gone) if (n.brief) close(n)
		choose()
	}

	// ---- what you can do with one ----------------------------------------------
	function seen() { for (const n of list) n.fresh = false; line = []; back = []; choose(); keep() }     // the list is open
	function close(note) { if (note.from) note.from.dismiss(); else drop(note) }
	function clear(name) { for (const n of [...list]) if (name === undefined || n.name === name) close(n) }
	function open(note) {                  // a click: what the program meant by it, else its window
		const window = note.first || note.run ? null : windowOf(note)
		if (note.first || note.run || window) Ui.close()          // you want to see that, not the list
		if (note.first) note.first.invoke()
		else if (note.run) note.run()
		else if (window) window.activate()
		done(note)
	}
	function act(note, action) { if (action.invoke) action.invoke(); else action.run(); done(note) }
	function done(note) {                  // it has been used
		if (!list.includes(note) || note.busy) return
		if (note.lasts) { note.fresh = false; line = line.filter(n => n !== note); choose() } else close(note)
	}
	function windowOf(note) {
		return [...ToplevelManager.toplevels.values].find(t => {
			const id = t.appId.toLowerCase()
			return id !== "" && (id === note.entry.toLowerCase() || id === note.name.toLowerCase() || DesktopEntries.heuristicLookup(t.appId)?.name === note.name)
		}) ?? null
	}
	function clocked(at) { return Qt.formatDateTime(at, Settings.clock.hours24 ? "HH:mm" : "h:mm AP").replace(/ ?[AP]M$/i, "") }
	function ago(at) {
		const m = Math.round((clock.date - at) / 60000), day = d => Qt.formatDate(d, "yyyyMMdd")
		if (m < 1) return "now"
		if (m < 60) return m + " min"
		if (day(at) === day(clock.date)) return clocked(at)
		return day(at) === day(new Date(clock.date.getTime() - 864e5)) ? "yesterday" : Qt.formatDate(at, "ddd d MMM")
	}
	SystemClock { id: clock; precision: SystemClock.Minutes; enabled: root.count > 0 }

	// ---- one arrives -------------------------------------------------------------
	function find(key) { return list.find(n => n.key === key) ?? null }
	function say(what) {                   // from the desktop itself; the same key changes the one that is there
		const note = (what.key && find(what.key)) || maker.createObject(root)
		Object.assign(note, { run: null, actions: [], text: "", glyph: "", icon: "", picture: "", part: -1, critical: false, brief: false, lasts: false, busy: false }, what)
		note.level = what.level ?? levelOf(note.name)
		note.stays = what.stays ?? note.level === "important"
		if (!what.level) remember(note.name)
		arrive(note)
		return note
	}
	function gone(key) { const n = find(key); if (n) close(n) }          // it no longer matters

	property int made: 0
	function arrive(note, before) {
		if (!note.number) note.number = ++made
		const first = !list.includes(note)
		note.at = before?.at ? new Date(before.at) : new Date()
		note.fresh = before ? before.fresh : note.level !== "silent"
		list = [note].concat(list.filter(n => n !== note))
		if (note.from) remember(note.name)
		for (const old of list.slice(100)) close(old)
		keep()

		if (Ui.open === "Home" && Ui.page === "notices") note.fresh = false
		else if (note.level === "silent" || (before && note.level !== "important")) return
		else if (calm && note.level !== "important") { if (note.brief) close(note); else if (first) back = back.concat([note]) }
		else {
			line = line.filter(n => n !== note).concat([note])
			if (note !== now) choose()
			else if (over.running) over.restart()
		}
	}
	Connections { target: Ui; function onClosing() { for (const n of root.list.filter(n => n.brief && !root.line.includes(n))) root.close(n) } }
	function drop(note) {
		if (!list.includes(note)) return
		list = list.filter(n => n !== note)
		line = line.filter(n => n !== note)
		note.from = null
		note.first = null
		choose()
		note.destroy(3000)                 // the island may still be fading it out
	}

	// programs may send formatting although we say we don't take any
	function plain(s, most) {
		return String(s ?? "").slice(0, most).replace(/<br\s*\/?>/gi, "\n").replace(/<\/?(b|i|u|a|p|em|strong|small|img|span|font)\b[^>]*>/gi, "")
			.replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&(apos|#39);/g, "'").replace(/&amp;/g, "&")
			.replace(/\r/g, "").replace(/\n{3,}/g, "\n\n").trim()
	}
	readonly property var trouble: /error|fail|den(y|ied)/i
	readonly property var backup: /back[- ]?ups?\b|btrbk|rewind point/i

	function read(note) {                  // what the program says, into our own words
		const n = note.from
		if (!n) return
		const by = n.appName === "notify-send" ? "" : n.appName
		const entry = (n.desktopEntry && DesktopEntries.byId(n.desktopEntry.replace(/\.desktop$/, ""))) || (by && DesktopEntries.heuristicLookup(by)) || null
		const last = by.includes(".") && !by.includes(" ") ? by.split(".").pop() : by
		const title = plain(n.summary, 400).replace(/\s*\n\s*/g, " "), text = plain(n.body, 6000)
		note.name = entry?.name || (last ? last.charAt(0).toUpperCase() + last.slice(1) : "This computer")
		note.entry = entry?.id ?? n.desktopEntry
		note.icon = entry?.icon || (by ? n.appIcon : "")
		note.glyph = by === "" ? "computer" : ""
		note.title = title || text.split("\n")[0]
		note.text = title ? text : text.split("\n").slice(1).join("\n")
		note.picture = n.image !== "" && n.image !== "image://icon/" + note.icon && !(n.image.startsWith("image://icon/") && Quickshell.iconPath(n.image.slice(13), true) === "") ? n.image : by === "" && /^(\/|file:)/.test(n.appIcon) ? (n.appIcon.startsWith("/") ? "file://" : "") + n.appIcon : ""
		note.part = n.hints.value !== undefined ? Math.max(0, Math.min(1, Number(n.hints.value) / 100)) : -1
		note.first = n.actions.find(a => a.identifier === "default") ?? null
		note.actions = n.actions.filter(a => a.identifier !== "default" && a.text !== "")
		note.brief = n.transient
		note.critical = n.urgency === NotificationUrgency.Critical
		const words = note.title + " " + note.text, wrong = trouble.test(words)
		const chosen = levelOf(note.name)
		note.level = note.critical || (backup.test(note.name + " " + words) && (wrong || /missing|could not|did not|problem|needs fixing|too old/i.test(words))) ? "important"
			: chosen === "normal" && n.urgency === NotificationUrgency.Low ? "silent" : chosen
		note.stays = note.level === "important" || (note.level === "normal" && wrong)
	}
	function changed(note) {               // a program changed what it said; how far something is does not count as news
		if (!note?.from) return
		const was = note.title + "\n" + note.text
		read(note)
		if (note.part < 0 && was !== note.title + "\n" + note.text) arrive(note)
	}

	// when you change a file of the desktop it loads again; this keeps their times
	PersistentProperties { id: past; reloadableId: "notices"; property string at: "{}" }
	property var before: null
	function keep() { const at = {}; for (const n of list) if (n.from) at[n.from.id] = { at: n.at.getTime(), fresh: n.fresh }; past.at = JSON.stringify(at) }

	NotificationServer {
		bodySupported: true
		actionsSupported: true
		imageSupported: true
		persistenceSupported: true
		onNotification: n => {
			n.tracked = true
			const note = maker.createObject(root, { from: n })
			root.read(note)
			if (n.lastGeneration && !root.before) root.before = JSON.parse(past.at)
			root.arrive(note, n.lastGeneration ? root.before[n.id] ?? { fresh: false } : undefined)
		}
	}

	Component { id: maker; Note {} }
	component Note: QtObject {
		id: note
		property int number                // which one it is, for the list
		property string key: ""            // only ours have one
		property var from: null            // the program's own notification, or null for one of ours
		property string name               // which program
		property string entry: ""
		property string icon: ""           // its picture, or
		property string glyph: ""          // an icon by name
		property string title
		property string text: ""
		property string picture: ""
		property real part: -1             // how far something is, 0 to 1
		property var first: null           // what a click does, if the program says so
		property var run: null             // the same for one of ours
		property var actions: []           // [{ text, invoke() or run() }]
		property date at
		property string level: "normal"
		property bool critical: false
		property bool stays: false         // until you click it
		property bool brief: false         // only for the moment, never kept in the list
		property bool lasts: false         // stays in the list after you used it, such as a stick that is still in
		property bool busy: false          // doing what you asked
		property bool fresh: false
		readonly property Connections ear: Connections {
			target: note.from
			function onClosed() { root.drop(note) }
			function onSummaryChanged() { Qt.callLater(root.changed, note) }
			function onBodyChanged() { Qt.callLater(root.changed, note) }
			function onHintsChanged() { Qt.callLater(root.changed, note) }
			function onActionsChanged() { Qt.callLater(root.changed, note) }
		}
	}
}
