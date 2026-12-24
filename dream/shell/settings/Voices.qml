// How much each program may say. Every program that ever sent a notification
// is here by itself.

import QtQuick
import Quickshell
import qs.core
import qs.parts

Column {
	id: root
	readonly property var names: [...new Set(Notices.known.concat(Object.keys(Settings.notifications.apps ?? {})))].sort((a, b) => a.localeCompare(b))
	readonly property bool narrow: width < 460 * Look.k

	Repeater {
		model: ScriptModel { values: [...root.names] }
		Item {
			id: line
			required property string modelData
			readonly property string first: Settings.original("notifications.apps")?.[modelData] ?? "normal"
			readonly property string level: Notices.levelOf(modelData)
			width: root.width
			implicitHeight: root.narrow ? 88 : 48
			Label { x: 16; height: 48; width: root.narrow ? parent.width - 32 : pick.x - x - 48; text: line.modelData }
			IconButton {
				id: undo
				visible: line.level !== line.first
				anchors { right: pick.left; rightMargin: 8; verticalCenter: pick.verticalCenter }
				width: 32; height: 32; size: 18
				icon: "restart_alt"; color: Look.text2
				tip: "Put back: " + ({ important: "Important", normal: "Normal", silent: "Silent" })[line.first]
				onTapped: { Way.leave(undo); Notices.setLevel(line.modelData, line.first) }
			}
			Segmented {
				id: pick
				anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 6 }
				options: [{ value: "important", text: "Important" }, { value: "normal", text: "Normal" }, { value: "silent", text: "Silent" }]
				value: line.level
				onPicked: v => Notices.setLevel(line.modelData, v)
				Accessible.name: line.modelData
			}
		}
	}
	Label {
		x: 16
		width: root.width - 32
		topPadding: root.names.length ? 4 : 14
		bottomPadding: 14
		text: root.names.length ? "Important ones pop up even when it is quiet, and stay. Silent ones go straight into the list."
			: "No program has sent anything yet. Each one appears here with its first notification."
		font.pixelSize: Look.small; color: Look.text2; wrapMode: Text.WordWrap; lineHeight: 1.2
	}
}
