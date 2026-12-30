// The island at rest: the time, and round it only what matters right now.
//   under it     your workspaces, once one of them is out of sight: small marks, that
//                turn into numbers when you change workspace or come near
//   rest on it   the week: today large, three days before it and three after; and how
//                much of the computer is in use, if you want that
//   beside it    what is going on, such as a recording, a timer or music, and a small
//                sign when something wants you; the percentages too, if they are to stay

import QtQuick
import Quickshell
import qs.core
import qs.parts

Item {
	id: root
	required property var island
	readonly property bool time: true
	readonly property bool near: island.peek
	readonly property bool rows: Settings.island.spaces === "always" || (Settings.island.spaces !== "never" && Hypr.crowded)
	readonly property bool counts: rows && (near || island.counting)       // numbers instead of marks

	// what is going on, the most important one with its number
	readonly property string going: Shots.recording ? "film" : Timers.running ? "timer" : Settings.island.music && Media.playing && Media.there ? "music" : ""
	readonly property bool matters: going === "film" || going === "timer" || Battery.low || Vpn.state === "error" || Sound.hearing.length > 0
	readonly property var use: Load.chosen
	readonly property bool stays: Settings.island.load === "always" && use.length > 0        // the percentages, beside the time
	readonly property bool more: near && Settings.island.load === "hover" && use.length > 0        // or under the week
	readonly property real side: Math.max(left.implicitWidth, right.implicitWidth)       // the same on both sides, so the time stays in the middle

	readonly property real high: island.restTall
	readonly property real plain: Math.round((Settings.clock.seconds ? 64 : 46) * Look.k) + (side > 0 ? 2 * side + 40 : 30)
	implicitWidth: Math.max(plain, near ? week.width + 20 : 0, more ? busy.width + 16 : 0, rows ? marks.wants + (counts ? 24 : 30) : 0)
	implicitHeight: high + (rows ? counts ? 24 : 10 : 0) + (near ? week.height + (rows ? 3 : 0) + 8 : 0) + (more ? 26 : 0)

	// ---- beside the time ------------------------------------------------------
	Row {
		id: left
		x: 9
		height: root.high
		spacing: 6
		Use { of: root.use.slice(0, Math.ceil(root.use.length / 2)) }
		Cover { visible: root.going === "music"; anchors.verticalCenter: parent.verticalCenter; size: root.high - 12 }
		IconButton {
			visible: root.going === "film" || root.going === "timer"
			anchors.verticalCenter: parent.verticalCenter
			width: 24; height: 24; size: 16; reach: 3
			activeFocusOnTab: false
			fill: root.going === "film"
			icon: root.going === "film" ? "radio_button_checked" : "timer"
			color: root.going === "film" ? Look.bad : Look.text
			tip: root.going === "film" ? "Stop recording" : Timers.paused ? "Timer, paused" : "Timer"
			onTapped: if (root.going === "film") Shots.stop(); else Ui.show("Home", "timer")
		}
	}
	Row {
		id: right
		anchors { right: parent.right; rightMargin: 12 }
		height: root.high
		spacing: 6
		Label { visible: text !== ""; height: parent.height; even: true; font.pixelSize: Look.small; text: root.going === "film" ? Shots.time : root.going === "timer" ? Timers.left : "" }
		Icon { visible: root.going === "music"; height: parent.height; name: "graphic_eq"; size: 18; color: Look.accentText }
		Icon { visible: Shots.recording && Timers.running; height: parent.height; name: "timer"; size: 16 }
		Icon { visible: Sound.hearing.length > 0; height: parent.height; name: "mic"; size: 16; fill: true; color: Look.warn }
		Icon { visible: Battery.low; height: parent.height; name: "battery_alert"; size: 16; color: Look.bad }
		Icon { visible: Vpn.state === "error"; height: parent.height; name: "gpp_bad"; size: 16; color: Look.bad }
		Item { visible: Notices.unseen > 0; width: 6; height: parent.height; Rectangle { anchors.centerIn: parent; width: 6; height: 6; radius: Look.round === 0 ? 0 : 3; color: Look.accentText } }
		Use { of: root.use.slice(Math.ceil(root.use.length / 2)) }
	}
	component Use: Tap {
		id: some
		property alias of: list.parts
		visible: root.stays && of.length > 0
		anchors.verticalCenter: parent?.verticalCenter
		width: list.implicitWidth + 12
		height: 24
		round: 999
		give: 1
		activeFocusOnTab: false
		tip: list.told
		onTapped: Ui.show("Computer", "", root.island.modelData)
		Percents { id: list; x: 6 }
	}

	// ---- the workspaces ---------------------------------------------------------
	Item {
		id: marks
		readonly property var all: Hypr.spaces
		readonly property int cell: root.counts ? 28 : 14
		readonly property real wants: all.length * cell + (Hypr.aside ? cell : 0) + (Hypr.pc ? cell : 0)
		anchors.horizontalCenter: parent.horizontalCenter
		// the numbers grow round the marks, so nothing moves away from the pointer. With only the
		// time, the marks stand closer to it: there is nothing between them and the windows
		y: root.high + 1 - height / 2 + (root.counts ? 5 : root.island.plain ? -5 : 0)
		width: row.width
		height: 22
		opacity: root.rows ? 1 : 0
		visible: opacity > 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
		Behavior on y { NumberAnimation { duration: Look.settle; easing.type: Easing.BezierSpline; easing.bezierCurve: Look.curve } }

		Follow {
			of: cells
			at: marks.all.findIndex(w => w.active && w.monitor?.name === root.island.modelData.name)
			radius: Look.round === 0 ? 0 : Math.min(height / 2, Look.round - 4)
			color: Look.accent
		}
		Row {
			id: row
			height: parent.height
			Repeater {
				id: cells
				model: marks.all
				Mark {
					required property var modelData
					readonly property bool here: modelData.active && modelData.monitor?.name === root.island.modelData.name
					text: modelData.name
					ink: here ? Look.accentInk : modelData.urgent ? Look.warn : Look.text
					shown: modelData.active && !here           // on another screen
					lit: here
					tip: here ? "" : Wins.on(modelData).join(", ")
					onTapped: modelData.activate()
				}
			}
			Mark { visible: Hypr.pc !== null; icon: "computer"; tip: "The PC"; tipKey: KeyList.hint("pc"); onTapped: Hypr.run("function() dream.pc() end") }
			// what you put aside is easily forgotten, so it has a mark of its own
			Mark { visible: Hypr.aside; icon: "inventory_2"; tip: "Put aside"; tipKey: KeyList.hint("asideShow"); onTapped: Hypr.run("hl.dsp.workspace.toggle_special('aside')") }
		}
	}
	component Mark: Tap {
		id: m
		property string text
		property string icon
		property color ink: Look.text
		property bool lit: false
		property bool shown: false
		width: marks.cell
		// the highlight lies behind this item, so in marks it is only as high as a mark
		height: root.counts ? 22 : 6
		anchors.verticalCenter: parent?.verticalCenter
		round: Look.round === 0 ? 0 : Math.min(height / 2, Look.round - 4)
		activeFocusOnTab: false
		give: 1
		reach: root.counts ? 3 : 0
		Behavior on width { NumberAnimation { duration: Look.settle; easing.type: Easing.BezierSpline; easing.bezierCurve: Look.curve } }
		Behavior on height { NumberAnimation { duration: Look.settle; easing.type: Easing.BezierSpline; easing.bezierCurve: Look.curve } }
		Rectangle {
			anchors.centerIn: parent
			width: root.counts ? parent.width : 6
			height: root.counts ? parent.height : 6
			radius: Look.round === 0 ? 0 : Math.min(height / 2, Look.round - 4)
			color: root.counts || m.lit ? "transparent" : m.icon ? "transparent" : Look.fade(m.ink, m.shown ? 0.9 : 0.42)
			border { width: (root.counts && m.shown) || (!root.counts && m.icon) ? 1.5 : 0; color: Look.edge }
		}
		Label { anchors.centerIn: parent; opacity: root.counts && m.icon === "" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Look.quick } } text: m.text; even: true; font { pixelSize: Look.small; weight: Font.DemiBold } color: m.ink }
		Icon { anchors.centerIn: parent; opacity: root.counts && m.icon !== "" ? 1 : 0; Behavior on opacity { NumberAnimation { duration: Look.quick } } name: m.icon; size: 15; color: Look.text2 }
	}

	// ---- the percentages under the week ----------------------------------------------
	Tap {
		id: busy
		anchors.horizontalCenter: parent.horizontalCenter
		y: week.y + week.height + 2
		width: line.implicitWidth + 20
		height: 26
		round: 999
		give: 1
		opacity: root.more ? 1 : 0
		visible: opacity > 0
		enabled: root.more
		activeFocusOnTab: false
		Accessible.name: line.told
		onTapped: Ui.show("Computer", "", root.island.modelData)
		Behavior on opacity { NumberAnimation { duration: root.more ? Look.ease : Look.quick } }
		Percents { id: line; x: 10; tall: 26; named: true; parts: Settings.island.load === "hover" ? root.use : [] }
	}

	// ---- the week -----------------------------------------------------------------
	SystemClock { id: clock; precision: SystemClock.Hours }
	Tap {
		id: week
		anchors.horizontalCenter: parent.horizontalCenter
		y: root.high + (root.rows ? 27 : 0)
		width: days.implicitWidth + 12
		height: Math.round(50 * Look.k)
		opacity: root.near ? 1 : 0
		visible: opacity > 0
		enabled: root.near
		activeFocusOnTab: false
		Accessible.name: "Calendar"
		onTapped: Ui.show("Calendar", "", root.island.modelData)
		Behavior on opacity { NumberAnimation { duration: root.near ? Look.ease : Look.quick } }

		Row {
			id: days
			anchors.centerIn: parent
			scale: root.near ? 1 : 0.9
			transformOrigin: Item.Top
			Behavior on scale { NumberAnimation { duration: Look.settle; easing.type: Easing.BezierSpline; easing.bezierCurve: Look.curve } }
			Repeater {
				model: 7
				Item {
					id: day
					required property int index
					readonly property int away: index - 3
					readonly property bool today: away === 0
					// the farther from today, the dimmer and a little smaller
					readonly property int far: Math.abs(away)
					readonly property color ink: [Look.text, Look.mix(Look.text2, Look.text, 0.5), Look.text2, Look.text3][far]
					readonly property var date: new Date(clock.date.getFullYear(), clock.date.getMonth(), clock.date.getDate() + away)
					readonly property string name: Qt.locale().standaloneDayName(date.getDay(), Locale.ShortFormat)
					width: Math.round([60, 36, 32, 28][far] * Look.k)
					height: week.height
					Label {
						anchors { horizontalCenter: parent.horizontalCenter; baseline: parent.top; baselineOffset: Math.round(18 * Look.k) }
						text: day.today ? day.name : day.name.charAt(0)
						font { pixelSize: Math.round([15, 13, 12, 12][day.far] * Look.k); weight: day.today ? Font.DemiBold : Font.Medium }
						color: day.ink
					}
					Label {
						anchors { horizontalCenter: parent.horizontalCenter; baseline: parent.top; baselineOffset: Math.round(39 * Look.k) }
						text: day.date.getDate()
						even: true
						font { pixelSize: Math.round([21, 16, 14, 12][day.far] * Look.k); weight: day.today ? Font.DemiBold : Font.Medium }
						color: day.ink
					}
				}
			}
		}
	}
}
