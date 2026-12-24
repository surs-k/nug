// Pick one of a few. options: [{ value, text, icon }]

import QtQuick
import qs.core

Item {
	id: root
	property var options: []
	property var value
	signal picked(var value)
	readonly property int at: options.findIndex(o => o.value === value)

	implicitWidth: row.implicitWidth + 6
	implicitHeight: Look.target
	opacity: enabled ? 1 : 0.5

	Rectangle { anchors.fill: parent; radius: Look.round; color: Look.card }
	Rectangle {
		visible: root.at >= 0
		readonly property Item cell: cells.made ? cells.itemAt(Math.max(0, root.at)) : null
		x: 3 + (cell?.x ?? 0)
		y: 3
		width: cell?.width ?? 0
		height: parent.height - 6
		radius: Math.max(0, Look.round - 3)
		color: Look.accent
		Behavior on x { NumberAnimation { duration: Look.quick * 1.4; easing.type: Easing.OutCubic } }
		Behavior on width { NumberAnimation { duration: Look.quick * 1.4; easing.type: Easing.OutCubic } }
	}
	Row {
		id: row
		x: 3; y: 3
		height: parent.height - 6
		Repeater {
			id: cells
			property int made: 0           // counts the cells as they come, a window may build them one by one
			onItemAdded: made++
			model: root.options
			Tap {
				id: cell
				required property var modelData
				required property int index
				readonly property color ink: index === root.at ? Look.accentInk : Look.text
				width: word.implicitWidth + 24
				height: row.height
				round: Math.max(0, Look.round - 3)
				Accessible.name: modelData.text ?? ""
				onTapped: root.picked(modelData.value)
				Keys.onLeftPressed: if (index > 0) { root.picked(root.options[index - 1].value); cells.itemAt(index - 1).forceActiveFocus() }
				Keys.onRightPressed: if (index < cells.count - 1) { root.picked(root.options[index + 1].value); cells.itemAt(index + 1).forceActiveFocus() }
				Row {
					id: word
					anchors.centerIn: parent
					spacing: 6
					Icon { visible: !!cell.modelData.icon; name: cell.modelData.icon ?? ""; size: 18; color: cell.ink; anchors.verticalCenter: parent.verticalCenter }
					Label { visible: !!cell.modelData.text; text: cell.modelData.text ?? ""; color: cell.ink; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
				}
			}
		}
	}
}
