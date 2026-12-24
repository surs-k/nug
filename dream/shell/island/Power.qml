// Lock, sleep, log out, restart, shut down. Arrows or the first letter of the word
// choose, Enter does it. If something is in the middle of its work, it is named first.
//   open Power   Power.sleep   Power.logout   Power.restart   Power.off    that one is chosen

import QtQuick
import qs.core
import qs.parts

Item {
	id: root
	required property var island
	readonly property bool time: true

	readonly property var ways: [
		{ id: "lock", word: "Lock", icon: "lock", run: () => Session.lock() },
		{ id: "sleep", word: "Sleep", icon: "bedtime", run: () => Session.sleep() },
		{ id: "logout", word: "Log out", icon: "logout", run: () => Session.logout() },
		{ id: "restart", word: "Restart", icon: "restart_alt", run: () => Session.restart() },
		{ id: "off", word: "Shut down", icon: "power_settings_new", run: () => Session.off() }
	]
	property int at: 0
	property var asks: null                // the one that has to wait for your answer
	property var wish: null                // chosen before it was known who asks to wait
	readonly property var reasons: asks ? Session.waiting.filter(w => asks.id !== "logout" || w.updates) : []

	implicitWidth: 2 * Look.pad + (asks ? 440 : ways.length * 116 + (ways.length - 1) * 8)
	implicitHeight: island.restTall + 4 + (asks ? ask.implicitHeight : 108) + Look.pad

	Component.onCompleted: { Session.look(); choose(Ui.page); if (Session.known) Session.known = false }
	Connections { target: Ui; function onPageChanged() { if (Ui.open === "Power") root.choose(Ui.page) } }
	Connections { target: Session; function onKnownChanged() { if (Session.known && root.wish) root.pick(root.wish) } }
	function choose(id) { at = Math.max(0, ways.findIndex(w => w.id === id)); asks = null; wish = null }

	function pick(way) {
		if (way.id === "lock" || way.id === "sleep") return way.run()
		if (!Session.known) { wish = way; return }
		wish = null
		asks = way
		if (reasons.length === 0) { asks = null; way.run() }
	}
	function back() { if (!asks) return false; asks = null; root.forceActiveFocus(); return true }

	focus: true
	Keys.onPressed: e => {
		if (asks) return
		const l = e.text.toLowerCase(), step = { [Qt.Key_Right]: 1, [Qt.Key_Tab]: 1, [Qt.Key_Down]: 1, [Qt.Key_Left]: -1, [Qt.Key_Backtab]: -1, [Qt.Key_Up]: -1 }[e.key]
		if (step) at = (at + step + ways.length) % ways.length
		else if (e.key === Qt.Key_Home) at = 0
		else if (e.key === Qt.Key_End) at = ways.length - 1
		else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) { if (!e.isAutoRepeat) pick(ways[at]) }
		// L is Lock and Log out, S is Sleep and Shut down: again takes the next one
		else if (l && ways.some(w => w.word.toLowerCase().startsWith(l))) { for (let i = 1; i <= ways.length; i++) { const n = (at + i) % ways.length; if (ways[n].word.toLowerCase().startsWith(l)) { at = n; break } } }
		else return
		e.accepted = true
	}

	Row {
		visible: !root.asks
		x: Look.pad
		y: root.island.restTall + 4
		spacing: 8
		Repeater {
			model: root.ways
			Tap {
				id: way
				required property var modelData
				required property int index
				readonly property bool here: root.at === index
				width: 116
				height: 108
				round: Look.roundCard
				rest: here ? Look.accentSoft : Look.card
				activeFocusOnTab: false
				Accessible.name: modelData.word
				onTapped: { root.at = index; root.pick(modelData) }
				HoverHandler { property point last; onPointChanged: { const p = point.scenePosition, moved = last.x > 0 && (p.x !== last.x || p.y !== last.y); last = Qt.point(p.x, p.y); if (hovered && moved) root.at = way.index } }      // only a pointer that moves chooses
				Rectangle { anchors.fill: parent; visible: way.here; radius: Look.roundCard; color: "transparent"; border { width: 2; color: Look.accentText } }
				Column {
					anchors.centerIn: parent
					spacing: 12
					Icon { anchors.horizontalCenter: parent.horizontalCenter; name: way.modelData.icon; size: 32; color: way.here ? Look.text : Look.text2 }
					Label { anchors.horizontalCenter: parent.horizontalCenter; text: way.modelData.word; font.weight: Font.Medium }
				}
			}
		}
	}

	Column {
		id: ask
		visible: root.asks !== null
		x: Look.pad
		y: root.island.restTall + 4
		width: parent.width - 2 * Look.pad
		spacing: 12
		Repeater {
			model: root.reasons.slice(0, 3)
			Row {
				id: reason
				required property var modelData
				width: ask.width
				spacing: 12
				leftPadding: 8
				Icon { name: reason.modelData.updates ? "system_update_alt" : "hourglass_top"; size: 24; color: Look.warn }
				Column {
					width: parent.width - 52
					spacing: 2
					Label { width: parent.width; text: reason.modelData.updates ? "Updates are being installed" : reason.modelData.who + " asks to wait"; font.weight: Font.Medium }
					Label { width: parent.width; visible: text !== ""; text: reason.modelData.why; font.pixelSize: Look.small; color: Look.text2; wrapMode: Text.Wrap; maximumLineCount: 3 }
				}
			}
		}
		Row {
			anchors.right: parent.right
			spacing: 8
			topPadding: 4
			Button { id: no; text: "Not now"; focus: root.asks !== null; onTapped: root.back() }
			Button { text: root.asks ? root.asks.word + " anyway" : ""; danger: true; onTapped: { const w = root.asks; root.asks = null; w.run() } }
		}
	}
	onAsksChanged: if (asks) { Ui.keyboard = true; no.forceActiveFocus() }
}
