// What is in the Settings window: the pages at the left, one page at the right.
// Tab goes from one thing to the next, the arrow keys too; Ctrl+F searches,
// Escape closes.

import QtQuick
import Quickshell
import qs.core
import qs.parts

FocusScope {
	id: root
	readonly property bool slim: width < 660          // only the icons of the pages

	Side {
		id: side
		z: 2
		height: parent.height
		slim: root.slim
		focus: true
		onInto: page.enter()
	}

	Item {
		id: right
		anchors { left: parent.left; leftMargin: root.slim ? 56 : side.width; right: parent.right; top: parent.top; bottom: parent.bottom }

		Typo { id: typo; width: parent.width }
		Loader {
			id: page
			anchors { top: typo.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
			sourceComponent: Page { page: Catalog.page(Ui.settingsPage) }
			function enter() { item?.enter() }
		}
	}
	Tip { within: root }

	Keys.onPressed: e => {
		if (e.key === Qt.Key_F && e.modifiers === Qt.ControlModifier) { side.search(); e.accepted = true; return }
		if (e.key === Qt.Key_Escape || (e.key === Qt.Key_W && e.modifiers === Qt.ControlModifier)) { Ui.settings = false; e.accepted = true; return }
		if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) { Ui.keyboard = true; return }
		const way = { [Qt.Key_Down]: "down", [Qt.Key_Right]: "right", [Qt.Key_Up]: "up", [Qt.Key_Left]: "left" }[e.key]
		if (way) { Ui.keyboard = true; step(way); e.accepted = true }
	}
	// down and up stay in the page or in the list; right goes into the page, left out of it at its edge
	function step(way) {
		const from = Window.activeFocusItem
		if (!from) return
		const home = Arrows.inside(from, right) ? right : side, to = Arrows.near(from, way, home, 0.15)
		if (to) to.forceActiveFocus(Qt.TabFocusReason)
		else if (way === "right" && home === side) page.enter()
		else if (way === "left" && home === right) side.forceActiveFocus()
	}
}
