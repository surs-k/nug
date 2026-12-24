import qs.core
import qs.parts

Tile { icon: Modes.quiet ? "do_not_disturb_on" : "notifications"; name: "Quiet"; state: Modes.quiet ? "Only important ones" : "Off"; lit: Modes.quiet; onTapped: Modes.setQuiet(!Modes.quiet) }
