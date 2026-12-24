// A line in a list that can unfold: the line, and under it what belongs to it.
// While it is open it lies on a card, so you see what goes together.

import QtQuick
import qs.core

Rectangle {
	id: root
	property bool open: false
	property string pale: ""               // a fainter icon under the icon: the arcs a weak signal does not reach
	property alias icon: row.icon
	property alias picture: row.picture
	property alias title: row.title
	property alias about: row.about
	property alias strong: row.strong
	property alias iconColor: row.iconColor
	property alias aboutColor: row.aboutColor
	property alias trailing: row.trailing
	property alias line: row
	default property alias more: under.data
	signal tapped()
	signal menu()

	width: parent?.width ?? 300
	implicitHeight: row.height + (open ? under.implicitHeight + 12 : 0)
	radius: Look.round
	color: open ? Look.card : "transparent"
	clip: open

	Icon { visible: root.pale !== ""; x: 12; y: (row.height - height) / 2; name: root.pale; color: Look.track }
	ListRow { id: row; onTapped: root.tapped(); onMenu: root.menu() }
	Column {
		id: under
		visible: root.open
		anchors { left: parent.left; leftMargin: 44; right: parent.right; rightMargin: 12; top: row.bottom }
		spacing: 8
	}
}
