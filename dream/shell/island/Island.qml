// The island: the time in the middle of the screen's edge, and everything that
// grows out of it. What it shows is a "view", one file in this folder. A view
// says how big it wants to be; the island glides to that size while the old
// view fades out and the new one comes in.
//
// Your own view: put MyThing.qml in ~/.config/dream/island/ and open it with
//   dream open MyThing        or give it a key in Settings, Keys.
// A view is an Item with these, all but the first two optional:
//   required property var island     this window: restTall, most, tallest, modelData (the screen)
//   implicitWidth, implicitHeight   how big it wants to be, its own margins included
//   property bool time, dates       show the time line at the top, and the date beside it
//   property bool firm              a click elsewhere does not close it
//   function back()                 Escape: do something and return true, or it closes
// At rest it shows Rest.qml, which also has what you see when you rest on it.

import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core
import qs.parts

PanelWindow {
	id: win

	required property var modelData
	readonly property bool atTop: Settings.island.side !== "bottom"
	readonly property int restTall: Math.round(Settings.island.height * Math.max(1, Look.k))
	readonly property bool joined: Settings.island.shape === "edge"        // it grows out of the screen's edge
	readonly property int edge: joined ? 0 : Settings.island.gap           // how far it stands from that
	readonly property int around: 36                         // room for the shadow and the small labels
	readonly property int most: win.implicitWidth - around   // the widest a view may be
	readonly property int tallest: win.implicitHeight - edge - around

	// ---- what to show -------------------------------------------------------
	readonly property bool mine: Ui.screen === modelData
	readonly property string asked: mine ? Ui.open || Ui.flash || Ui.notice : ""
	readonly property bool counting: asked === "Space"       // you changed workspace: Rest.qml shows their numbers for a moment
	readonly property string view: asked === "" || asked === "Space" ? "Rest" : asked
	readonly property bool used: mine && Ui.open !== ""
	readonly property bool big: tall.goal > restTall + 16
	property bool peek: false                                // the pointer rests on it
	// a look can ask for an empty desktop: then it waits above the edge until you need it
	readonly property bool empty: (Hyprland.monitorFor(modelData)?.activeWorkspace?.toplevels.values.length ?? 0) === 0
	readonly property bool gone: Look.bare && empty && view === "Rest" && !peek && !counting && !(now?.matters ?? false)
	// only the time, with nothing behind it: it stands a little higher, and the windows with it
	readonly property bool alone: Settings.island.shape === "bare"
	readonly property bool plain: alone && view === "Rest" && !peek && !counting
	readonly property Item now: slots.front.item

	screen: modelData
	color: "transparent"
	anchors { top: win.atTop; bottom: !win.atTop }
	implicitWidth: Math.min(1240, screen.width)
	implicitHeight: Math.min(920, screen.height - 24)
	// windows begin right under it while it shows only the time; what it unfolds lies over them
	exclusiveZone: Settings.island.overWindows ? 0 : (alone ? restTall : edge + restTall + 2) - (Settings.windows.gap ?? Look.l.gap)

	WlrLayershell.namespace: "dream-island"
	WlrLayershell.layer: asked ? WlrLayer.Overlay : WlrLayer.Top
	// Under a window that fills the screen Hyprland gives it no more frames, and without one it
	// cannot come forward. So there it goes away for a moment, and comes back on top
	readonly property bool under: Hyprland.monitorFor(modelData)?.activeWorkspace?.toplevels.values.some(t => t.wayland?.fullscreen) ?? false
	readonly property bool forward: asked !== ""
	onForwardChanged: if (forward && under) { visible = false; anew.restart() }
	Timer { id: anew; interval: 1; onTriggered: win.visible = true }
	WlrLayershell.keyboardFocus: used ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
	BackgroundEffect.blurRegion: Look.glass ? glass : null
	mask: Region { item: touch }

	// never empty and never taken away while it moves: without one, all of the window is
	// blurred for a moment, a dark box round the island. Out of sight it is one point
	Region {
		id: glass
		readonly property rect at: wide.moving || tall.moving || up.moving || off.moving ? win.drawn : Qt.rect(card.x, card.y, card.width, card.height)
		readonly property bool there: !win.plain && (win.atTop ? at.y + at.height >= 1 : at.y <= win.height - 1)
		x: there ? at.x : 0
		y: there ? Math.max(0, Math.round(at.y)) : 0
		width: there ? Math.max(1, at.width) : 1
		height: there ? Math.max(1, Math.min(win.height, Math.round(at.y) + at.height) - Math.max(0, Math.round(at.y))) : 1
		radius: there ? win.rounded(at.height) : 0
		topLeftRadius: win.joined && win.atTop ? 0 : radius
		topRightRadius: topLeftRadius
		bottomLeftRadius: win.joined && !win.atTop ? 0 : radius
		bottomRightRadius: bottomLeftRadius
	}
	// Hyprland hears of this glass before it gets the picture it belongs to. So while the
	// island moves, the glass is the one of the picture before; else it runs ahead, a dark rim
	property rect drawn: Qt.rect(0, 0, 1, 1)
	Connections { target: card.Window.window; function onAfterAnimating() { win.drawn = Qt.rect(card.x, card.y, card.width, card.height) } }
	function rounded(tall) { return Look.round === 0 ? 0 : Math.min(tall / 2, Look.roundPanel) }

	// a click anywhere else closes it. The grab waits until this window has the
	// keyboard, otherwise Hyprland lets go of it at once.
	HyprlandFocusGrab { id: grab; windows: [win]; onCleared: if (win.used) Ui.close() }
	Timer { id: hold; interval: 60; onTriggered: grab.active = win.used && !(win.now?.firm ?? false) }
	onUsedChanged: { peek = false; if (used) hold.restart(); else { hold.stop(); grab.active = false; Hypr.run('hl.dsp.event("island")') } }        // bin/loose waits for it

	// ---- its size -------------------------------------------------------------
	// it opens with a little life, sideways first, and closes calmly, upwards first
	Glide { id: wide; goal: Math.min(win.most, Math.round(win.now?.implicitWidth ?? 80)); time: 0.30; bounce: 0.15; timeBack: 0.28; bounceBack: 0.05 }
	Glide { id: tall; goal: Math.min(win.tallest, Math.round(win.now?.implicitHeight ?? win.restTall)); time: 0.34; bounce: 0.13; timeBack: 0.25; bounceBack: 0.03 }
	Glide { id: off; goal: win.plain ? -1 : win.edge; time: 0.30; bounce: 0.05 }         // from the edge
	Glide { id: up; goal: win.gone ? 1 : 0; time: 0.32; bounce: 0.02; timeBack: 0.34; bounceBack: 0.14; near: 0.002 }

	// a click beside the buttons of a view, or on the time
	MouseArea {
		anchors.fill: touch
		acceptedButtons: Qt.LeftButton | Qt.RightButton
		onClicked: e => { if (win.asked) return; if (e.button === Qt.RightButton) { win.peek = false; Ui.openSettings() } else Ui.show("Home", "", win.modelData) }
		property int turned: 0
		onWheel: e => { turned += e.angleDelta.y; const n = Math.trunc(turned / 120); if (n && !win.used) { turned -= n * 120; Sound.step(n) } }
	}

	RectangularShadow {
		anchors.fill: card
		radius: card.radius
		blur: win.big ? 28 : 10
		offset.y: win.big ? 6 : 2
		color: win.plain ? Look.fade(Look.shadow, 0) : Look.shadow
		visible: color.a > 0
		Behavior on blur { NumberAnimation { duration: Look.ease } }
		Behavior on color { ColorAnimation { duration: Look.ease } }
	}

	// where it joins the edge, its corners run out along it
	component Ear: Shape {
		id: ear
		property bool turned: false
		readonly property real r: win.rounded(win.restTall) * 0.85
		visible: win.joined && r > 0 && !win.gone
		x: turned ? card.x - r : card.x + card.width
		y: win.atTop ? card.y : card.y + card.height - r
		width: r; height: r
		preferredRendererType: Shape.CurveRenderer
		transform: Scale { origin.x: ear.r / 2; origin.y: ear.r / 2; xScale: ear.turned ? -1 : 1; yScale: win.atTop ? 1 : -1 }
		ShapePath {
			strokeWidth: -1
			fillColor: card.color
			startX: 0; startY: 0
			PathLine { x: ear.r; y: 0 }
			PathArc { x: 0; y: ear.r; radiusX: ear.r; radiusY: ear.r; direction: PathArc.Counterclockwise }
			PathLine { x: 0; y: 0 }
		}
	}
	Loader { active: win.joined; sourceComponent: Item { Ear { turned: true } Ear {} } }

	Rectangle {
		id: card
		x: Math.round((parent.width - width) / 2)
		readonly property real hidden: up.value * (height + win.edge + 14)
		y: win.atTop ? off.value - hidden : parent.height - off.value - height + hidden
		width: Math.round(wide.value / 2) * 2
		height: Math.round(tall.value)
		radius: win.rounded(height)
		topLeftRadius: win.joined && win.atTop ? 0 : radius
		topRightRadius: topLeftRadius
		bottomLeftRadius: win.joined && !win.atTop ? 0 : radius
		bottomRightRadius: bottomLeftRadius
		color: win.plain ? Look.fade(Look.pill, 0) : win.big ? Look.panel : Look.pill
		border { width: win.joined ? 0 : 1; color: win.plain ? Look.fade(Look.line, 0) : Look.line }
		clip: true
		Behavior on color { ColorAnimation { duration: Look.ease } }

		// two places for a view, so the old one can fade while the new one comes in
		FocusScope {
			id: slots
			anchors.fill: parent
			focus: true
			layer.enabled: win.plain
			layer.effect: Rim {}
			property View front: a
			readonly property View rear: front === a ? b : a
			View { id: a }
			View { id: b }

			Keys.onEscapePressed: if (!(win.now?.back && win.now.back())) Ui.close()
			Keys.onPressed: e => {
				if (e.key === Qt.Key_Tab || e.key === Qt.Key_Backtab) Ui.keyboard = true
				else Arrows.go(e, slots)
			}
		}
		TimeLine {
			x: Math.round((parent.width - width) / 2)
			height: win.restTall
			visible: opacity > 0
			opacity: win.now?.time ?? false ? 1 : 0
			full: win.now?.dates ?? false
			alone: win.plain
			Behavior on opacity { NumberAnimation { duration: Look.quick } }
		}
	}
	Tip { within: win.contentItem }

	// ---- from one view to the next ----------------------------------------------
	property real turn: 1
	NumberAnimation { id: turning; target: win; property: "turn"; from: 0; to: 1; duration: 240 * Look.pace }

	component View: Loader {
		id: v
		property string name
		readonly property bool on: slots.front === v
		x: Math.round((parent.width - width) / 2)
		// one view makes room for the next at once; closing, it goes along with the island, so that is never an empty box
		opacity: on ? Math.max(0, Math.min(1, (win.turn - 0.2) / 0.5)) : parting * Math.max(0, 1 - win.turn / goes)
		property real parting: 1           // how much of it was to be seen when it had to go
		property real goes: 0.28           // and how much of the turn it has for that
		// it comes out of the time: a hair smaller, and settles
		transformOrigin: Item.Top
		scale: v.on ? 0.95 + 0.05 * v.opacity : 1 - 0.03 * (1 - v.opacity)
		enabled: on
		focus: on
		onOpacityChanged: if (opacity === 0 && !on) { source = ""; name = "" }
		function load(n) {
			name = n
			setSource(Settings.ownView(n) ? "file://" + Settings.dir + "/island/" + n + ".qml" : Qt.resolvedUrl(n + ".qml"), { island: win })
			if (status === Loader.Error) {
				console.warn("this view does not work:", n)
				Qt.callLater(() => { if (Ui.open !== n) return; Ui.close(); Ui.tell("Word", { icon: "error", text: "There is no working view “" + n + "”", more: Settings.ownView(n) ? "dream log says why" : "", tone: "warn" }, 5000) })
			}
		}
	}

	onViewChanged: change()
	Component.onCompleted: { slots.front.load(view); turn = 1 }
	function change() {
		if (slots.front.name === view) return
		const old = slots.front, next = slots.rear
		next.load(view)
		old.parting = old.opacity; old.goes = view === "Rest" ? 0.6 : 0.28
		turning.stop(); turn = 0           // first of all: with the last turn's 1 the old view would be gone at once
		slots.front = next
		if (old.opacity === 0) { old.source = ""; old.name = "" }          // closed before it could be seen: nothing would tell it to go
		next.forceActiveFocus()
		if (Look.pace === 0) turn = 1; else turning.restart()
	}

	// ---- the pointer ----------------------------------------------------------------
	// reaches to the very edge of the screen, so throwing the pointer up is enough
	Item {
		id: touch
		x: win.gone ? Math.round((parent.width - width) / 2) : card.x
		width: win.gone ? 420 : card.width
		height: win.gone ? 3 : card.height + win.edge
		y: win.atTop ? 0 : parent.height - height
	}
	// on the window itself, not on an item above the views: Qt gives the pointer to
	// one item and the ones around it, so the views would never feel it
	HoverHandler { id: over; onHoveredChanged: if (hovered) { go.stop(); come.restart() } else { come.stop(); go.restart() } }
	readonly property bool hovered: over.hovered
	// a picture dropped on the time becomes a wallpaper
	DropArea {
		x: touch.x; y: touch.y; width: touch.width; height: touch.height
		keys: ["text/uri-list"]
		enabled: !win.used
		onEntered: Ui.tell("Word", { icon: "add_photo_alternate", text: "Drop a picture here to add it" }, 60000)      // which files they are is only told at the drop
		onExited: Ui.flash = ""
		onDropped: d => { Ui.flash = ""; const some = Papers.dropped(d); if (some.length) Papers.add(some) }
	}
	Timer { id: come; interval: Settings.island.hoverWait; onTriggered: if (over.hovered && (!win.asked || win.counting) && Settings.island.hover) win.peek = true }
	Timer { id: go; interval: 350; onTriggered: if (!over.hovered) win.peek = false }
}
