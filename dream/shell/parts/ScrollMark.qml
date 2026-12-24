// A slim mark that shows where you are in a long list. It can be dragged.

import QtQuick
import qs.core

Item {
	id: root
	required property Flickable view
	parent: view
	z: 5
	anchors { right: parent.right; rightMargin: -2; top: parent.top; bottom: parent.bottom }
	width: 10
	visible: view.contentHeight > view.height + 1
	Rectangle {
		id: bar
		x: 3
		width: area.containsMouse || area.drag.active ? 6 : 4
		radius: Look.round === 0 ? 0 : width / 2
		height: Math.max(28, root.height * root.view.height / root.view.contentHeight)
		y: area.drag.active ? y : (root.height - height) * root.view.contentY / Math.max(1, root.view.contentHeight - root.view.height)
		color: Look.edge
		opacity: area.containsMouse || area.drag.active || root.view.moving ? 1 : 0.6
		onYChanged: if (area.drag.active) root.view.contentY = y / (root.height - height) * (root.view.contentHeight - root.view.height)
	}
	MouseArea {
		id: area
		anchors.fill: parent
		hoverEnabled: true
		drag { target: bar; axis: Drag.YAxis; minimumY: 0; maximumY: root.height - bar.height }
	}
}
