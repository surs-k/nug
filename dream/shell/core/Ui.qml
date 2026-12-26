pragma Singleton

// What the island shows right now, and on which screen.
// Three things can ask for it, the first one wins:
//   open    you opened it, with a key or a click; it stays until you close it
//   flash   something changed: volume, workspace, a device; it goes by itself
//   notice  a notification that wants to be seen
// With none of them the island shows the time, and a little more when you rest on it.

import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
	id: root

	property string open: ""               // a file in island/, such as Launcher, or one of yours
	property string page: ""               // a page inside it: Ui.show("Home", "wifi")
	property string flash: ""
	property var flashed: ({})             // what the flash is about, such as { icon, text }
	property string notice: ""             // set by core/Notices.qml
	property bool direct: false            // the page was opened by itself, so Escape closes instead of going back
	property var screen: here()            // the screen it all happens on
	property bool keyboard: false          // true once keys are used to move around; the ring shows only then
	property bool settings: false          // the Settings window
	property string settingsPage: "look"
	property string letters: ""            // typed before the launcher was there, see sky/SkyWindow.qml
	signal closing(string view)

	// the screen it was on is gone: what was open closes, or nothing could come out any more
	Connections { target: Quickshell; function onScreensChanged() { if (Quickshell.screens.includes(root.screen)) return; root.close(); root.screen = root.here() } }

	function here() {
		const name = Hyprland.focusedMonitor?.name
		return Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0]
	}
	function show(view, pg, where) {
		if (view === "Settings") { openSettings(pg); return }
		dropTip(null)
		if (!open) keyboard = false
		screen = where ?? here()
		page = pg ?? ""
		direct = page !== ""
		flash = ""
		open = view
	}
	onPageChanged: if (page === "") direct = false
	function toggle(view, pg) {
		if (open === view && (pg ?? "") === page) close()
		else show(view, pg)
	}
	function close() { if (open === "") return; const was = open; dropTip(null); open = ""; page = ""; closing(was) }
	function openSettings(pg) {
		close()
		if (pg) settingsPage = pg
		if (settings) Wins.fetch(w => w.title === "Settings" && w.wayland?.appId === "org.quickshell")
		settings = true
	}

	// three fingers on a touchpad: away from its edge they pull the island open, back to
	// the edge they push it in again, or bring the launcher when it is not open
	function pull(down) {
		const away = down === (Settings.island.side !== "bottom")
		if (open) { if (!away) close() } else show(away ? "Home" : "Launcher")
	}

	// a short message in the island; not while you are using it for something else
	function tell(view, about, ms) {
		if (open) return
		screen = here()
		flashed = about ?? {}
		flash = view
		flashOver.interval = ms ?? 1500
		flashOver.restart()
	}
	function holdFlash(held) { if (held) flashOver.stop(); else if (flash) flashOver.restart() }
	Timer { id: flashOver; onTriggered: root.flash = "" }

	// ---- the small label that names a thing when you rest on it -----------
	property Item tipFor: null
	property Item tipNext: null
	function askTip(item) { tipNext = item; if (tipFor) tipFor = item; else tipWait.restart() }
	function dropTip(item) {
		if (item && tipNext !== item && tipFor !== item) return
		tipNext = null; tipWait.stop()
		if (item) tipGone.restart(); else tipFor = null
	}
	Timer { id: tipWait; interval: 500; onTriggered: root.tipFor = root.tipNext }
	Timer { id: tipGone; interval: 90; onTriggered: if (!root.tipNext) root.tipFor = null }
}
