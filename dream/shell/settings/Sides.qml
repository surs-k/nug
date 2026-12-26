// The pieces left and right of the island. On top is the edge of your screen,
// below are the pieces you can put there. Drag one, or press it and choose;
// with the keyboard the left and right arrows move it, Delete takes it out.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Item {
	id: root
	readonly property var known: ({
		spaces: ["grid_view", "Workspaces"], title: ["title", "Window title"], music: ["music_note", "Music"], network: ["lan", "Network"], vpn: ["shield_lock", "VPN"],
		sound: ["volume_up", "Sound"], battery: ["battery_full", "Battery"], updates: ["system_update_alt", "Updates"], notices: ["notifications", "Notifications"],
		tray: ["widgets", "Programs in the tray"], computer: ["monitoring", "The computer, in percent"]
	})
	readonly property var names: Object.keys(known).concat(Settings.own.filter(f => f.startsWith("side/")).map(f => f.slice(5)))
	property var placed: stored()          // [left, right]: one value, so a piece that changes sides is never in neither
	readonly property var atLeft: placed[0]
	readonly property var atRight: placed[1]
	readonly property var out: names.filter(n => !placed[0].includes(n) && !placed[1].includes(n))
	property string held: ""
	property bool ready: false
	property var wide: ({})                // how wide each piece is with its words
	Timer { interval: 200; running: true; onTriggered: root.ready = true }
	readonly property int strip: 56        // the edge of the screen
	implicitHeight: 16 + strip + 12 + hint.height + 12 + places.tall + 16

	// where every piece stands: [x, y]
	readonly property var places: {
		const at = {}, w = width - 32
		atLeft.forEach((n, i) => at[n] = [16 + 10 + i * 38, 16 + 10])
		atRight.forEach((n, i) => at[n] = [16 + w - 10 - (atRight.length - i) * 38 + 4, 16 + 10])
		let x = 0, y = 0
		for (const n of out) { const wd = wide[n] ?? 120; if (x > 0 && x + wd > w) { x = 0; y += 44 } at[n] = [16 + x, 16 + strip + 12 + hint.height + 12 + y]; x += wd + 8 }
		at.tall = out.length ? y + 36 : 0
		return at
	}
	function stored() {
		const l = (Settings.sides.left ?? []).filter(n => names.includes(n))
		return [l, (Settings.sides.right ?? []).filter(n => names.includes(n) && !l.includes(n))]
	}
	function side(n) { return atLeft.includes(n) ? "left" : atRight.includes(n) ? "right" : "out" }
	function put(n, to, i) {
		const l = atLeft.filter(x => x !== n), r = atRight.filter(x => x !== n)
		if (to === "left") l.splice(i ?? l.length, 0, n); else if (to === "right") r.splice(i ?? 0, 0, n)
		placed = [l, r]
	}
	function keep() {
		const [l, r] = placed
		Settings.set("sides.left", l)
		Settings.set("sides.right", r)
		placed = Qt.binding(stored)
	}
	function nudge(n, way) {
		Ui.dropTip(null)
		const s = side(n), l = s === "left" ? atLeft : atRight, i = l.indexOf(n) + way
		if (s === "out") put(n, way < 0 ? "left" : "right")
		else if (s === "left" && i >= l.length) put(n, "right", 0)
		else if (s === "right" && i < 0) put(n, "left")
		else put(n, s, Math.max(0, i))
		keep()
	}

	Head {
		z: 3
		visible: Settings.changed("sides.left") || Settings.changed("sides.right")
		anchors { right: parent.right; bottom: parent.top; bottomMargin: 2 }
		width: 40
		changed: true
		was: "none"
		onReset: { Settings.reset("sides.left"); Settings.reset("sides.right") }
	}

	Paper {
		x: 16; y: 16
		width: parent.width - 32
		height: root.strip
		radius: Look.round
		paper: Papers.now
		Component.onCompleted: Papers.refresh()
		Rectangle {
			anchors.centerIn: parent
			width: 76; height: 32
			radius: Look.round === 0 ? 0 : 16
			color: Look.pill
			border { width: 1; color: Look.line }
			Label { anchors.centerIn: parent; text: Settings.time(new Date()); strong: true; even: true }
		}
		// where it would land
		Rectangle { x: 6; y: 6; width: parent.width / 2 - 56; height: parent.height - 12; radius: Look.round; color: Look.fade(Look.accent, 0.35); visible: root.held !== "" && root.atLeft.includes(root.held) }
		Rectangle { x: parent.width / 2 + 50; y: 6; width: parent.width / 2 - 56; height: parent.height - 12; radius: Look.round; color: Look.fade(Look.accent, 0.35); visible: root.held !== "" && root.atRight.includes(root.held) }
	}
	Label {
		id: hint
		x: 16; y: 16 + root.strip + 12
		width: parent.width - 32
		text: root.out.length ? "Drag a piece up to the left or the right, or press it" : "Everything is up there. Drag a piece down to take it out."
		font.pixelSize: Look.small; color: Look.text2; wrapMode: Text.WordWrap
	}

	Repeater {
		// in the order you see, so Tab goes through them that way
		model: ScriptModel { values: [...root.placed[0], ...root.placed[1], ...root.names.filter(n => !root.placed[0].includes(n) && !root.placed[1].includes(n))] }
		Tap {
			id: piece
			required property string modelData
			readonly property var it: root.known[modelData] ?? ["extension", modelData]
			readonly property bool inside: root.side(modelData) !== "out"
			readonly property bool up: root.held === modelData
			property point drag
			property bool asks: false
			x: up ? drag.x : root.places[modelData]?.[0] ?? 0
			y: up ? drag.y : root.places[modelData]?.[1] ?? 0
			z: up ? 5 : 1
			width: inside && !up ? 34 : full
			height: 36
			readonly property real full: name.implicitWidth + 48
			onFullChanged: root.wide = Object.assign({}, root.wide, { [modelData]: full })
			Component.onCompleted: fullChanged()
			rest: up ? Look.mix(Look.base, Look.text, 0.2) : inside ? Look.pill : Look.hover
			tip: inside ? it[1] : ""
			Accessible.name: it[1] + ({ left: ", at the left", right: ", at the right", out: ", not shown" })[root.side(modelData)]
			onTapped: asks = true
			Keys.onLeftPressed: { Ui.keyboard = true; root.nudge(modelData, -1) }
			Keys.onRightPressed: { Ui.keyboard = true; root.nudge(modelData, 1) }
			Keys.onDeletePressed: { root.put(modelData, "out"); root.keep() }
			Behavior on x { enabled: root.ready && !piece.up; NumberAnimation { duration: Look.quick * 1.5; easing.type: Easing.OutCubic } }
			Behavior on y { enabled: root.ready && !piece.up; NumberAnimation { duration: Look.quick * 1.5; easing.type: Easing.OutCubic } }
			Icon { x: piece.inside && !piece.up ? 7 : 10; anchors.verticalCenter: parent.verticalCenter; name: piece.it[0] }
			Label { id: name; visible: !piece.inside || piece.up; x: 38; anchors.verticalCenter: parent.verticalCenter; text: piece.it[1] }

			MouseArea {
				parent: piece                 // over the one it has
				z: 2
				anchors.fill: parent
				cursorShape: Qt.PointingHandCursor
				preventStealing: true
				property point from
				onPressed: e => { from = Qt.point(e.x, e.y); Ui.dropTip(null) }
				onPositionChanged: e => {
					if (!pressed) return
					if (!piece.up && Math.hypot(e.x - from.x, e.y - from.y) < 8) return
					const p = mapToItem(root, e.x, e.y)
					if (!piece.up) { root.held = piece.modelData; from = Qt.point(Math.min(from.x, 24), 18) }
					piece.drag = Qt.point(p.x - from.x, p.y - from.y)
					if (p.y > 16 + root.strip + 8 || p.y < 0) { if (piece.inside) root.put(piece.modelData, "out") }
					else {
						const l = p.x < root.width / 2, list = (l ? root.atLeft : root.atRight).filter(n => n !== piece.modelData)
						const i = l ? Math.round((p.x - 26 - 17) / 38) : list.length - Math.round((root.width - 26 - p.x - 17) / 38)
						root.put(piece.modelData, l ? "left" : "right", Math.max(0, Math.min(list.length, i)))
					}
				}
				onReleased: { if (piece.up) { root.held = ""; root.keep() } else { Ui.keyboard = false; piece.tapped() } }
				onCanceled: if (piece.up) { root.held = ""; root.keep() }
			}
			Loader {
				active: piece.asks
				parent: piece.Window.contentItem
				anchors.fill: parent
				z: 900
				sourceComponent: Drop {
					from: piece
					options: [{ value: "left", text: "At the left", icon: "align_horizontal_left" }, { value: "right", text: "At the right", icon: "align_horizontal_right" }, { value: "out", text: "Not shown", icon: "visibility_off" }]
					value: root.side(piece.modelData)
					onPicked: v => { piece.asks = false; piece.forceActiveFocus(); if (v !== root.side(piece.modelData)) { root.put(piece.modelData, v); root.keep() } }
					onGone: { piece.asks = false; piece.forceActiveFocus() }
				}
			}
		}
	}
}
