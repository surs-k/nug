import qs.core
import qs.parts

Tile { icon: Net.icon; name: Net.name; state: Net.state; lit: Net.online; switches: false; opens: true; onOpened: Ui.page = "network" }
