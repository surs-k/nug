// The three programs that use the most of something. A click goes to that one in the
// list. All the others follow in a few lines, so that it adds up to what is used.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	property string by: "use"              // or "gpu", or "ram"
	readonly property var lines: Running.ready ? few.concat(Running.others(few, by)) : few
	property var show: x => ""             // the number, as words
	signal picked(string key)
	readonly property bool held: over.hovered
	property var few: []
	property int most: 3                   // it grows when there is more to say, and never shrinks while you look
	implicitHeight: most * 36
	function look() {
		if (!held || few.length < 3) few = Running.top(by, 3); else few = few.map(x => Running.lines[x.key] ?? x)
		if (Running.ready) most = Math.max(most, lines.length)
	}
	Component.onCompleted: look()
	Connections { target: Running; function onLinesChanged() { root.look() } }
	HoverHandler { id: over }
	Repeater {
		model: 6
		Tap {
			id: line
			required property int index
			readonly property var p: root.lines[index] ?? null
			readonly property bool sum: index >= root.few.length
			readonly property bool pictured: p !== null && p.yours === true && p.glyph !== "terminal"
			y: index * 36
			width: root.width
			height: 36
			ringGap: -2
			tip: p?.tip ?? ""
			visible: p !== null
			Accessible.name: p ? p.name + ", " + root.show(p) : ""
			onTapped: root.picked(p.key)
			AppIcon { x: 8; anchors.verticalCenter: parent.verticalCenter; visible: line.pictured; size: 20; icon: line.p?.icon ?? ""; name: line.p?.name ?? "" }
			Icon { x: 8; anchors.verticalCenter: parent.verticalCenter; visible: line.p !== null && !line.pictured; size: 20; name: line.p?.key === "-rest" ? "apps" : line.p?.yours ? "terminal" : line.p?.key === Running.linux ? "memory" : "settings"; color: Look.text2 }
			Label { x: 40; width: parent.width - 140; height: parent.height; text: line.p?.name ?? ""; color: line.sum ? Look.text2 : Look.text }
			Label { anchors { right: parent.right; rightMargin: 8 } height: parent.height; text: line.p ? root.show(line.p) : ""; even: true; color: Look.text2 }
		}
	}
}
