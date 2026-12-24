import qs.core
import qs.parts

Tile { there: Bt.there; icon: Bt.icon; name: "Bluetooth"; state: Bt.words; lit: Bt.on; opens: true; onTapped: Bt.set(!Bt.on); onOpened: Ui.page = "bluetooth" }
