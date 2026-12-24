// A picture with round corners. It fills its place and is cut to fit,
// or with "all" shows whole.

import QtQuick
import Quickshell.Widgets
import qs.core

ClippingRectangle {
	id: root
	property string source
	property bool all: false
	readonly property bool ready: pic.status === Image.Ready
	readonly property bool failed: pic.status === Image.Error
	radius: Look.round === 0 ? 0 : 8
	color: Look.card
	Image {
		id: pic
		anchors.fill: parent
		source: root.source
		fillMode: root.all ? Image.PreserveAspectFit : Image.PreserveAspectCrop
		asynchronous: true
		autoTransform: true
		sourceSize: Qt.size(Math.max(1, root.width * 2), Math.max(1, root.height * 2))
	}
}
