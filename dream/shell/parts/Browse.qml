// What Looks and Wallpapers have in common: the time and a search icon on one line, the
// pictures under it as a dial, and the desktop behind that shows the choice at once.
// Enter or a click on the middle one keeps it, Escape puts everything back, a click
// somewhere else keeps what you see. The right button opens what can be done with one.
//   Browse { name: "Looks"; all: …; key: x => …; words: x => …; face: …; wearing: x => … }

import QtQuick
import qs.core

FocusScope {
	id: root
	required property var island
	property string name                   // the view this is
	readonly property bool time: true
	focus: true

	property var all: []
	property var key: x => x               // what tells one from the other
	property var words: x => ""            // what it is found by
	property var title: x => x
	property var group: x => ""            // those with the same one stand close together
	property var wearing: x => null        // what "look" in the settings becomes with it
	property var choices: x => []          // for the right button, see Choices.qml
	property string start                  // the key of the one in use
	property real wide: 400
	property real tall: 250
	property bool page: false              // something else is shown in place of the dial
	property Item home: base               // where the keyboard belongs when it is not in the search
	property string note: ""               // stands in place of the name for a while
	property string empty: "Nothing like that"
	property string none: "Nothing here"   // when there is nothing at all, search or not
	readonly property alias base: base     // has the keyboard when nothing else has. Not the view itself: that would hand it to whoever had it last
	property alias search: search
	property alias face: dial.face
	property alias dial: dial
	property alias tools: tools.data       // unfolds together with the search
	property Item tool: null               // the first of them, for Tab
	readonly property bool toolUsed: tool !== null && (tool.hovered || tool.activeFocus)
	signal typed()

	property string chosen: start
	property var was: ({})                 // how it was before, for Escape
	property bool gone: false
	readonly property var item: dial.items[dial.at] ?? null

	// as wide as all of them need, also while you search or look at something else
	implicitWidth: Math.min(island.most, Math.max(620, room))
	property real room: 620
	function measure() { if (search.text === "" && !page) room = dial.full ? dial.best : dial.best + 2 * 24 }
	implicitHeight: island.restTall + 8 + tall + 40

	// ---- what is in it -----------------------------------------------------------------
	onAllChanged: fill()
	Component.onDestruction: finish()      // the island may let go of this before the line below hears of it
	Component.onCompleted: { was = JSON.parse(JSON.stringify(Papers.look)); chosen = start; fill() }
	function found() {
		const asked = search.text.toLowerCase().split(/\s+/).filter(w => w)
		if (!asked.length) return all
		return all.filter(x => { const has = words(x).toLowerCase().split(/[\s.,]+/); return asked.every(a => has.some(w => w.startsWith(a))) })
	}
	function fill() {
		const list = page ? all : found(), i = list.findIndex(x => key(x) === chosen)
		dial.fill(list, Math.max(0, i), list.map((x, n) => group(x) !== group(list[(n + list.length - 1) % list.length])))
		measure()
		if (i < 0 && list.length && start !== "") pick(0)
	}
	function pick(i) { const it = dial.items[i]; if (!it) return; card.close(); note = ""; chosen = key(it); soon.restart() }
	function turnTo(k) { chosen = k; const i = dial.items.findIndex(x => key(x) === k); if (i >= 0) dial.go(i); soon.restart() }

	// ---- the desktop behind ----------------------------------------------------------------
	// while it turns fast only the dial moves; the rest of the computer follows when you stop
	Timer { id: soon; interval: 70; onTriggered: root.show() }
	Timer { id: rest; interval: 600; onTriggered: Papers.put(Papers.look) }
	function show() { const it = all.find(x => key(x) === chosen), look = it ? wearing(it) : null; if (look) { Papers.put(look, true); rest.restart() } }
	function keep() { finish(); Ui.close() }
	function finish() {
		if (gone) return
		gone = true
		if (soon.running) { soon.stop(); show() }
		if (rest.running) { rest.stop(); Papers.put(Papers.look) }
	}
	function back() { return goBack() }
	function goBack() {
		if (card.back() || search.fold()) return true
		gone = true
		soon.stop(); rest.stop()
		if (JSON.stringify(was) !== JSON.stringify(Papers.look)) Papers.put(was)
		return false
	}
	Connections { target: Ui; function onOpenChanged() { if (Ui.open !== root.name) root.finish() } }
	// a picture has another place now: "as it was" has to know it too
	Connections { target: Papers; function onReplaced(from, to) { root.was = Papers.swap(JSON.parse(JSON.stringify(root.was)), from, to, false) } }

	// ---- keys --------------------------------------------------------------------------------
	function hand(e) {
		if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) {      // round: the dial, the search, what is beside it
			Ui.keyboard = true
			const on = search.activeFocus ? 1 : toolUsed && tool.activeFocus ? 2 : 0, to = (on + (e.key === Qt.Key_Tab ? 1 : 2)) % 3
			if (to === 1) search.forceActiveFocus(); else if (to === 2 && tool) tool.forceActiveFocus(Qt.TabFocusReason); else home.forceActiveFocus()
			return true
		}
		if (page) return false
		const way = { [Qt.Key_Right]: 1, [Qt.Key_Down]: 1, [Qt.Key_Left]: -1, [Qt.Key_Up]: -1 }[e.key]
		if (way) dial.by(way)
		else if (e.key === Qt.Key_Home) dial.to(0)
		else if (e.key === Qt.Key_End) dial.to(dial.count - 1)
		else if (e.key === Qt.Key_PageDown || e.key === Qt.Key_PageUp) leap(e.key === Qt.Key_PageDown ? 1 : -1)
		else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) keep()
		else if (e.key === Qt.Key_Menu || (e.key === Qt.Key_F10 && e.modifiers & Qt.ShiftModifier)) ask()
		else return false
		return true
	}
	function leap(way) {                   // to the first of the next group
		const n = dial.count
		for (let k = 1; k <= n; k++) { const i = ((dial.at + way * k) % n + n) % n; if (dial.starts[i]) return dial.to(i) }
		dial.by(way)
	}
	Keys.onPressed: e => {
		if (hand(e)) e.accepted = true
		else if (e.key === Qt.Key_Space && !page) { keep(); e.accepted = true }
		else search.take(e)
	}
	function ask() { const some = item ? choices(item) : []; if (some.length) card.show(some) }

	Item { id: base; focus: true }

	// ---- to see ---------------------------------------------------------------------------------
	Item {
		id: tools
		readonly property bool shown: search.open
		anchors { right: search.left; rightMargin: 4; verticalCenter: search.verticalCenter }
		width: childrenRect.width; height: 32
		opacity: shown ? 1 : 0
		visible: opacity > 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
	}
	Search {
		id: search
		anchors { right: parent.right; rightMargin: 10 }
		y: Math.round((root.island.restTall - height) / 2) + 4
		home: root.home
		stay: root.toolUsed || root.page
		first: e => root.hand(e)
		onTextChanged: { card.close(); if (!root.page) root.fill(); root.typed() }
	}
	Reel {
		id: dial
		readonly property bool full: ring && best >= room
		anchors.horizontalCenter: parent.horizontalCenter
		y: root.island.restTall + 8
		width: root.width
		wide: root.wide; tall: root.tall
		room: root.island.most
		visible: opacity > 0
		opacity: root.page ? 0 : 1
		enabled: !root.page
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
		onTurned: i => root.pick(i)
		onKept: if (card.open) card.close(); else root.keep()
		onAsked: root.ask()
	}
	Label {
		anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: dial.verticalCenter; verticalCenterOffset: -17 }
		visible: !root.page && dial.count === 0
		text: !Papers.ready ? "Looking for the pictures" : root.all.length ? root.empty : root.none
		color: Look.text2
	}
	Choices {
		id: card
		home: root.home
		wide: Math.min(256, root.wide - 24)
		most: root.tall - 24
		x: Math.round(dial.middleOf(dial.at) - width / 2)
		y: dial.y + Math.round((root.tall - height) / 2)
	}
}
