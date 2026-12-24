// Shown on top when settings.json can't be read, usually a comma too many or
// too few after a change by hand. Nothing is overwritten until you say so.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.parts

Item {
	id: root
	visible: Settings.typo
	height: visible ? box.height + 16 : 0

	Rectangle {
		id: box
		x: 16; y: 16
		width: parent.width - 32
		height: Math.max(56, words.implicitHeight + 24)
		radius: Look.roundCard
		color: Look.card
		Icon { id: sign; x: 14; anchors.verticalCenter: parent.verticalCenter; name: "warning"; fill: true; color: Look.warn }
		Column {
			id: words
			anchors { left: sign.right; leftMargin: 12; right: ways.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
			spacing: 2
			Label { width: parent.width; text: "Your settings file has a mistake in it"; font.weight: Font.Medium; wrapMode: Text.WordWrap }
			Label { width: parent.width; text: "Changes are not kept until that is solved."; font.pixelSize: Look.small; color: Look.text2; wrapMode: Text.WordWrap }
		}
		Row {
			id: ways
			anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
			spacing: 8
			Button { text: "Open the file"; onTapped: Files.open(Files.mine) }
			Button { text: "Start fresh"; onTapped: Files.fresh() }
		}
	}
}
