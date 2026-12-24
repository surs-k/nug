// The picture of what is playing, with round corners.

import QtQuick
import Quickshell.Widgets
import qs.core

ClippingRectangle {
	id: root
	property real size: 48
	property string source: Media.art
	width: size
	height: size
	radius: Look.round === 0 ? 0 : Math.min(8, size * 0.22)
	color: Look.card
	Icon { anchors.centerIn: parent; visible: pic.status !== Image.Ready; name: "music_note"; size: Math.round(root.size * 0.6); color: Look.text2 }
	Image {
		id: pic
		anchors.fill: parent
		source: root.source
		fillMode: Image.PreserveAspectCrop
		asynchronous: true
		sourceSize: Qt.size(root.size * 2, root.size * 2)
	}
}
