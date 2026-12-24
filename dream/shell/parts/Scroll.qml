// Room that scrolls when what is in it is taller than "most".

import QtQuick
import qs.core

Flickable {
	id: root
	property real most: 400
	default property alias content: col.data
	property alias spacing: col.spacing

	implicitHeight: Math.min(most, col.implicitHeight)
	contentHeight: col.implicitHeight
	contentWidth: width
	clip: contentHeight > height
	interactive: contentHeight > height
	boundsBehavior: Flickable.StopAtBounds

	// keep what the keyboard is on in sight
	readonly property Item on: Window.activeFocusItem
	onOnChanged: {
		if (!on || !Ui.keyboard || !interactive) return
		let p = on; while (p && p !== col) p = p.parent
		if (!p) return
		const y = on.mapToItem(col, 0, 0).y
		if (y < contentY + 8) contentY = Math.max(0, y - 8)
		else if (y + on.height > contentY + height - 8) contentY = Math.min(contentHeight - height, y + on.height - height + 8)
	}

	Column { id: col; width: root.width - (root.interactive ? 12 : 0) }
	ScrollMark { view: root }
}
