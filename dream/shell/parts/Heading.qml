// The small words above a group of lines, with room at the end.

import QtQuick
import qs.core

Item {
	id: root
	property string text
	default property alias trailing: end.data

	width: parent?.width ?? 300
	implicitHeight: Math.max(32, end.implicitHeight)
	Label {
		anchors { left: parent.left; leftMargin: 12; right: end.left; rightMargin: 8; verticalCenter: parent.verticalCenter; verticalCenterOffset: end.implicitHeight > 28 ? 0 : 4 }
		text: root.text
		font.pixelSize: Look.small
		color: Look.text2
	}
	Row { id: end; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } spacing: 4 }
}
