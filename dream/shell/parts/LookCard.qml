// A look as a card: a drawing of it, and its name. The one in use has a frame
// and a tick.

import QtQuick
import qs.core

Tap {
	id: root
	property string name
	property bool chosen: Settings.look.name === name
	readonly property alias foot: foot

	implicitWidth: 192
	implicitHeight: pic.height + 48
	round: Look.roundCard
	rest: Look.card
	Accessible.name: name + (chosen ? ", in use" : "")

	LookPicture {
		id: pic
		x: 6; y: 6
		width: parent.width - 12
		height: Math.round(width * 0.625)
		radius: Math.max(0, Look.roundCard - 6)
		look: Look.looks[root.name] ? Papers.seen(root.name) : null
	}
	Item {
		id: foot
		anchors { left: parent.left; leftMargin: 12; right: parent.right; rightMargin: 8; bottom: parent.bottom }
		height: 42
		Label { anchors { left: parent.left; right: tick.left; rightMargin: 4 } height: parent.height; text: root.name; font.weight: root.chosen ? Font.Medium : Font.Normal }
		Icon { id: tick; visible: root.chosen; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: visible ? 20 : 0; name: "check_circle"; fill: true; color: Look.accentText }
	}
	Rectangle {
		anchors.fill: parent
		visible: root.chosen
		radius: Look.roundCard
		color: "transparent"
		border { width: 2; color: Look.accentText }
	}
}
