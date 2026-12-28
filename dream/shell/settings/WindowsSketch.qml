// A corner of the desktop at its real size, so a change to the space, the
// frame or the see-through shows here before you look at your own windows.

import QtQuick
import QtQuick.Effects
import Quickshell.Widgets
import qs.core
import qs.parts

Item {
	id: root
	implicitHeight: 208
	readonly property int gap: Settings.windows.gap ?? Look.l.gap
	readonly property string edge: Settings.windows.edge
	readonly property int frame: edge === "fine" ? 1 : edge === "glow" ? 0 : Settings.windows.border
	readonly property real middle: Math.round(width * 0.58)
	Component.onCompleted: Papers.refresh()

	component Pane: Item {
		id: pane
		property bool used: false
		property string words
		readonly property real through: used ? { glass: 0.88, clear: 0.78 }[See.front] ?? 1 : Settings.windows.others
		readonly property bool soft: Settings.windows.blur && (used ? See.front !== "clear" : !Settings.windows.sharp)
		readonly property bool lit: used && root.edge === "glow"
		RectangularShadow { visible: Settings.windows.shadow || root.edge === "glow"; anchors.fill: parent; radius: Look.round; blur: parent.lit ? 34 : 18; color: parent.lit ? Look.fade(Look.accent, 0.62) : Qt.rgba(0, 0, 0, Look.dark ? 0.35 : 0.16) }
		ClippingRectangle {
			anchors.fill: parent
			radius: Look.round
			color: "transparent"
			// what lies behind it, soft when blur is on
			Item {
				anchors.fill: parent
				visible: pane.through < 1
				clip: true
				Paper { id: under; radius: 0; x: -pane.x; y: -pane.y; width: root.width; height: root.height; paper: Papers.now; layer.enabled: pane.soft; layer.effect: MultiEffect { blurEnabled: true; blurMax: 48; blur: 1; autoPaddingEnabled: false; brightness: Look.dark ? -0.12 : 0.02 } }
			}
			Rectangle { anchors.fill: parent; color: Look.fade(Look.mix(Look.base, Look.text, Look.dark ? 0.06 : 0), pane.through) }
			Rectangle { anchors.fill: parent; color: "transparent"; radius: Look.round; border { width: root.frame; color: pane.used ? root.edge === "fine" ? Look.fade(Look.text, 0.6) : Look.accent : Look.fade(Look.text, Look.dark ? 0.14 : 0.18) } visible: root.frame > 0 }
		}
		Label { x: 16 + root.frame; y: 12 + root.frame; width: parent.width - 2 * x; opacity: pane.through; text: pane.words }
		Column {
			visible: parent.height > 96
			x: 16 + root.frame; y: 44 + root.frame
			spacing: 8
			opacity: pane.through
			Repeater { model: [0.72, 0.86, 0.58]; Rectangle { required property real modelData; width: (pane.width - 32 - 2 * root.frame) * modelData; height: 6; radius: Look.round === 0 ? 0 : 3; color: Look.fade(Look.text, 0.22) } }
		}
	}

	ClippingRectangle {
		anchors.fill: parent
		radius: Look.roundCard
		color: Look.base
		Paper { radius: 0; anchors.fill: parent; paper: Papers.now }
		Pane { used: true; words: "The window you are in"; x: root.gap; y: root.gap; width: root.middle - root.gap; height: root.height + 40 }
		Pane { words: "Another one"; x: root.middle + root.gap; y: root.gap; width: root.width - root.middle - 2 * root.gap; height: Math.round((root.height - 3 * root.gap) / 2) }
		Pane { words: "And another"; x: root.middle + root.gap; y: 2 * root.gap + Math.round((root.height - 3 * root.gap) / 2); width: root.width - root.middle - 2 * root.gap; height: Math.round((root.height - 3 * root.gap) / 2) }
	}
}
