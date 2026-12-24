// The calendar: a month, today marked, and nothing else. Click its name and it
// steps back to the whole year; click a month there to go into it.
//   left and right: a month on, up and down: a year, Home: today, Enter: the year

import QtQuick
import Quickshell
import qs.core
import qs.parts

FocusScope {
	id: root
	required property var island
	readonly property bool time: true
	focus: true
	implicitWidth: Math.round(368 * Look.k)
	implicitHeight: island.restTall + 4 + head.height + 4 + (year ? months.height : grid.height) + 12

	SystemClock { id: clock; precision: SystemClock.Hours }
	readonly property var today: new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate(), 12)
	property int yr: today.getFullYear()    // what is shown
	property int mon: today.getMonth()
	property bool year: false
	property int way: 1                    // where the last step went, for the motion
	readonly property bool home: !year && yr === today.getFullYear() && mon === today.getMonth()

	function same(a, b) { return a.getFullYear() === b.getFullYear() && a.getMonth() === b.getMonth() && a.getDate() === b.getDate() }
	function turn(n) {                     // n months on, or years
		if (n === 0) return
		way = n > 0 ? 1 : -1
		const t = year ? (yr + n) * 12 + mon : yr * 12 + mon + n
		yr = Math.floor(t / 12); mon = t - yr * 12
		slide.restart()
	}
	function zoom(to) { year = to; way = to ? -1 : 1; grow.restart() }
	function back() { if (year) { zoom(false); return true } return false }

	Keys.onPressed: e => {
		const n = { [Qt.Key_Left]: -1, [Qt.Key_Right]: 1, [Qt.Key_PageUp]: -1, [Qt.Key_PageDown]: 1 }[e.key], line = { [Qt.Key_Up]: -1, [Qt.Key_Down]: 1 }[e.key]
		if (year && (n || line)) turnMonth(n ?? line * 3)
		else if (n || line) turn(n ?? line * 12)
		else if (e.key === Qt.Key_Home) reset()
		else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter || e.key === Qt.Key_Space) zoom(!year)
		else return
		Ui.keyboard = true
		e.accepted = true
	}
	function turnMonth(n) { const t = yr * 12 + mon + n; const was = yr; yr = Math.floor(t / 12); mon = t - yr * 12; if (yr !== was) { way = n; slide.restart() } }
	function reset() { if (year) zoom(false); if (yr !== today.getFullYear() || mon !== today.getMonth()) { way = -1; yr = today.getFullYear(); mon = today.getMonth(); slide.restart() } }

	// ---- its name, and the way on -----------------------------------------------
	Item {
		id: head
		x: 12; y: root.island.restTall + 4
		width: parent.width - 24
		height: 36
		Tap {
			width: title.implicitWidth + 24
			height: parent.height
			activeFocusOnTab: false
			tip: root.year ? "" : "The whole year"
			onTapped: root.zoom(!root.year)
			Row {
				id: title
				anchors.centerIn: parent
				spacing: 6
				Label { visible: !root.year; text: Qt.locale().standaloneMonthName(root.mon); strong: true; font.pixelSize: Look.big }
				Label { text: root.yr; even: true; strong: root.year; font.pixelSize: Look.big; color: root.year ? Look.text : Look.text2 }
			}
		}
		Row {
			anchors.right: parent.right
			IconButton { visible: !root.home; icon: "today"; tip: "Today"; tipKey: "Home"; activeFocusOnTab: false; onTapped: root.reset() }
			IconButton { icon: "chevron_left"; tip: root.year ? "Year before" : "Month before"; activeFocusOnTab: false; onTapped: root.turn(-1) }
			IconButton { icon: "chevron_right"; tip: root.year ? "Next year" : "Next month"; activeFocusOnTab: false; onTapped: root.turn(1) }
		}
	}
	WheelHandler { property int turned: 0; onWheel: e => { turned += e.angleDelta.y || -e.angleDelta.x; const n = Math.trunc(turned / 120); if (n) { turned -= n * 120; root.turn(-n) } } }

	// ---- how it moves: the new one slides in the way you went, a zoom grows -----------
	property real step: 1
	property real size: 1
	NumberAnimation { id: slide; target: root; property: "step"; from: 0; to: 1; duration: Look.settle; easing.type: Easing.BezierSpline; easing.bezierCurve: Look.curve }
	NumberAnimation { id: grow; target: root; property: "size"; from: 0; to: 1; duration: Look.settle; easing.type: Easing.BezierSpline; easing.bezierCurve: Look.curve }

	Item {
		id: body
		x: 12 + (1 - root.step) * 28 * root.way
		y: head.y + head.height + 4
		width: parent.width - 24
		height: root.year ? months.height : grid.height
		opacity: Math.min(root.step, root.size)
		scale: 1 + (1 - root.size) * 0.08 * -root.way

		// a month
		Item {
			id: grid
			visible: !root.year
			readonly property int first: Settings.clock.mondayFirst ? 1 : 0
			readonly property int lead: (new Date(root.yr, root.mon, 1).getDay() - first + 7) % 7          // days of the month before, in the first line
			readonly property real cell: parent.width / 7
			readonly property int line: Math.round(36 * Look.k)
			readonly property int lines: Math.ceil((lead + new Date(root.yr, root.mon + 1, 0).getDate()) / 7)
			width: parent.width
			height: 24 + lines * line
			Repeater {
				model: 7
				Label { required property int index; x: index * grid.cell; width: grid.cell; height: 24; horizontalAlignment: Text.AlignHCenter; text: Qt.locale().standaloneDayName((index + grid.first) % 7, Locale.ShortFormat).charAt(0); font.pixelSize: Look.small; color: Look.text3 }
			}
			Repeater {
				model: grid.lines * 7
				Item {
					id: one
					required property int index
					readonly property var date: new Date(root.yr, root.mon, index - grid.lead + 1, 12)
					readonly property bool inside: date.getMonth() === root.mon
					readonly property bool now: root.same(date, root.today)
					x: (index % 7) * grid.cell + (grid.cell - width) / 2
					y: 24 + Math.floor(index / 7) * grid.line
					width: Math.min(grid.cell, 44 * Look.k)
					height: grid.line
					Rectangle { visible: one.now; anchors.fill: parent; anchors.margins: 2; radius: Look.round === 0 ? 0 : Math.min(height / 2, Look.round); color: Look.accent }
					Label { anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; even: true; text: one.date.getDate(); strong: one.now; color: one.now ? Look.accentInk : one.inside ? Look.text : Look.text3; Accessible.name: Qt.formatDate(one.date, "dddd d MMMM") }
				}
			}
		}

		// a year
		Item {
			id: months
			visible: root.year
			width: parent.width
			height: 4 * Math.round(52 * Look.k)
			Follow { of: each; at: root.mon; color: Look.press; border { width: Ui.keyboard ? 2 : 0; color: Look.accentText } }
			Repeater {
				id: each
				model: 12
				Tap {
					id: mo
					required property int index
					readonly property bool now: root.yr === root.today.getFullYear() && index === root.today.getMonth()
					x: (index % 3) * width; y: Math.floor(index / 3) * height
					width: months.width / 3; height: months.height / 4
					activeFocusOnTab: false
					onTapped: { root.mon = index; root.zoom(false) }
					Label { anchors.fill: parent; horizontalAlignment: Text.AlignHCenter; text: Qt.locale().standaloneMonthName(mo.index); strong: mo.now; color: mo.now ? Look.accentText : Look.text }
				}
			}
		}
	}
}
