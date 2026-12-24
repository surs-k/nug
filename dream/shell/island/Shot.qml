// The picture you just took, or the recording, for a moment. A click opens it.
// While the pointer is here it stays.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	required property var island
	readonly property bool time: true
	property var shot: Ui.flashed          // { file, about, video, picture }; stays the same while it fades out
	readonly property bool film: shot.video ?? false
	implicitWidth: 392
	implicitHeight: island.restTall + 4 + pic.height + Look.pad
	Component.onCompleted: shot = Ui.flashed
	Connections { target: Ui; function onFlashedChanged() { Qt.callLater(root.follow) } }
	function follow() { if (Ui.flash === "Shot") shot = Ui.flashed }

	HoverHandler { onHoveredChanged: Ui.holdFlash(hovered) }
	MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Shots.open(root.shot.file) }

	Thumb {
		id: pic
		x: Look.pad
		y: root.island.restTall + 4
		width: 144; height: 81
		all: true
		source: { const f = root.film ? root.shot.picture : root.shot.file; return f ? "file://" + Shots.link(f) : "" }
		Rectangle {
			visible: root.film
			anchors.centerIn: parent
			width: 36; height: 36; radius: 18
			color: Look.veil
			Icon { anchors.centerIn: parent; name: "play_arrow"; size: 24; fill: true; color: "white" }
		}
	}
	Column {
		anchors { left: pic.right; leftMargin: 14; right: parent.right; rightMargin: Look.pad; top: pic.top; topMargin: 2 }
		Label { width: parent.width; text: root.film ? "Recording saved" : "Picture saved and copied"; strong: true }
		Label { width: parent.width; text: root.shot.about ?? ""; color: Look.text2; font.pixelSize: Look.small; even: true }
		Row {
			x: -8
			topPadding: 8
			spacing: 4
			IconButton { icon: "content_copy"; tip: "Copy"; onTapped: Shots.copy(root.shot.file) }
			IconButton { visible: !root.film; icon: "edit"; tip: "Edit"; onTapped: Shots.edit(root.shot.file) }
			IconButton { visible: !root.film; icon: "wallpaper"; tip: "Add to the wallpapers"; onTapped: { Ui.flash = ""; Papers.add([root.shot.file]) } }
			IconButton { icon: "folder_open"; tip: "Open folder"; onTapped: Shots.folder(root.shot.file) }
			IconButton { icon: "delete"; tip: "Delete"; onTapped: Shots.remove(root.shot.file) }
		}
	}
}
