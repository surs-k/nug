// How much of the computer is in use, in percent: an icon and a number for each part.
// For the island at rest and the strips beside it. The numbers keep their width, so
// nothing beside them moves; it asks for them only while it can be seen.

import QtQuick
import qs.core

Row {
	id: root
	property var parts: []                 // cpu, gpu, mem, disk
	property bool named: false             // words instead of icons
	property real tall: 24
	readonly property bool watched: visible && parts.length > 0
	readonly property string told: parts.filter(p => Load.share(p) !== undefined).map(p => Load.parts[p][1] + " " + Load.say(Load.part(Load.share(p)))).join(", ")
	spacing: named ? 16 : 10
	onWatchedChanged: Load.eye(root, watched)
	Component.onCompleted: Load.eye(root, watched)
	Component.onDestruction: Load.eye(root, false)

	Repeater {
		model: root.parts
		Item {
			id: one
			required property string modelData
			readonly property var part: Load.share(modelData)
			// a busy processor is at work, a full memory or disk is in trouble
			readonly property bool full: part > 0.92 && (modelData === "mem" || modelData === "disk")
			readonly property color ink: full ? Look.warn : Look.text2
			width: number.x + number.width
			height: root.tall
			Icon { visible: !root.named; height: parent.height; name: Load.parts[one.modelData][0]; size: 15; color: one.ink }
			Label { id: name; visible: root.named; height: parent.height; font.pixelSize: Look.small; color: Look.text2; text: one.modelData === "disk" ? "Disk" : Load.parts[one.modelData][1] }
			Label {
				id: number
				x: root.named ? name.implicitWidth + 6 : 19
				width: Math.ceil(room.advanceWidth)
				height: parent.height
				even: true
				font.pixelSize: Look.small
				font.weight: root.named ? Font.DemiBold : Font.Normal
				color: root.named && !one.full ? Look.text : one.ink
				text: one.part === undefined ? "–" : Load.say(Load.part(one.part))
				opacity: one.part === undefined ? 0.5 : 1
				Behavior on opacity { NumberAnimation { duration: Look.ease } }
			}
			TextMetrics { id: room; font.family: number.font.family; font.pixelSize: number.font.pixelSize; font.weight: number.font.weight; font.features: number.font.features; text: one.part >= 0.995 ? "100 %" : "88 %" }
		}
	}
}
