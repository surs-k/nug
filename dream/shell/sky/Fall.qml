// A shooting star over the windows: a message comes, and the sky is covered. This sheet
// is only there while it falls, and nothing on it can be clicked.

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core

PanelWindow {
	id: win
	required property var modelData
	screen: modelData
	anchors { top: true; left: true; right: true }
	implicitHeight: Math.round(modelData.height * 0.34)
	exclusionMode: ExclusionMode.Ignore
	color: "transparent"
	mask: Region {}
	WlrLayershell.layer: WlrLayer.Overlay
	WlrLayershell.namespace: "dream-arrive"
	Meteor { width: win.modelData.width; height: win.modelData.height; Component.onCompleted: fall(); onLanded: Sky.falling = null }
}
