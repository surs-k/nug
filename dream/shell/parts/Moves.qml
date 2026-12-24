// How things make room for one another. A Column, Row, Flow or Grid takes it:
//   Column { move: Moves {} }

import QtQuick
import qs.core

Transition {
	NumberAnimation { properties: "x,y"; duration: Look.settle; easing.type: Easing.BezierSpline; easing.bezierCurve: Look.curve }
}
