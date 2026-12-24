pragma Singleton

// Programs that sit in the background and hang out a sign ("system tray"),
// such as a chat or a sync program. Must be in use from the start: a program
// only hangs out its sign when a desktop looks for them.

import QtQuick
import Quickshell
import Quickshell.Services.SystemTray

Singleton {
	id: root
	readonly property var all: [...SystemTray.items.values].sort((a, b) => (a.status === Status.Passive) - (b.status === Status.Passive) || name(a).localeCompare(name(b)))
	readonly property var gone: Settings.all.background?.hidden ?? []        // those you hid from the list
	readonly property var shown: all.filter(i => !hidden(i))
	readonly property var kept: all.filter(i => hidden(i))
	readonly property bool there: all.length > 0
	readonly property var calling: shown.filter(i => i.status === Status.NeedsAttention)

	// many programs only sign with a number of their framework: then the title or the label says who it is
	function dull(id) { return /^(chrome_status_icon|tray|status|systray|indicator|item)[-_ ]?\w*$/i.test(id ?? "") }
	function app(i) { return Who.app([dull(i.id) ? "" : i.id, i.title, i.tooltipTitle, sign(i)]) }
	function name(i) { return app(i)?.name || i.title || i.tooltipTitle || (dull(i.id) ? "Something in the background" : Who.nice(i.id)) }
	function key(i) { return app(i)?.id ?? ((dull(i.id) ? "" : i.id) || i.title || i.tooltipTitle) }
	function plain(s) { return (s ?? "").replace(/<br\s*\/?>/gi, "\n").replace(/<[^>]*>/g, "").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, '"').replace(/&nbsp;/g, " ").replace(/&amp;/g, "&").replace(/\s*\n\s*/g, ", ").trim() }
	function says(i) {
		const n = name(i), all = [plain(i.tooltipTitle), plain(i.tooltipDescription)].filter(s => s && s !== n && s !== i.title)
		return all.join(", ") || (i.title !== n ? i.title : "")
	}

	// its picture: its own if that can be found, else the program's
	function sign(i) { const m = /^image:\/\/icon\/([^?]*)$/.exec(i.icon ?? ""); return m ? decodeURIComponent(m[1]) : "" }
	function picture(i) { const s = sign(i); return (s && !Quickshell.iconPath(s, true) ? "" : i.icon) || (app(i)?.icon ?? "") }

	function hidden(i) { return gone.includes(key(i)) }
	function hide(i, to) { const k = key(i), rest = gone.filter(g => g !== k); Settings.set("background.hidden", to ? [...rest, k].sort() : rest) }
}
