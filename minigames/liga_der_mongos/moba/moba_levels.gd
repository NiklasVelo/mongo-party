extends RefCounted
## Stufen und Erfahrung (Etappe 2, einfache Form): Erfahrung gibt es für besiegte Vasallen,
## Champions und Türme in der Nähe. Jede Stufe macht den Champion zäher und stärker; die
## Fähigkeitswerte selbst bleiben, nur der Schaden wächst mit.

const MAX_LEVEL := 6
const HP_PER_LEVEL := 0.08
const DAMAGE_PER_LEVEL := 0.07
## Erfahrung für einen besiegten Vasallen, Champion, Turm.
const XP_MINION := 14.0
const XP_CHAMPION := 45.0
const XP_TOWER := 80.0
## Wer so nah an einem besiegten Gegner steht, bekommt Erfahrung.
const SHARE_RADIUS := 13.0


## Erfahrung, die von Stufe level auf level + 1 fehlt.
static func xp_needed(level: int) -> float:
	return 40.0 + 20.0 * (level - 1)


static func hp_bonus(level: int) -> float:
	return HP_PER_LEVEL * (level - 1)


static func damage_scale(level: int) -> float:
	return 1.0 + DAMAGE_PER_LEVEL * (level - 1)
