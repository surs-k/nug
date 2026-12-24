pragma Singleton

// The open windows: which one was used last, going to one, closing and moving it.
// Hyprland is told a window's number, never its title: a title could be anything.

import QtQuick
import Quickshell
import Quickshell.Hyprland

Singleton {
	id: root

	readonly property var all: [...Hyprland.toplevels.values].filter(w => w.wayland && w.workspace)
	readonly property var recent: [...all].sort((a, b) => aside(a) - aside(b) || place(a) - place(b))      // the one in use first, those put aside last
	property var order: []                 // numbers of the windows used since the desktop started

	// on an empty workspace Hyprland still names the last window; then nobody is in use
	readonly property var now: Hyprland.activeToplevel?.wayland?.activated ? Hyprland.activeToplevel : null
	onNowChanged: if (now && order[0] !== now.address) order = [now.address, ...order.filter(a => a !== now.address && all.some(w => w.address === a))]
	Component.onCompleted: fresh()
	function before() { return recent[now && !aside(now) ? 1 : 0] ?? recent[0] ?? null }        // the one you used before that
	function fresh() { Hyprland.refreshToplevels() }         // sizes and places are only told when asked for
	function place(w) { const i = order.indexOf(w.address); return i >= 0 ? i : 1000 + (w.lastIpcObject?.focusHistoryID ?? 999) }

	function number(w) { return /^[0-9a-f]+$/i.test(w?.address ?? "") ? "address:0x" + w.address : "" }
	function aside(w) { return (w?.workspace?.name ?? "").startsWith("special:") }
	function app(w) { return DesktopEntries.heuristicLookup(w?.wayland?.appId || w?.lastIpcObject?.class || "") }
	function icon(w) { return app(w)?.icon || w?.wayland?.appId || "" }
	function name(w) { return app(w)?.name || w?.wayland?.appId || "" }
	function on(space) { return [...new Set([...space.toplevels.values].map(w => name(w)).filter(n => n))] }       // the programs on a workspace
	function title(w) { return w?.title || name(w) || "Without a name" }

	// The island has the keyboard until it is closed, and Hyprland gives it to no
	// window before that. So ask again until it worked, for half a second at most.
	function go(w) {
		const n = number(w), home = Hyprland.focusedMonitor?.activeWorkspace?.name ?? ""
		Ui.close()
		if (n === "") return
		const back = aside(w) && /^[\w-]+$/.test(home) ? `hl.dispatch(hl.dsp.window.move({ window = "${n}", workspace = "${/^\d+$/.test(home) ? home : "name:" + home}" }))` : ""
		Hypr.run(`function()
			local tries = 0
			${back}
			local function go()
				local w, now = hl.get_window("${n}"), nil
				if not w then return end
				hl.dispatch(hl.dsp.focus({ window = "${n}" }))
				now, tries = hl.get_active_window(), tries + 1
				if tries < 14 and not (now and now.address == w.address) then hl.timer(go, { timeout = 35, type = "oneshot" }) end
			end
			go()
		end`)
	}
	function close(w) { w?.wayland?.close() }
	// a window that is open somewhere else comes to where you are
	function fetch(is) {
		const w = all.find(is), here = Hyprland.focusedWorkspace, n = number(w)
		if (!n) return
		if (here && here.id > 0 && w.workspace?.id !== here.id) Hypr.run(`hl.dsp.window.move({ workspace = ${here.id}, window = "${n}" })`)
		Hypr.run(`hl.dsp.focus({ window = "${n}" })`)
	}
	// to: a workspace's number, "empty" or "special:aside"
	function move(w, to) {
		const n = number(w)
		if (n && /^(\d+|empty|special:aside)$/.test(String(to))) Hypr.run(`hl.dsp.window.move({ window = "${n}", workspace = "${to}", follow = false })`)
	}
}
