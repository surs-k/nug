// A click stops the music and starts it again, the right button shows more.
import QtQuick
import qs.core
import qs.parts

Piece {
	id: root
	there: Media.there
	implicitWidth: Math.min(240, Math.ceil(name.implicitWidth) + 38)
	tip: Media.playing ? "Pause" : "Play"
	onTapped: Media.flip()
	onMenu: home()
	Cover { x: 3; anchors.verticalCenter: parent.verticalCenter; size: 18 }
	Label { id: name; x: 28; width: root.width - 36; height: parent.height; text: Media.title; font.pixelSize: Look.small; color: Media.playing ? Look.text : Look.text2 }
}
