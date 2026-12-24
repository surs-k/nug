import qs.core
import qs.parts

Piece {
	there: Updates.count > 0
	icon: "system_update_alt"
	text: Updates.count
	tip: Updates.count === 1 ? "1 update waits" : Updates.count + " updates wait"
	onTapped: home("updates")
}
