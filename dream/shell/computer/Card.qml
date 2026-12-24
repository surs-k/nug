// One tile of the performance view: a name, a number, the last minute. Pressed, it
// grows out of its place and shows what more there is; its upper part folds it again.
// The view says where it goes ("to"); it glides there and can be turned round halfway.

import QtQuick
import qs.core
import qs.parts

FocusScope {
	id: root
	property string name
	property string says                   // for those who listen instead of look
	property rect to
	property bool open: false
	property bool small: false             // another one is open: only the number
	property bool moves: true
	property var points: []
	property var second: []
	property real most: 1
	property alias numbers: numbers.data
	property alias facts: facts.data
	property Component more: null
	readonly property real headTall: Math.round(68 * Look.k)
	readonly property real lineTall: 40 + 40 * grown.value
	readonly property real openTall: headTall + 80 + 12 + (inside.item?.implicitHeight ?? 0) + 12       // what it wants to be when open
	signal tapped()

	component Side: Glide { time: 0.32; bounce: 0.08; onGoalChanged: if (!root.moves) jump() }
	Side { id: px; goal: root.to.x }
	Side { id: py; goal: root.to.y }
	Side { id: pw; goal: root.to.width }
	Side { id: ph; goal: root.to.height }
	Glide { id: grown; goal: root.open ? 1 : 0; time: 0.32; bounce: 0; near: 0.004 }
	Glide { id: shut; goal: root.small ? 1 : 0; time: 0.26; bounce: 0; near: 0.004 }
	x: px.value; y: py.value; width: Math.max(0, pw.value); height: Math.max(0, ph.value)
	z: open ? 2 : grown.value > 0 ? 1 : 0
	clip: pw.moving || ph.moving

	Rectangle { anchors.fill: parent; radius: Look.roundCard; color: Look.card }
	Tap {
		id: press
		width: parent.width
		height: root.open ? root.headTall : parent.height
		round: Look.roundCard
		ringGap: -2
		give: 1
		focus: true
		Accessible.name: root.name + ", " + root.says
		onTapped: root.tapped()
		Label { x: 14; y: 10; width: parent.width - 60; text: root.name; color: Look.text2 }
		Row { id: numbers; x: 14; y: Math.round(28 * Look.k); spacing: 18 }
		Icon { anchors { right: parent.right; rightMargin: 12 } y: 10; name: "keyboard_arrow_up"; size: 18; color: Look.text2; opacity: grown.value; visible: opacity > 0 }
	}
	Row { id: facts; anchors { right: parent.right; rightMargin: 14 } y: Math.round(37 * Look.k); spacing: 16; opacity: Math.max(0, grown.value * 2 - 1); visible: opacity > 0 }
	Trend {
		x: 14
		y: root.headTall + 4
		width: parent.width - 28
		height: root.lineTall
		visible: opacity > 0
		opacity: 1 - Math.min(1, shut.value * 2)
		points: visible ? root.points : []
		second: visible ? root.second : []
		most: root.most
	}
	Loader {
		id: inside
		x: 14
		y: root.headTall + 80 + 12
		width: Math.max(0, root.to.width - 28)
		active: root.open || grown.value > 0.02
		sourceComponent: root.more
		opacity: Math.max(0, (grown.value - 0.35) / 0.65)
	}
}
