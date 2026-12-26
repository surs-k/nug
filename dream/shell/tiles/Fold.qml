import qs.core
import qs.parts

// only while the laptop is folded over
Tile { there: Fold.folded || Fold.turns !== 0; icon: Fold.held ? "screen_lock_rotation" : "screen_rotation"; name: "Turning"; state: Fold.held ? "Stays this way" : "With the laptop"; lit: !Fold.held; onTapped: Fold.held = !Fold.held }
