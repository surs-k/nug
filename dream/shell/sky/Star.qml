// One star. It answers with a soft glow, and with a small glad pulse when it is linked.
// Soft ones keep quiet; bright ones are larger and in their true colours, and with "rays"
// the brightest get four fine ones.

import QtQuick
import qs.core

Item {
	id: root
	property var star: ({ x: 0, y: 0, size: 40, kind: 1, dim: 1 })
	property real glow: 0                  // where it goes to, 0 to 1
	property real light: 0                 // on top of that, set by the figure while it blooms
	property real heat: glow
	property real pop: 0
	property real ringed: 0                // the ring a star chart draws round it
	readonly property string face: Sky.starFace(star)
	readonly property real wide: Sky.starWide(star)
	x: star.x
	y: star.y
	Behavior on heat { NumberAnimation { duration: root.glow > root.heat ? 140 * Look.pace : 260 * Look.pace; easing.type: Easing.OutCubic } }
	function ping() { if (Look.pace > 0) beat.restart() }

	Image {
		readonly property real wide: 58 + root.star.size * 0.9
		width: wide; height: wide; x: -wide / 2; y: -wide / 2
		source: "halo.png"
		opacity: Math.min(1, root.heat * 0.62 + root.light * 0.8 + Math.max(0, root.pop) * 0.5)
		visible: opacity > 0.004
		scale: 0.72 + 0.28 * Math.min(1, root.heat + root.light) + 0.25 * root.pop
	}
	Image {
		width: root.wide; height: width; x: -width / 2; y: -width / 2
		source: root.face + ".png"
		mipmap: true
		opacity: root.star.dim
		scale: 1 + 0.14 * root.heat + 0.16 * root.light + 0.42 * root.pop
	}
	Rectangle {
		visible: root.ringed > 0.01
		width: 19; height: width; radius: width / 2
		x: -width / 2; y: -width / 2
		color: "transparent"
		antialiasing: true
		border { width: 1.2; color: Look.mix(Look.accentText, Look.text, 0.6) }
		opacity: root.ringed
	}
	Rectangle {                              // a ring runs off, like a drop in still water
		id: ring
		property real t: 1
		visible: t < 1
		width: 14 + 46 * t; height: width; radius: width / 2
		x: -width / 2; y: -width / 2
		color: "transparent"
		antialiasing: true
		border { width: 1.5; color: Look.accentText }
		opacity: 0.75 * (1 - t) * (1 - t)
	}
	ParallelAnimation {
		id: beat
		SequentialAnimation {
			NumberAnimation { target: root; property: "pop"; to: 1; duration: 80 * Look.pace; easing.type: Easing.OutQuad }
			NumberAnimation { target: root; property: "pop"; to: 0; duration: 380 * Look.pace; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
		}
		NumberAnimation { target: ring; property: "t"; from: 0; to: 1; duration: 460 * Look.pace; easing.type: Easing.OutCubic }
	}
}
