// One line that only tells you something: an icon or a picture, a title, a
// quieter second line that may wrap, and room at the end. Can you press it?
// Then it is a ListRow.

import QtQuick
import qs.core

Item {
	id: root
	property string icon: ""
	property string picture: ""            // a program's own picture
	property string title: ""
	property string about: ""
	property bool strong: false
	property color iconColor: Look.text2
	property color aboutColor: Look.text2
	default property alias trailing: end.data

	width: parent?.width ?? 300
	implicitHeight: Math.max(44, words.implicitHeight + 18)

	Icon { visible: root.icon !== ""; x: 12; anchors.verticalCenter: parent.verticalCenter; name: root.icon; color: root.iconColor }
	AppIcon { visible: root.icon === "" && (root.picture !== "" || root.title !== ""); x: 8; anchors.verticalCenter: parent.verticalCenter; size: 28; icon: root.picture; name: root.title }
	Column {
		id: words
		anchors { left: parent.left; leftMargin: 44; right: end.left; rightMargin: end.implicitWidth ? 8 : 0; verticalCenter: parent.verticalCenter }
		spacing: 1
		Label { width: parent.width; visible: text !== ""; text: root.title; font.weight: root.strong ? Font.DemiBold : Font.Normal }
		Label { width: parent.width; visible: text !== ""; text: root.about; color: root.aboutColor; font.pixelSize: Look.small; wrapMode: Text.Wrap; maximumLineCount: 4 }
	}
	Row {
		id: end
		anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
		spacing: 4
	}
}
