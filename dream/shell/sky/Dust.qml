// Stardust along a line that may hang: some straight pieces, so its middle can swing.

import QtQuick

Item {
	id: root
	property real ax                       // from here
	property real ay
	property real bx                       // to here
	property real by
	property real cx: (ax + bx) / 2        // what draws its middle aside
	property real cy: (ay + by) / 2
	property real loose: 0
	property int parts: 8
	function at(p) { const q = 1 - p; return Qt.point(q * q * ax + 2 * q * p * cx + p * p * bx, q * q * ay + 2 * q * p * cy + p * p * by) }

	Repeater {
		model: root.parts
		Strip {
			required property int index
			readonly property point p: root.at(index / root.parts)
			readonly property point q: root.at((index + 1) / root.parts)
			x: p.x; y: p.y
			width: Math.hypot(q.x - p.x, q.y - p.y)
			transformOrigin: Item.TopLeft
			rotation: Math.atan2(q.y - p.y, q.x - p.x) * 180 / Math.PI
			loose: root.loose
			turn: index
		}
	}
}
