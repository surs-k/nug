// The line of light between a star and your hand, or the next star. It bends behind a
// quick hand and swings back like a string, and grows thinner the longer it gets.
// Stardust hangs the same way and settles once it has its second star; the dashes of a
// star chart are straight.

import QtQuick
import QtQuick.Shapes
import qs.core
import qs.parts

Item {
	id: root
	property real ax: 0                    // the star it begins at
	property real ay: 0
	property real px: ax                   // the hand
	property real py: ay
	property real sx: px                   // the star that draws its end
	property real sy: py
	property real pull: 0                  // 0 the end is at the hand, 1 at that star
	property real back: 0                  // let go: 1 is all back at the first star
	property real loose: 0.7               // stardust: how much of it is not settled yet
	readonly property real ex: (px + (sx - px) * pull) * (1 - back) + ax * back
	readonly property real ey: (py + (sy - py) * pull) * (1 - back) + ay * back
	readonly property real mx: (ax + ex) / 2
	readonly property real my: (ay + ey) / 2
	readonly property real far: Math.hypot(ex - ax, ey - ay)
	readonly property real most: far * 0.16
	readonly property real thin: Math.max(0.55, 1 - far / 1400)
	readonly property bool still: !bx.moving && !by.moving
	function settle() { bx.jump(); by.jump() }
	function calm(v) { return Math.max(-most, Math.min(most, v)) }

	Glide { id: bx; goal: root.mx; time: 0.30; bounce: 0.62; near: 0.4 }
	Glide { id: by; goal: root.my; time: 0.30; bounce: 0.62; near: 0.4 }
	readonly property real cx: mx + 1.7 * calm(bx.value - mx)
	readonly property real cy: my + 1.7 * calm(by.value - my)

	Loader {
		active: Sky.line === "dust"
		sourceComponent: Dust { ax: root.ax; ay: root.ay; bx: root.ex; by: root.ey; cx: root.cx; cy: root.cy; loose: root.loose }
	}
	Loader {
		active: Sky.line === "chart"
		// it leaves the ring round each star free
		sourceComponent: Strip {
			readonly property real room: Math.min(12, root.far * 0.3)
			way: "chart"
			x: root.ax + (root.ex - root.ax) / Math.max(1, root.far) * room
			y: root.ay + (root.ey - root.ay) / Math.max(1, root.far) * room
			width: Math.max(0, root.far - room * (1 + root.pull))
			transformOrigin: Item.TopLeft
			rotation: Math.atan2(root.ey - root.ay, root.ex - root.ax) * 180 / Math.PI
		}
	}
	Shape {
		visible: Sky.line === "thread"
		anchors.fill: parent
		preferredRendererType: Shape.CurveRenderer
		component Stroke: ShapePath {
			fillColor: "transparent"
			capStyle: ShapePath.RoundCap
			startX: root.ax; startY: root.ay
			PathQuad { x: root.ex; y: root.ey; controlX: root.cx; controlY: root.cy }
		}
		Stroke { strokeWidth: 11 * root.thin; strokeColor: Look.fade(Look.accentText, 0.07) }
		Stroke { strokeWidth: 5 * root.thin; strokeColor: Look.fade(Look.accentText, 0.18) }
		Stroke { strokeWidth: 1.8 * root.thin; strokeColor: Look.mix(Look.accentText, Look.text, 0.6) }
	}
}
