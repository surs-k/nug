// Finding a picture on this computer: folders first, then the pictures in them.

import QtQuick
import Qt.labs.folderlistmodel
import qs.core
import qs.parts

Sheet {
	id: root
	signal picked(string path)
	readonly property string home: "file://" + Settings.user
	title: "Choose a picture"
	wide: 680
	tall: 560
	room: 560 - 56
	Component.onCompleted: { files.folder = home + "/Downloads"; grid.forceActiveFocus() }

	FolderListModel {
		id: files
		nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.avif", "*.jxl"]
		caseSensitive: false
		showDirsFirst: true
		showDotAndDotDot: false
		showOnlyReadable: true
		sortField: FolderListModel.Name
		onStatusChanged: if (status === FolderListModel.Ready) grid.currentIndex = 0
	}
	readonly property string at: decodeURIComponent(String(files.folder)).slice(7)
	readonly property string shortly: at === Settings.user ? "Home" : at.startsWith(Settings.user + "/") ? at.slice(Settings.user.length + 1).replace(/\//g, "  ›  ") : at

	function up() { if (String(files.folder) !== "file:///") files.folder = files.parentFolder }
	function take(i) { const p = files.get(i, "filePath"); if (!p) return; if (files.isFolder(i)) files.folder = files.get(i, "fileUrl"); else picked(p) }

	Row {
		id: top
		width: parent.width
		spacing: 8
		IconButton { icon: "arrow_upward"; tip: "The folder above"; tipKey: "Backspace"; enabled: String(files.folder) !== "file:///"; onTapped: root.up() }
		Label { height: Look.target; width: parent.width - 44 - places.width - 16; text: root.shortly }
		Row {
			id: places
			spacing: 8
			Button { text: "Home"; onTapped: files.folder = root.home }
			Button { text: "Downloads"; onTapped: files.folder = root.home + "/Downloads" }
		}
	}
	GridView {
		id: grid
		anchors { left: parent.left; right: parent.right; top: top.bottom; topMargin: 12; bottom: parent.bottom; bottomMargin: 16 }
		clip: true
		focus: true
		boundsBehavior: Flickable.StopAtBounds
		cellWidth: Math.floor(width / Math.floor(width / 152))
		cellHeight: 124
		model: files
		keyNavigationEnabled: true
		highlightMoveDuration: 0
		highlight: Rectangle { radius: Look.round; color: Look.accentSoft }
		Keys.onReturnPressed: root.take(currentIndex)
		Keys.onEnterPressed: root.take(currentIndex)
		Keys.onSpacePressed: root.take(currentIndex)
		Keys.onPressed: e => { if (e.key === Qt.Key_Backspace) { root.up(); e.accepted = true } }
		ScrollMark { view: grid }
		delegate: Item {
			id: cell
			required property int index
			required property string fileName
			required property string filePath
			required property bool fileIsDir
			width: grid.cellWidth
			height: grid.cellHeight
			Image {
				visible: !cell.fileIsDir
				anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 }
				width: parent.width - 16; height: 80
				source: cell.fileIsDir ? "" : Papers.url(cell.filePath)
				sourceSize: Qt.size(256, 256)
				fillMode: Image.PreserveAspectFit
				asynchronous: true
				cache: false
			}
			Icon { visible: cell.fileIsDir; anchors.horizontalCenter: parent.horizontalCenter; y: 24; name: "folder"; fill: true; size: 48; color: Look.text2 }
			Label { x: 8; width: parent.width - 16; y: 94; height: 22; horizontalAlignment: Text.AlignHCenter; text: cell.fileName; font.pixelSize: Look.small; elide: Text.ElideMiddle }
			MouseArea { anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onPositionChanged: grid.currentIndex = cell.index; onClicked: root.take(cell.index) }
		}
		Column {
			anchors.centerIn: parent
			visible: files.status === FolderListModel.Ready && files.count === 0
			spacing: 8
			Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "image_search"; size: 32; color: Look.text2 }
			Label { text: "No pictures in this folder" }
		}
	}
}
