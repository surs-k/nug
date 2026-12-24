// The window you are in, on this screen. A click finds another one.
import QtQuick
import Quickshell.Hyprland
import qs.core
import qs.parts

Piece {
	id: root
	readonly property var mine: Wins.now && Wins.now.monitor?.name === screen?.name ? Wins.now : Wins.recent.find(w => w.workspace.active && w.monitor?.name === root.screen?.name) ?? null
	there: mine !== null
	implicitWidth: Math.min(380, Math.ceil(words.implicitWidth) + 38)
	tip: "Find and start anything"; tipKey: KeyList.hint("launcher")
	onTapped: Ui.show("Launcher", "", screen)
	AppIcon { x: 4; anchors.verticalCenter: parent.verticalCenter; size: 17; icon: Wins.icon(root.mine); name: Wins.name(root.mine) }
	Label { id: words; x: 28; width: root.width - 36; height: parent.height; text: Wins.title(root.mine); font.pixelSize: Look.small }
}
