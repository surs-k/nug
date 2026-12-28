// The stars of one screen. At rest this window lies on the wallpaper, under every
// window, and nothing in it moves. Called by its key it comes over the windows, which
// sink into the dark, and goes back under them when the last light is gone.

import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core
import qs.parts

PanelWindow {
	id: win
	required property var modelData
	readonly property bool up: Sky.called && Sky.screen === modelData
	property bool over: false              // it lies over the windows: from the call until the last light is gone
	readonly property bool alone: (Hyprland.monitorFor(modelData)?.activeWorkspace?.toplevels.values.length ?? 0) === 0
	readonly property bool map: up && Sky.map
	readonly property bool drawing: up && Sky.drawing
	readonly property bool asking: up && (Sky.card !== "" || Sky.menu.x >= 0)
	readonly property var geo: Sky.place(Sky.list, width, height)
	readonly property var figures: Sky.list.map(f => geo[f.id]).filter(g => g)
	readonly property var worn: [figures, Sky.stars, Hyprland.monitorFor(modelData)?.scale]
	onWornChanged: Sky.tell(modelData.name, figures, width, height, Hyprland.monitorFor(modelData)?.scale ?? 1)
	Connections {
		target: Sky
		function onShow(id, whole) { if (Sky.screen !== win.modelData || !win.up) return; if (whole) win.open(id === "" ? win.first() : id); else win.chosen = win.first() }
	}

	screen: modelData
	anchors { top: true; bottom: true; left: true; right: true }
	exclusionMode: ExclusionMode.Ignore
	color: "transparent"
	WlrLayershell.namespace: "dream-sky"
	WlrLayershell.layer: over ? WlrLayer.Overlay : WlrLayer.Bottom
	// on an empty desktop the arrows and Enter work too; beside windows it never takes their keyboard
	WlrLayershell.keyboardFocus: up || typing.running ? WlrKeyboardFocus.Exclusive : (alone || hand.tapping) && !over && Ui.open === "" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
	mask: over && !up && !alone ? nothing : null
	Region { id: nothing }

	// ---- coming and going -----------------------------------------------------------------
	property real dark: 0                  // the windows sink
	property real shown: 0                 // the stars come forward
	property bool covered: false           // there were windows when it was called
	Component.onCompleted: { shown = 0; dawn.duration = Look.slow; dawn.restart() }
	onUpChanged: {
		if (up) {
			drop.stop(); dusk.stop()
			covered = !alone
			over = true
			hand.letGo(); hand.settle()
			chosen = ""
			hold.restart(); young.restart()
			if (covered) { if (dark === 0) shown = 0; dawn.duration = 200 * Look.pace; dawn.restart() }
			keys.forceActiveFocus()
		} else {
			grab.active = false; hold.stop()
			chosen = ""
			if (hand.linking) hand.letGo()
			dusk.lead = bright === "" ? 0 : 170 * Look.pace
			dusk.restart()
			if (bright === "") drop.restart()
		}
	}
	readonly property bool veiled: up && covered
	NumberAnimation { id: dawn; target: win; property: "shown"; to: 1; easing.type: Easing.OutCubic }
	onVeiledChanged: if (veiled) sink.restart()
	NumberAnimation { id: sink; target: win; property: "dark"; to: 1; duration: 180 * Look.pace; easing.type: Easing.OutCubic }
	SequentialAnimation {
		id: dusk
		property real lead: 0
		PauseAnimation { duration: dusk.lead }
		ParallelAnimation {
			NumberAnimation { target: win; property: "dark"; to: 0; duration: 170 * Look.pace; easing.type: Easing.InOutSine }
			NumberAnimation { target: win; property: "shown"; to: win.covered ? 0 : 1; duration: 150 * Look.pace; easing.type: Easing.InOutSine }
		}
	}
	Timer { id: drop; interval: 200 * Look.pace; onTriggered: { win.over = false; win.dark = 0; if (win.shown < 1) { dawn.duration = Look.settle; dawn.restart() } } }
	// a click on another screen or on the time closes it. On a busy computer Hyprland lets go
	// of the grab because the keyboard is not here yet: then it is asked for once more
	HyprlandFocusGrab { id: grab; windows: [win]; onCleared: if (win.up) { if (young.running) hold.restart(); else Sky.close() } }
	Timer { id: young; interval: 600 }
	Timer { id: hold; interval: 60; onTriggered: grab.active = win.up }

	// ---- which figure shows itself: the one you started, or the arrows chose ------------------------------------------------------------
	property string chosen: ""             // by the keyboard
	property string bright: ""             // linked just now, still glowing
	function item(id) { for (let i = 0; i < sky.count; i++) if (sky.itemAt(i)?.modelData === id) return sky.itemAt(i); return null }
	// the first one is always the same, so Super and Enter always do the same
	function first() { return geo.canisminor ? "canisminor" : figures.length ? figures.map(f => [Math.hypot(f.box.x + f.box.w / 2 - width / 2, f.box.y + f.box.h / 2 - height / 2), f.id]).sort((a, b) => a[0] - b[0])[0][1] : "" }
	function step(dx, dy) {
		const now = geo[chosen]
		if (!now) { chosen = first(); return }
		const mid = f => [f.box.x + f.box.w / 2, f.box.y + f.box.h / 2], a = mid(now)
		let best = "", least = Infinity
		for (const f of figures) {
			const b = mid(f), ahead = (b[0] - a[0]) * dx + (b[1] - a[1]) * dy, aside = Math.abs((b[0] - a[0]) * dy) + Math.abs((b[1] - a[1]) * dx)
			if (f.id === now.id || ahead < 20 || aside > ahead * 2.2) continue
			if (ahead + aside * 1.8 < least) { least = ahead + aside * 1.8; best = f.id }
		}
		if (best) { hand.forget(); chosen = best }
	}

	// ---- it is linked --------------------------------------------------------------------------
	// Programs start at once, so they are there about when the glow goes; the island opens
	// after the light has run through.
	function open(id, path, made) {
		const f = Sky.find(id), it = item(id), does = f?.does ?? ""
		if (!it) return
		bright = id
		hand.forget()
		const ms = it.finish(path ?? [], made ?? [])
		trace.yield()
		if (!does.startsWith("open ")) Sky.send(modelData, geo[id])
		if (/^(open|do) /.test(does)) { after.does = does; after.interval = Math.max(1, ms * 0.8 + 60 * Look.pace); after.restart() }
		else Sky.perform(does, modelData)
		if (up) Sky.close()
	}
	Timer { id: after; property string does; onTriggered: Sky.perform(does, win.modelData) }

	// ---- the keyboard ----------------------------------------------------------------------------
	Item {
		id: keys
		anchors.fill: parent
		focus: true
		Keys.onPressed: e => {
			const way = { [Qt.Key_Left]: [-1, 0], [Qt.Key_Right]: [1, 0], [Qt.Key_Up]: [0, -1], [Qt.Key_Down]: [0, 1] }[e.key]
			if (e.key === Qt.Key_Escape) { if (hand.linking) hand.letGo(); else if (win.up) Sky.close(); else win.chosen = "" }
			else if (win.drawing) { if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) win.drawn(); else return }
			else if (way) win.step(way[0], way[1])
			else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (win.chosen) win.pick(win.chosen) }
			else if (e.key === Qt.Key_Menu && win.chosen) win.ask(win.chosen)
			else if (win.map && e.key === Qt.Key_Tab) win.allKeys()
			else if (e.text.length > 0 && e.text.charCodeAt(0) > 32 && !(e.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
				Ui.letters += e.text                    // a word: the launcher goes on with it
				typing.restart()
				if (Ui.open !== "Launcher") Ui.show("Launcher", "", win.modelData)
			} else return
			e.accepted = true
		}
	}
	function pick(id) { if (Sky.changing) ask(id); else open(id) }
	Timer { id: typing; interval: 160 }     // the keyboard stays here until the launcher has it, so no letter is lost
	function allKeys() { Sky.close(); Ui.show("AllKeys", "", modelData) }
	function ask(id) { if (!up) Sky.call(modelData); Sky.map = false; Sky.menu = Qt.point(-1, -1); Sky.card = id }

	// ---- a figure of your own ------------------------------------------------------------------------
	readonly property var loose: drawing ? Sky.loose(geo, width, height) : null
	onDrawingChanged: { hand.made = []; hand.path = []; if (drawing) { trace.clear(); chosen = ""; keys.forceActiveFocus() } else trace.yield() }
	function drawn() { if (hand.made.length > 0) { hand.letGo(); Sky.card = "draft" } }
	readonly property var draft: {
		if (!loose || hand.made.length === 0) return null
		const used = [...new Set(hand.made.reduce((l, m) => l.concat(m), []))], xs = used.map(i => loose.stars[i].x), ys = used.map(i => loose.stars[i].y)
		return { used: used, box: { x: Math.min(...xs), y: Math.min(...ys), w: Math.max(...xs) - Math.min(...xs), h: Math.max(...ys) - Math.min(...ys) } }
	}
	function enough() { if (Sky.card === "draft") Sky.card = ""; else Sky.close() }        // the drawing is not lost
	function give(id, does) {
		if (id !== "draft") { Sky.give(id, does); Sky.close(); Qt.callLater(() => win.glow(id)); return }
		const d = draft, made = hand.made, round = (v, n) => Math.round(v * n) / n
		if (!d) return
		const its = d.used.map(i => loose.stars[i])
		const own = Sky.add({ do: does, w: width, h: height, stars: its.map(s => [round(s.x / width, 1e4), round(s.y / height, 1e4), round(s.mag - 0.9, 10), s.kind]), links: made.map(m => m.map(i => d.used.indexOf(i))) })
		Sky.close()
		Qt.callLater(() => win.glow(own))
	}
	function glow(id) { const it = item(id); if (it) { bright = id; it.finish([], []) } }

	// ---- drawing ---------------------------------------------------------------------------------------
	// the same picture as the wallpaper, so the sky you know comes over the windows
	Item {
		anchors.fill: parent
		visible: win.dark > 0
		opacity: win.dark
		Rectangle { anchors.fill: parent; color: Look.base; opacity: 0.90 }
		Image {
			id: picture
			anchors.fill: parent
			source: win.dark > 0 || keep.running ? Papers.url(Look.wallpaper.slice(7)) : ""
			sourceSize.height: Math.min(1080, win.height)
			fillMode: Image.PreserveAspectCrop
			asynchronous: true
			opacity: status === Image.Ready ? 0.94 : 0
			Behavior on opacity { NumberAnimation { duration: 160 * Look.pace } }
		}
	}
	// called on an empty desktop there is nothing to come back: under the new window at once
	onAloneChanged: if (!alone && over && !up && !covered) { drop.stop(); over = false }
	Timer { id: keep; interval: 45000 }     // called again soon, it is there at once
	onOverChanged: if (!over && covered) keep.restart()

	Item {
		id: field
		anchors.fill: parent
		scale: win.covered && win.over ? 1.035 - 0.035 * win.shown : 1

		Loader { anchors.fill: parent; active: win.map || opacity > 0; opacity: win.map ? 1 : 0; sourceComponent: Chart {} Behavior on opacity { NumberAnimation { duration: Look.ease } } }
		Meteor { id: meteor; anchors.fill: parent; Connections { target: Sky; function onFell(screen) { if (screen === win.modelData) meteor.fall() } } }
		Trace { id: trace; anchors.fill: parent }
		Repeater {
			id: sky
			model: Sky.ids === "" ? [] : Sky.ids.split(" ")
			Figure {
				required property string modelData
				readonly property bool mine: win.chosen === modelData || (hand.game !== null && hand.game.id === modelData)
				anchors.fill: parent
				geo: win.geo[modelData] ?? null
				who: Sky.find(modelData)
				near: hand.near === modelData && !win.asking ? hand.star : -1
				taken: hand.game !== null && hand.game.id === modelData ? hand.path : []
				lit: win.map || Sky.card === modelData && win.up || (mine && !win.asking && win.bright === "")
				map: win.map
				named: hand.name === modelData
				strength: win.shown * (win.drawing ? 0.35 : hand.linking && !mine ? 0.7 : 1)
				Behavior on strength { enabled: !dawn.running && !dusk.running; NumberAnimation { duration: Look.ease } }
				onDone: { if (win.bright === modelData) win.bright = ""; if (!win.up && win.over) drop.restart() }
			}
		}
		Repeater {
			id: bits
			model: win.loose?.stars.length ?? 0
			Star {
				id: bit
				required property int index
				star: win.loose?.stars[index] ?? { x: 0, y: 0, size: 0, kind: 0, dim: 0 }
				glow: hand.star === index || Sky.card === "draft" && win.draft?.used.includes(index) ? 1 : hand.path.includes(index) || win.draft?.used.includes(index) ? 0.5 : 0.16
				opacity: 0
				Component.onCompleted: opacity = 1
				Behavior on opacity { NumberAnimation { duration: Look.slow } }
			}
		}
	}

	Hand {
		id: hand
		property string name: ""             // the figure whose name the pointer is on
		enabled: !win.asking
		pointed: name !== ""
		choosing: Sky.changing
		figures: win.figures
		draft: win.loose
		trace: trace
		onPositionChanged: e => names(e.x, e.y)
		function names(x, y) {
			const on = win.figures.find(f => { const l = win.item(f.id)?.label; return l && x > l.x - 10 && x < l.x + l.width + 10 && y > l.y - 8 && y < l.y + l.height + 8 })
			name = win.map && !linking && on ? on.id : ""
			if (name !== "" && near === "") near = name
		}
		onLinked: (id, i) => { if (id === "draft") bits.itemAt(i)?.ping(); else win.item(id)?.ping(i) }
		onComplete: (id, path, made) => win.open(id, path, made)
		onBeside: (x, y) => { names(x, y); if (name !== "") win.pick(name); else if (win.up && !win.drawing) Sky.close(); else win.chosen = "" }
		onAsked: (id, x, y) => {
			if (win.drawing) return
			if (id !== "") win.ask(id)
			else { if (!win.up) Sky.call(win.modelData); Sky.map = false; win.chosen = ""; Sky.menu = Qt.point(x, y) }
		}
	}

	Foot { changing: Sky.changing; onChange: Sky.changing = true; visible: opacity > 0; opacity: win.map || win.drawing && Sky.card === "" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Look.ease } } drawing: win.drawing; ready: hand.made.length > 0; onKeys: win.allKeys(); onFinished: win.drawn(); onStopped: Sky.close() }
	// a click beside the card
	MouseArea { anchors.fill: parent; visible: win.asking; acceptedButtons: Qt.LeftButton | Qt.RightButton; onPressed: win.enough() }
	Loader {
		active: win.up && Sky.card !== ""
		anchors.fill: parent
		focus: active
		sourceComponent: Card { which: Sky.card; box: Sky.card === "draft" ? win.draft?.box ?? null : win.geo[Sky.card]?.box ?? null; onGiven: does => win.give(Sky.card, does); onEnded: win.enough() }
	}
	Loader {
		active: win.up && Sky.menu.x >= 0
		anchors.fill: parent
		focus: active
		sourceComponent: SkyMenu { at: Sky.menu; onDraw: { Sky.menu = Qt.point(-1, -1); Sky.drawing = true } onChange: { Sky.menu = Qt.point(-1, -1); Sky.changing = Sky.map = true; keys.forceActiveFocus() } onMap: { Sky.menu = Qt.point(-1, -1); Sky.map = true; keys.forceActiveFocus() } onLooks: { Sky.close(); Ui.show("Looks", "", win.modelData) } }
	}
	onAskingChanged: if (!asking && up) keys.forceActiveFocus()
	Tip { within: win.contentItem }
}
