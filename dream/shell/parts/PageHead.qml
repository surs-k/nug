// The top of a page inside the island: back, the title, and room at the end.

import QtQuick
import qs.core

Item {
	id: root
	property string title
	default property alias trailing: end.data
	signal back()

	width: parent?.width ?? 300
	implicitHeight: 40
	IconButton { id: b; x: 4; anchors.verticalCenter: parent.verticalCenter; icon: "arrow_back"; tip: "Back"; tipKey: "Esc"; onTapped: root.back() }
	Label { anchors { left: b.right; leftMargin: 4; right: end.left; rightMargin: 8; verticalCenter: parent.verticalCenter } text: root.title; strong: true; font.pixelSize: Look.big }
	Row { id: end; anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter } spacing: 6 }
}
