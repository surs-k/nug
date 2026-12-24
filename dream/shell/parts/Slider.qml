// A line with a knob. Drag it, click on it, roll the wheel over it, or use the arrow keys.

import QtQuick
import qs.core

Item {
	id: root
	property real value: 0
	property real from: 0
	property real to: 1
	property real step: 0.05
	property bool off: false               // greyed: muted, or nothing to set
	property real mark: NaN                // a small line on the track, such as 1 for 100 %
	property bool wheels: true             // false on a page that scrolls, so rolling past changes nothing
	readonly property real part: Math.max(0, Math.min(1, ((held ? wish : value) - from) / (to - from)))
	readonly property bool held: area.pressed
	property real wish: value
	signal moved(real to)                  // while dragging
	signal done(real to)                   // when you let go

	implicitWidth: 200
	implicitHeight: Look.target
	activeFocusOnTab: enabled
	opacity: enabled ? 1 : 0.5
	Accessible.role: Accessible.Slider
	Keys.onTabPressed: e => { Ui.keyboard = true; e.accepted = false }       // the ring shows from the first Tab on
	Keys.onBacktabPressed: e => { Ui.keyboard = true; e.accepted = false }
	Keys.onLeftPressed: nudge(-1)
	Keys.onRightPressed: nudge(1)
	Keys.onPressed: e => {
		if (e.key === Qt.Key_Home) set(from); else if (e.key === Qt.Key_End) set(to)
		else if (e.key === Qt.Key_PageUp) nudge(4); else if (e.key === Qt.Key_PageDown) nudge(-4); else return
		e.accepted = true
	}

	function snap(v) { const s = Math.round((v - from) / step) * step + from; return Math.max(from, Math.min(to, Math.round(s * 1e6) / 1e6)) }
	function set(v) { const s = snap(v); if (s !== value) { moved(s); done(s) } }
	function nudge(n) { set(value + n * step) }

	Rectangle {
		id: track
		anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
		height: 6
		radius: Look.round === 0 ? 0 : 3
		color: Look.track
		Rectangle {
			width: knob.x + knob.width / 2
			height: parent.height
			radius: parent.radius
			color: root.off ? Look.edge : Look.accent
		}
		Rectangle {
			visible: !isNaN(root.mark)
			x: Math.round(parent.width * (root.mark - root.from) / (root.to - root.from)) - 1
			anchors.verticalCenter: parent.verticalCenter
			width: 2; height: 12; radius: 1
			color: Look.edge
		}
		Rectangle {
			id: knob
			anchors.verticalCenter: parent.verticalCenter
			x: Math.round((parent.width - width) * root.part)
			width: 18; height: 18
			radius: Look.round === 0 ? 0 : 9
			color: root.off ? Look.text2 : Look.dark ? Look.text : Look.accent
			scale: root.held ? 1.12 : 1
			Behavior on scale { NumberAnimation { duration: Look.quick } }
			Rectangle {
				anchors { fill: parent; margins: -4 }
				radius: Look.round === 0 ? 0 : height / 2
				visible: root.activeFocus && Ui.keyboard
				color: "transparent"
				border { width: 2; color: Look.accentText }
			}
		}
	}
	MouseArea {
		id: area
		anchors.fill: parent
		cursorShape: Qt.PointingHandCursor
		preventStealing: true
		function at(x) { return root.snap(root.from + Math.max(0, Math.min(1, (x - 9) / (width - 18))) * (root.to - root.from)) }
		onPressed: e => { Ui.keyboard = false; root.wish = at(e.x); root.moved(root.wish) }
		onPositionChanged: e => { if (pressed) { const w = at(e.x); if (w !== root.wish) { root.wish = w; root.moved(w) } } }
		onReleased: root.done(root.wish)
		property int turned: 0
		onWheel: e => { if (!root.wheels) { e.accepted = false; return } turned += e.angleDelta.y || -e.angleDelta.x; const n = Math.trunc(turned / 120); if (n) { turned -= n * 120; root.nudge(n) } }
	}
}
