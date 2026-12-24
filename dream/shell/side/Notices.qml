// The right button makes the desktop quiet, and loud again.
import qs.core
import qs.parts

Piece {
	icon: Modes.quiet ? "notifications_off" : "notifications"
	color: Modes.quiet ? Look.text2 : Look.text
	dot: Notices.unseen > 0
	tip: Modes.quiet ? "Quiet" : Notices.count === 0 ? "No notifications" : Notices.count === 1 ? "1 notification" : Notices.count + " notifications"
	onMenu: Modes.setQuiet(!Modes.quiet)
	onTapped: home("notices")
}
