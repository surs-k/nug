// Sound or light in one line: an icon you can press, a slider and its number.
// With a picture and a name it is the line of one program; "more" is the page
// the arrow at the end opens.

import QtQuick
import qs.core

Item {
	id: root
	property string icon: ""
	property string picture: ""
	property string name: ""
	property string tip: ""
	property string more: ""
	property alias value: line.value
	property alias off: line.off
	property alias to: line.to
	property alias mark: line.mark
	property alias wheels: line.wheels     // false where rolling past would change it by accident
	signal moved(real v)
	signal iconTapped()

	width: parent?.width ?? 300
	implicitHeight: 40
	Accessible.name: name

	AppIcon { id: pic; visible: root.name !== ""; x: 8; anchors.verticalCenter: parent.verticalCenter; size: 28; icon: root.picture; name: root.name; opacity: line.off ? 0.5 : 1 }
	Label { id: who; visible: root.name !== ""; x: 44; width: 108; anchors.verticalCenter: parent.verticalCenter; text: root.name }
	IconButton {
		id: b
		x: root.name === "" ? 4 : parent.width - width - 4
		anchors.verticalCenter: parent.verticalCenter
		icon: root.name === "" ? root.icon : line.off ? "volume_off" : "volume_up"
		color: root.name !== "" && !line.off ? Look.text2 : Look.text
		tip: root.tip
		enabled: tip !== ""
		focus: true
		onTapped: root.iconTapped()
	}
	Slider {
		id: line
		anchors { left: root.name === "" ? b.right : who.right; leftMargin: root.name === "" ? 4 : 12; right: num.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
		onMoved: v => root.moved(v)
	}
	Label { id: num; anchors { right: root.name === "" ? arrow.left : b.left; rightMargin: root.name !== "" ? 0 : root.more ? 4 : 12; verticalCenter: parent.verticalCenter } width: 28 * Look.k; horizontalAlignment: Text.AlignRight; even: true; font.pixelSize: Look.small; color: Look.text2; text: Math.round((line.held ? line.wish : root.value) * 100) }
	IconButton { id: arrow; visible: root.more !== ""; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: visible ? 28 : 0; icon: "chevron_right"; size: 18; color: Look.text2; tip: "More"; onTapped: Ui.page = root.more }
}
