// A row of pictures that turns like a dial. The one in the middle is a little larger
// and has its name under it. Arrows, the wheel, two fingers, a drag or a click on
// another one turn it, and it runs softly into the next notch. A few stand still in the
// middle and only the larger place wanders; many go round and round.
//   Reel { id: dial; face: Component { … }; onTurned: i => …; onKept: … }      dial.fill(names, 2, [])
// A face is an Item with:  property var it; property int index; property real near (1 in the middle)

import QtQuick
import qs.core

Item {
	id: root
	property var items: []
	property int at: 0                     // the one in the middle, or on its way there
	property Component face
	property var starts: []                // true at i: a group begins there, with a little more room before it
	property real wide: 400                // the one in the middle
	property real tall: 225
	property real small: 0.82              // the ones beside it, against that
	property real gap: 16
	property real apart: 20                // and that much more between groups
	property real room: 1180               // the widest it may be
	signal turned(int i)
	signal kept()                          // the middle one was pressed
	signal asked(int i)                    // the right button

	readonly property int count: items.length
	readonly property real least: wide * small
	readonly property real step: (wide + least) / 2 + gap                 // from one middle to the next
	readonly property real whole: wide + (count - 1) * (least + gap) + extra(1, count)
	readonly property bool ring: whole > room + 1
	// as wide as it can be without showing one picture at both ends
	readonly property real best: ring ? Math.min(room, 2 * edge(count / 2)) : Math.max(0, whole)
	readonly property alias turn: dial.value
	readonly property bool moving: dial.moving || held
	property bool held: false              // fingers or the mouse have it
	readonly property bool near: Math.abs(dial.goal - dial.value) < 0.55

	implicitWidth: best
	implicitHeight: tall + 34

	function wrap(i) { return count ? ((i % count) + count) % count : 0 }
	function extra(from, to) { let s = 0; for (let i = from; i < to; i++) if (starts[wrap(i)]) s += apart; return s }
	function size(d) { const x = Math.min(1, Math.abs(d)), k = x * x * (3 - 2 * x); return 1 - (1 - small) * k }
	function edge(d) { const r = d % 1, m = Math.floor(d); return r * step + wide * size(r) / 2 + gap + (m - 1) * (least + gap) }

	// ---- turning -------------------------------------------------------------------------
	Glide { id: dial; time: 0.34; bounce: 0.1; near: 0.0015 }
	function go(i) {                       // the short way round
		if (!count) return
		let d = wrap(i) - wrap(dial.goal)
		if (ring) { if (d > count / 2) d -= count; else if (d < -count / 2) d += count }
		dial.goal = Math.round(dial.goal) + d
	}
	function by(n) { if (count) { dial.goal = ring ? Math.round(dial.goal) + n : Math.max(0, Math.min(count - 1, Math.round(dial.goal) + n)); say() } }
	function to(i) { go(i); say() }
	function say() { const i = wrap(Math.round(dial.goal)); if (i !== at) { at = i; turned(i) } }
	function there() { dial.goal = at; dial.jump(); lay() }                        // at once
	onAtChanged: if (wrap(Math.round(dial.goal)) !== at) go(at)
	// other things in it, with this one in the middle, without a turn
	function fill(list, i, marks) { starts = marks ?? []; items = list; at = i; there() }
	// where the middle of this one is, or will be once it has come to rest
	function middleOf(i) { return ring ? width / 2 : (width - whole) / 2 + i * (least + gap) + extra(1, i + 1) + wide / 2 }

	// two fingers and a drag hold the dial itself; let go, it runs on a little and into a notch
	property real pace: 0                  // notches a second
	property double last: 0
	function pull(by) {
		const now = Date.now(), dt = Math.max(0.004, Math.min(0.1, (now - last) / 1000))
		if (!held) { held = true; pace = 0; dial.anim.running = false; dial.speed = 0 }
		pace = pace * 0.6 + by / dt * 0.4
		last = now
		let v = dial.value + by
		if (!ring) v = Math.max(-0.3, Math.min(count - 0.7, v))
		dial.value = v
		const i = Math.round(v)
		if (wrap(i) !== at && i >= (ring ? -1e9 : 0) && i <= (ring ? 1e9 : count - 1)) { at = wrap(i); turned(at) }
	}
	function letGo() {
		if (!held) return
		held = false
		const run = Date.now() - last > 90 ? 0 : pace
		let i = Math.round(dial.value + Math.max(-3, Math.min(3, run * 0.16)))
		if (!ring) i = Math.max(0, Math.min(count - 1, i))
		dial.speed = Math.max(-14, Math.min(14, run))
		if (Look.pace === 0) { dial.goal = i; dial.jump() } else { dial.goal = i; dial.anim.running = true }
		say()
	}
	WheelHandler {
		property int notch: 0
		acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
		onWheel: e => {
			// a mouse wheel comes in steps of 120, fingers come in any size and say when they begin and end
			const p = e.pixelDelta, turn = e.angleDelta.y || e.angleDelta.x, fine = (p.x !== 0 || p.y !== 0) && !(e.phase === Qt.NoScrollPhase && turn % 120 === 0)
			if (fine) { root.pull(-(Math.abs(p.x) > Math.abs(p.y) ? p.x : p.y) / root.step * 1.4); still.restart() }
			else if (e.phase === Qt.ScrollEnd) { still.stop(); root.letGo() }
			else { notch += turn; const n = Math.trunc(notch / 120); if (n) { notch -= n * 120; root.by(-n) } }
		}
	}
	Timer { id: still; interval: 140; onTriggered: root.letGo() }
	DragHandler {
		id: drag
		target: null
		yAxis.enabled: false
		dragThreshold: 8
		grabPermissions: PointerHandler.CanTakeOverFromItems | PointerHandler.CanTakeOverFromHandlersOfDifferentType | PointerHandler.ApprovesTakeOverByAnything
		property real was: 0
		onActiveChanged: if (active) was = activeTranslation.x; else root.letGo()
		onActiveTranslationChanged: if (active) { root.pull(-(activeTranslation.x - was) / root.step); was = activeTranslation.x }
	}

	// ---- where they stand -------------------------------------------------------------------
	// only as many as can be seen, each taking over the next picture on the other side
	readonly property int slots: ring ? Math.ceil(room / (least + gap)) + 3 : count
	onTurnChanged: lay()
	onWidthChanged: lay()
	onSlotsChanged: lay()
	onStepChanged: lay()
	function lay() {
		if (!count || cells.count !== slots) return
		const turn = dial.value, base = ring ? Math.floor(turn) : Math.max(0, Math.min(count - 2, Math.floor(turn))), t = turn - base
		const first = ring ? base - Math.floor((slots - 2) / 2) : 0
		// the middle of "base", and from there to both sides
		let mid = width / 2 - t * (step + (starts[wrap(base + 1)] ? apart : 0))
		if (!ring) { mid = (width - whole) / 2 + wide * size(turn) / 2; for (let i = 0; i < base; i++) mid += wide * (size(i - turn) + size(i + 1 - turn)) / 2 + gap + (starts[i + 1] ? apart : 0) }
		const put = (i, x) => { const c = cells.itemAt(((i % slots) + slots) % slots); if (c) { c.place = i; c.index = wrap(i); c.near = 1 - (1 - size(i - turn)) / (1 - small); c.scale = size(i - turn); c.x = (moving ? x : Math.round(x)) - wide / 2 } }
		let x = mid
		put(base, mid)
		for (let i = base + 1; i < first + slots; i++) { x += wide * (size(i - 1 - turn) + size(i - turn)) / 2 + gap + (starts[wrap(i)] ? apart : 0); put(i, x) }
		x = mid
		for (let i = base - 1; i >= first; i--) { x -= wide * (size(i + 1 - turn) + size(i - turn)) / 2 + gap + (starts[wrap(i + 1)] ? apart : 0); put(i, x) }
	}
	onMovingChanged: if (!moving) lay()

	Repeater {
		id: cells
		model: root.slots
		onCountChanged: Qt.callLater(root.lay)
		Item {
			id: cell
			property int place
			property int index: -1
			property real near: 0
			readonly property bool middle: root.at === index && root.wrap(Math.round(root.turn)) === index
			width: root.wide; height: root.tall + 34
			transform: Translate { y: root.tall / 2 * (1 - cell.scale) }      // it grows from the middle of the picture, not of the cell
			transformOrigin: Item.Top
			visible: index >= 0 && x + width > -20 && x < root.width + 20
			z: near
			Loader {
				anchors.fill: parent
				sourceComponent: root.face
				readonly property real quiet: Look.dark ? 0.62 : 0.74
				opacity: quiet + (1 - quiet) * cell.near + (area.containsMouse ? 0.2 * (1 - cell.near) : 0)
				Behavior on opacity { enabled: !root.moving; NumberAnimation { duration: Look.quick } }
				onLoaded: { item.it = Qt.binding(() => root.items[cell.index] ?? null); item.near = Qt.binding(() => cell.near); item.index = Qt.binding(() => cell.index) }
			}
			MouseArea {
				id: area
				z: -1
				width: parent.width; height: root.tall
				hoverEnabled: true
				cursorShape: Qt.PointingHandCursor
				acceptedButtons: Qt.LeftButton | Qt.RightButton
				onClicked: e => {
					Ui.keyboard = false
					if (e.button === Qt.RightButton) { root.to(cell.index); root.asked(cell.index) }
					else if (cell.middle) root.kept()
					else root.to(cell.index)
				}
			}
		}
	}
}
