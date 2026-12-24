import qs.core
import qs.parts

Piece {
	there: Vpn.there
	icon: Vpn.icon
	color: Vpn.blocks ? Look.bad : Vpn.on ? Look.text : Look.text2
	tip: "VPN: " + Vpn.words
	onTapped: home("vpn")
}
