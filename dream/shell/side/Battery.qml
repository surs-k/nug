import qs.core
import qs.parts

Piece {
	there: Battery.there
	icon: Battery.icon
	text: Battery.words
	color: Battery.low ? Look.bad : Look.text
	tip: Battery.left
	onTapped: home()
}
