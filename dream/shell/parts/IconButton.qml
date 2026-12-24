// A button that is only an icon. Give it a tip, so it can say its name.

import QtQuick
import qs.core

Tap {
	id: root
	property string icon
	property real size: 20
	property bool fill: false
	property color color: on ? Look.accentInk : Look.text

	implicitWidth: Look.target
	implicitHeight: Look.target
	round: Look.round === 0 ? 0 : 999
	Icon { anchors.centerIn: parent; name: root.icon; size: root.size; fill: root.fill || root.on; color: root.color }
}
