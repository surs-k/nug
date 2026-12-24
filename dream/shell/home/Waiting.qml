// What waits for you, in Home: the newest two, and the way to all of them.
// With nothing waiting it takes no room at all.
// A click opens one, the middle button removes it, the right one shows the list.

import QtQuick
import qs.core
import qs.parts

Column {
	id: root
	width: parent?.width ?? 384
	spacing: 4

	Repeater {
		model: Notices.list.slice(0, 2)
		Tap {
			id: row
			required property var modelData
			width: root.width
			implicitHeight: 48
			round: Look.roundCard
			rest: Look.card
			Accessible.name: modelData.name + ", " + modelData.title
			onTapped: Notices.open(modelData)
			onMiddle: Notices.close(modelData)
			onMenu: Ui.page = "notices"
			Keys.onDeletePressed: Notices.close(modelData)
			NoteIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; size: 24; note: row.modelData }
			Column {
				anchors { left: parent.left; leftMargin: 46; right: when.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
				Label { width: parent.width; text: row.modelData.title; font.weight: Font.Medium }
				Label { width: parent.width; text: row.modelData.text.replace(/\n+/g, " ") || row.modelData.name; color: Look.text2; font.pixelSize: Look.small }
			}
			Label { id: when; anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter } text: Notices.ago(row.modelData.at); color: Look.text3; font.pixelSize: Look.small; even: true }
		}
	}
	Tap {
		visible: Notices.count > 2
		width: root.width
		implicitHeight: 32
		Accessible.name: words.text
		onTapped: Ui.page = "notices"
		Label { id: words; x: 12; height: parent.height; text: "All " + Notices.count; font.pixelSize: Look.small; font.weight: Font.Medium }
		Icon { anchors { right: parent.right; rightMargin: 10 } height: parent.height; name: "chevron_right"; size: 18; color: Look.text2 }
	}
}
