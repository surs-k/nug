// A place to try the pen of a drawing tablet: press harder and the line gets
// thicker. The upper button, or the other end of the pen, takes away again.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	width: parent?.width ?? 300
	implicitHeight: field.height + under.height + 20
	Component.onCompleted: Monitors.refresh()          // the row below names your screens

	Rectangle {
		id: field
		x: 12; y: 12
		width: parent.width - 24
		height: 168
		radius: Look.round
		color: Look.card
		border { width: 1; color: Look.edge }
		clip: true

		Canvas {
			id: paper
			anchors { fill: parent; margins: 1 }
			property var todo: []             // pieces of line not drawn yet
			property bool empty: true
			property bool wipe: false
			// a piece goes from the middle of one step to the middle of the next and
			// bends at the point between, so the line is round where the pen turned
			function piece(c, p) {
				const n = Math.max(1, Math.ceil((Math.hypot(p.bx - p.ax, p.by - p.ay) + Math.hypot(p.cx - p.bx, p.cy - p.by)) / 3))
				let x = p.ax, y = p.ay
				for (let i = 1; i <= n; i++) {
					const t = i / n, s = 1 - t
					const u = s * s * p.ax + 2 * s * t * p.bx + t * t * p.cx, v = s * s * p.ay + 2 * s * t * p.by + t * t * p.cy
					c.lineWidth = p.rubber ? 28 : 1 + (p.from + (p.to - p.from) * t) * 15
					c.beginPath(); c.moveTo(x, y); c.lineTo(u, v); c.stroke()
					x = u; y = v
				}
			}
			onPaint: {
				const c = getContext("2d")
				if (wipe) { c.reset(); wipe = false }
				c.lineCap = "round"
				c.strokeStyle = Look.text
				for (const p of todo) { c.globalCompositeOperation = p.rubber ? "destination-out" : "source-over"; piece(c, p) }
				todo = []
			}
		}
		Label {
			anchors.centerIn: parent
			visible: paper.empty
			text: "Draw here, softly and hard"
			color: Look.text3
		}

		PointHandler {
			id: pen
			property point was                 // where the last piece ended, and where the pen was
			property point last
			property real hard: 0
			property real most: 0
			readonly property bool rubber: point.device?.pointerType === PointerDevice.Eraser
			target: null
			acceptedDevices: PointerDevice.Stylus
			acceptedPointerTypes: PointerDevice.Pen | PointerDevice.Eraser
			acceptedButtons: Qt.AllButtons
			onActiveChanged: if (active) { was = last = point.position; hard = point.pressure; paper.empty = false }
			onPointChanged: {
				if (!active) return
				const at = point.position, mid = Qt.point((last.x + at.x) / 2, (last.y + at.y) / 2)
				paper.todo.push({ ax: was.x, ay: was.y, bx: last.x, by: last.y, cx: mid.x, cy: mid.y, from: hard, to: point.pressure, rubber })
				most = Math.max(most, point.pressure)
				was = mid; last = at; hard = point.pressure
				paper.requestPaint()
			}
		}
	}
	Item {
		id: under
		anchors { left: field.left; right: field.right; top: field.bottom }
		height: 44
		Label {
			anchors { left: parent.left; right: clear.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
			even: true
			font.pixelSize: Look.small
			color: Look.text2
			elide: Text.ElideRight
			text: paper.empty ? "Press harder for a thicker line." + (Settings.all.tablet.eraser ? " Hold the pen's upper button to take away." : "")
				: !pen.active ? "Hardest so far " + Math.round(pen.most * 100) + " %"
				: pen.rubber ? "Eraser" : "Pressed " + Math.round(pen.point.pressure * 100) + " %"
		}
		Button {
			id: clear
			anchors { right: parent.right; verticalCenter: parent.verticalCenter }
			visible: !paper.empty
			text: "Clear"
			onTapped: { paper.wipe = true; paper.empty = true; pen.most = 0; paper.requestPaint() }
		}
	}
}
