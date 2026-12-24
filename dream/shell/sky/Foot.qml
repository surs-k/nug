// The quiet line at the bottom: on the map the few keys that are no figure, and while
// you draw a figure of your own what comes next.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	property bool drawing: false
	property bool ready: false             // there is a link
	property bool changing: false          // you choose the one to change
	signal keys()
	signal change()
	signal finished()
	signal stopped()
	property bool shows: drawing           // stays as it was while it fades
	Connections { target: root; function onVisibleChanged() { if (root.visible) root.shows = root.drawing } function onDrawingChanged() { if (root.drawing) root.shows = true } }

	anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 10 }
	width: row.width
	height: 36

	component Hint: Row {
		id: hint
		property string which
		property string word
		readonly property var key: KeyList.find(which)
		visible: !root.shows && !root.changing && !!key?.keys.length && root.parent.width >= 1000
		spacing: 4
		height: root.height
		Repeater { model: hint.key?.keys.length ? KeyList.pretty(hint.key.keys[0]) : []; Cap { required property string modelData; anchors.verticalCenter: parent.verticalCenter; text: modelData } }
		Label { leftPadding: 6; height: parent.height; text: hint.word; font.pixelSize: Look.small; color: Look.text2 }
	}
	Row {
		id: row
		spacing: 28
		Hint { which: "drag"; word: "moves a window" }
		Hint { which: "dragSize"; word: "resizes it" }
		Hint { which: "close"; word: "closes it" }
		Label { visible: root.changing && !root.shows; height: root.height; text: "Click the one you want to change"; color: Look.text2 }
		Button { visible: !root.shows && !root.changing; text: "Change what they open"; icon: "edit"; activeFocusOnTab: false; onTapped: root.change() }
		Button { visible: !root.shows && !root.changing; text: "All keys"; icon: "keyboard"; activeFocusOnTab: false; onTapped: root.keys() }
		Label { visible: root.shows; height: root.height; text: root.ready ? "Go on, or choose what it opens" : "Link a few stars"; color: Look.text2 }
		Button { visible: root.shows; activeFocusOnTab: false; main: root.ready; text: root.ready ? "Choose" : "Cancel"; onTapped: root.ready ? root.finished() : root.stopped() }
	}
}
