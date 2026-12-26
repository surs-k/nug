// The last minute as one fine line, now at the right. It is worked out anew only when a
// number comes; then it slides one step to the left and rests until the next.
// Low numbers are lifted a little, so a calm computer still shows a living line; the
// same number always stands at the same height.

import QtQuick
import QtQuick.Shapes
import qs.core

Item {
	id: root
	property var points: []                // oldest first, 0 to 1 or more; null where nobody looked
	property var second: []                // a quieter one beside it
	property real most: 1                  // what reaches the upper edge
	property bool moves: true

	clip: true
	readonly property real end: width - 4                    // room for the dot
	readonly property real gap: end / Math.max(1, Load.span - 1)
	property real slid: 1
	property real high: most
	Behavior on high { NumberAnimation { duration: Look.settle; easing.type: Easing.OutCubic } }
	onPointsChanged: if (moves && Look.pace > 0) slide.restart()
	NumberAnimation { id: slide; target: root; property: "slid"; from: 0; to: 1; duration: 620; easing.type: Easing.InOutSine }

	function tall(v) { return height - 3 - Math.pow(Math.min(1, v / Math.max(1e-9, high)), 0.62) * (height - 7) }
	// how steep the line is at each point, so that it never swings past one
	function trace(all) {
		const y = all.map(v => v === null || v === undefined ? null : tall(v)), n = y.length, m = []
		for (let i = 0; i < n; i++) {
			const a = i > 0 && y[i] !== null && y[i - 1] !== null ? y[i] - y[i - 1] : null, b = i < n - 1 && y[i] !== null && y[i + 1] !== null ? y[i + 1] - y[i] : null
			m.push(a === null ? b ?? 0 : b === null ? a : a * b <= 0 ? 0 : 2 * a * b / (a + b))
		}
		return { y: y, m: m }
	}
	function path(t, filled) {
		const n = t.y.length, at = i => (end - (n - 1 - i) * gap).toFixed(1), f = v => v.toFixed(1)
		let s = "", from = -1
		for (let i = 0; i < n; i++) {
			if (t.y[i] === null) continue
			if (i === 0 || t.y[i - 1] === null) { from = i; s += (filled ? `M${at(i)},${height} L` : "M") + `${at(i)},${f(t.y[i])}` }
			else s += ` C${(end - (n - 1 - i + 2 / 3) * gap).toFixed(1)},${f(t.y[i - 1] + t.m[i - 1] / 3)} ${(end - (n - 1 - i + 1 / 3) * gap).toFixed(1)},${f(t.y[i] - t.m[i] / 3)} ${at(i)},${f(t.y[i])}`
			if (filled && (i === n - 1 || t.y[i + 1] === null)) s += ` L${at(i)},${height} Z `
		}
		return s || "M0,0"
	}
	readonly property var line: width > 0 && height > 0 ? trace(points) : { y: [], m: [] }
	readonly property var line2: width > 0 && height > 0 && second.length ? trace(second) : { y: [], m: [] }
	// where a line is at the right edge while it slides: the dot rides on it
	function now(t) {
		const n = t.y.length, a = t.y[n - 2] ?? null, b = t.y[n - 1] ?? null, p = slid
		if (b === null) return height
		if (a === null || p >= 1) return b
		const q = p * p, c = q * p
		return a * (2 * c - 3 * q + 1) + t.m[n - 2] * (c - 2 * q + p) + b * (3 * q - 2 * c) + t.m[n - 1] * (c - q)
	}

	Rectangle { y: parent.height - 3; width: root.end; height: 1; color: Look.line }          // the floor, so it is a chart from the first moment on
	Shape {
		x: (1 - root.slid) * root.gap
		width: root.width; height: root.height
		preferredRendererType: Shape.CurveRenderer
		ShapePath {
			strokeWidth: -1
			fillGradient: LinearGradient {
				x1: 0; y1: 0; x2: 0; y2: root.height
				GradientStop { position: 0; color: Look.fade(Look.accent, 0.30) }
				GradientStop { position: 1; color: Look.fade(Look.accent, 0) }
			}
			PathSvg { path: root.path(root.line, true) }
		}
		ShapePath { strokeWidth: root.second.length ? 1.5 : -1; strokeColor: Look.text3; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: root.path(root.line2, false) } }
		ShapePath { strokeWidth: 1.75; strokeColor: Look.accentText; fillColor: "transparent"; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; PathSvg { path: root.path(root.line, false) } }
	}
	Rectangle { visible: root.line.y.length > 0; x: root.end - 3; y: root.now(root.line) - 3; width: 6; height: 6; radius: 3; color: Look.accentText }
}
