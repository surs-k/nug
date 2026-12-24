// The pointer in the sky: which star it is near, and the linking. Hold and draw, or tap
// from star to star. After a few links, or with the whole figure, it is done.

import QtQuick
import qs.core

MouseArea {
	id: root
	property var figures: []               // from Sky.place: those you can link
	property var draft: null               // or the loose stars, while you draw a figure of your own
	property Item trace: null
	property string near: ""               // the figure under the pointer
	property int star: -1                  // and its star
	property var game: null                // the figure being linked
	property var path: []                  // its stars, in the order you took them
	property var made: []                  // and the links
	property bool held: false
	property bool tapping: false
	readonly property bool linking: held || tapping
	property bool choosing: false          // a click anywhere on a figure takes the whole figure, no linking
	property bool pointed: false           // something else to click on, such as a name
	property point last
	property point from
	signal linked(string id, int star)                       // one more star has the light
	signal complete(string id, var path, var made)
	signal beside(real x, real y)                            // a click on nothing
	signal asked(string id, real x, real y)                  // the right button

	anchors.fill: parent
	hoverEnabled: true
	preventStealing: true
	acceptedButtons: Qt.LeftButton | Qt.RightButton
	cursorShape: held && Math.hypot(last.x - from.x, last.y - from.y) > 6 ? Qt.BlankCursor : star >= 0 || linking || pointed || choosing && near !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor

	// ---- finding ----------------------------------------------------------------------
	function starAt(fig, x, y, room) {
		let best = -1, least = room
		fig.stars.forEach((s, i) => { const d = Math.hypot(s.x - x, s.y - y); if (d < (room > 60 ? least : Math.min(least, Math.max(s.reach, 22)))) { least = d; best = i } })
		return best
	}
	function look(x, y) {
		if (draft) { near = "draft"; star = starAt(draft, x, y, 40); return }
		let id = "", least = near !== "" ? 64 : 48
		for (const f of figures) {
			const b = f.box
			if (x < b.x - 70 || y < b.y - 70 || x > b.x + b.w + 70 || y > b.y + b.h + 70) continue
			const d = x > b.x && y > b.y && x < b.x + b.w && y < b.y + b.h + 46 ? 20 : Sky.away(x, y, f)
			if (d < least) { least = d; id = f.id }
		}
		const f = figures.find(f => f.id === id)
		star = f ? starAt(f, x, y, 40) : -1
		near = id
	}
	// the sky came to the pointer, not the pointer to a star: it has to move first
	property bool wait: false
	property point stood: Qt.point(-1, -1)
	function settle() { forget(); wait = true; stood = Qt.point(-1, -1) }
	function moved(x, y) {
		if (wait && stood.x < 0) stood = Qt.point(x, y)
		if (wait && Math.hypot(x - stood.x, y - stood.y) > 5) wait = false
		return !wait
	}
	function forget() { near = ""; star = -1 }

	// ---- linking ------------------------------------------------------------------------
	function has(a, b) { return made.some(m => (m[0] === a && m[1] === b) || (m[0] === b && m[1] === a)) }
	function can(i) {
		const now = path[path.length - 1]
		if (i === now || has(now, i)) return false
		return !!draft || !path.includes(i) || game.links.some(l => (l[0] === now && l[1] === i) || (l[1] === now && l[0] === i))
	}
	function need() { return draft ? Infinity : Math.min(Sky.links, game.links.length, game.stars.length - 1) }          // with every star lit there is nothing left to ask
	function begin(fig, i, x, y) {
		game = fig; path = [i]; if (!draft) made = []
		trace.begin(fig.stars[i], x, y, !!draft)
		linked(fig.id, i)
		tired.stop()
	}
	function link(i) {
		const now = path[path.length - 1], g = game
		made = made.concat([[now, i]])
		path = path.concat([i])
		trace.link(g.stars[now], g.stars[i])
		linked(g.id, i)
		if (tapping) tired.restart()
		if (made.length < need()) return true
		held = tapping = false
		trace.snap = null
		game = null
		near = g.id; star = -1
		complete(g.id, path, made)
		return false
	}
	function letGo() {
		held = tapping = false
		tired.stop()
		trace.snap = null
		game = null; path = []
		if (draft) { trace.rest(); return }          // what you drew stays
		made = []
		trace.release()
	}
	// a quick hand jumps far from one report to the next: every star it swept over counts
	function sweep(x, y) {
		const a = { x: last.x, y: last.y }, b = { x: x, y: y }, long = Math.hypot(b.x - a.x, b.y - a.y)
		const met = game.stars.map((s, i) => [i, Sky.beside(s.x, s.y, a, b), long < 1 ? 0 : ((s.x - a.x) * (b.x - a.x) + (s.y - a.y) * (b.y - a.y)) / long, s.reach]).filter(m => m[1] <= m[3]).sort((p, q) => p[2] - q[2])
		for (const m of met) if (can(m[0]) && !link(m[0])) return
	}
	Timer { id: tired; interval: 9000; onTriggered: root.letGo() }

	onExited: if (!linking) forget()
	onPositionChanged: e => {
		if (held) {
			trace.handX = e.x; trace.handY = e.y
			sweep(e.x, e.y)
		} else if (tapping) {
			trace.handX = e.x; trace.handY = e.y
			const i = starAt(game, e.x, e.y, 44)
			star = i >= 0 && can(i) ? i : -1
			trace.snap = star >= 0 ? game.stars[star] : null
			tired.restart()
		} else if (moved(e.x, e.y)) look(e.x, e.y)
		last = Qt.point(e.x, e.y)
	}
	onPressed: e => {
		last = from = Qt.point(e.x, e.y)
		wait = false
		if (e.button === Qt.RightButton) { if (linking) letGo(); look(e.x, e.y); asked(near, e.x, e.y); return }
		if (tapping) {
			const i = starAt(game, e.x, e.y, 44)
			if (i >= 0 && can(i)) link(i); else if (i < 0) letGo()
			return
		}
		look(e.x, e.y)
		if (choosing && near !== "") { asked(near, e.x, e.y); return }
		if (star < 0) { beside(e.x, e.y); return }
		held = true
		begin(draft ?? figures.find(f => f.id === near), star, e.x, e.y)
	}
	onReleased: e => {
		if (!held) return
		if (path.length === 1 && Math.hypot(e.x - from.x, e.y - from.y) < 14) { held = false; tapping = true; tired.restart() }
		else if (draft) { held = false; game = null; path = []; trace.rest() }
		else letGo()
	}
	onCanceled: if (held) letGo()
}
