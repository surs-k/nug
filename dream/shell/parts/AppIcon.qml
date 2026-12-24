// A program's own picture. One without a picture gets its first letter.

import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.core

Item {
	id: root
	property string icon: ""
	property string name: ""
	property real size: 32
	readonly property string found: icon === "" ? "" : icon.startsWith("/") ? "file://" + icon
		: icon.includes("://") ? icon : Quickshell.iconPath(icon, true)

	implicitWidth: size
	implicitHeight: size
	width: size
	height: size

	IconImage {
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
