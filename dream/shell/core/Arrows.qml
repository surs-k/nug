pragma Singleton

// Arrow keys go where they point: down is the thing below, right the thing beside.
// Looks at everything Tab can reach and takes the nearest one that way.
//   Keys.onPressed: e => Arrows.go(e, root)

import QtQuick
import Quickshell

Singleton {
	id: root

	// true when it was an arrow; at the edge the focus stays where it is
	function go(e, item) {
		const way = { [Qt.Key_Down]: "down", [Qt.Key_Up]: "up", [Qt.Key_Right]: "right", [Qt.Key_Left]: "left" }[e.key]
		if (!way || (e.modifiers & ~Qt.KeypadModifier)) return false
		const now = item?.Window.activeFocusItem
		if (!now) return false
		Ui.keyboard = true
		e.accepted = true
		let from = now
		while (from && !from.activeFocusOnTab) from = from.parent          // a line of a list counts as its list
		const to = from ? near(from, way) : now.nextItemInFocusChain(way === "down" || way === "right")
		to?.forceActiveFocus(Qt.TabFocusReason)
		return true
	}

	function inside(it, box) { let p = it; while (p && p !== box) p = p.parent; return p === box }
	function box(it) { const p = it.mapToItem(null, 0, 0); return { l: p.x, t: p.y, r: p.x + it.width, b: p.y + it.height } }
	// within: only things in there. aside: how much it matters that a thing lies to the side
	function near(from, way, within, lean = 2) {
		const a = box(from), flat = way === "left" || way === "right", sign = way === "down" || way === "right" ? 1 : -1
		let best = null, least = Infinity, first = null, it = from.nextItemInFocusChain(true)
		for (let n = 0; it && it !== from && it !== first && n < 400; n++, it = it.nextItemInFocusChain(true)) {
			if (!first) first = it
			if (within && !inside(it, within)) continue
			const b = box(it)
			// how much further its middle is that way, how far apart they are, and how far aside it lies
			const ahead = sign * (flat ? b.l + b.r - a.l - a.r : b.t + b.b - a.t - a.b) / 2
			const aside = flat ? Math.max(0, b.t - a.b + 1, a.t - b.b + 1) : Math.max(0, b.l - a.r, a.l - b.r)
			const holds = b.l <= a.l && b.r >= a.r && b.t <= a.t && b.b >= a.b          // the line a button lies in comes after its neighbours
			const held = !flat && sign > 0 && b.t - a.t > 24 && inside(it, from)        // down goes into a card that has more rows, from the first on
			if (held) { const cost = (b.t - a.t + b.l - a.l) * 0.001 - 1000; if (cost < least) { least = cost; best = it } continue }
			if ((ahead < 4 && !(holds && sign < 0)) || (flat && aside > 0)) continue
			const gap = holds ? flat ? a.l - b.l : a.t - b.t : flat ? Math.max(0, sign > 0 ? b.l - a.r : a.l - b.r) : Math.max(0, sign > 0 ? b.t - a.b : a.t - b.b)
			const cost = gap + aside * lean + Math.abs(b.l - a.l) * 0.01 - (flat ? 0 : Math.min(40, b.b - b.t) * 0.02)
			if (cost < least) { least = cost; best = it }
		}
		return best
	}
}
