pragma Singleton

// Looks at a picture and says what it is made of: how dark it is, the colour of its
// ground, the colour the eye goes to. With that a picture finds the theme it fits,
// or gets a theme of its own. The sums are in hues.js.
// One picture at a time, on a thread of its own; nothing runs in between.

import QtQuick
import Quickshell
import Quickshell.Io
import "hues.js" as Sums

Singleton {
	id: root
	property var waiting: []               // { path, then }
	property string at: ""

	// then(p) gets what was found, or null when the file is no picture
	function look(path, then) {
		waiting = waiting.concat([{ path: path, then: then }])
		if (waiting.length === 1) Qt.callLater(next)
	}
	function next() {
		const path = waiting[0]?.path ?? ""
		if (path === "" || path === at) cut.source = ""             // the same one again would be no change
		at = path
		if (path === "") return
		tried = false
		probe.source = Papers.url(path)
	}
	// a quick small look first: that tells at once when a file is no picture
	Image {
		id: probe
		asynchronous: true
		cache: false
		sourceSize: Qt.size(64, 64)
		onStatusChanged: {
			if (status !== Image.Ready && status !== Image.Error) return
			const good = status === Image.Ready
			late.restart()
			if (good) cut.source = source; else { root.tried = true; root.found([]) }
			source = ""
		}
	}
	// one that is too large to be read whole is made small before
	property bool tried: false
	Process { id: small; onExited: code => { late.restart(); if (code === 0) { cut.source = ""; cut.source = Papers.url(Papers.cache + "/look.png") } else root.found([]) } }
	function found(colours) {
		if (!late.running) return
		late.stop()
		if (!colours.length && !tried) { tried = true; small.exec(["sh", "-c", 'magick -define jpeg:size=512x512 "$1[0]" -thumbnail 256x256 "$2" 2> /dev/null || ffmpeg -v error -y -i "$1" -vf scale=256:-2 -frames:v 1 "$2"', "sh", at, Papers.cache + "/look.png"]); return }
		const it = waiting[0], p = colours.length ? Sums.read(colours) : null
		waiting = waiting.slice(1)
		Qt.callLater(next)
		it.then(p)
	}

	// ---- themes -------------------------------------------------------------------
	function six(c) { const q = Qt.color(c); return "#" + [q.r, q.g, q.b].map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("") }
	// where you can put a picture by hand, and those one finds its way to by itself: a sky draws its own
	readonly property var places: Look.names.map(n => { const l = Look.looks[n]; return { name: n, dark: l.dark, base: six(l.base), accent: six(l.accent) } })
	readonly property var themes: places.filter(t => !Look.looks[t.name].sky)

	// the theme it belongs to, or "" when none is near; near by any means with "anyway"
	function home(p, anyway) { return Sums.fit(p, themes, anyway ? 99 : 1).name }
	// the theme most like this one
	function near(name) {
		const one = themes.find(t => t.name === name), rest = themes.filter(t => t !== one)
		return one ? rest.map(t => ({ name: t.name, far: Sums.far(one, t) + (one.dark === t.dark ? 0 : 9) })).sort((a, b) => a.far - b.far)[0]?.name ?? "" : ""
	}
	// a new one: { name, look }
	function make(p) { const look = Sums.make(p); return { name: Sums.call(p, look, Look.names), look: look } }

	// words to look for them with: "blue", "light", "warm"
	function words(p) { return Sums.words(p) }
	function themeWords(name) { const l = Look.looks[name]; return l ? Sums.themeWords({ dark: l.dark, base: six(l.base), accent: six(l.accent) }) : "" }

	ColorQuantizer {
		id: cut
		depth: 8                           // 256 colours, every one for the same share of the picture
		rescaleSize: 128
		onColorsChanged: if (String(source) !== "") root.found([...colors])
	}
	Timer { id: late; interval: 4000; onTriggered: { start(); root.found([]) } }              // it says nothing when it can't read one
}
