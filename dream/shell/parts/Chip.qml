// An icon with a word or two beside it: how one thing stands. Click it for more.

import QtQuick
import qs.core

Tap {
	id: root
	property string icon
	property string text: ""
	property color color: Look.text
	implicitWidth: row.implicitWidth + 18
	implicitHeight: 32
	Accessible.name: text

	Row {
		id: row
		anchors.centerIn: parent
		height: parent.height
		spacing: 6
		Icon { height: parent.height; name: root.icon; size: 18; color: root.color }
		Label { visible: text !== ""; height: parent.height; text: root.text; font.pixelSize: Look.bar; even: true; color: root.color }
	}
}
