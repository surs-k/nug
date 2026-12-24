// Home: what a click on the time opens. Switches, sound, what is playing, what is
// waiting. Everything else is a page behind it, one file in shell/home/.

import QtQuick
import qs.core
import qs.parts
import qs.home

Item {
	id: root
	required property var island
	readonly property bool time: Ui.page === ""
	readonly property bool dates: true
	implicitWidth: 408
	implicitHeight: (Ui.page === "" ? island.restTall + 4 + main.implicitHeight : 8 + (shown.item?.implicitHeight ?? 300)) + Look.pad

	function back() { if (Ui.page === "" || Ui.direct) return false; Ui.page = ""; return true }

	Column {
		id: main
		x: Look.pad
		y: root.island.restTall + 4
		width: parent.width - 2 * Look.pad
		spacing: 8
		enabled: Ui.page === ""
		opacity: enabled ? 1 : 0
		visible: opacity > 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }

		// two in a row; one left over takes the whole row
		Flow {
			id: tiles
			width: parent.width
			spacing: 8
			readonly property int count: { let n = 0; for (let i = 0; i < each.count; i++) if (each.itemAt(i)?.shows) n++; return n }
			Repeater {
				id: each
				model: Settings.home.tiles
				Loader {
					required property string modelData
					required property int index
					readonly property bool shows: item?.there ?? false
					readonly property bool alone: { if (tiles.count % 2 === 0) return false; for (let i = index + 1; i < each.count; i++) if (each.itemAt(i)?.shows) return false; return true }
					width: alone ? tiles.width : (tiles.width - 8) / 2
					height: 56
					visible: shows
					source: Settings.ownTile(modelData) ? "file://" + Settings.dir + "/tiles/" + modelData + ".qml"
						: Qt.resolvedUrl("../tiles/" + modelData.charAt(0).toUpperCase() + modelData.slice(1) + ".qml")
				}
			}
		}
		Column {
			width: parent.width
			topPadding: 4
			LevelRow { visible: Sound.there; icon: Sound.icon; value: Sound.level; off: Sound.muted; more: "sound"; tip: Sound.muted ? "Sound on" : "Mute"; onMoved: v => Sound.set(v); onIconTapped: Sound.mute() }
			LevelRow { visible: Bright.there; icon: Bright.icon; value: Bright.level; onMoved: v => Bright.set(v) }
		}
		NowPlaying { visible: Media.there; width: parent.width }
		Waiting { visible: Notices.count > 0 }
		Item {
			width: parent.width
			height: 40
			// at the left only what there is to say right now
			Row {
				id: says
				anchors { left: parent.left; leftMargin: 2; verticalCenter: parent.verticalCenter }
				spacing: 2
				Label {
					visible: Battery.there
					height: 32
					leftPadding: 6; rightPadding: 6
					text: Battery.words + (Timers.running || Updates.count > 0 ? "" : "   " + Battery.left)
					color: Look.text2
					font.pixelSize: Look.small
				}
				Sign { visible: Timers.running; icon: "timer"; text: Timers.left; tip: "Timer"; onTapped: Ui.page = "timer" }
				Sign { visible: Updates.count > 0; icon: "system_update_alt"; text: Updates.count + (Timers.running || Battery.there ? "" : Updates.count === 1 ? " update" : " updates"); tip: Updates.count === 1 ? "1 update waits" : Updates.count + " updates wait"; onTapped: Ui.page = "updates" }
			}
			Row {
				anchors { right: parent.right; verticalCenter: parent.verticalCenter }
				spacing: 4
				IconButton { icon: "monitoring"; tip: "Performance and programs"; tipKey: KeyList.hint("computer"); onTapped: Ui.show("Computer") }
				IconButton {
					visible: Tray.there
					icon: "layers"
					tip: "Programs in the background"
					onTapped: Ui.page = "background"
					Rectangle { visible: Tray.calling.length > 0; x: parent.width - 11; y: 5; width: 7; height: 7; radius: Look.round === 0 ? 0 : 3.5; color: Look.accentText }
				}
				IconButton { icon: "tune"; tip: "Settings"; tipKey: KeyList.hint("settings"); onTapped: Ui.openSettings() }
				IconButton { icon: "lock"; tip: "Lock"; tipKey: KeyList.hint("lock"); onTapped: Session.lock() }
				IconButton { icon: "power_settings_new"; tip: "Shut down, restart, log out"; tipKey: KeyList.hint("power"); onTapped: Ui.show("Power") }
			}
		}
	}

	component Sign: Tap {
		id: sign
		property string icon
		property string text
		width: words.implicitWidth + 38
		height: 32
		Accessible.name: tip
		Icon { x: 8; height: parent.height; name: sign.icon; size: 18; color: Look.text2 }
		Label { id: words; x: 30; height: parent.height; text: sign.text; even: true; font.pixelSize: Look.small; color: Look.text2 }
	}

	Loader {
		id: shown
		property string page
		x: Look.pad
		y: 8
		width: parent.width - 2 * Look.pad
		enabled: Ui.page !== ""
		focus: enabled
		opacity: enabled ? 1 : 0
		visible: opacity > 0
		Behavior on opacity { NumberAnimation { duration: Look.quick } }
		source: page === "" ? "" : Qt.resolvedUrl("../home/" + page.charAt(0).toUpperCase() + page.slice(1) + ".qml")
		onOpacityChanged: if (opacity === 0 && Ui.page === "") page = ""
	}
	Connections { target: Ui; function onPageChanged() { root.turn() } }
	Component.onCompleted: turn()
	function turn() { if (Ui.page !== "") { shown.page = Ui.page; shown.forceActiveFocus() } else main.forceActiveFocus() }
}
