import qs.core
import qs.parts

Tile { icon: "sports_esports"; name: "Game mode"; state: Modes.game ? "No motion, no pop-ups" : "Off"; lit: Modes.game; onTapped: Modes.setGame(!Modes.game) }
