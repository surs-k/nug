// A thin bar, filled as far as "part" goes.

import QtQuick
import qs.core

Rectangle {
	id: root
	property real part: 0
	property color fill: Look.accent
	property int pace: Look.settle
	implicitHeight: 6
	radius: Look.round === 0 ? 0 : height / 2
	color: Look.track
	Rectangle {
		width: root.part > 0 ? Math.max(parent.height, parent.width * Math.min(1, root.part)) : 0
		height: parent.height
		radius: parent.radius
		color: root.fill
		Behavior on width { NumberAnimation { duration: root.pace; easing.type: Easing.OutCubic } }
	}
}
