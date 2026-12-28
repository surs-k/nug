// How much shines through each program while you are in it. Those that are open are here,
// and those you gave a way of their own.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Column {
	id: root
	readonly property var programs: [...new Set(Wins.all.map(w => See.program(w)).concat(Object.keys(See.each)).filter(p => p))].sort((a, b) => See.name(a).localeCompare(See.name(b)))
	readonly property bool narrow: width < 460 * Look.k

	Repeater {
		model: ScriptModel { values: [...root.programs] }
		Item {
			id: line
			required property string modelData
			readonly property string first: See.first(modelData) || See.front
			readonly property string way: See.of(modelData)
			width: root.width
			implicitHeight: root.narrow ? 88 : 48
			AppIcon { id: face; x: 16; y: 12; size: 24; icon: See.icon(line.modelData); name: words.text }
			Label { id: words; x: 52; height: 48; width: (root.narrow ? parent.width - 16 : pick.x - 48) - x; text: See.name(line.modelData) }
			IconButton {
				id: undo
				visible: line.way !== line.first
				anchors { right: pick.left; rightMargin: 8; verticalCenter: pick.verticalCenter }
				width: 32; height: 32; size: 18
				icon: "restart_alt"; color: Look.text2
				tip: "Put back: " + See.ways.find(w => w.value === line.first).text
				onTapped: { Way.leave(undo); See.give(line.modelData, line.first) }
			}
			Segmented {
				id: pick
				anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 6 }
				options: See.ways
				value: line.way
				onPicked: v => See.give(line.modelData, v)
				Accessible.name: words.text
			}
		}
	}
	Label {
		x: 16
		width: root.width - 32
		topPadding: root.programs.length ? 4 : 14
		bottomPadding: 14
		text: root.programs.length ? KeyList.hint("see") ? KeyList.hint("see") + " changes it for the window you are in." : "" : "No program is open. An open one appears here."
		font.pixelSize: Look.small; color: Look.text2; wrapMode: Text.WordWrap; lineHeight: 1.2
	}
}
