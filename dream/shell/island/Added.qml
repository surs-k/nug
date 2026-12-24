// What became of pictures you added: the picture itself, the theme it went to, and one
// thing to do about it. Several at once make one message.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	required property var island
	readonly property bool time: true
	property var news: Ui.flashed          // { all: [{ paper, look, made, same }], bad: [{ name, why }] }; stays the same while it fades out
	readonly property var all: news.all ?? []
	readonly property var bad: news.bad ?? []
	readonly property var last: all[all.length - 1] ?? null
	readonly property var made: [...new Set(all.filter(d => d.made).map(d => d.look))]
	readonly property var homes: [...new Set(all.map(d => d.look))]
	readonly property int more: Math.max(0, Math.min(2, all.length - 1))       // those peeping out behind it
	readonly property string trouble: bad.length === 0 ? "" : bad.some(b => b.why === "full") ? "There is no room left on the disk"
		: bad.length === 1 ? "“" + bad[0].name + "” can’t be read" : bad.length + " files can’t be read"

	implicitWidth: 392
	implicitHeight: island.restTall + 4 + 84 + Look.pad
	Component.onCompleted: news = Ui.flashed
	Connections { target: Ui; function onFlashedChanged() { Qt.callLater(root.follow) } }
	function follow() { if (Ui.flash === "Added") news = Ui.flashed }
	HoverHandler { onHoveredChanged: Ui.holdFlash(hovered) }

	function does() { if (all.length === 1) { Papers.hang(last.paper); Ui.flash = "" } else if (all.length) { Papers.hang(last.paper); Ui.show("Wallpapers", "", island.modelData) } }

	Repeater {
		model: root.more
		Rectangle {
			required property int index
			readonly property int far: root.more - index
			x: pic.x + 7 * far; y: pic.y + 6 * far
			width: pic.width; height: pic.height - 12 * far
			radius: pic.radius
			color: Look.mix(Look.base, Look.text, 0.30 - 0.08 * far)
			border { width: 1; color: Look.line }
		}
	}
	Paper { id: pic; visible: root.last !== null; x: Look.pad; y: root.island.restTall + 4; width: 134; height: 84; paper: root.last?.paper ?? null }
	Icon { visible: !root.last; anchors.centerIn: pic; name: "broken_image"; size: 32; color: Look.text2 }

	Column {
		anchors { left: pic.right; leftMargin: 14 + 8 * root.more; right: parent.right; rightMargin: Look.pad; verticalCenter: pic.verticalCenter }
		spacing: 2
		Label {
			width: parent.width
			strong: true
			text: root.all.length > 1 ? root.all.length + " pictures added" : root.last ? (root.last.made ? "New theme: " : root.last.same ? "Already in " : "Added to ") + root.last.look : root.trouble
			wrapMode: Text.WordWrap; maximumLineCount: 2
		}
		Label {
			width: parent.width
			visible: text !== ""
			color: root.last && root.trouble !== "" ? Look.warn : Look.text2
			font.pixelSize: Look.small
			wrapMode: Text.WordWrap; maximumLineCount: 2
			text: !root.last ? "It stays where you put it" : root.trouble !== "" ? root.trouble : root.all.length < 2 ? "" : root.made.length ? "New: " + root.made.join(", ") : "To " + root.homes.join(", ")
		}
		Item { visible: root.last !== null; width: 1; height: 6 }
		Button { visible: root.last !== null; height: 32; text: root.all.length > 1 ? "Show them" : "Wear it now"; onTapped: root.does() }
	}
}
