pragma Singleton

// Which installed program something belongs to, from whatever it calls itself:
// a sound, a process, a sign in the background. That gives it a proper name and picture.

import QtQuick
import Quickshell

Singleton {
	id: root

	readonly property var book: {
		const all = [...DesktopEntries.applications.values], b = {}, common = /^(env|sh|bash|flatpak|gtk-launch|python3?|java|electron\d*|steam)$/
		const put = (word, a) => { const k = flat(word); if (k.length > 1 && !b[k]) b[k] = a }
		for (const a of all) put(a.id, a)
		for (const a of all) put(a.startupClass, a)
		for (const a of all) put(a.id.split(".").pop(), a)
		for (const a of all) put(a.name, a)
		for (const a of all) { const c = (a.command[0] ?? "").split("/").pop(); if (!common.test(c)) put(c, a) }
		return b
	}
	function flat(s) { return String(s ?? "").toLowerCase().replace(/\.desktop$/, "").replace(/[^a-z0-9+]/g, "") }

	// the first of these names that is a program here, or null
	function app(names) {
		for (const n of names) {
			const k = flat(n), a = book[k]
			if (a) return a
			// Linux cuts a process name after 15 letters
			if (String(n).length === 15 && k.length > 11) { const long = Object.keys(book).find(b => b.startsWith(k)); if (long) return book[long] }
		}
		return null
	}
	// "some-program_name" as a person would write it
	function nice(s) { const w = String(s ?? "").replace(/\.(exe|bin|sh|py)$/i, "").replace(/[-_]+/g, " ").trim(); return w.charAt(0).toUpperCase() + w.slice(1) }
}
