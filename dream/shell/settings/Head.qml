// The words above a wide setting, with the arrow that puts it back.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	property string text
	property string about: ""
	property bool changed: false
	property string was: ""
	default property alias trailing: end.data
	signal reset()

	width: parent?.width ?? 300
	implicitHeight: Math.max(32, words.height)

	Column {
		id: words
		anchors { left: parent.left; right: end.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
		spacing: 2
		Label { width: parent.width; text: root.text }
		Label { width: parent.width; visible: text !== ""; text: root.about; font.pixelSize: Look.small; color: Look.text2; wrapMode: Text.WordWrap }
	}
	Row {
		id: end
		anchors { right: parent.right; verticalCenter: parent.verticalCenter }
		spacing: 8
		IconButton { id: undo; visible: root.changed; width: 32; height: 32; size: 18; icon: "restart_alt"; color: Look.text2; tip: "Put back" + (root.was ? ": " + root.was : ""); onTapped: { Way.leave(undo); root.reset() } }
	}
}
