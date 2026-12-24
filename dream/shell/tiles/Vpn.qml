import qs.core
import qs.parts

Tile { there: Vpn.there; icon: Vpn.icon; name: "VPN"; state: Vpn.words; lit: Vpn.on; opens: true; onTapped: Vpn.flip(); onOpened: Ui.page = "vpn" }
