// The one highlight of a list or a row. It glides to whatever is chosen, and its
// front edge gets there a little before its back edge, like a drop that is pulled
// along. Put it before the things it lies behind, in the same item or above them:
//   Follow { to: list.currentItem }
//   Follow { of: cells; at: chosen }       a Repeater, and which of its items

import QtQuick
import qs.core

Rectangle {
	id: root
	property Item to: null                 // nothing: it fades away where it is
	property Repeater of: null
	property int at: -1
	property real around: 0                // stands out this far on every side
	property real quick: 0.17              // the front edge, in seconds
	property real late: 0.27               // the back edge
	readonly property bool moving: l.moving || r.moving || t.moving || b.moving

	radius: Look.round
	color: Look.hover
	x: l.value; y: t.value
	width: Math.max(0, r.value - l.value); height: Math.max(0, b.value - t.value)
	opacity: to ? 1 : 0
	visible: opacity > 0
	Behavior on opacity { NumberAnimation { duration: Look.quick } }

	component Side: Glide { bounce: 0.1; near: 0.2 }
	Side { id: l }
	Side { id: r }
	Side { id: t }
	Side { id: b }

	property bool there: false             // the first place is taken at once
	function place() {
		if (!to || !parent) return
		const p = to.mapToItem(parent, 0, 0), a = p.x - around, c = p.y - around, right = a + to.width + 2 * around, low = c + to.height + 2 * around
		if (to.width <= 0 || to.height <= 0) return
		const over = right + a > r.goal + l.goal, down = low + c > b.goal + t.goal
		l.time = over ? late : quick; r.time = over ? quick : late
		t.time = down ? late : quick; b.time = down ? quick : late
		l.goal = a; r.goal = right; t.goal = c; b.goal = low
		if (!there || opacity === 0) { for (const s of [l, r, t, b]) s.jump(); there = true }
	}
	onToChanged: place()
	onAtChanged: pick()
	Component.onCompleted: { pick(); place() }
	function pick() { if (of) to = at >= 0 && at < of.count ? of.itemAt(at) : null }
	Connections { target: root.of; function onItemAdded() { root.pick() } function onItemRemoved() { root.pick() } }
	Connections {
		target: root.to
		function onXChanged() { root.place() }
		function onYChanged() { root.place() }
		function onWidthChanged() { root.place() }
		function onHeightChanged() { root.place() }
	}
}
