// A short message for a moment: an icon, a few words, and maybe a figure.
//   Ui.tell("Word", { icon: "mic_off", text: "Microphone off", more: "", tone: "" })
// tone is "good", "warn" or "bad". With "run" a click does something, and it
// waits while the pointer is on it:  { …, run: () => Ui.show("Home", "notices") }

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	required property var island
	property var said: Ui.flashed          // stays the same while it fades out
	readonly property bool acts: typeof said.run === "function"
	readonly property color tone: ({ good: Look.good, warn: Look.warn, bad: Look.bad })[said.tone] ?? Look.text
	implicitWidth: Math.min(row.implicitWidth + (acts ? 24 : 30), island.most)
	implicitHeight: island.restTall
	Component.onCompleted: said = Ui.flashed
	Connections { target: Ui; function onFlashedChanged() { Qt.callLater(root.follow) } }
	function follow() { if (Ui.flash === "Word") said = Ui.flashed }

	Row {
		id: row
		x: root.acts ? 14 : (parent.width - width) / 2
		height: parent.height
		spacing: 9
		Icon { height: parent.height; visible: name !== ""; name: root.said.icon ?? ""; size: 18; fill: true; color: root.tone }
		Label { height: parent.height; text: root.said.text ?? ""; font { pixelSize: Look.bar; weight: Font.Medium } width: Math.min(Math.ceil(implicitWidth), 420) }
		Label { height: parent.height; visible: text !== ""; text: root.said.more ?? ""; font.pixelSize: Look.bar; color: Look.text2; even: true; width: Math.min(Math.ceil(implicitWidth), 260) }
		Icon { height: parent.height; visible: root.acts; name: "chevron_right"; size: 18; color: Look.text2 }
	}
	HoverHandler { enabled: root.acts; onHoveredChanged: Ui.holdFlash(hovered) }
	MouseArea { anchors.fill: parent; enabled: root.acts; cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor; onClicked: { const run = root.said.run; Ui.flash = ""; run() } }
}
