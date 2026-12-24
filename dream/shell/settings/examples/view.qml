// A view of the island of my own. A key opens it with:  open NAME
import QtQuick
import qs.core
import qs.parts

Item {
	required property var island
	implicitWidth: 320
	implicitHeight: 120
	Label { anchors.centerIn: parent; text: "Hello"; font.pixelSize: Look.title }
}
