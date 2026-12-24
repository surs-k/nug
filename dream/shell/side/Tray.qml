// Programs in the background. A click opens one, the right button shows its menu.
import QtQuick
import Quickshell
import qs.core
import qs.parts

Row {
	id: root
	readonly property bool there: Tray.shown.length > 0
	readonly property var screen: QsWindow.window?.screen ?? null
	Repeater {
		model: ScriptModel { values: Tray.shown }
		Tap {
			required property var modelData
			implicitWidth: 26; implicitHeight: 24
			round: 999; give: 1
			activeFocusOnTab: false
			tip: modelData ? Tray.name(modelData) : ""
			onTapped: if (modelData.onlyMenu) Ui.show("Home", "background", root.screen); else modelData.activate()
			onMenu: Ui.show("Home", "background", root.screen)
			onMiddle: modelData.secondaryActivate()
			onWheel: n => modelData.scroll(n, false)
			AppIcon { anchors.centerIn: parent; size: 17; icon: parent.parent.modelData ? Tray.picture(parent.parent.modelData) : ""; name: parent.parent.tip }
		}
	}
}
