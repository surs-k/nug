// One line in a list of things: a picture or icon, its words, and what you can
// do with it at the right end.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	property string title
	property string about: ""
	property string icon: ""
	property string picture: ""            // a program's own picture
	property color ink: Look.text
	default property alias trailing: end.data

	width: parent?.width ?? 300
	implicitHeight: Math.max(48, words.height + 14)

	Item {
		id: mark
		visible: root.icon !== "" || root.picture !== ""
		x: 16; width: visible ? 24 : 0; height: parent.height
		AppIcon { visible: root.picture !== ""; anchors.centerIn: parent; size: 24; icon: root.picture; name: root.title }
		Icon { visible: root.picture === "" && root.icon !== ""; anchors.centerIn: parent; name: root.icon; color: Look.text2 }
	}
	Column {
		id: words
		anchors { left: parent.left; leftMargin: mark.visible ? 52 : 16; right: end.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
		spacing: 2
		Label { width: parent.width; text: root.title; color: root.ink; wrapMode: Text.WordWrap }
		Label { width: parent.width; visible: text !== ""; text: root.about; font.pixelSize: Look.small; color: Look.text2; wrapMode: Text.WordWrap }
	}
	Row { id: end; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 8 }
}
