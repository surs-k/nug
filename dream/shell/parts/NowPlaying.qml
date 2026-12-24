// What is playing, with its buttons, and a thin line that shows how far it is
// when the player says how long the piece takes. Drag it, or use the arrow keys.

import QtQuick
import qs.core

Rectangle {
	id: root
	readonly property bool far: Media.length > 0
	readonly property bool aiming: area.containsMouse || area.pressed || line.activeFocus && Ui.keyboard
	implicitHeight: far ? 80 : 64
	radius: Look.roundCard
	color: Look.card

	Cover { id: pic; x: 8; y: 8; size: 48 }
	Column {
		anchors { left: pic.right; leftMargin: 12; right: keys.left; rightMargin: 8; verticalCenter: pic.verticalCenter }
		spacing: 1
		Label { width: parent.width; text: Media.title; font.weight: Font.Medium }
		Label { width: parent.width; even: root.aiming; text: root.aiming && root.far ? Media.clock(line.at) + " of " + Media.clock(Media.length) : Media.artist || Media.app; font.pixelSize: Look.small; color: Look.text2 }
	}
	Row {
		id: keys
		anchors { right: parent.right; rightMargin: 8; verticalCenter: pic.verticalCenter }
		IconButton { icon: "skip_previous"; fill: true; tip: "Previous"; enabled: Media.now?.canGoPrevious ?? false; onTapped: Media.previous() }
		IconButton { icon: Media.playing ? "pause" : "play_arrow"; size: 24; fill: true; tip: Media.playing ? "Pause" : "Play"; onTapped: Media.flip() }
		IconButton { icon: "skip_next"; fill: true; tip: "Next"; enabled: Media.now?.canGoNext ?? false; onTapped: Media.next() }
	}

	Item {
		id: line
		visible: root.far
		property real wish: -1                 // where you hold it, or where it was just sent
		readonly property real at: wish >= 0 ? wish : Media.position
		anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 12; rightMargin: 12 }
		height: 28
		activeFocusOnTab: Media.canSeek
		Accessible.role: Accessible.Slider
		Accessible.name: "Position"
		Keys.onLeftPressed: go(at - 5)
		Keys.onRightPressed: go(at + 5)
		function go(to) { if (!Media.canSeek) return; wish = Math.max(0, Math.min(Media.length, to)); Media.seek(wish); settle.restart() }
		Timer { id: settle; interval: 700; onTriggered: { Media.tick(); line.wish = -1 } }        // the player needs a moment
		Timer { running: root.visible && root.far && Media.playing && line.wish < 0; interval: 1000; repeat: true; triggeredOnStart: true; onTriggered: Media.tick() }

		Rectangle {
			anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 12 }
			height: 4
			radius: Look.round === 0 ? 0 : 2
			color: Look.track
			Rectangle {
				width: parent.width * line.at / Math.max(1, Media.length)
				height: 4
				radius: parent.radius
				color: Look.accent
			}
			Rectangle {
				visible: root.aiming && Media.canSeek
				x: Math.round((parent.width - 12) * line.at / Math.max(1, Media.length))
				anchors.verticalCenter: parent.verticalCenter
				width: 12; height: 12
				radius: Look.round === 0 ? 0 : 6
				color: Look.dark ? Look.text : Look.accent
				Rectangle { anchors { fill: parent; margins: -4 } visible: line.activeFocus && Ui.keyboard; radius: Look.round === 0 ? 0 : 10; color: "transparent"; border { width: 2; color: Look.accentText } }
			}
		}
		MouseArea {
			id: area
			anchors.fill: parent
			enabled: Media.canSeek
			hoverEnabled: true
			preventStealing: true
			cursorShape: Qt.PointingHandCursor
			function aim(x) { line.wish = Math.max(0, Math.min(1, x / width)) * Media.length; settle.stop() }
			onPressed: e => { Ui.keyboard = false; aim(e.x) }
			onPositionChanged: e => { if (pressed) aim(e.x) }
			onReleased: line.go(line.wish)
		}
	}
}
