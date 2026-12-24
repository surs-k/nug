// A short example, and a button that makes it a file of yours to play with.
// Nothing you already have is ever written over.

import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.parts

Item {
	id: root
	property string title
	property string about
	property string from                   // the example, in the folder beside this file
	property string into: ""               // "tiles/MyFiles": the file it becomes in ~/.config/dream
	property bool there: Settings.own.includes(into)
	property string done: ""               // said once it is there
	property string trouble: ""
	readonly property alias words: file
	default property alias extra: ways.data
	signal make()
	signal made()

	implicitHeight: col.implicitHeight + 16
	width: parent?.width ?? 300

	Column {
		id: col
		width: parent.width
		spacing: 8
		Label { width: parent.width; text: root.title; font.weight: Font.Medium }
		Label { width: parent.width; text: root.about; color: Look.text2; wrapMode: Text.WordWrap; lineHeight: 1.15 }
		Rectangle {
			width: parent.width
			height: code.implicitHeight + 24
			radius: Look.roundCard
			color: Look.card
			Label { id: code; x: 16; y: 12; width: parent.width - 32; text: String(file.text()).replace(/\s+$/, "").replace(/\t/g, "   ").replace(/NAME/g, root.into.split("/").pop()); font { family: Look.mono; pixelSize: Look.small } wrapMode: Text.WrapAnywhere; lineHeight: 1.3 }
		}
		Item {
			width: parent.width
			height: Look.target
			Label { anchors { left: parent.left; right: ways.left; rightMargin: 12 } height: parent.height; text: root.trouble || (root.there ? root.done : ""); color: root.trouble ? Look.bad : Look.text2; font.pixelSize: Look.small; wrapMode: Text.WordWrap; maximumLineCount: 2 }
			Row {
				id: ways
				anchors.right: parent.right
				spacing: 8
				layoutDirection: Qt.RightToLeft
				Button { visible: root.into !== ""; text: root.there ? "Open the file" : "Make this file"; onTapped: if (root.there) Files.open(Settings.dir + "/" + root.into + ".qml"); else write.exec(["sh", "-c", 'mkdir -p "${2%/*}" && [ ! -e "$2" ] && sed "s/NAME/$3/g" "$1" > "$2"', "sh", Quickshell.shellDir + "/settings/examples/" + root.from, Settings.dir + "/" + root.into + ".qml", root.into.split("/").pop()]) }
			}
		}
	}
	FileView { id: file; path: Quickshell.shellDir + "/settings/examples/" + root.from; blockLoading: true }
	Process {
		id: write
		onExited: code => {
			root.trouble = code === 0 ? "" : "The file could not be made in " + Settings.dir.replace(Settings.user, "~")
			if (code !== 0) return
			if (!Settings.own.includes(root.into)) Settings.own = Settings.own.concat([root.into])
			root.made()
			Files.open(Settings.dir + "/" + root.into + ".qml")
		}
	}
}
