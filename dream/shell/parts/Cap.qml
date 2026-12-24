// One key as it looks on the keyboard, small enough for the end of a line.

import QtQuick
import qs.core

Rectangle {
	property alias text: word.text
	width: Math.max(height, word.implicitWidth + 10)
	height: Math.round(22 * Math.max(1, Look.k))
	radius: Math.min(6, Look.round)
	color: Look.hover
	border { width: 1; color: Look.line }
	Label { id: word; anchors.centerIn: parent; font.pixelSize: Look.small; color: Look.text2 }
}
