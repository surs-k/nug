// The screens as they stand on your desk. Drag one, or go to it with the
// keyboard and use the arrows; below are the settings of the one you chose.

import QtQuick
import QtQuick.Effects
import Quickshell
import qs.core
import qs.parts

Column {
	id: root
	spacing: 16
	property string chosen: ""
	readonly property var s: Monitors.find(chosen) ?? Monitors.list[0] ?? null
	readonly property bool several: Monitors.list.length > 1
	Component.onCompleted: { Monitors.refresh(); Papers.refresh() }
	Component.onDestruction: Monitors.back()

	Rectangle {
		id: map
		width: parent.width
		height: Math.min(260, Math.max(180, width * 0.42))
		radius: Look.roundCard
		color: Look.card
		readonly property var on: Monitors.on
		readonly property real x0: Math.min(...on.map(s => s.x))
		readonly property real y0: Math.min(...on.map(s => s.y))
		readonly property real w: Math.max(...on.map(s => s.x + Monitors.wide(s))) - x0
		readonly property real h: Math.max(...on.map(s => s.y + Monitors.tall(s))) - y0
		readonly property real f: on.length ? Math.min((width - 48) / w / (on.length > 1 ? 1 : 2), (height - 40) / h) : 1
		readonly property real left0: (width - w * f) / 2 - x0 * f
		readonly property real top0: (height - h * f) / 2 - y0 * f

		Label { anchors.centerIn: parent; visible: Monitors.list.length === 0; text: Monitors.failed ? "Hyprland did not say which screens there are" : "Looking for the screens"; color: Look.text2 }
		Repeater {
			model: ScriptModel { values: map.on.map(s => s.name) }
			Tap {
				id: one
				required property string modelData
				required property int index
				readonly property var it: Monitors.find(modelData) ?? { x: 0, y: 0, width: 16, height: 9, scale: 1, turn: 0, label: "" }
				readonly property bool mine: root.s?.name === modelData
				property bool held: false
				property point drag
				x: held ? drag.x : map.left0 + it.x * map.f + 2
				y: held ? drag.y : map.top0 + it.y * map.f + 2
				z: held ? 3 : mine ? 2 : 1
				width: Monitors.wide(it) * map.f - 4
				height: Monitors.tall(it) * map.f - 4
				round: Math.min(8, Look.round)
				opacity: held ? 0.85 : 1
				Accessible.name: it.label + ", " + Monitors.wide(it) + " by " + Monitors.tall(it)
				onTapped: root.chosen = modelData
				onActiveFocusChanged: if (activeFocus && Ui.keyboard) root.chosen = modelData
				Keys.onPressed: e => {
					const way = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }[e.key]
					if (!way || map.on.length < 2) return
					Ui.keyboard = true; e.accepted = true
					Monitors.nudge(modelData, way[0], way[1])
				}
				Paper { anchors.fill: parent; radius: Math.min(8, Look.round); paper: Papers.now }
				Rectangle { anchors.fill: parent; radius: Math.min(8, Look.round); color: Look.fade(Look.base, 0.45); border { width: one.mine ? 2 : 1; color: one.mine ? Look.accentText : Look.edge } }
				Column {
					anchors.centerIn: parent
					width: parent.width - 12
					Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: one.it.label; font.weight: Font.Medium; wrapMode: Text.WordWrap; maximumLineCount: 2 }
				}
				MouseArea {
					parent: one                 // over the one it has
					z: 2
					anchors.fill: parent
					enabled: map.on.length > 1
					preventStealing: true
					cursorShape: one.held ? Qt.ClosedHandCursor : Qt.PointingHandCursor
					property point from
					onPressed: e => { Ui.keyboard = false; from = Qt.point(e.x, e.y); root.chosen = one.modelData; one.forceActiveFocus() }
					onPositionChanged: e => {
						if (!pressed || (!one.held && Math.hypot(e.x - from.x, e.y - from.y) < 6)) return
						const p = mapToItem(map, e.x, e.y)
						one.drag = Qt.point(p.x - from.x, p.y - from.y)
						one.held = true
					}
					onReleased: { if (!one.held) return; one.held = false; Monitors.drop(one.modelData, (one.drag.x - map.left0 - 2) / map.f, (one.drag.y - map.top0 - 2) / map.f) }
					onCanceled: one.held = false
				}
			}
		}
	}
	// a screen that is off has no place on the desk
	Flow {
		visible: Monitors.list.some(s => s.off)
		width: parent.width
		spacing: 8
		Repeater { model: Monitors.list.filter(s => s.off); Button { required property var modelData; icon: "desktop_access_disabled"; text: modelData.label + ", off"; onTapped: root.chosen = modelData.name } }
	}

	Column {
		visible: root.s !== null
		width: parent.width
		spacing: 8
		Head { visible: root.several || changed; text: root.s?.label ?? ""; changed: Monitors.stored[root.s?.name ?? ""] !== undefined; was: "as the screen asks for"; onReset: Monitors.forget(root.s.name) }
		Rectangle {
			width: parent.width
			height: rows.implicitHeight
			radius: Look.roundCard
			color: Look.card
			Column {
				id: rows
				width: parent.width
				Line {
					width: parent.width
					row: ({ name: "In use", flip: true, when: () => root.several, value: () => !(root.s?.off ?? false), about: () => !root.s?.off && Monitors.on.length < 2 ? "It is the only one that is on" : "",
						set: v => { if (v || Monitors.on.length > 1) Monitors.attempt(root.s.name, { off: !v }) } })
				}
				Line {
					width: parent.width
					row: ({ name: "Resolution", when: () => !root.s?.off, value: () => root.s ? root.s.width + "x" + root.s.height : "",
						choose: () => [...new Set((root.s?.modes ?? []).map(m => m[0]).concat(root.s ? [root.s.width + "x" + root.s.height] : []))].sort((a, b) => root.area(b) - root.area(a)).map(v => ({ value: v, text: v.replace("x", " × ") })),
						set: v => root.size(v) })
				}
				Line {
					width: parent.width
					row: ({ name: "Speed", when: () => !root.s?.off && root.speeds().length > 1, value: () => root.s?.hz ?? "", choose: () => root.speeds().map(v => ({ value: v, text: root.hertz(v) })), set: v => Monitors.attempt(root.s.name, { hz: v }), about: () => "How often a second the picture changes" })
				}
				Line {
					width: parent.width
					row: ({ name: "Size of things", when: () => !root.s?.off, value: () => root.s ? Number(root.s.scale).toFixed(4) : "", choose: () => (root.s ? Monitors.steps(root.s) : []).map(v => ({ value: v.toFixed(4), text: Math.round(v * 100) + " %" })), set: v => root.scaled(Number(v)) })
				}
				Line {
					width: parent.width
					row: ({ name: "Turned", when: () => !root.s?.off, value: () => root.s?.turn ?? 0, choose: () => root.turns(), set: v => Monitors.attempt(root.s.name, { turn: v }) })
				}
			}
		}
	}
	Label { visible: Monitors.on.length > 1; width: parent.width; text: "Drag a screen to where it stands on your desk, or choose it and press an arrow key."; font.pixelSize: Look.small; color: Look.text2; wrapMode: Text.WordWrap }

	// some screens are built upright, so what "turned" gives depends on the screen
	function turns() { const tall = (s?.height ?? 0) > (s?.width ?? 1), a = tall ? "Tall" : "Wide", b = tall ? "Wide" : "Tall"; return [[0, a], [1, b], [3, b + ", the other way round"], [2, a + ", upside down"]].map(v => ({ value: v[0], text: v[1] })) }
	function area(v) { const p = v.split("x"); return p[0] * p[1] }
	function hertz(v) { const n = Number(v); return (Math.abs(n - Math.round(n)) < 0.06 ? Math.round(n) : n.toFixed(1)) + " Hz" }
	function speeds() { if (!s) return []; const size = s.width + "x" + s.height; return [...new Set(s.modes.filter(m => m[0] === size).map(m => m[1]).concat([s.hz]))].sort((a, b) => b - a).filter((v, i, l) => i === 0 || hertz(l[i - 1]) !== hertz(v) || v === s.hz) }
	function size(v) {
		const p = v.split("x").map(Number), fast = s.modes.filter(m => m[0] === v).map(m => m[1]).sort((a, b) => b - a), next = { width: p[0], height: p[1], hz: fast.includes(s.hz) ? s.hz : fast[0] ?? s.hz }
		next.scale = Monitors.clean(next, s.scale)
		Monitors.attempt(s.name, next)
	}
	function scaled(v) { const real = Monitors.steps(s).find(x => Math.abs(x - v) < 0.0002); if (real) Monitors.attempt(s.name, { scale: real }) }

	// ---- keep it? ----------------------------------------------------------------------
	Loader {
		active: Monitors.was !== null
		parent: root.Window.contentItem
		anchors.fill: parent
		z: 850
		sourceComponent: FocusScope {
			id: ask
			Component.onCompleted: yes.forceActiveFocus()
			Keys.onEscapePressed: Monitors.back()
			Rectangle { anchors.fill: parent; color: Look.veil }
			MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; hoverEnabled: true; onWheel: e => e.accepted = true }
			RectangularShadow { anchors.fill: card; radius: card.radius; blur: 28; offset.y: 6; color: Look.shadow }
			Rectangle {
				id: card
				anchors.centerIn: parent
				width: Math.min(380, parent.width - 32)
				height: 148
				radius: Look.roundPanel
				color: Look.mix(Look.base, Look.text, Look.dark ? 0.05 : 0)
				border { width: 1; color: Look.line }
				Label { x: 20; y: 16; width: parent.width - 40; text: "Keep this?"; strong: true; font.pixelSize: Look.big }
				Label { x: 20; y: 46; width: parent.width - 40; text: "It goes back by itself in " + Monitors.left + (Monitors.left === 1 ? " second" : " seconds"); even: true; color: Look.text2 }
				Row {
					anchors { right: parent.right; bottom: parent.bottom; margins: 20 }
					spacing: 8
					Button { id: no; text: "Go back"; onTapped: Monitors.back(); Keys.onRightPressed: { Ui.keyboard = true; yes.forceActiveFocus() } }
					Button { id: yes; text: "Keep"; main: true; onTapped: Monitors.keep(); Keys.onLeftPressed: { Ui.keyboard = true; no.forceActiveFocus() } }
				}
			}
			Keys.onTabPressed: (yes.activeFocus ? no : yes).forceActiveFocus()
		}
	}
}
