// A soft dark rim round light words, or a light one round dark words, where they lie on
// a picture with nothing between.

import QtQuick
import QtQuick.Effects
import qs.core

MultiEffect {
	shadowEnabled: true
	shadowColor: Look.dark ? "black" : "white"
	shadowOpacity: 0.9
	shadowBlur: 0.35
	shadowVerticalOffset: Look.dark ? 1 : 0
	blurMax: 16
}
