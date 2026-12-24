// All your workspaces. A click goes to one, the wheel to the next.
import QtQuick
import Quickshell
import qs.core
import qs.parts

Item {
	id: root
	readonly property var screen: QsWindow.window?.screen ?? null
	implicitWidth: row.implicitWidth
	implicitHeight: 24
	Follow {
		of: cells
		at: Hypr.spaces.findIndex(w => w.active && w.monitor?.name === root.screen?.name)
		radius: Look.round === 0 ? 0 : Math.min(12, Look.round)
		color: Look.accent
	}
	Row {
		id: row
		Repeater {
			id: cells
			model: Hypr.spaces
			Tap {
				id: cell
				required property var modelData
				readonly property bool here: modelData.active && modelData.monitor?.name === root.screen?.name
				readonly property bool empty: modelData.toplevels.values.length === 0
				implicitWidth: 26; implicitHeight: 24
				round: 999; give: 1
				activeFocusOnTab: false
				eatsWheel: true
				tip: here ? "" : Wins.on(modelData).join(", ")
				Accessible.name: "Workspace " + modelData.name
				onTapped: modelData.activate()
				onWheel: n => { const i = Hypr.spaces.findIndex(w => w.active && w.monitor?.name === root.screen?.name), to = Hypr.spaces[i - n]; if (to) to.activate() }
				Label { anchors.centerIn: parent; text: cell.modelData.name; even: true; font { pixelSize: Look.small; weight: Font.DemiBold } color: cell.here ? Look.accentInk : cell.modelData.urgent ? Look.warn : cell.empty ? Look.text3 : Look.text }
			}
		}
	}
}
