// Waits for new keys and takes them at once. While it waits Hyprland passes
// every key on to here and does nothing itself; it gets its keys back when one
// was taken, on Escape, when this window is left or closed, after ten seconds
// without a key, and by a clock of its own should the shell ever stop here.

import QtQuick
import Quickshell.Hyprland
import qs.core
import qs.parts

FocusScope {
	id: root
	property string entry: ""              // its id in KeyList, "" for one that is still being made
	property string series: ""             // "numbers", "arrows" or "pad": only Super, Ctrl, Alt and Shift change
	property bool removable: false         // Backspace takes the old keys away
	property bool sends: false             // these are keys to be sent: any will do, whoever else has them
	property bool waiting: false
	property string held: ""               // what is down now
	property string wrong: ""              // why the last ones were no good
	property var clash: null               // { combo, other, free }: another thing has these keys
	property string alone: ""              // one of Super, Ctrl and Alt went down, and nothing else yet
	signal took(string combo)
	signal gone()                          // nothing changes
	signal removed()

	implicitWidth: 300
	implicitHeight: col.implicitHeight

	function start() {
		held = ""; wrong = ""; clash = null; alone = ""; kept = []
		waiting = true
		listen.forceActiveFocus()
		arm()
	}
	function arm() {
		idle.restart()
		Hypr.run('function() if dream and dream.sides then dream.sides() end hl.dispatch(hl.dsp.submap("dream-press")) if dream then dream.press = (dream.press or 0) + 1 local n = dream.press hl.timer(function() if dream.press == n then hl.dispatch(hl.dsp.submap("reset")) end end, { timeout = 12000, type = "oneshot" }) end end')
	}
	function stop() {
		if (!waiting) return
		waiting = false
		idle.stop()
		Hypr.run('function() if dream then dream.press = (dream.press or 0) + 1 end hl.dispatch(hl.dsp.submap("reset")) end')
	}
	function leave() { stop(); gone() }
	Component.onDestruction: stop()
	readonly property bool here: Window.active
	onHereChanged: if (!here && waiting) leave()
	Timer { id: idle; interval: 10000; onTriggered: root.leave() }

	// ---- the keys ------------------------------------------------------------------
	readonly property var mods: ({ [Qt.Key_Super_L]: "SUPER", [Qt.Key_Super_R]: "SUPER", [Qt.Key_Meta]: "SUPER", [Qt.Key_Control]: "CTRL", [Qt.Key_Alt]: "ALT", [Qt.Key_Shift]: "SHIFT" })
	function down(m, also) { return ["SUPER", "CTRL", "ALT", "SHIFT"].filter((n, i) => (m & [Qt.MetaModifier, Qt.ControlModifier, Qt.AltModifier, Qt.ShiftModifier][i]) || n === also) }
	function refuse(why) { wrong = why; held = ""; arm() }

	// the buttons at the side of a mouse: Hyprland knows from which device a key comes
	property var kept: []
	Connections {
		target: Hyprland
		enabled: root.waiting
		function onRawEvent(e) {
			const m = e.name === "custom" ? /^dream-side (\d+)$/.exec(e.data) : null
			if (m) { root.alone = "-"; root.offer(root.kept, "side:" + m[1]) }
		}
	}

	function offer(list, key) {
		if (sends) {
			if (key === "" || /^(side|mouse)[:_]/.test(key)) refuse(key === "" ? "This key has no name here, take another one" : "Press keys on the keyboard, the button comes later")
			else { stop(); held = ""; wrong = ""; took(list.concat([key]).join(" + ")) }
			return
		}
		const strong = list.some(m => m !== "SHIFT")
		if (series !== "") { if (!strong) refuse("Hold Super, Ctrl or Alt while you press it"); else settle(list.concat(["#"]).join(" + ")); return }
		if (key === "") { refuse("This key has no name here, take another one"); return }
		// a letter alone could not be typed any more
		if (!strong && !/^(F\d+|XF86\w+|Print|Pause|Scroll_Lock|Menu|Help|Cancel|side:\d+|mouse:27[5-9])$/.test(key)) { refuse("Hold Super, Ctrl or Alt while you press it, or you could not type it any more"); return }
		settle(list.concat([key]).join(" + "))
	}
	function settle(combo) {
		stop()
		held = ""; wrong = ""
		const want = KeyList.spread(combo, series), other = KeyList.clash(combo, entry)
		if (!other) { clash = null; took(combo); return }
		// it can give them up only when that takes nothing else away from it
		const hits = other.keys.filter(c => KeyList.spread(c, other.series).some(x => want.includes(x)))
		clash = { combo: combo, other: other, hits: hits, free: hits.every(c => KeyList.spread(c, other.series).every(x => want.includes(x))) }
		Qt.callLater(() => (clash?.free ? here1 : again).forceActiveFocus())
	}
	function force() {
		const c = clash, rest = c.other.keys.filter(k => !c.hits.includes(k))
		if (c.other.own) KeyList.change(c.other.at, { keys: rest }); else KeyList.keysOf(c.other.id, rest)
		settle(c.combo)
	}
	function names() {
		if (!clash) return ""
		const o = clash.other, keys = KeyList.pretty(clash.combo, series).join(" ")
		return o.group === "Programs" ? keys + " opens " + o.name : keys + " is taken: " + o.name
	}

	Item {
		id: listen
		focus: true
		Keys.onPressed: e => {
			if (!root.waiting) return
			e.accepted = true
			if (e.isAutoRepeat) return
			idle.restart()
			const mod = root.mods[e.key], list = root.down(e.modifiers, mod)
			root.kept = list
			if (mod) { root.alone = root.alone === "" && list.length === 1 && mod !== "SHIFT" ? mod : "-"; root.wrong = ""; root.held = KeyList.pretty(list.join(" + "), "").join(" "); return }
			if ([Qt.Key_CapsLock, Qt.Key_NumLock, Qt.Key_AltGr, Qt.Key_unknown].includes(e.key)) return
			root.alone = "-"
			if (list.length === 0 && e.key === Qt.Key_Escape) { root.leave(); return }
			if (list.length === 0 && root.removable && (e.key === Qt.Key_Backspace || e.key === Qt.Key_Delete)) { root.stop(); root.removed(); return }
			root.offer(list, Keymap.name(e))
		}
		Keys.onReleased: e => {
			if (!root.waiting) return
			e.accepted = true
			if (e.isAutoRepeat) return
			const mod = root.mods[e.key]
			if (mod && mod === root.alone && root.series === "" && !root.sends) { root.settle(mod); return }
			const list = root.down(e.modifiers, "").filter(m => m !== mod)
			root.kept = list
			if (list.length === 0) root.alone = ""
			root.held = list.length ? KeyList.pretty(list.join(" + "), "").join(" ") : ""
		}
	}
	// the mouse belongs to it too: Super and a button, Super and the wheel. A click alone leaves it.
	MouseArea {
		parent: root.Window.contentItem
		anchors.fill: parent
		z: 950
		visible: root.waiting
		acceptedButtons: Qt.AllButtons
		cursorShape: Qt.ArrowCursor
		onPressed: e => {
			const list = root.down(e.modifiers, ""), n = { [Qt.LeftButton]: 272, [Qt.RightButton]: 273, [Qt.MiddleButton]: 274, [Qt.BackButton]: 275, [Qt.ForwardButton]: 276, [Qt.TaskButton]: 277 }[e.button]
			if ((n > 274 || list.some(m => m !== "SHIFT")) && n && root.series === "") { root.alone = "-"; root.offer(list, "mouse:" + n) } else root.leave()
		}
		onWheel: e => {
			const list = root.down(e.modifiers, "")
			if (list.some(m => m !== "SHIFT") && root.series === "" && e.angleDelta.y) { root.alone = "-"; root.offer(list, e.angleDelta.y > 0 ? "mouse_up" : "mouse_down") }
		}
	}

	Column {
		id: col
		width: parent.width
		spacing: 6
		Rectangle {
			visible: root.clash === null
			width: parent.width
			height: 40
			radius: Look.round
			color: Look.accentSoft
			border { width: 2; color: Look.accentText }
			Label { anchors { fill: parent; leftMargin: 12; rightMargin: 12 } text: root.held !== "" ? root.held + " …" : root.series === "numbers" || root.series === "pad" ? "Press the new keys, with any number" : root.series === "arrows" ? "Press the new keys, with any arrow" : root.sends ? "Press the keys it sends" : "Press the new keys, or a button of the mouse"; font.weight: Font.Medium }
		}
		Label {
			visible: root.clash === null
			width: parent.width
			text: root.wrong || (root.removable ? "Esc leaves it as it is, Backspace takes the old ones away" : "Esc leaves it as it is")
			color: root.wrong ? Look.warn : Look.text2
			font.pixelSize: Look.small
			wrapMode: Text.WordWrap
		}
		Label {
			visible: root.clash !== null
			width: parent.width
			topPadding: 4
			text: root.names()
			font.weight: Font.Medium
			wrapMode: Text.WordWrap
		}
		Flow {
			visible: root.clash !== null
			width: parent.width
			spacing: 8
			Button { id: here1; visible: root.clash?.free ?? false; text: "Use it here anyway"; onTapped: root.force() }
			Button { id: again; text: "Other keys"; onTapped: root.start() }
			Button { text: "Leave it"; onTapped: root.leave() }
		}
	}
	Keys.onEscapePressed: root.leave()
}
