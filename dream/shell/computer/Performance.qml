// How is my computer doing: a few tiles, each a number and its last minute, and one
// quiet line. One tile at a time can be open; then the others stand small under it.

import QtQuick
import qs.core
import qs.parts

FocusScope {
	id: root
	property string open: ""               // cpu, gpu, mem, net or disks
	signal program(string key)             // go to this one in the list of programs
	function picked(by, key) { Running.by = by; program(key) }
	readonly property var n: Load.now
	readonly property bool known: Load.has.disks !== undefined
	readonly property var tiles: ["cpu", ...(known && !Load.graphics ? [] : ["gpu"]), "mem", ...(known && Load.ready && n.downAll === undefined ? [] : ["net"])]
	readonly property string hero: tiles.includes(open) ? open : ""
	readonly property var cards: ({ cpu: cpu, gpu: gpu, mem: mem, net: net })
	implicitHeight: foot.y + foot.height + (open === "disks" ? disks.implicitHeight + 8 : 0)

	property bool settled: false
	Timer { interval: 60; running: root.known; onTriggered: root.settled = true }        // the first places are taken at once

	readonly property int gap: 8
	readonly property int tileTall: Math.round(68 * Look.k) + 4 + 40 + 12
	readonly property int smallTall: Math.round(72 * Look.k)
	readonly property var places: {
		const out = {}, w = width, g = gap
		if (hero) {
			const others = tiles.filter(t => t !== hero), tall = cards[hero].openTall, each = (w - g * (others.length - 1)) / others.length
			out[hero] = Qt.rect(0, 0, w, tall)
			others.forEach((t, i) => out[t] = Qt.rect(i * (each + g), tall + g, each, smallTall))
			out.end = tall + g + smallTall
		} else {
			// an odd one takes a whole line, and that is the first
			const odd = tiles.length % 2, half = (w - g) / 2
			tiles.forEach((t, i) => { const at = i + odd, wide = odd && i === 0; out[t] = Qt.rect(wide || at % 2 === 0 ? 0 : half + g, (wide ? 0 : Math.floor(at / 2)) * (tileTall + g), wide ? w : half, tileTall) })
			out.end = Math.ceil(tiles.length / 2) * (tileTall + g) - g
		}
		return out
	}
	onOpenChanged: { take(); ask() }
	Component.onCompleted: { take(); ask() }
	Component.onDestruction: Running.ask(root, false)
	function ask() { Running.ask(root, ["cpu", "gpu", "mem"].includes(open), open === "gpu") }
	function take() { const c = cards[open] ?? (open === "disks" ? space : null); if (c && c.visible) c.forceActiveFocus() }
	function flip(which) { open = open === which ? "" : which }
	function back() { if (open === "") return false; const c = cards[open]; open = ""; (c ?? space).forceActiveFocus(); return true }
	function degrees(v) { return v === undefined || v === null ? "" : Math.round(v) + " °C" }
	function watts(v) { return v === undefined ? "" : Math.round(v) + " W" }

	component Place: Card {
		required property string which
		visible: root.tiles.includes(which)
		to: root.places[which] ?? Qt.rect(0, 0, 0, 0)
		open: root.hero === which
		small: root.hero !== "" && !open
		moves: root.settled
		onTapped: root.flip(which)
	}
	Place {
		id: cpu
		focus: true
		which: "cpu"
		name: "Processor"
		says: Load.say(Load.part(root.n.cpu ?? 0))
		points: Load.past.cpu ?? []
		// open, it is the sum of the list under it
		readonly property real busy: open && Running.ready ? Running.whole.use : root.n.cpu ?? 0
		numbers: Big { of: Load.ready ? Load.part(cpu.busy) : ["–", ""] }
		facts: [
			Figure { icon: "speed"; text: root.n.ghz === undefined ? "" : root.n.ghz.toFixed(1) + " GHz"; tip: "Speed of the busiest core" },
			Figure { icon: "thermostat"; text: root.degrees(root.n.heat); tip: "Heat"; warn: root.n.heat >= 90 },
			Figure { icon: "bolt"; text: root.watts(root.n.watt); tip: "Power it takes" }
		]
		more: Column {
			spacing: 12
			Row {
				id: cores
				width: parent.width
				spacing: 4
				Repeater {
					model: root.n.cores?.length ?? 0
					Bar { required property int index; width: (cores.width - 4 * (root.n.cores.length - 1)) / root.n.cores.length; part: root.n.cores?.[index] ?? 0; Accessible.name: "Core " + (index + 1) }
				}
			}
			Busiest { x: -8; width: parent.width + 16; by: "use"; show: p => Load.say(Load.fine(p.use)); onPicked: key => root.picked("use", key) }
		}
	}
	Place {
		id: gpu
		which: "gpu"
		name: "Graphics"
		says: root.n.gpu === undefined ? "" : Load.say(Load.part(root.n.gpu))
		points: Load.past.gpu ?? []
		readonly property real busy: open && Running.ready && Running.drawn ? Running.whole.gpu : root.n.gpu ?? 0
		numbers: Big { of: root.n.gpu === undefined ? ["–", ""] : Load.part(gpu.busy) }
		facts: [
			Figure { icon: "speed"; text: root.n.gpuGhz === undefined ? "" : root.n.gpuGhz.toFixed(1) + " GHz"; tip: "Clock" },
			Figure { icon: "thermostat"; text: root.degrees(root.n.cardHeat); tip: "Heat"; warn: root.n.cardHeat >= 84 },
			Figure { icon: "bolt"; text: root.watts(root.n.cardWatt); tip: root.n.cardWattMost ? "Power it takes, " + Math.round(root.n.cardWattMost) + " W at most" : "Power it takes" }
		]
		more: Column {
			spacing: 8
			Item {
				visible: root.n.cardMemAll > 0
				width: parent.width
				height: 24
				Label { height: parent.height; text: "Its own memory" }
				Label { anchors.right: parent.right; height: parent.height; even: true; color: Look.text2; text: root.n.cardMemAll ? (Load.percent ? Load.say(Load.part((root.n.cardMem ?? 0) / root.n.cardMemAll)) + ", " : "") + Load.outOf(root.n.cardMem ?? 0, root.n.cardMemAll) : "" }
			}
			Bar { visible: root.n.cardMemAll > 0; width: parent.width; part: root.n.cardMemAll ? (root.n.cardMem ?? 0) / root.n.cardMemAll : 0 }
			Busiest { visible: Running.drawn; x: -8; width: parent.width + 16; by: "gpu"; show: p => Load.say(Load.fine(p.gpu)); onPicked: key => root.picked("gpu", key) }
			Label { width: parent.width; height: 24; text: root.n.cardName ?? (Load.has.card ? Load.has.card + " graphics, part of the processor" : ""); visible: text !== ""; color: Look.text2; font.pixelSize: Look.small }
		}
	}
	Place {
		id: mem
		which: "mem"
		name: "Memory"
		readonly property real part: root.n.mem ? root.n.mem / root.n.memAll : 0
		says: root.n.mem ? Load.say(Load.part(part)) + ", " + Load.outOf(root.n.mem, root.n.memAll) : ""
		points: Load.past.mem ?? []
		numbers: Big { of: !root.n.mem ? ["–", ""] : Load.percent ? Load.part(mem.part) : Load.room(root.n.mem); more: !root.n.mem || mem.small && Load.percent ? "" : Load.percent ? Load.outOf(root.n.mem, root.n.memAll) : "of " + Math.round(root.n.memAll / 1048576) }
		facts: Figure { icon: "warning"; text: root.n.mem / root.n.memAll > 0.92 ? "Almost full" : ""; warn: true }
		more: Column {
			spacing: 12
			Rectangle {
				width: parent.width
				height: 6
				radius: Look.round === 0 ? 0 : 3
				color: Look.track
				readonly property real most: Math.max(1, root.n.memAll ?? 1)
				Rectangle { width: parent.width * Math.min(1, ((root.n.mem ?? 0) + (root.n.memKept ?? 0)) / parent.most); height: 6; radius: parent.radius; color: Look.fade(Look.accent, 0.42) }
				Rectangle { width: parent.width * Math.min(1, (root.n.mem ?? 0) / parent.most); height: 6; radius: parent.radius; color: Look.accent }
			}
			Flow {
				width: parent.width
				spacing: 20
				Part { dot: Look.accent; text: "Used"; value: root.n.mem ?? 0 }
				Part { dot: Look.fade(Look.accent, 0.42); text: "Kept ready"; value: root.n.memKept ?? 0; tip: "Files kept at hand. A program that needs the room gets it at once" }
				Part { dot: Look.track; text: "Free"; value: Math.max(0, (root.n.memAll ?? 0) - (root.n.mem ?? 0) - (root.n.memKept ?? 0)) }
				Part { visible: root.n.swap > 1024; dot: "transparent"; text: "Put aside"; value: root.n.swap ?? 0; tip: "Not used for a while, so it was moved out of the way (swap)" }
			}
			Busiest { x: -8; width: parent.width + 16; by: "ram"; show: p => Load.say(Load.much(p.ram, root.n.memAll)); onPicked: key => root.picked("ram", key) }
		}
	}
	Place {
		id: net
		which: "net"
		name: "Network"
		says: "down " + Load.say(Load.pace(root.n.down ?? 0)) + ", up " + Load.say(Load.pace(root.n.up ?? 0))
		points: Load.past.down ?? []
		second: Load.past.up ?? []
		// it has no upper end of its own: the busiest second of the last minute, and at least 2 Mbit/s
		most: { let m = 250000; for (const a of [points, second]) for (const v of a) if (v > m) m = v; return m * 1.15 }
		numbers: [
			Big { icon: "arrow_downward"; of: Load.pace(root.n.down ?? 0); bare: net.small },
			Big { icon: "arrow_upward"; of: Load.pace(root.n.up ?? 0); bare: net.small }
		]
		more: Column {
			spacing: 8
			Internet { width: parent.width }
		}
	}
	component Part: Item {
		id: part
		property color dot
		property string text
		property real value
		property string tip: ""
		width: said.implicitWidth + 16
		height: 24
		Rectangle { visible: part.dot.a > 0; anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: Look.round === 0 ? 0 : 4; color: part.dot }
		Label { id: said; x: part.dot.a > 0 ? 14 : 0; height: parent.height; even: true; color: Look.text2; text: part.text + " " + Load.say(Load.percent && root.n.memAll ? Load.part(part.value / root.n.memAll) : Load.room(part.value)) }
		HoverHandler { onHoveredChanged: if (part.tip) { if (hovered) Ui.askTip(part); else Ui.dropTip(part) } }
		Component.onDestruction: Ui.dropTip(part)
	}

	// ---- the quiet line, and the disks that unfold under it ------------------------------
	readonly property real heat: Math.max(n.heat ?? 0, n.cardHeat ?? 0)
	readonly property bool hot: n.heat >= 90 || n.cardHeat >= 84
	readonly property var drives: Load.drives
	readonly property var full: drives.find(d => d.free / d.all < 0.07) ?? null          // one that is almost full is said, whatever the others have
	Item {
		id: foot
		y: down.value
		width: parent.width
		height: 40
		Glide { id: down; goal: root.places.end + 4; time: 0.32; bounce: 0.08; onGoalChanged: if (!root.settled) jump() }
		Row {
			x: 14
			height: parent.height
			spacing: 18
			Figure { anchors.verticalCenter: parent.verticalCenter; icon: "schedule"; text: root.n.on === undefined ? "" : "Up " + Load.long(root.n.on) }
			Figure { anchors.verticalCenter: parent.verticalCenter; icon: "thermostat"; warn: root.hot; text: root.heat > 0 ? root.degrees(root.heat) + (root.hot ? ", too hot" : "") : "" }
		}
		Tap {
			id: space
			anchors { right: parent.right; verticalCenter: parent.verticalCenter }
			visible: root.drives.length > 0
			width: room.implicitWidth + 50
			height: 32
			Accessible.name: room.text
			onTapped: root.flip("disks")
			Icon { x: 10; height: parent.height; name: root.full ? "warning" : "hard_drive"; size: 16; color: root.full ? Look.warn : Look.text2 }
			Label { id: room; x: 30; height: parent.height; even: true; color: root.full ? Look.warn : Look.text2; text: root.full ? root.full.name + " is almost full" : Load.percent ? "Disks " + Load.say(Load.part(1 - root.drives.reduce((s, d) => s + d.free, 0) / root.drives.reduce((s, d) => s + d.all, 0))) + " full" : Load.say(Load.room(root.drives.reduce((s, d) => s + d.free, 0) / 1024)) + " free" }
			Icon { anchors { right: parent.right; rightMargin: 4 } height: parent.height; name: "keyboard_arrow_down"; size: 16; color: Look.text2; rotation: root.open === "disks" ? 180 : 0; Behavior on rotation { NumberAnimation { duration: Look.ease; easing.type: Easing.OutCubic } } }
		}
	}
	Item {
		id: disks
		readonly property bool shown: root.open === "disks"
		y: foot.y + foot.height
		width: parent.width
		implicitHeight: list.implicitHeight + 16
		height: unfold.value
		clip: true
		visible: height > 1
		Glide { id: unfold; goal: disks.shown ? disks.implicitHeight : 0; time: 0.3; bounce: 0.08; bounceBack: 0 }
		Rectangle { anchors.fill: parent; radius: Look.roundCard; color: Look.card }
		Column {
			id: list
			x: 14; y: 8
			width: parent.width - 28
			opacity: Math.min(1, unfold.value / Math.max(1, disks.implicitHeight))
			Repeater {
				model: disks.visible ? root.drives.length : 0
				Item {
					id: disk
					required property int index
					readonly property var d: root.drives[index] ?? { name: "", read: 0, write: 0, free: 0, all: 1, heat: null }
					readonly property bool tight: d.free / d.all < 0.07
					width: list.width
					height: 56
					Label { y: 6; height: 24; width: parent.width / 2; text: disk.d.name }
					Row {
						anchors.right: parent.right
						y: 6
						spacing: 16
						Figure { icon: "arrow_upward"; tip: "Reading now"; text: disk.d.read > 50000 ? Load.say(Load.bytes(disk.d.read)) : "" }
						Figure { icon: "arrow_downward"; tip: "Writing now"; text: disk.d.write > 50000 ? Load.say(Load.bytes(disk.d.write)) : "" }
						Figure { icon: "thermostat"; tip: "Heat"; warn: disk.d.heat >= 70; text: root.degrees(disk.d.heat) }
						Label { height: 24; even: true; color: disk.tight ? Look.warn : Look.text2; text: Load.percent ? Load.say(Load.part(1 - disk.d.free / disk.d.all)) + ", " + Load.outOf((disk.d.all - disk.d.free) / 1024, disk.d.all / 1024) : Load.say(Load.room(disk.d.free / 1024)) + " free of " + Load.say(Load.room(disk.d.all / 1024)) }
					}
					Bar { y: 38; width: parent.width; part: 1 - disk.d.free / disk.d.all; fill: disk.tight ? Look.warn : Look.accent }
				}
			}
		}
	}
	Fact { anchors.fill: cpu; visible: Load.failed; icon: "monitoring"; title: "No numbers"; about: "The small program that reads them did not start." }
}
