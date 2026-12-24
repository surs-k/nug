// The launcher. The programs you use most come first; type, and it finds anything:
// programs, open windows, things to do, settings, sums, a timer, files and the web.
// Its other pages: what you copied, emoji, symbols, and your files.
//   open Launcher   Launcher.clipboard   Launcher.emoji   Launcher.symbols   Launcher.files

import QtQuick
import Quickshell.Widgets
import qs.core
import qs.parts
import qs.settings

Item {
	id: root
	required property var island
	readonly property bool time: words.text === "" && words.title === ""
	readonly property var titles: ({ clipboard: ["Clipboard", "content_paste"], emoji: ["Emoji", "mood"], symbols: ["Symbols", "emoji_symbols"], files: ["Files", "search"] })

	property string kind: ""               // "" is programs; the pages above have their names
	property string from: ""               // where Escape goes back to, when you came here from the programs
	property var about: null               // the program whose extra actions are shown
	readonly property bool signs: kind === "emoji" || kind === "symbols"
	readonly property bool pictured: kind === "" && Settings.launcher.picture && Look.wallpaper !== "" && island.modelData.width >= 700
	readonly property int rows: Math.max(4, Math.min(Settings.launcher.rows, Math.floor((island.tallest - begin - 44) / list.tall)))
	readonly property int begin: island.restTall + 4

	implicitWidth: 2 * Look.pad + (kind === "" ? Math.round(400 * Math.max(1, Look.k)) + (pictured ? 212 : 0) : 560)
	implicitHeight: begin + (signs ? grid.implicitHeight : list.implicitHeight) + Look.pad

	// ---- which page ------------------------------------------------------------
	Component.onCompleted: { turn(Ui.page); early() }
	function early() { if (Ui.letters !== "") { words.text += Ui.letters; Ui.letters = "" } }          // letters typed before it was there
	Connections { target: Ui; function onLettersChanged() { root.early() } }
	Component.onDestruction: { if (kind === "clipboard") Clips.forget(); if (kind === "files") FileFind.stop() }
	Connections { target: Ui; function onPageChanged() { if (Ui.open === "Launcher" && Ui.page !== root.kind) { root.from = root.kind === "" && words.text !== "" ? words.text : ""; root.turn(Ui.page) } } }
	function turn(to) {
		if (from === "") words.clear()
		about = null
		kind = to
		list.first()
		if (kind === "clipboard") Clips.look()
		else if (kind === "files") FileFind.look(words.text)
		else if (kind === "") { Wins.fresh(); Session.look() }
	}
	function back() {
		if (about) { about = null; list.go(at); return true }
		if (from === "") return false
		const was = from
		Ui.page = ""
		words.text = was
		return true
	}
	property int at: 0                     // the line of that program, to come back to

	// ---- what is in the list -----------------------------------------------------
	readonly property var items: about ? actions(about) : kind === "clipboard" ? clips(words.text) : kind === "files" ? files(FileFind.list) : signs ? []
		: words.text.trim() === "" ? Apps.usual.map(a => ({ name: a.name, icon: a.icon || "none", app: a, run: () => { Ui.close(); Apps.start(a) } })) : Finder.find(words.text, rows)

	function actions(app) {
		const hidden = Apps.hidden.includes(app.id)
		return [
			{ name: "Open", glyph: "open_in_new", run: () => { Ui.close(); Apps.start(app) } },
			...[...app.actions].map(a => ({ name: a.name, icon: a.icon, glyph: "subdirectory_arrow_right", run: () => { Ui.close(); Apps.act(app, a) } })),
			{ name: hidden ? "Show in this list again" : "Hide from this list", glyph: hidden ? "visibility" : "visibility_off", run: () => { if (hidden) Apps.unhide(app); else Apps.hide(app); root.back() } },
			{ name: "Give it a key", glyph: "keyboard", run: () => { if ("program" in Way) Way.program = Programs.line(app); Ui.openSettings("keys") } }
		]
	}
	property bool sure: false              // "Clear all" asks once more
	function clips(text) {
		const q = Apps.clean(text.trim()), all = Clips.list.filter(c => q === "" || Apps.clean(c.text).includes(q) || (c.picture && "picture".startsWith(q)))
		const out = all.map(c => ({
			name: c.picture ? "Picture" : c.text, sub: c.size, lines: c.picture ? 0 : 2, clip: c, picture: c.picture ? Clips.seen[c.id] ?? "" : "",
			tint: /^#[0-9a-f]{6}$/i.test(c.text.trim()) ? c.text.trim() : "", glyph: c.picture ? "image" : /^https?:\/\/\S+$/.test(c.text.trim()) ? "link" : "notes", run: () => Clips.put(c)
		}))
		if (q === "" && out.length) out.push({ name: root.sure ? "Press again to clear all " + out.length : "Clear all", glyph: "delete_sweep", asks: true, run: () => { if (root.sure) Clips.clear(); else root.sure = true } })
		return out
	}
	function files(found) {
		return found.map(f => ({ name: f.name, sub: f.folder, about: FileFind.day(f.when), glyph: f.glyph, picture: f.picture ? f.path : "", file: f, run: () => FileFind.open(f) }))
	}
	readonly property string empty: about || signs || items.length ? "" : kind === "clipboard" ? Clips.problem || (words.text !== "" ? "Nothing you copied has these words" : Clips.asked ? "Nothing copied yet" : "")
		: kind === "files" ? (FileFind.busy ? "" : words.text !== "" ? "No file by that name" : "No files yet") : ""

	// small pictures for the lines you see
	readonly property var sight: kind === "clipboard" ? items.slice(list.page * rows, (list.page + 1) * rows).filter(i => i.clip?.picture).map(i => i.clip) : []
	onSightChanged: sight.forEach(c => Clips.show(c))

	// ---- the keys ------------------------------------------------------------------
	property bool hurry: false             // Enter came before the files did
	Connections { target: FileFind; function onDone() { list.first(); if (root.hurry) { root.hurry = false; root.pick(list.chosen) } } }
	function pick(i) { if (!i) return; const again = sure; i.run(); if (again || !i.asks) sure = false }
	function key(e) {
		const n = words.text === "", ctrl = e.modifiers & Qt.ControlModifier
		const l = signs ? grid : list
		if (e.key === Qt.Key_Down) l.move(signs ? 10 : 1)
		else if (e.key === Qt.Key_Up) l.move(signs ? -10 : -1)
		else if (e.key === Qt.Key_Tab) l.move(1)
		else if (e.key === Qt.Key_Backtab) l.move(-1)
		else if (e.key === Qt.Key_PageDown) l.flip(1)
		else if (e.key === Qt.Key_PageUp) l.flip(-1)
		else if (e.key === Qt.Key_Left && (n || signs)) { if (signs) l.move(-1); else l.flip(-1) }
		else if (e.key === Qt.Key_Right && (n || signs)) { if (signs) l.move(1); else l.flip(1) }
		else if (e.key === Qt.Key_Home && n) l.go(0)
		else if (e.key === Qt.Key_End && n) l.go(1e6)
		else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) {
			if (signs) { if (grid.chosen) Glyphs.put(kind, grid.chosen[0]) }
			else if (kind === "files" && FileFind.busy) hurry = true
			else if (ctrl && list.chosen?.file) FileFind.folder(list.chosen.file)
			else pick(list.chosen)
		}
		else if ((e.key === Qt.Key_Menu || (e.key === Qt.Key_F10 && e.modifiers & Qt.ShiftModifier)) && list.chosen?.app) ask(list.chosen)
		else if (e.key === Qt.Key_Delete && kind === "clipboard" && list.chosen?.clip) Clips.remove(list.chosen.clip)
		else return
		e.accepted = true
	}
	function ask(i) { if (i.app) { at = list.index; about = i.app; list.first() } }

	Typed {
		id: words
		island: root.island
		enabled: root.about === null
		rests: root.about !== null
		title: root.about?.name ?? root.titles[root.kind]?.[0] ?? ""
		icon: root.titles[root.kind]?.[1] ?? ""
		picture: root.about ? root.about.icon || "none" : ""
		onKey: e => root.key(e)
		onTextChanged: { list.first(); root.sure = false; root.hurry = false; if (root.kind === "files") FileFind.look(text) }
	}
	focus: about !== null
	Keys.onPressed: e => { if (about) key(e) }

	// ---- drawing --------------------------------------------------------------------
	ClippingRectangle {
		id: tall
		visible: root.pictured
		x: Look.pad
		y: root.begin
		width: 200
		height: list.height - 4
		radius: Look.round === 0 ? 0 : Look.roundPanel - Look.pad
		color: Look.card
		Image { anchors.fill: parent; source: root.pictured ? Apps.picture : ""; sourceSize.height: 560; fillMode: Image.PreserveAspectCrop; asynchronous: true; mipmap: true }
		Tap { anchors.fill: parent; round: tall.radius; activeFocusOnTab: false; tip: "Change the wallpaper"; onTapped: Ui.show("Wallpapers", "", root.island.modelData) }
	}
	Pages {
		id: list
		visible: !root.signs
		x: root.width - Look.pad - width
		y: root.begin
		width: root.implicitWidth - 2 * Look.pad - (root.pictured ? 212 : 0)
		height: implicitHeight
		rows: root.rows
		lead: root.kind === "clipboard" ? 56 : root.kind === "files" ? 48 : 32
		more: root.kind === "" && !root.about
		dots: root.kind === "" ? 12 : 6
		hint: root.kind === "clipboard" && chosen?.clip ? ["Delete", "removes it"] : root.kind === "files" && chosen ? ["Ctrl", "Enter", "opens its folder"] : []
		items: root.items
		onPicked: i => root.pick(i)
		onAsked: i => root.ask(i)
	}
	Loader {
		id: grid
		readonly property var chosen: item?.chosen ?? null
		function move(n) { item?.move(n) }
		function flip(n) { item?.flip(n) }
		function go(n) { item?.go(n) }
		active: root.signs
		visible: active
		x: Look.pad
		y: root.begin
		width: parent.width - 2 * Look.pad
		sourceComponent: GlyphGrid { kind: root.kind; text: words.text; onPicked: s => Glyphs.put(root.kind, s) }
	}
	Column {
		visible: root.empty !== ""
		anchors.horizontalCenter: list.horizontalCenter
		y: list.y + list.tall * 2
		spacing: 4
		Label { anchors.horizontalCenter: parent.horizontalCenter; text: root.empty }
		Label { anchors.horizontalCenter: parent.horizontalCenter; visible: text !== ""; text: ({ "Nothing copied yet": "Words and pictures you copy will be here until you log out.", "No files yet": "The ones you used last will be here. Type a name to find any file." })[root.empty] ?? ""; font.pixelSize: Look.small; color: Look.text2 }
	}
}
