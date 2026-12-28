// What you have linked so far, and the line that follows your hand.

import QtQuick
import qs.core

Item {
	id: root
	property real handX: 0
	property real handY: 0
	property var snap: null                // the star that draws the line's end, before you tap on it
	readonly property bool busy: live.visible || set.count > 0

	function begin(star, x, y, more) {
		drop.stop(); fade.stop(); if (!more) set.clear(); live.back = 0; opacity = 1
		start(star, x, y)
	}
	function start(star, x, y) { live.ax = star.x; live.ay = star.y; handX = x; handY = y; live.visible = true; live.settle() }
	// the line's end jumps onto the star, and a new line begins there
	function link(from, to) {
		set.append({ fx: from.x, fy: from.y, bx: to.x, by: to.y, hx: live.ex, hy: live.ey })
		live.ax = to.x; live.ay = to.y
		live.pullTo(0)
		live.settle()
	}
	function rest() { live.visible = false }                                     // no line at the hand, the links stay
	function release() { if (!busy) return; live.pullTo(0); drop.restart() }     // let go: all of it goes back without a word
	function clear() { drop.stop(); live.visible = false; set.clear() }
	function yield() { live.visible = false; fade.restart() }                    // the figure's own light takes over

	ListModel { id: set }
	Repeater {
		model: set
		Thread {
			id: t
			required property real fx
			required property real fy
			required property real bx
			required property real by
			required property real hx
			required property real hy
			anchors.fill: parent
			ax: fx; ay: fy; px: hx; py: hy; sx: bx; sy: by
			Component.onCompleted: if (Look.pace > 0) { snapped.start(); settled.start() } else { pull = 1; loose = 0 }
			NumberAnimation { id: settled; target: t; property: "loose"; to: 0; duration: 320 * Look.pace; easing.type: Easing.OutCubic }
			NumberAnimation { id: snapped; target: t; property: "pull"; from: 0; to: 1; duration: 190 * Look.pace; easing.type: Easing.OutBack; easing.overshoot: 2 }
		}
	}
	Thread {
		id: live
		visible: false
		anchors.fill: parent
		px: root.handX; py: root.handY
		sx: root.snap?.x ?? px; sy: root.snap?.y ?? py
		readonly property bool held: root.snap !== null
		onHeldChanged: pullTo(held ? 1 : 0)
		function pullTo(v) { draw.stop(); if (Look.pace === 0 || v === 0) pull = v; else { draw.to = v; draw.start() } }
		NumberAnimation { id: draw; target: live; property: "pull"; duration: 130 * Look.pace; easing.type: Easing.OutCubic }
	}
	Image {                                  // the light in your hand
		visible: live.visible
		x: live.ex - width / 2; y: live.ey - height / 2
		width: 40; height: 40
		source: "halo.png"
		opacity: 0.9
	}
	ParallelAnimation {
		id: drop
		NumberAnimation { target: live; property: "back"; to: 1; duration: 260 * Look.pace; easing.type: Easing.OutCubic }
		NumberAnimation { target: root; property: "opacity"; to: 0; duration: 280 * Look.pace; easing.type: Easing.InQuad }
		onFinished: { root.clear(); live.back = 0; root.opacity = 1 }
	}
	SequentialAnimation {
		id: fade
		NumberAnimation { target: root; property: "opacity"; to: 0; duration: 220 * Look.pace }
		ScriptAction { script: { set.clear(); root.opacity = 1 } }
	}
}
