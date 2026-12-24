import qs.core
import qs.parts

Tile { icon: "nightlight"; name: "Night light"; state: Modes.night ? "Warmer colours" : Settings.night.auto ? "From " + Settings.night.from : "Off"; lit: Modes.night; onTapped: Modes.setNight(!Modes.night) }
