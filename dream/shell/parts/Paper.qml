// A wallpaper, small and sharp. The first time it comes from the big file, and a small
// copy is kept; after that only the copy is read, and at the size it is shown.
//   Paper { paper: Papers.list[0] }

import QtQuick
import Quickshell.Widgets
import qs.core

ClippingRectangle {
	id: root
	property var paper: null
	readonly property bool kept: paper !== null && Papers.made[paper.small] === true
	property bool copied: false            // set once, so a copy made meanwhile does not load it twice
	readonly property bool shown: pic.status === Image.Ready

	radius: Look.round === 0 ? 0 : 8
	color: Look.card
	property string what: ""
	onPaperChanged: {
		const next = paper?.small ?? ""
		if (next === what) return
		what = next
		pic.source = ""
		if (!paper) return
		copied = Papers.made[paper.small] === true          // not "kept": that still speaks of the one before
		pic.source = Papers.url(copied ? Papers.cache + "/" + paper.small : paper.path)
	}
	Component.onCompleted: { room(); paperChanged() }

	// as many dots as it covers on the screen; more are asked for when it has grown by a good deal
	property size dots: Qt.size(0, 0)
	function room() {
		const w = Math.ceil(width * Screen.devicePixelRatio), h = Math.ceil(height * Screen.devicePixelRatio)
		if (w > dots.width * 1.02 || h > dots.height * 1.02) dots = Qt.size(Math.max(w, dots.width), Math.max(h, dots.height))
	}
	onWidthChanged: room()
	onHeightChanged: room()

	Image {
		id: pic
		readonly property real ratio: implicitHeight > 0 ? implicitWidth / implicitHeight : 1.6
		anchors.centerIn: parent
		width: Math.max(parent.width, parent.height * ratio)
		height: width / ratio
		fillMode: Image.PreserveAspectCrop
		sourceSize: root.copied ? root.dots : Qt.size(640, 640)       // the shorter side of the copy
		asynchronous: true
		retainWhileLoading: true
		smooth: true
		mipmap: !root.copied
		opacity: status === Image.Ready || implicitWidth > 0 ? 1 : 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
		onStatusChanged: if (status === Image.Ready && root.paper && !root.copied && !root.kept) keep(root.paper.small)
		function keep(name) {
			grabToImage(r => { if (r.saveToFile(Papers.cache + "/" + name)) Papers.made = Object.assign({ [name]: true }, Papers.made) }, Qt.size(implicitWidth, implicitHeight))
		}
	}
	Icon { anchors.centerIn: parent; visible: pic.status === Image.Error; name: "broken_image"; size: 24; color: Look.text2 }
}
