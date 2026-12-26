// How much of the computer is in use, in percent: the parts you chose in Settings,
// Island. A click opens the rest.
import QtQuick
import Quickshell
import qs.core
import qs.parts

Tap {
	id: root
	readonly property var screen: QsWindow.window?.screen ?? null
	implicitWidth: all.implicitWidth + 16
	implicitHeight: 24
	round: 999
	give: 1
	activeFocusOnTab: false
	tip: all.told
	Accessible.name: tip
	onTapped: Ui.show("Computer", "", screen)
	Percents { id: all; x: 8; parts: Load.chosen }
}
