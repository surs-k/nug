// One strip beside the island. Every piece in it is a small file in shell/side/;
// yours go in ~/.config/dream/side/. A piece is any Item with
//   implicitWidth           how wide it is
//   property bool there     optional: is there something to show just now
// parts/Piece.qml is one ready to use: an icon, a word and what a click does.

import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.parts

PanelWindow {
	id: win
	property bool left: true
	property var names: []
	readonly property bool atTop: Settings.island.side !== "bottom"
	readonly property int tall: Math.round(Settings.island.height * Math.max(1, Look.k))
	readonly property int out: Math.max(Settings.island.gap, Settings.windows.gap ?? Look.l.gap)       // in line with the windows below it

	color: "transparent"
	anchors { top: win.atTop; bottom: !win.atTop; left: win.left; right: !win.left }
	implicitWidth: Math.max(160, Math.min(720, Math.round(screen.width / 2) - 90))
	implicitHeight: Settings.island.gap + tall + 48
	exclusionMode: ExclusionMode.Ignore
	WlrLayershell.namespace: "dream-corner"
	WlrLayershell.layer: WlrLayer.Top
	WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
	BackgroundEffect.blurRegion: Look.glass && card.visible ? glass : null
	mask: Region { item: card.visible ? card : null }
	Region { id: glass; item: card; radius: card.radius }

	RectangularShadow { anchors.fill: card; visible: card.visible; radius: card.radius; blur: 10; offset.y: 2; color: Look.shadow }
	Rectangle {
		id: card
		visible: row.implicitWidth > 0
		x: win.left ? win.out : parent.width - win.out - width
		y: win.atTop ? Settings.island.gap : parent.height - Settings.island.gap - height
		width: Math.min(parent.width - win.out - 20, Math.round(wide.value))
		height: win.tall
		radius: Look.round === 0 ? 0 : Math.min(height / 2, Look.roundPanel)
		color: Look.pill
		border { width: 1; color: Look.line }
		clip: true
		Glide { id: wide; goal: row.implicitWidth + 10; time: 0.26; bounce: 0.06 }
		Row {
			id: row
			x: win.left ? 5 : parent.width - 5 - width
			height: parent.height
			spacing: 2
			Repeater {
				model: win.names
				Loader {
					id: spot
					required property string modelData
					anchors.verticalCenter: parent?.verticalCenter
					active: Settings.ownPiece(modelData) || /^[a-z]\w*$/.test(modelData)
					source: Settings.ownPiece(modelData) ? "file://" + Settings.dir + "/side/" + modelData + ".qml"
						: Qt.resolvedUrl("../side/" + modelData.charAt(0).toUpperCase() + modelData.slice(1) + ".qml")
					// asked of the piece, not of what is visible: hidden things are never told they may show
					readonly property bool there: status === Loader.Ready && (item?.there ?? true)
					visible: there
				}
			}
		}
	}
	Tip { within: win.contentItem }
}
