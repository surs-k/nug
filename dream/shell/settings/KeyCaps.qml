// A few keys as they look on the keyboard: [Super] [Shift] [V]

import QtQuick
import qs.core
import qs.parts

Row {
	id: root
	property var words: []
	property color ink: Look.text
	property real tall: 26 * Math.max(1, Look.k * 0.94)
	property int size: Look.small
	spacing: 4
	Repeater {
		model: root.words
		Rectangle {
			required property string modelData
			width: Math.max(root.tall, word.implicitWidth + 14)
			height: root.tall
			radius: Math.min(6, Look.round)
			color: Look.hover
			border { width: 1; color: Look.line }
			Label { id: word; anchors.centerIn: parent; text: parent.modelData; font.pixelSize: root.size; font.weight: Font.Medium; color: root.ink }
		}
	}
}
