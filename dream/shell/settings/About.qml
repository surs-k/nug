// What this is, and which version of it.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.parts

Item {
	id: root
	readonly property string version: String(file.text()).trim().split("\n")[0]
	implicitHeight: 88

	Rectangle {
		id: sign
		anchors.verticalCenter: parent.verticalCenter
		width: 72; height: 72
		radius: Look.round === 0 ? 0 : 20
		color: Look.accent
		// the island, as a sign
		Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: 26; width: 40; height: 20; radius: Look.round === 0 ? 0 : 10; color: Look.accentInk }
	}
	Column {
		anchors { left: sign.right; leftMargin: 16; right: parent.right; verticalCenter: parent.verticalCenter }
		spacing: 4
		Label { width: parent.width; text: "Dream"; strong: true; font.pixelSize: Look.title }
		Label { width: parent.width; text: root.version ? "Version " + root.version : "Your desktop: an island, a launcher and your windows"; color: Look.text2; wrapMode: Text.WordWrap }
	}
	FileView { id: file; path: Quickshell.shellDir + "/../VERSION"; blockLoading: true; printErrors: false }
}
