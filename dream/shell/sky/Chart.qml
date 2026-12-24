// Behind the map: the faint rings and hour lines of an old star chart, drawn once.

import QtQuick
import QtQuick.Shapes
import qs.core

Shape {
	id: root
	readonly property real cx: width * 0.5
	readonly property real cy: -height * 0.34
	readonly property real step: Math.max(width, height) * 0.135
	preferredRendererType: Shape.CurveRenderer

	ShapePath {
		strokeColor: Look.fade(Look.accentText, 0.10)
		strokeWidth: 1
		fillColor: "transparent"
		PathSvg {
			path: {
				let p = ""
				const reach = Math.hypot(root.width / 2, root.height - root.cy)
				for (let r = root.step * 2; r < reach; r += root.step) p += `M ${root.cx - r} ${root.cy} A ${r} ${r} 0 0 0 ${root.cx + r} ${root.cy} `
				for (let a = 0; a <= 180; a += 15) { const c = Math.cos(a * Math.PI / 180), s = Math.sin(a * Math.PI / 180); p += `M ${root.cx + c * root.step * 2} ${root.cy + s * root.step * 2} L ${root.cx + c * reach} ${root.cy + s * reach} ` }
				return p
			}
		}
	}
}
