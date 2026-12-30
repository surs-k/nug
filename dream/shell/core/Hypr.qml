pragma Singleton

// Talking to Hyprland, the part that places the windows.
// Every command is Lua. Never put a window's title or other outside text in one.

import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
	id: root

	readonly property var spaces: [...Hyprland.workspaces.values].filter(w => w.id > 0).sort((a, b) => a.id - b.id)
	// a workspace with windows that no screen shows: then the island tells you
	readonly property bool aside: Hyprland.workspaces.values.some(w => w.name === "special:aside" && w.toplevels.values.length > 0)
	// the PC at home, streamed or on its way (hypr/parts/pc.lua)
	readonly property var pc: Hyprland.workspaces.values.find(w => w.name === "pc" && w.toplevels.values.length > 0) ?? null
	readonly property bool crowded: aside || (pc && !pc.active) || spaces.some(w => !w.active && w.toplevels.values.length > 0)
	readonly property var window: Hyprland.activeToplevel
	readonly property bool fullscreen: Hyprland.focusedWorkspace?.hasFullscreen ?? false

	function run(lua) { Hyprland.dispatch(lua) }
	function workspace(w) { run(`hl.dsp.focus({ workspace = ${typeof w === "number" ? w : JSON.stringify(w)} })`) }
	function config(lua) { run(`function() hl.config(${lua}) end`) }

	// hypr/hyprland.lua reads your settings file again: look, gaps, input, screens, keys
	function apply() { run("function() if dream then dream.apply() end end") }
	function look(game) { run(`function() if dream then dream.look(${game}) end end`) }
	readonly property string cares: JSON.stringify([Settings.look, Settings.windows, Settings.input, Settings.all.tablet, Settings.keys, Settings.all.ownKeys, Settings.all.screens, Settings.apps])
	property string told: ""
	Component.onCompleted: told = cares
	Connections { target: Settings; function onSaved() { if (root.told !== root.cares) { root.told = root.cares; root.apply() } } }

	Connections {
		target: Hyprland
		// Quickshell loses track of named workspaces when you change screens; ask again
		function onRawEvent(e) { if (e.name === "focusedmon") Hyprland.refreshMonitors() }
	}
}
