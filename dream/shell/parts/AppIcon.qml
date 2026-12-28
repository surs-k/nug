// A program's own picture. One without a picture gets its first letter.

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.core

Item {
	id: root
	property string icon: ""
	property string name: ""
	property real size: 32
	property bool at: false                // it is the one chosen, if only that one may have its colours
	readonly property string found: icon === "" ? "" : icon.startsWith("/") ? "file://" + icon
		: icon.includes("://") ? icon : Quickshell.iconPath(icon, true)

	implicitWidth: size
	implicitHeight: size
	width: size
	height: size

	// in one colour (Settings, Look, "Icons"): the light and dark of the picture, in the theme's own light
	readonly property bool plain: Look.tint === "one" || Look.tint === "chosen" && !at && !rests.hovered
	property real grey: plain ? 1 : 0
	Behavior on grey { NumberAnimation { duration: Look.quick } }
	HoverHandler { id: rests; enabled: Look.tint === "chosen" }

	IconImage {
		layer.enabled: root.grey > 0
		layer.smooth: true
		layer.effect: MultiEffect { brightness: (Look.dark ? 0.14 : -0.03) * root.grey; contrast: -0.1 * root.grey; colorization: root.grey; colorizationColor: Look.mix(Look.accentText, Look.text, 0.12) }
		anchors.fill: parent
		visible: root.found !== ""
		source: root.found
		asynchronous: true
		mipmap: true
	}
	Rectangle {
		anchors.fill: parent
		visible: root.found === ""
		radius: width * 0.28
		color: Look.accentSoft
		Label {
			anchors.centerIn: parent
			text: (root.name || "?").charAt(0).toUpperCase()
			strong: true
			font.pixelSize: root.size * 0.46
			color: Look.accent
		}
	}
}
