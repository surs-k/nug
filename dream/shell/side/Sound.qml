// The wheel makes it louder and quieter, the right button mutes it.
import qs.core
import qs.parts

Piece {
	icon: Sound.icon
	color: Sound.muted ? Look.text2 : Look.text
	tip: "Sound: " + Sound.words
	eatsWheel: true
	onWheel: n => Sound.step(n)
	onMenu: Sound.mute()
	onTapped: home("sound")
}
