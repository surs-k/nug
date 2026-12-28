// A shooting star. A message comes with it (core/Notices.qml), and about where it goes out
// the island opens. Each one takes a little other way down.

import QtQuick
import qs.core

Item {
	id: root
	property real t: -1
	signal landed()
	property point from
	property point to
	readonly property real p: 1 - Math.pow(1 - Math.max(0, t), 3)
	readonly property real q: Math.max(0, p - 0.34 * (1 - Math.max(0, t) * 0.5))      // where its tail ends
	readonly property real strong: Math.min(1, (1 - t) * 2.6)
	visible: t >= 0

	function fall() {
		const side = Math.random() < 0.5 ? 1 : -1
		to = Qt.point(width * (0.5 + side * (0.05 + 0.04 * Math.random())), height * (0.20 + 0.08 * Math.random()))
		from = Qt.point(to.x + side * width * (0.22 + 0.08 * Math.random()), height * (0.03 + 0.04 * Math.random()))
		go.restart()
	}
	NumberAnimation { id: go; target: root; property: "t"; from: 0; to: 1; duration: 640 * Look.pace; onFinished: { root.t = -1; root.landed() } }

	Rectangle {
		x: root.from.x + (root.to.x - root.from.x) * root.q
		y: root.from.y + (root.to.y - root.from.y) * root.q - height / 2
		width: Math.hypot(root.to.x - root.from.x, root.to.y - root.from.y) * (root.p - root.q)
		height: 2.2
		antialiasing: true
		transformOrigin: Item.Left
		rotation: Math.atan2(root.to.y - root.from.y, root.to.x - root.from.x) * 180 / Math.PI
		opacity: root.strong
		gradient: Gradient {
			orientation: Gradient.Horizontal
			GradientStop { position: 0; color: Look.fade(Look.accentText, 0) }
			GradientStop { position: 1; color: Look.mix(Look.accentText, Look.text, 0.85) }
		}
	}
	Image {
		x: root.from.x + (root.to.x - root.from.x) * root.p - width / 2
		y: root.from.y + (root.to.y - root.from.y) * root.p - height / 2
		width: 44; height: 44
		source: "halo.png"
		opacity: root.strong
	}
}
