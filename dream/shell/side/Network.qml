import qs.core
import qs.parts

Piece {
	icon: Net.icon
	color: Net.trouble ? Look.warn : Net.online ? Look.text : Look.text2
	tip: Net.name + ", " + Net.state
	onTapped: home("network")
}
