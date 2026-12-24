// Who a notification is from: the program's picture, or a sign for one of the
// desktop's own. An urgent one carries a mark, so it can be told apart
// without colour too.

import QtQuick
import qs.core

Item {
	id: root
	property var note
	property real size: 36
	readonly property bool loud: note?.critical ?? false
	readonly property bool sign: (note?.glyph ?? "") !== ""
	width: size
	height: size

	AppIcon { anchors.fill: parent; visible: !root.sign; size: root.size; icon: root.note?.icon ?? ""; name: root.note?.name ?? "" }
	Rectangle {
		anchors.fill: parent
		visible: root.sign
		radius: Look.round === 0 ? 0 : root.size * 0.28
		color: root.loud ? Look.bad : Look.card
		Icon { anchors.centerIn: parent; size: Math.round(root.size * 0.56 / 2) * 2; name: root.loud ? "priority_high" : root.note?.glyph ?? ""; color: root.loud ? Look.badInk : Look.text }
	}
	Rectangle {
		visible: root.loud && !root.sign
		anchors { right: parent.right; bottom: parent.bottom; margins: -4 }
		width: Math.round(root.size / 4) * 2
		height: width
		radius: Look.round === 0 ? 0 : width / 2
		color: Look.bad
		Icon { anchors.centerIn: parent; size: parent.width - 4; name: "priority_high"; color: Look.badInk }
	}
}
