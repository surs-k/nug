//@ pragma ShellId dream
//@ pragma NativeTextRendering
//@ pragma Env QS_NO_RELOAD_POPUP=1

// The Dream desktop: this file only says which parts run.
// Take a line out and that part is gone.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core
import qs.island
import qs.panels
import qs.settings
import qs.sky

ShellRoot {
	// a workspace change shows itself in the island for a moment; going over to
	// another screen is not one
	Connections {
		target: Hyprland
		property var last: ({})              // screen: the workspace it showed last
		function onFocusedWorkspaceChanged() {
			const w = Hyprland.focusedWorkspace, m = w?.monitor?.name
			if (!m || w.id < 1) return
			if (last[m] !== undefined && last[m] !== w.id) Ui.tell("Space", {}, 1100)
			for (const s of Hyprland.monitors.values) if (s.activeWorkspace) last[s.name] = s.activeWorkspace.id
			last[m] = w.id
		}
	}

	Variants { model: Quickshell.screens; Wallpaper {} }
	Variants { model: Look.sky ? Quickshell.screens : []; SkyWindow {} }
	Variants { model: Sky.sent ? [Sky.sent.screen] : []; Arrive {} }
	Variants { model: Sky.falling ? [Sky.falling] : []; Fall {} }
	Variants { model: Quickshell.screens; Island {} }
	Variants { model: Quickshell.screens; Corners {} }
	Listen {}
	Dress {}
	Early {}
	SettingsWindow {}
	Dusk { id: dusk }

	// programs only go to the background when somebody is there to show them
	readonly property bool signs: Tray.there

	// a part of core/ only lives once somebody asks for it; these have to listen from the start:
	// a stick is plugged in, a headset comes back, the evening comes, the laptop is folded, a day has passed since the last look for updates
	readonly property var ears: [Drives.ready, Bt.there, Bright.there, Fold.there, Updates.settled]

	// the search for a faster VPN server was cut off: your place comes back

	// keys and commands reach the desktop here:  dream open Launcher
	IpcHandler {
		target: "dream"
		function open(view: string): void { const p = view.split("."); Ui.toggle(p[0], p[1]) }
		function close(): void { Ui.close() }
		function tell(view: string, about: string): void { Ui.tell(view, JSON.parse(about || "{}")) }
		function set(path: string, value: string): void { Settings.set(path, JSON.parse(value)) }
		function dusk(): void { dusk.fall() }
		function act(name: string): void { KeyList.act(name) }
		function acts(): string { return KeyList.told() }
		function get(path: string): string { return JSON.stringify(Settings.get(path)) }
	}
}
