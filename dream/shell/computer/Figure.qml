// A small fact: an icon and a few words. Rest on it and it says what it is.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	property string icon
	property string text
	property string tip: ""
	property bool warn: false
	visible: text !== ""
	implicitWidth: words.implicitWidth + 22
	implicitHeight: 24
	Accessible.role: Accessible.StaticText
	Accessible.name: (tip ? tip + ": " : "") + text
	Icon { anchors.verticalCenter: parent.verticalCenter; name: root.icon; size: 16; color: root.warn ? Look.warn : Look.text2 }
	Label { id: words; x: 21; height: parent.height; text: root.text; even: true; color: root.warn ? Look.warn : Look.text2 }
	HoverHandler { onHoveredChanged: if (root.tip) { if (hovered) Ui.askTip(root); else Ui.dropTip(root) } }
	Component.onDestruction: Ui.dropTip(root)
}
