// The lock screen can only be there or not be there. So the screens go dark while
// it starts, stay so behind it, and light up again when it is gone.
// "dream lock" asks for it. The fading is Hyprland's own: this is a flat window that
// comes and goes, and it is only there while the screen is locked. A laptop that is
// folded over has a shorter one, for the moment its picture turns.

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.core

Scope {
	id: root
	property bool on: false
	function fall() { if (Look.pace > 0) on = true }

	// it goes with hyprlock, however that ends, and by itself if hyprlock never comes
	Process {
		running: root.on
		command: ["sh", "-c", 'i=0; until p=$(pgrep -n -u "$(id -u)" -x hyprlock); do i=$((i + 1)); [ "$i" -lt 30 ] || exit; sleep 0.1; done; exec waitpid "$p"']
		onExited: root.on = false
	}

	component Flat: PanelWindow {
		required property var modelData
		screen: modelData
		readonly property int side: Math.max(screen.width, screen.height)        // square, so it covers the screen turned too
		anchors { top: true; left: true }
		implicitWidth: side; implicitHeight: side
		exclusionMode: ExclusionMode.Ignore
		WlrLayershell.layer: WlrLayer.Overlay
		WlrLayershell.namespace: "dusk"            // not "dream-…": those move by themselves
		mask: Region {}                            // nothing to click
	}
	Variants {
		model: root.on ? Quickshell.screens : []
		Flat { color: Qt.alpha(Look.dark ? "black" : Look.base, 0.5) }
	}
	Variants {
		model: Fold.dark ? Quickshell.screens.filter(s => Fold.own(s.name)) : []
		Flat { color: Look.dark ? "black" : Look.base }
	}
}
