// What the desktop looks like with a theme, in small: its picture, the time at the top,
// and two windows in its colours and shapes. A theme with stars shows a few linked ones.
//   LookPicture { look: Papers.seen("Forest dusk"); width: 400; height: 250 }

import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.core

ClippingRectangle {
	id: root
	property var look: null
	readonly property var l: Object.assign({}, Look.fallback, look)
	readonly property bool sky: l.sky ?? false
	readonly property color base: l.base
	readonly property color ink: l.text
	readonly property color accent: l.accent
	readonly property bool tallish: height > width
	readonly property real u: Math.sqrt(width * height) / 316          // everything grows with the picture
	function p(v) { return Math.round(v * u) }                          // on whole dots, so it stays sharp

	implicitWidth: 192
	implicitHeight: 120
	radius: Look.round === 0 ? 0 : Math.min(Look.roundCard, 14)
	color: base

	Paper { anchors.fill: parent; radius: 0; color: "transparent"; paper: Papers.find(root.l.wallpaper) }

	component Bar: Rectangle { height: Math.max(2, root.p(4.5)); radius: height / 2; color: Look.fade(root.ink, 0.42) }
	component Pane: Rectangle {
		property bool used: false
		readonly property int inner: root.p(13)
		radius: root.p(root.l.round * 0.72)
		color: Look.fade(Look.mix(root.base, root.ink, used ? 0.03 : 0), used ? 1 : Math.max(0.62, Math.min(0.92, root.l.glass)))
		border { width: Math.max(1, root.p(used ? 1.6 : 1)); color: used ? root.accent : Look.fade(root.ink, 0.16) }
	}

	Item {
		anchors.fill: parent
		visible: !root.sky

		// behind: a terminal, where the theme's signal colours are at home
		Pane {
			id: rear
			x: root.tallish ? front.x : front.x + front.width + root.p(4 + root.l.gap * 0.7)
			y: root.tallish ? front.y + front.height + root.p(4 + root.l.gap * 0.7) : front.y + front.height - height
			width: root.tallish ? front.width : root.width - x - front.x
			height: root.p(root.tallish ? 88 : 84)
			Column {
				x: rear.inner; y: rear.inner
				spacing: root.p(8)
				Repeater {
					model: [["accent", 20, 34], ["good", 13, 48], ["warn", 24, 22], ["bad", 11, 38]]
					Row {
						required property var modelData
						spacing: root.p(5)
						Bar { width: root.p(parent.modelData[1]); color: root.l[parent.modelData[0]] }
						Bar { width: root.p(parent.modelData[2]) }
					}
				}
			}
		}
		RectangularShadow { anchors.fill: front; radius: front.radius; blur: root.p(18); offset.y: root.p(4); color: Qt.rgba(0, 0, 0, root.l.dark ? 0.38 : 0.16) }
		// in front: the window in use
		Pane {
			id: front
			used: true
			x: root.p(20)
			width: root.tallish ? root.width - 2 * x : Math.round(root.width * 0.50)
			height: root.p(root.tallish ? 146 : 124)
			y: root.tallish ? Math.round(root.height * 0.40) : root.height - height - x
			Bar { x: front.inner; y: front.inner + root.p(1); width: root.p(56); height: Math.max(3, root.p(7)); color: root.ink }
			Column {
				x: front.inner; y: front.inner + root.p(20)
				spacing: root.p(8)
				Repeater { model: [0.96, 0.82, 0.90]; Bar { required property real modelData; width: Math.round((front.width - 2 * front.inner) * modelData) } }
			}
			Row {
				anchors { right: parent.right; bottom: parent.bottom; margins: front.inner }
				spacing: root.p(7)
				Repeater {
					model: 2
					Rectangle {
						id: press
						required property int index
						width: root.p(index ? 52 : 40); height: root.p(21)
						radius: Math.min(height / 2, root.p(root.l.round * 0.6))
						color: index ? root.accent : Look.fade(root.ink, root.l.dark ? 0.10 : 0.07)
						Bar { anchors.centerIn: parent; width: root.p(press.index ? 28 : 20); color: press.index ? Look.ink(Qt.color(root.accent)) : Look.fade(root.ink, 0.7) }
					}
				}
			}
		}
		// the island at rest
		Rectangle {
			anchors.horizontalCenter: parent.horizontalCenter
			y: root.p(8)
			width: Math.round(root.p(54) / 2) * 2
			height: root.p(20)
			radius: root.l.round === 0 ? 0 : height / 2
			color: Look.fade(root.base, root.l.glass < 1 ? Math.max(0.55, root.l.glass - 0.14) : 1)
			border { width: 1; color: Look.fade(root.ink, 0.12) }
			Label { anchors.centerIn: parent; visible: root.p(11) >= 8; text: "10:24"; strong: true; even: true; font.pixelSize: Math.max(1, root.p(11)); color: root.ink }
			Bar { anchors.centerIn: parent; visible: root.p(11) < 8; width: root.p(24); color: root.ink }
		}
	}

	// stars, some of them linked
	Item {
		id: stars
		visible: root.sky
		readonly property real s: Math.min(root.width, root.height * 1.2)
		readonly property var at: [[-0.34, 0.10], [-0.19, -0.03], [-0.05, 0.03], [0.09, -0.04], [0.13, 0.15], [0.31, 0.17], [0.34, -0.02]]
		x: Math.round(root.width / 2); y: Math.round(root.height / 2)
		Repeater {
			model: [[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 6], [6, 3]]
			Rectangle {
				required property var modelData
				readonly property var a: stars.at[modelData[0]]
				readonly property var b: stars.at[modelData[1]]
				readonly property real dx: (b[0] - a[0]) * stars.s
				readonly property real dy: (b[1] - a[1]) * stars.s
				x: a[0] * stars.s; y: a[1] * stars.s - height / 2
				width: Math.hypot(dx, dy); height: Math.max(1, root.u * 1.1)
				transformOrigin: Item.Left
				rotation: Math.atan2(dy, dx) * 180 / Math.PI
				antialiasing: true
				color: Look.fade(root.accent, 0.55)
			}
		}
		Repeater {
			model: stars.at
			Rectangle {
				required property var modelData
				required property int index
				readonly property real big: root.u * (index % 3 === 0 ? 7 : 5)
				x: modelData[0] * stars.s - width / 2; y: modelData[1] * stars.s - height / 2
				width: big * 2.6; height: width; radius: width / 2
				color: Look.fade(root.accent, 0.18)
				Rectangle { anchors.centerIn: parent; width: parent.big; height: width; radius: width / 2; color: root.ink }
			}
		}
	}
}
