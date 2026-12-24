// One line in a list: an icon or a picture, a title, a quieter second line,
// and room for something at the end.

import QtQuick
import qs.core

Tap {
	id: root
	property string icon: ""               // an icon by name, or
	property string picture: ""            // a program's own picture
	property string title
	property string about: ""
	property bool strong: false
	property color iconColor: Look.text2
	property color aboutColor: Look.text2
	default property alias trailing: end.data

	width: parent?.width ?? 300
	ringGap: 0                             // inside, or a list that scrolls would cut it off
	implicitHeight: about === "" ? 44 : 56
	Accessible.name: title + (about ? ", " + about : "")

	Icon { id: glyph; visible: root.icon !== ""; x: 12; anchors.verticalCenter: parent.verticalCenter; name: root.icon; color: root.iconColor }
	AppIcon { id: pic; visible: root.icon === "" && root.picture !== ""; x: 10; anchors.verticalCenter: parent.verticalCenter; size: 28; icon: root.picture; name: root.title }
	Column {
		anchors {
			left: parent.left; leftMargin: root.icon !== "" ? 44 : root.picture !== "" ? 50 : 12
			right: end.left; rightMargin: 8; verticalCenter: parent.verticalCenter
		}
		spacing: 1
		Label { width: parent.width; text: root.title; font.weight: root.strong ? Font.DemiBold : Font.Normal }
		Label { width: parent.width; visible: text !== ""; text: root.about; color: root.aboutColor; font.pixelSize: Look.small }
	}
	Row {
		id: end
		anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
		spacing: 4
	}
}
