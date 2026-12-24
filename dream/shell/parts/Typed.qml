// What you type into the island, in the place of the time. There is no box to click
// into: a letter is enough, and with the last letter gone the time is back.
//   Typed { id: words; island: root.island; title: "Clipboard"; onKey: e => … }
// Keys that are no letters come in as key(event) first; accept those you use.

import QtQuick
import qs.core

FocusScope {
	id: root
	required property var island
	property alias text: input.text
	property string title: ""              // stands there while nothing is typed; without one it is the time
	property string icon: ""
	property string picture: ""            // or a program's own picture
	property bool rests: false             // the title stands there although something is typed
	signal key(var event)

	x: Look.pad
	width: parent ? parent.width - 2 * Look.pad : 0
	height: island.restTall
	focus: enabled

	function clear() { input.text = "" }

	Row {
		anchors.centerIn: parent
		visible: root.title !== "" && (input.text === "" || root.rests)
		height: parent.height
		spacing: 8
		Icon { visible: name !== "" && root.picture === ""; height: parent.height; name: root.icon; size: 18; color: Look.text2 }
		AppIcon { visible: root.picture !== ""; anchors.verticalCenter: parent.verticalCenter; size: 20; icon: root.picture; name: root.title }
		Label { height: parent.height; text: root.title; strong: true }
	}
	TextInput {
		id: input
		anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
		focus: true
		visible: !root.rests
		clip: true
		horizontalAlignment: TextInput.AlignHCenter
		color: Look.text
		selectionColor: Look.accent
		selectedTextColor: Look.accentInk
		font { family: Look.font; pixelSize: Look.title; weight: Font.DemiBold }
		// it does not blink: a picture that never rests costs power
		cursorDelegate: Rectangle { width: 2; radius: 1; color: Look.accentText; visible: input.text !== "" }
		Keys.onPressed: e => root.key(e)
	}
}
