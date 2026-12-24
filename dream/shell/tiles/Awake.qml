import qs.core
import qs.parts

Tile { icon: "coffee"; name: "Stay awake"; state: Modes.awake ? "Will not lock" : "Locks after " + Settings.away.lockMinutes + " min"; lit: Modes.awake; onTapped: Modes.awake = !Modes.awake }
