// One constellation: its stars, and once you start it its lines. What it opens is
// written beside it on the star map only.
// The lines grow out of the star you are at. Once it is linked, light runs through
// what is left, the figure blooms once, and the light goes.

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	property var geo: null                 // from Sky.place
	property var who: null                 // from Sky.list
	property bool lit: false               // its lines
	property bool map: false               // with its name, what it opens and the key
	property int near: -1                  // the star under the pointer
	property bool named: false             // the pointer is on its name
	property real strength: 1              // fades with the rest of the sky, but not while it blooms
	property var taken: []                 // the stars you have linked so far, for the rings of a star chart
	readonly property bool blooming: play.running
	signal done()

	readonly property var stars: geo?.stars ?? []
	readonly property var links: geo?.links ?? []
	opacity: blooming ? Math.max(strength, ebb ? Math.min(1, bloom * 2.2) : 1) : strength

	// ---- how light runs through it -------------------------------------------------------
	// from: stars that have the light already; had: links that are drawn. For every link and
	// star it says when, 0 to 1, the light comes there
	function plan(from, had) {
		const far = stars.map((_, i) => from.includes(i) ? 0 : Infinity), size = links.map(([a, b]) => Math.hypot(stars[a].x - stars[b].x, stars[a].y - stars[b].y))
		const spread = () => { for (let n = 0; n < stars.length; n++) links.forEach(([a, b], i) => { far[a] = Math.min(far[a], far[b] + size[i]); far[b] = Math.min(far[b], far[a] + size[i]) }) }
		spread()
		for (let n = 0; n < stars.length && far.includes(Infinity); n++) {          // a stroke that hangs together with nothing begins at its nearest star
			let at = -1, least = Infinity
			far.forEach((f, i) => { if (f === Infinity) far.forEach((g, j) => { const d = Math.hypot(stars[i].x - stars[j].x, stars[i].y - stars[j].y); if (g < Infinity && d < least) { least = d; at = i } }) })
			if (at < 0) { far[0] = 0 } else far[at] = least * 0.4
			spread()
		}
		const is = (a, b) => had.some(h => (h[0] === a && h[1] === b) || (h[0] === b && h[1] === a))
		const end = Math.max(1, ...links.map(([a, b], i) => is(a, b) ? 0 : Math.min(far[a], far[b]) + size[i]))
		return {
			links: links.map(([a, b], i) => { const t = Math.min(far[a], far[b]) / end; return is(a, b) ? { from: a, to: b, t0: -1, t1: 0 } : far[a] <= far[b] ? { from: a, to: b, t0: t, t1: t + size[i] / end } : { from: b, to: a, t0: t, t1: t + size[i] / end } }),
			stars: far.map(f => Math.min(0.98, f / end)), left: links.filter(([a, b]) => !is(a, b)).length
		}
	}

	// ---- shown ------------------------------------------------------------------------------
	readonly property real aim: lit ? 1 : 0
	property real show: aim
	Behavior on show { NumberAnimation { duration: root.aim > root.show ? 220 * Look.pace : 300 * Look.pace; easing.type: Easing.OutCubic } }
	property var way: null
	property real grown: 0
	onAimChanged: if (aim > 0 && show < 0.02) { way = plan([near >= 0 ? near : Math.max(0, stars.reduce((b, s, i) => s.mag < stars[b].mag ? i : b, 0))], []); if (Look.pace === 0) grown = 1; else grow.restart() }
	Component.onCompleted: if (aim > 0) { way = plan([0], []); grown = 1 }
	NumberAnimation { id: grow; target: root; property: "grown"; from: 0; to: 1; duration: 420 * Look.pace; easing.type: Easing.OutCubic }

	// ---- linked -------------------------------------------------------------------------------
	property var light: null
	property real run: 0
	property real bloom: 0
	property bool ebb: false               // the bloom is past its brightest
	// answers how long the light needs until everything is lit
	function finish(from, had) {
		light = plan(from.length ? from : [0], had)
		const ms = light.left === 0 ? 1 : Math.min(from.length ? 300 : 380, 120 + 45 * light.left) * Look.pace
		running.duration = Math.max(1, ms)
		run = 0; bloom = 0; ebb = false
		play.restart()
		return ms
	}
	SequentialAnimation {
		id: play
		NumberAnimation { id: running; target: root; property: "run"; from: 0; to: 1; easing.type: Easing.InOutSine }
		NumberAnimation { target: root; property: "bloom"; from: 0; to: 1; duration: 120 * Look.pace; easing.type: Easing.OutQuad }
		ScriptAction { script: root.ebb = true }
		NumberAnimation { target: root; property: "bloom"; to: 0; duration: 680 * Look.pace; easing.type: Easing.InOutSine }
		ScriptAction { script: { root.run = 0; root.light = null; root.done() } }
	}

	// ---- lines ----------------------------------------------------------------------------------
	component Line: Item {
		id: line
		required property int index
		property var ways: null
		property real t: 0
		readonly property var w: ways?.links[index] ?? null
		readonly property var a: w ? root.stars[w.from] ?? null : null
		readonly property var b: w ? root.stars[w.to] ?? null : null
		readonly property real part: !w ? 0 : w.t0 < 0 ? 1 : Math.max(0, Math.min(1, (t - w.t0) / Math.max(0.01, w.t1 - w.t0)))
		readonly property real dx: a && b ? b.x - a.x : 0
		readonly property real dy: a && b ? b.y - a.y : 0
		readonly property real full: Math.hypot(dx, dy)
		readonly property real gap: Sky.line === "chart" ? Math.min(12, full * 0.3) : Math.min(9, full * 0.2)
		x: a ? a.x + dx / Math.max(1, full) * gap : 0
		y: a ? a.y + dy / Math.max(1, full) * gap : 0
		width: Math.max(0, (full - 2 * gap) * part)
		visible: part > 0
		transformOrigin: Item.TopLeft
		rotation: Math.atan2(dy, dx) * 180 / Math.PI
	}
	Repeater {
		model: root.show > 0 && root.way ? root.links.length : 0
		Line {
			ways: root.way
			t: root.grown
			opacity: root.show * (root.map ? 0.5 : 0.62)
			Loader { active: Sky.line !== "thread"; width: parent.width; sourceComponent: Strip { way: Sky.line; turn: parent.parent.index } }
			Rectangle {
				visible: Sky.line === "thread"
				y: -height / 2; width: parent.width; height: 1.2
				antialiasing: true
				gradient: Gradient {
					orientation: Gradient.Horizontal
					GradientStop { position: 0; color: Look.fade(Look.accentText, 0.25) }
					GradientStop { position: 0.16; color: Look.accentText }
					GradientStop { position: 0.84; color: Look.accentText }
					GradientStop { position: 1; color: Look.fade(Look.accentText, 0.25) }
				}
			}
		}
	}
	Repeater {
		model: root.light ? root.links.length : 0
		Line {
			id: beam
			ways: root.light
			t: root.run
			opacity: root.ebb ? Math.min(0.92, root.bloom * 1.5) : 0.92
			Loader { active: Sky.line !== "thread"; width: parent.width; sourceComponent: Strip { way: Sky.line; turn: beam.index; loose: root.ebb || root.bloom > 0 ? 0 : 0.5; Behavior on loose { NumberAnimation { duration: 260 * Look.pace; easing.type: Easing.OutCubic } } } }
			Image { x: -4; y: -height / 2; width: parent.width + 8; height: 24; source: "beam.png"; visible: Sky.line === "thread" }
			Image { x: -4; y: -height / 2; width: parent.width + 8; height: 40; source: "beam.png"; opacity: root.bloom * 0.7; visible: opacity > 0 && Sky.line === "thread" }
			Image { x: parent.width - width / 2; y: -height / 2; width: 44; height: 44; source: "halo.png"; visible: Sky.line !== "chart" && beam.part > 0 && beam.part < 1 && beam.w.t0 >= 0 }          // the light's head
		}
	}
	Repeater {
		model: root.stars.length
		Star {
			id: star
			required property int index
			star: root.stars[index] ?? { x: 0, y: 0, size: 0, kind: 0, dim: 0 }
			glow: root.near === index ? 1 : root.lit && !root.map ? 0.22 : 0
			light: hot ? 0.35 * (root.ebb ? Math.min(1, root.bloom * 2) : 1) + 0.65 * root.bloom : 0
			ringed: Sky.line !== "chart" ? 0 : hot ? (root.ebb ? Math.min(1, root.bloom * 1.6) : 1) : root.taken.includes(index) ? 1 : root.lit ? root.show * (root.map ? 0.5 : 0.62) : 0
			readonly property bool hot: root.light !== null && root.run >= (root.light.stars[index] ?? 1)
			onHotChanged: if (hot && root.light?.stars[index] > 0) ping()
		}
	}
	function ping(i) { for (const c of children) if (c.index === i && c.ping) c.ping() }

	// ---- what it opens -------------------------------------------------------------------------------
	readonly property alias label: words
	Column {
		id: words
		readonly property var b: root.geo?.box ?? { x: 0, y: 0, w: 0, h: 0 }
		readonly property bool above: b.y + b.h + 20 + height > root.height - (root.map ? 56 : 6)      // the line at the bottom of the map keeps its room
		x: Math.round(Math.max(12, Math.min(root.width - width - 12, b.x + b.w / 2 - width / 2)))
		y: Math.round(above ? b.y - height - 18 : b.y + b.h + 18)
		spacing: 3
		opacity: root.map ? root.show : 0
		visible: opacity > 0.01
		Behavior on opacity { NumberAnimation { duration: Look.ease } }
		Label {
			anchors.horizontalCenter: parent.horizontalCenter
			visible: root.map && !!root.who && !root.who.own
			text: (root.who?.name ?? "").toUpperCase()
			color: Look.text2
			font { pixelSize: Look.small; letterSpacing: 2.4 }
		}
		Row {
			anchors.horizontalCenter: parent.horizontalCenter
			spacing: 8
			Label { text: root.who ? Sky.word(root.who.does) : ""; color: root.named ? Look.accentText : Look.text; font { pixelSize: root.map ? Look.normal : Look.bar; weight: Font.Medium } }
			Label { anchors.verticalCenter: parent.verticalCenter; visible: root.map && text !== ""; text: root.map && root.who ? Sky.key(root.who.does) : ""; color: Look.text2; font.pixelSize: Look.small }
		}
	}
}
