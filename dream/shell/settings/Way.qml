pragma Singleton

// Where you are in the Settings window, and what was asked to be shown there.

import QtQuick
import Quickshell
import qs.core

Singleton {
	id: root
	property string at: ""                 // the setting to show, by its name; the page scrolls to it
	property bool grab: false              // and puts the keyboard on it
	property bool welcome: false           // the first greeting, see panels/Welcome.qml
	signal asked()

	// scrolls the page until something is in sight
	function reveal(item, middle) { let p = item.parent; while (p && !p.reveal) p = p.parent; p?.reveal(item, middle) }
	function revealSoon(item) { grown = item; soon.restart() }       // once the page has its new height
	property Item grown: null
	Timer { id: soon; interval: 40; onTriggered: { if (root.grown) root.reveal(root.grown); root.grown = null } }

	// a button that goes away when pressed hands the keyboard to what comes after it
	function leave(button) {
		Ui.dropTip(null)
		if (button.activeFocus) button.nextItemInFocusChain(true)?.forceActiveFocus(Qt.TabFocusReason)
	}

	function show(page, name, take) {
		Ui.settingsPage = page
		at = name
		grab = take ?? false
		asked()
	}
}
