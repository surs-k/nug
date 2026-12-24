// A piece beside the island of my own: an icon, a word if it helps, a click.
// Put it at the left or the right in Settings, Island, Pieces beside the island.
import qs.core
import qs.parts

Piece {
	icon: "favorite"
	text: "NAME"
	tip: "Says hello"
	onTapped: Ui.tell("Word", { icon: "favorite", text: "Hello" })
}
