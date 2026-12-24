pragma Singleton

// The installed programs, as lines Hyprland can start, for the settings that
// ask which program to use.

import QtQuick
import Quickshell
import qs.core

Singleton {
	id: root
	readonly property var all: [...DesktopEntries.applications.values].filter(a => !a.noDisplay).sort((a, b) => a.name.localeCompare(b.name))
	readonly property var choices: all.map(a => choice(a))

	function choice(a) { return { value: line(a), text: a.name, picture: a.icon || "none", id: a.id } }
	// [{ value: "kitty", text: "kitty", picture: "kitty" }, …] of one kind, such as WebBrowser
	function of(kind) { return all.filter(a => [...a.categories].includes(kind)).map(a => choice(a)) }

	function line(a) {
		const c = [...a.command], safe = w => /^[\w@%+=:,.\/-]+$/.test(w) ? w : "'" + w.replace(/'/g, "'\\''") + "'"
		if (/(^|\/)flatpak$/.test(c[0] ?? "") && c[1] === "run" && /^[\w.-]+$/.test(a.id)) return "flatpak run " + a.id
		while (c.length > 1 && c[c.length - 1] === "--") c.pop()
		return (a.runInTerminal ? Settings.apps.terminal + " -e " : "") + c.map(safe).join(" ")
	}
}
