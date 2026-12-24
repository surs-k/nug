// A tile in Home: an icon, what it is, and how it stands right now.
// A click switches it. If there is more to see, the arrow opens it; a tile
// that cannot be switched opens at once.

import QtQuick
import qs.core

Tap {
	id: root
	property string icon
	property string name
	property string state: ""              // the truth in a word or two: the network's name, "Off"
	property bool opens: false             // there is a page behind it
	property bool switches: true
	property bool there: true              // false hides it, such as Bluetooth on a computer without it
	signal opened()

	implicitWidth: 180
	implicitHeight: 56
	round: Look.roundCard
	rest: Look.card
	on: false
	property bool lit: false               // on: the icon stands on the accent colour
	onTapped: if (!switches) opened()
	onMenu: if (opens) opened()
	Accessible.name: name + ", " + state

	Rectangle {
		id: disc
		x: 10
		anchors.verticalCenter: parent.verticalCenter
		width: 36; height: 36
		radius: Look.round === 0 ? 0 : 18
		color: root.lit ? Look.accent : Look.hover
		Behavior on color { ColorAnimation { duration: Look.quick } }
		Icon { anchors.centerIn: parent; name: root.icon; fill: root.lit; color: root.lit ? Look.accentInk : Look.text }
	}
	Column {
		anchors { left: disc.right; leftMargin: 10; right: parent.right; rightMargin: root.opens ? 32 : 10; verticalCenter: parent.verticalCenter }
		Label { width: parent.width; text: root.name; font.weight: Font.Medium }
		Label { width: parent.width; text: root.state; font.pixelSize: Look.small; color: Look.text2; visible: text !== "" }
	}
	Tap {
		visible: root.opens
		anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
		width: 28; height: 48
		round: Look.round
		activeFocusOnTab: root.switches && root.opens
		tip: root.switches ? root.name + ", more" : ""
		onTapped: root.opened()
		Icon { anchors.centerIn: parent; name: "chevron_right"; size: 18; color: Look.text2 }
	}
}
