// A right click on the empty sky.

import QtQuick
import QtQuick.Effects
import qs.core
import qs.parts

FocusScope {
	id: root
	property point at
	property int chosen: -1
	signal draw()
	signal map()
	signal change()
	signal looks()
	focus: true
	readonly property var lines: [["edit", "Change what they open", "", () => root.change()], ["draw", "Draw your own", "", () => root.draw()], ["explore", "Star map", KeyList.hint("keys"), () => root.map()], ["palette", "Change the look", KeyList.hint("looks"), () => root.looks()]]
	Keys.onPressed: e => {
		if (e.key === Qt.Key_Escape) Sky.close()
		else if (e.key === Qt.Key_Down || e.key === Qt.Key_Tab) chosen = (chosen + 1) % 4
		else if (e.key === Qt.Key_Up || e.key === Qt.Key_Backtab) chosen = chosen < 1 ? 3 : chosen - 1
		else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && chosen >= 0) lines[chosen][3]()
		else return
		e.accepted = true
	}
	Component.onCompleted: forceActiveFocus()

	Rectangle {
		id: card
		width: 260
		height: rows.height + 12
		x: Math.round(Math.max(12, Math.min(root.width - width - 12, root.at.x + 4)))
		y: Math.round(Math.max(12, Math.min(root.height - height - 12, root.at.y + 4)))
		radius: Look.round === 0 ? 0 : Look.round + 6
		color: Look.mix(Look.base, Look.text, 0.05)
		border { width: 1; color: Look.line }
		transformOrigin: Item.TopLeft
		scale: come.value
		opacity: Math.min(1, (come.value - 0.94) * 25)
		Glide { id: come; goal: 1; time: 0.26; bounce: 0.16; near: 0.001; Component.onCompleted: { value = Look.pace > 0 ? 0.94 : 1; if (value < 1) anim.running = true } }
		RectangularShadow { z: -1; anchors.fill: parent; radius: parent.radius; blur: 24; offset.y: 5; color: Look.shadow }
		Column {
			id: rows
			x: 6; y: 6
			width: parent.width - 12
			Repeater {
				model: root.lines
				Tap {
					id: line
					required property var modelData
					required property int index
					width: rows.width
					height: 40
					activeFocusOnTab: false
					rest: root.chosen === index ? Look.accentSoft : "transparent"
					onTapped: modelData[3]()
					Icon { x: 10; height: parent.height; name: line.modelData[0]; color: Look.text2 }
					Label { x: 42; height: parent.height; text: line.modelData[1] }
					Label { anchors { right: parent.right; rightMargin: 10 } height: parent.height; text: line.modelData[2]; font.pixelSize: Look.small; color: Look.text2 }
				}
			}
		}
	}
}
