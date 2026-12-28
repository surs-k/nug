// The pictures on this computer, the newest first, to pick one from.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

FocusScope {
	id: root
	property string text: ""               // only those with this in their name
	property var all: []
	property bool ready: false
	readonly property var some: { const t = text.toLowerCase().split(/\s+/).filter(w => w); return t.length ? all.filter(f => { const n = f.toLowerCase(); return t.every(w => n.includes(w)) }) : all }
	signal picked(string path)

	Process {
		running: true
		// hidden folders, those of programs and the project's own have none of yours
		command: ["sh", "-c", 'find "$1" -mindepth 1 -maxdepth 6 \\( -name ".*" -o -name node_modules -o -name steamapps -o -path "*/dream/wallpapers" \\) -prune -o -type f -size +30k -regextype posix-extended -iregex ".*\\.(jpe?g|png|webp|avif|jxl|bmp|heic)" -printf "%T@ %p\\0" 2> /dev/null | sort -zrn | head -zn 400 | cut -zd " " -f 2-', "sh", Settings.user]
		stdout: StdioCollector { onStreamFinished: { root.all = text.split("\0").filter(f => f); root.ready = true } }
	}
	GridView {
		id: grid
		anchors.fill: parent
		focus: true
		clip: true
		boundsBehavior: Flickable.StopAtBounds
		readonly property int across: Math.max(3, Math.floor(width / 170))
		cellWidth: Math.floor(width / across)
		cellHeight: Math.round((cellWidth - 10) * 0.625) + 10
		model: ScriptModel { values: root.some }
		cacheBuffer: 200
		keyNavigationEnabled: true
		highlightMoveDuration: 0
		currentIndex: 0
		Keys.onReturnPressed: root.take()
		Keys.onEnterPressed: root.take()
		Keys.onSpacePressed: root.take()
		Keys.onPressed: e => { if ([Qt.Key_Up, Qt.Key_Down, Qt.Key_Left, Qt.Key_Right].includes(e.key)) Ui.keyboard = true; e.accepted = false }
		ScrollMark { view: grid }
		delegate: Item {
			id: cell
			required property int index
			required property string modelData
			readonly property bool on: GridView.isCurrentItem && (Ui.keyboard || area.containsMouse)
			width: grid.cellWidth; height: grid.cellHeight
			Thumb {
				id: pic
				anchors { fill: parent; margins: 5 }
				source: Papers.url(cell.modelData)
				opacity: ready ? 1 : 0.5
				Behavior on opacity { NumberAnimation { duration: Look.quick } }
				Icon { anchors.centerIn: parent; visible: pic.failed; name: "broken_image"; color: Look.text2 }
			}
			Rectangle { anchors { fill: parent; margins: 2 } visible: cell.on; radius: pic.radius === 0 ? 0 : pic.radius + 3; color: "transparent"; border { width: 2; color: Look.accentText } }
			MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: { Ui.keyboard = false; grid.currentIndex = cell.index } onClicked: root.picked(cell.modelData) }
		}
	}
	property alias at: grid.currentIndex
	function take() { const f = some[grid.currentIndex]; if (f) picked(f) }
	Label { anchors.centerIn: parent; visible: root.some.length === 0; text: !root.ready ? "Looking for your pictures" : root.text !== "" ? "No picture with that name" : "No pictures in your folders yet"; color: Look.text2 }
}
