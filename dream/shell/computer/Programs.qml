// What runs, as programs: first those with windows, then, folded, those without, and
// one step further the parts of the system, which can only be looked at.
// The line you are on shows what you can do with it. While you are on the list no line
// moves; else they glide to where they belong. A press on the name of a column sorts by
// it, one more puts them back in the order of all together.
//   arrows: a line on; Enter or Delete: quit; Menu key: force quit; typing searches

import QtQuick
import Quickshell
import qs.core
import qs.parts

FocusScope {
	id: root
	property real tallest: 600
	property string find: ""
	property string go: ""                 // go to this one as soon as it is there
	property string on: ""                 // the key of the line you are on; "" is none
	property string armed: ""              // the line where "Force quit" was asked for
	property bool more: false              // those without a window
	property bool all: false               // the system's too
	property bool keys: false              // moved by keyboard: the pointer does not take it back until it moves
	implicitHeight: heads.height + scroll.implicitHeight
	readonly property bool cards: Running.drawn && Load.now.gpu !== undefined            // the card says who uses it
	readonly property int col: Math.round(76 * Look.k)

	readonly property string word: Apps.clean(find.trim())
	function fits(k) { const l = Running.lines[k]; return !!l && (k === on || Apps.fit(l.name, word) > 30 || l.wins.some(w => Apps.clean(w.title).includes(word))) }
	readonly property var list: {
		if (word) return [...Running.open, ...Running.rest, ...Running.parts].filter(fits)
		return [...Running.open, ...(Running.open.length ? [] : ["-none"]), ...(Running.rest.length ? ["-rest", ...(more ? Running.rest : [])] : []), ...(more || !Running.rest.length ? ["-parts", ...(all ? Running.parts : [])] : [])]
	}
	Component.onCompleted: { Running.ask(root, true, true); seek() }
	Component.onDestruction: { Running.ask(root, false); Running.held = false; Running.by = "" }
	readonly property bool held: over.hovered || on !== "" && keys
	onHeldChanged: Running.held = held
	onWordChanged: { on = ""; on = word ? list.find(k => k[0] !== "-") ?? "" : ""; keys = on !== ""; armed = ""; scroll.contentY = 0 }
	onOnChanged: if (armed !== on) armed = ""
	onGoChanged: seek()
	onListChanged: if (on && !list.includes(on)) on = ""
	Connections { target: Running; function onReadyChanged() { root.seek() } }
	property bool fresh: true
	function seek() {
		if (!Running.ready) return
		if (!go) { if (fresh && Ui.keyboard && activeFocus) step(0); fresh = false; return }      // came by keyboard: it shows where you are
		if (go === "-rest" || go === "-parts") { more = true; all = all || go === "-parts"; on = go; keys = true; Qt.callLater(show); go = ""; return }
		if (Running.rest.includes(go)) more = true
		else if (Running.parts.includes(go)) { more = true; all = true }
		if (Running.lines[go]) { on = go; keys = true; Qt.callLater(show) }
		go = ""
	}

	// ---- keys ------------------------------------------------------------------------
	property int slot: -1                  // where you were, should that line be gone
	function step(n) {
		const can = list.filter(k => k !== "-none")
		if (!can.length) return
		const at = can.indexOf(on)
		slot = Math.max(0, Math.min(can.length - 1, at < 0 ? slot < 0 ? 0 : slot : at + n))
		on = can[slot]; keys = true
		show()
	}
	function show() {
		for (let i = 0; i < each.count; i++) {
			const l = each.itemAt(i)
			if (l?.modelData !== on) continue
			if (l.y < scroll.contentY) scroll.contentY = l.y
			else if (l.y + l.height > scroll.contentY + scroll.height) scroll.contentY = l.y + l.height - scroll.height
		}
	}
	function press(k) {
		if (k === "-rest") { more = !more; if (!more) all = false }
		else if (k === "-parts") all = !all
		else act(k)
	}
	// the one thing the line offers now
	function act(k) {
		const g = Running.leaving[k]
		if (armed === k || g?.step === "stuck") { armed = ""; Running.force(k) }
		else if (g?.step === "asking") { const w = g.windows(); if (w.length) Wins.go(w.find(x => !g.first.includes(x.address)) ?? w[0]) }
		else if (!g) Running.quit(k)
	}
	function arm(k) { if (Running.lines[k]?.yours && !Running.lines[k].ended) { on = k; armed = armed === k ? "" : k } }
	function back() { if (armed) { armed = ""; return true } if (on && keys && !word) { on = ""; keys = false; return true } return false }
	Keys.onPressed: e => {
		if (e.key === Qt.Key_Down) step(1)
		else if (e.key === Qt.Key_Up) step(-1)
		else if (e.key === Qt.Key_PageDown) step(8)
		else if (e.key === Qt.Key_PageUp) step(-8)
		else if (on && (e.key === Qt.Key_Return || e.key === Qt.Key_Enter)) { if (!e.isAutoRepeat) press(on) }
		else if (on && e.key === Qt.Key_Delete) { if (on[0] !== "-" && !e.isAutoRepeat) act(on) }
		else if (on && (e.key === Qt.Key_Menu || (e.key === Qt.Key_F10 && e.modifiers & Qt.ShiftModifier))) arm(on)
		else return
		Ui.keyboard = true
		e.accepted = true
	}

	// ---- the columns ----------------------------------------------------------------
	Row {
		id: heads
		anchors { right: parent.right; rightMargin: 6 }
		height: 28
		layoutDirection: Qt.RightToLeft
		opacity: Running.ready && root.list.length ? 1 : 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
		Repeater {
			model: [["ram", "Memory"], ...(root.cards ? [["gpu", "Graphics"]] : []), ["use", "Processor"]]
			Tap {
				id: head
				required property var modelData
				readonly property bool chosen: Running.by === modelData[0]
				width: root.col
				height: 28
				round: Look.round === 0 ? 0 : 14
				ringGap: -2
				activeFocusOnTab: false
				Accessible.name: "Sort by " + modelData[1]
				tip: chosen ? "Back to all together" : "Sort by this"
				onTapped: { Running.by = chosen ? "" : modelData[0]; scroll.contentY = 0; root.forceActiveFocus() }
				Label { anchors { right: parent.right; rightMargin: 8 } height: parent.height; text: head.modelData[1]; font.pixelSize: Look.small; font.weight: head.chosen ? Font.DemiBold : Font.Normal; color: head.chosen ? Look.accentText : Look.text2 }
			}
		}
	}

	Scroll {
		id: scroll
		y: heads.height
		width: parent.width
		focus: true
		most: root.tallest - heads.height
		Item {
			width: parent.width
			height: col.implicitHeight
			implicitHeight: height
			HoverHandler { id: over; onHoveredChanged: if (!hovered && !root.keys) root.on = "" }
			Follow { id: mark; border { width: root.keys && Ui.keyboard && root.word === "" ? 2 : 0; color: Look.accentText } opacity: to && !(Running.lines[root.on]?.ended ?? false) ? 1 : 0 }
			Column {
				id: col
				width: parent.width
				move: root.word ? null : glide
				Moves { id: glide }
				Repeater {
					id: each
					model: ScriptModel { values: root.list }
					Line {}
				}
				Label { visible: root.word !== "" && root.list.length === 0; height: 44; leftPadding: 14; text: "No program here is called that."; color: Look.text2 }
			}
		}
	}

	component Line: Item {
		id: line
		required property string modelData
		readonly property bool fold: modelData[0] === "-"
		readonly property var p: Running.lines[modelData] ?? kept
		property var kept: null
		onPChanged: if (p && p !== kept) kept = p
		readonly property bool here: root.on === modelData
		readonly property var bye: Running.leaving[modelData] ?? null
		readonly property bool armed: root.armed === modelData
		readonly property bool ended: p?.ended ?? false
		readonly property bool force: armed || bye?.step === "stuck"
		readonly property bool can: !!p && p.yours && !ended
		onHereChanged: if (here) mark.to = line; else if (mark.to === line) mark.to = null
		Component.onCompleted: if (here) mark.to = line
		Component.onDestruction: if (mark.to === line) mark.to = null
		width: parent?.width ?? 0
		height: fold ? 40 : 44
		opacity: ended ? 0.5 : 1
		Accessible.role: Accessible.ListItem
		Accessible.name: fold ? says.text : (p?.name ?? "") + ", " + use.text + " processor, " + (root.cards ? gpu.text + " graphics, " : "") + ram.text + " memory"
		Accessible.focused: here

		MouseArea {
			anchors.fill: parent
			hoverEnabled: true
			acceptedButtons: Qt.LeftButton | Qt.RightButton
			cursorShape: line.fold && line.modelData !== "-none" ? Qt.PointingHandCursor : Qt.ArrowCursor
			function take() { if (line.modelData === "-none") return; root.keys = false; root.on = line.modelData }
			onEntered: if (!root.keys && !scroll.moving) take()
			onPositionChanged: if (root.on !== line.modelData || root.keys) take()
			onClicked: e => { Ui.keyboard = false; take(); if (e.button === Qt.RightButton) root.arm(line.modelData); else if (line.fold) root.press(line.modelData) }
		}

		// a fold: what is in it, how many, and how much they take together
		Label {
			id: says
			visible: line.fold
			x: 14; height: parent.height
			color: Look.text2
			text: line.modelData === "-none" ? "No window is open." : line.modelData === "-rest" ? "In the background, " + Running.rest.length : "Parts of the system"
		}
		Icon { visible: line.fold && line.modelData !== "-none"; x: says.x + says.implicitWidth + 6; anchors.verticalCenter: parent.verticalCenter; name: "keyboard_arrow_down"; size: 18; color: Look.text2; rotation: (line.modelData === "-rest" ? root.more : root.all) ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Look.ease; easing.type: Easing.OutCubic } } }

		AppIcon { visible: !line.fold && !!line.p?.yours && line.p.glyph !== "terminal"; x: 12; anchors.verticalCenter: parent.verticalCenter; size: 28; icon: line.p?.icon ?? ""; name: line.p?.name ?? "" }
		Icon { visible: !line.fold && !!line.p && (!line.p.yours || line.p.glyph === "terminal"); x: 15; anchors.verticalCenter: parent.verticalCenter; size: 22; name: line.p?.yours ? "terminal" : "settings"; color: Look.text2 }
		Column {
			visible: !line.fold
			anchors { left: parent.left; leftMargin: 52; right: button.visible ? button.left : use.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
			Label { width: parent.width; text: line.p?.name ?? "" }
			Label {
				width: parent.width
				visible: text !== ""
				font.pixelSize: Look.small
				color: line.bye?.step === "stuck" || line.armed ? Look.warn : Look.text2
				text: line.ended ? "Ended" : line.armed ? "What is not saved in it is lost." : line.bye ? line.bye.words : line.p?.sub ?? ""
			}
		}
		Button {
			id: button
			visible: line.can && (line.here || line.bye !== null) && (line.bye === null || line.force || line.bye.step === "asking")
			anchors { right: use.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
			activeFocusOnTab: false
			implicitHeight: 30
			danger: line.force
			main: line.force
			text: line.force ? "Force quit" : line.bye?.step === "asking" ? "Show" : "Quit"
			onTapped: { root.act(line.modelData); root.forceActiveFocus() }
			onMenu: root.arm(line.modelData)
		}
		// ---- the numbers, a column each; a fold says how much is in it ---------------------
		readonly property bool sums: fold && modelData !== "-none"
		readonly property var its: modelData === "-rest" ? Running.rest : Running.parts
		function much(what) { return sums ? Running.sum(its, what) : p?.[what] ?? 0 }
		Cell { id: use; of: line; what: "use"; anchors.right: gpu.left }
		Cell { id: gpu; of: line; what: "gpu"; anchors.right: ram.left; width: root.cards ? root.col : 0; opacity: root.cards ? 1 : 0 }
		Cell { id: ram; of: line; what: "ram"; anchors { right: parent.right; rightMargin: 14 } }
	}
	component Cell: Label {
		property Item of
		property string what
		visible: (!of.fold || of.sums) && !of.ended
		width: root.col
		height: parent?.height ?? 0
		horizontalAlignment: Text.AlignRight
		even: true
		color: Running.by === what || !of.sums && what !== "ram" && of.much(what) > 0.25 ? Look.text : Look.text2
		text: Load.say(what === "ram" ? Load.much(of.much(what), Load.now.memAll) : Load.fine(of.much(what)))
	}
	Fact { visible: Running.failed; icon: "monitoring"; title: "No list"; about: "The small program that reads it did not start." }
}
