// One setting: its words, a quiet line where it helps, and the control at the
// right end, or below the words where there is no room beside them. A round
// arrow appears once you changed it, and puts it back as it came.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	property var row
	property bool bare: false
	signal reached(Item item)

	readonly property bool here: row.when?.() ?? true
	readonly property bool changed: row.path ? Settings.changed(row.path) : row.changed?.() ?? false
	readonly property var value: row.path ? Settings.get(row.path) ?? row.now?.() : row.value?.()
	readonly property var kind: row.flip ? flip : row.pick ? pick : row.some ? some : row.slide ? slide : row.choose ? choose : row.press ? press : null

	function set(v) { if (row.set) row.set(v); else Settings.set(row.path, v) }
	function reset() { if (row.reset) row.reset(); else Settings.reset(row.path) }
	function say(v) {
		if (v === null || v === undefined) v = row.now?.()
		if (row.flip) return v ? "On" : "Off"
		if (row.pick) return row.pick.find(p => p[0] === v)?.[1] ?? ""
		if (row.some) return row.some.filter(p => v.includes(p[0])).map(p => p[1]).join(", ")
		if (row.slide) return row.say(row.out ? row.out(v) : row.back ? row.back(v) : v)
		if (row.choose) return row.choose().find(o => o.value === v)?.text ?? ""
		return ""
	}

	visible: here
	height: !here ? 0 : row.block ? piece.height : Math.max(48, under ? words.height + control.height + 28 : Math.max(words.height, control.height) + 14)
	readonly property bool under: words.want + control.width + (undo.visible ? 40 : 0) + 48 > width

	// shown from the search: a soft light on it for a moment
	readonly property bool asked: Way.at === row.name
	onAskedChanged: if (asked) seek.restart()
	Connections { target: Way; function onAsked() { if (root.asked) seek.restart() } }
	Timer {
		id: seek
		running: root.asked
		interval: 60
		onTriggered: {
			Way.reveal(root, true)
			glow.opacity = 1; dim.restart()
			if (Way.grab) { Way.grab = false; Ui.keyboard = true; const first = root.nextItemInFocusChain(true); first?.forceActiveFocus(Qt.TabFocusReason) }
		}
	}
	Timer { id: dim; interval: 900; onTriggered: glow.opacity = 0 }
	Rectangle {
		id: glow
		anchors { fill: parent; margins: root.bare ? -8 : 0 }
		radius: Look.roundCard
		color: Look.accentSoft
		opacity: 0
		Behavior on opacity { NumberAnimation { duration: Look.ease } }
	}

	// a press anywhere on the line of a switch flips it
	MouseArea {
		id: whole
		anchors.fill: parent
		enabled: root.row.flip ?? false
		hoverEnabled: enabled
		cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
		onClicked: { Ui.keyboard = false; root.set(!root.value) }
		Rectangle { anchors.fill: parent; radius: Look.roundCard; color: Look.hover; opacity: whole.containsMouse ? 0.6 : 0; Behavior on opacity { NumberAnimation { duration: Look.quick } } }
	}

	Column {
		id: words
		readonly property real want: Math.min(260 * Look.k, title.implicitWidth)
		visible: !root.row.block
		x: 16
		y: root.under ? 12 : Math.round((root.height - height) / 2)
		width: root.under ? root.width - 32 : root.width - 32 - control.width - (undo.visible ? 40 : 0) - 12
		spacing: 2
		Label { id: title; width: parent.width; text: root.row.name; wrapMode: Text.WordWrap }
		Label { width: parent.width; visible: text !== ""; text: typeof root.row.about === "function" ? root.row.about() : root.row.about ?? ""; font.pixelSize: Look.small; color: Look.text2; wrapMode: Text.WordWrap }
	}
	IconButton {
		id: undo
		visible: root.changed && !root.row.block
		anchors { right: control.left; rightMargin: 8; verticalCenter: control.verticalCenter }
		width: 32; height: 32; size: 18
		icon: "restart_alt"
		color: Look.text2
		tip: "Put back" + (was !== "" ? ": " + was : "")
		readonly property string was: visible && root.row.path ? root.say(Settings.original(root.row.path)) : ""
		onTapped: { Way.leave(undo); root.reset() }
	}
	Loader {
		id: control
		anchors { right: parent.right; rightMargin: 16 }
		y: root.under ? root.height - height - 12 : Math.round((root.height - height) / 2)
		sourceComponent: root.kind
	}
	Loader {
		id: piece
		width: root.width
		height: item?.implicitHeight ?? 0
		active: root.row.block !== undefined
		source: active ? Qt.resolvedUrl(root.row.block + ".qml") : ""
	}

	Component { id: flip; Switch { on: root.value === true; onFlipped: to => root.set(to); Accessible.name: root.row.name } }
	Component { id: pick; Segmented { options: root.row.pick.map(p => ({ value: p[0], text: p[1] })); value: root.value; onPicked: v => root.set(v) } }
	// several of a few; one always stays
	Component {
		id: some
		Row {
			spacing: 6
			Repeater {
				model: root.row.some
				Tap {
					id: one
					required property var modelData
					on: (root.value ?? []).includes(modelData[0])
					width: word.implicitWidth + 24
					height: 32
					rest: Look.hover
					Accessible.role: Accessible.CheckBox
					Accessible.name: modelData[1]
					Accessible.checked: on
					onTapped: { const next = root.row.some.map(p => p[0]).filter(v => v === modelData[0] ? !on : root.value.includes(v)); if (next.length) root.set(next) }
					Label { id: word; anchors.centerIn: parent; text: one.modelData[1]; font.weight: Font.Medium; color: one.on ? Look.accentInk : Look.text }
				}
			}
		}
	}
	Component {
		id: slide
		Row {
			readonly property var row: root.row
			readonly property real shown: row.out ? row.out(root.value) : row.back ? row.back(root.value) : root.value
			spacing: 12
			Slider {
				width: Math.min(200, root.width - 32 - 72 * Look.k)
				from: parent.row.slide[0]; to: parent.row.slide[1]; step: parent.row.slide[2]
				mark: parent.row.mark ?? NaN
				wheels: false
				value: parent.shown
				onMoved: v => { v = Math.round(v * 1000) / 1000; root.set(parent.row.back ? Math.round(parent.row.back(v) * 1000) / 1000 : v) }
				Accessible.name: root.row.name
			}
			Label { width: 60 * Look.k; height: parent.height; horizontalAlignment: Text.AlignRight; even: true; color: Look.text2; text: typeof parent.row.say === "function" ? parent.row.say(parent.shown) : parent.shown }
		}
	}
	Component { id: choose; Choose { options: root.row.choose(); value: root.value; none: root.row.none ?? "Nothing chosen"; most: Math.min(340, root.width - 32); onPicked: v => root.set(v); Accessible.name: root.row.name } }
	Component { id: press; Button { text: root.row.press; onTapped: root.row.does() } }
}
