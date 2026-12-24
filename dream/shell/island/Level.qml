// The volume or the brightness, for a moment after you change it.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	required property var island
	property string what: "sound"          // or "light"; stays the same while it fades out
	readonly property bool light: what === "light"
	readonly property real level: light ? Bright.level : Sound.level
	readonly property bool muted: !light && Sound.muted
	implicitWidth: 246 + num.width         // the line keeps its length, whatever stands beside it
	implicitHeight: island.restTall
	Component.onCompleted: follow()
	Connections { target: Ui; function onFlashedChanged() { Qt.callLater(root.follow) } }
	function follow() { if (Ui.flash === "Level") what = Ui.flashed.what ?? "sound" }

	Icon { id: pic; x: 12; height: parent.height; name: root.light ? Bright.icon : Sound.icon }
	Rectangle {
		anchors { left: pic.right; leftMargin: 12; right: num.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
		height: 6
		radius: Look.round === 0 ? 0 : 3
		color: Look.track
		Rectangle {
			width: parent.width * Math.min(1, root.level)
			height: parent.height
			radius: parent.radius
			color: root.muted ? Look.edge : root.level > 1 ? Look.warn : Look.accent
			Behavior on width { NumberAnimation { duration: Look.quick } }
		}
	}
	Label {
		id: num
		anchors { right: parent.right; rightMargin: 16 }
		width: root.muted ? Math.ceil(word.advanceWidth) + 1 : 26 * Look.k
		height: parent.height
		even: true
		horizontalAlignment: Text.AlignRight
		font { pixelSize: Look.bar; weight: Font.Medium }
		text: root.muted ? "Muted" : Math.round(root.level * 100)
		TextMetrics { id: word; font: num.font; text: "Muted" }
	}
}
