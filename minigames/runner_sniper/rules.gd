extends RefCounted
## Alle Stellschrauben von „Sniper vs Runner“ an einer Stelle.
## Entfernungen in Metern, Zeiten in Sekunden.

# --- Ablauf ---
const ROUNDS := 3
const PREP_TIME := 4.0
const ROUND_TIME := 75.0
const END_TIME := 4.0
## So lange darf der Sniper nach dem Start noch nicht schießen.
const HEAD_START := 5.0
## Alle Sniper raus: so lange haben die übrigen Runner noch freie Bahn.
const FREE_RUN_TIME := 12.0
## Alle übrigen Runner sind im Ziel: so lange dauert das Duell mit dem Sniper höchstens.
const DUEL_TIME := 20.0
## Sniper je Durchgang nach Spielerzahl (Index = Spielerzahl).
const SNIPERS: Array[int] = [0, 1, 1, 1, 1, 2, 2, 2, 2, 2, 2, 3, 3]

# --- Gewehr (Sniper und Runner im Ziel) ---
const MAG_SIZE := 3
const RELOAD_TIME := 3.0
const SHOT_COOLDOWN := 1.0
## So lange muss der Laser an sein, bevor man schießen kann.
const AIM_MIN := 0.6
## So lange kann man am Stück zielen, dann geht der Laser aus ...
const AIM_MAX := 6.0
## ... und bleibt so lange aus. Die Reserve lädt sich ohne Zielen doppelt so schnell auf.
const AIM_REST := 1.5
const SHOT_RANGE := 150.0
## Gewehr der Runner im Rohbau: mehr Schuss, schneller nachladen und schießen, Laser fast sofort
## bereit. Der Vorteil dafür, dass sie es bis ins Ziel geschafft haben.
const RUNNER_MAG_SIZE := 5
const RUNNER_RELOAD_TIME := 2.0
const RUNNER_SHOT_COOLDOWN := 0.5
const RUNNER_AIM_MIN := 0.25


## Werte je Gewehr (gun["runner"]: Gewehr eines Runners im Ziel).
static func mag_size(gun: Dictionary) -> int:
	return RUNNER_MAG_SIZE if gun.get("runner", false) else MAG_SIZE


static func reload_time(gun: Dictionary) -> float:
	return RUNNER_RELOAD_TIME if gun.get("runner", false) else RELOAD_TIME


static func shot_cooldown(gun: Dictionary) -> float:
	return RUNNER_SHOT_COOLDOWN if gun.get("runner", false) else SHOT_COOLDOWN


static func aim_min(gun: Dictionary) -> float:
	return RUNNER_AIM_MIN if gun.get("runner", false) else AIM_MIN

# --- Runner ---
const DASH_SPEED := 17.0
const DASH_TIME := 0.22
const DASH_COOLDOWN := 5.0

# --- Rauch ---
const SMOKE_FIRST := 7.0
const SMOKE_MIN_WAIT := 11.0
const SMOKE_MAX_WAIT := 16.0
const SMOKE_DURATION := 6.0
const SMOKE_RADIUS := 4.0
## Ausgeschiedene Runner werfen Rauch; die Wartezeit teilen sich alle gemeinsam.
const GHOST_SMOKE_COOLDOWN := 10.0

# --- Punkte je Durchgang (beide Rollen höchstens 5) ---
const POINTS_SECTION := 1 # Markt, Baustelle und Ziel
const POINTS_SNIPER_HIT := 2 # Runner erschießt einen Sniper (einmal je Durchgang)
const POINTS_SNIPER_MAX := 5 # alle Runner erwischt
## So viel zählt für den Sniper ein Runner, der bei Zeitablauf nicht im Ziel ist.
const STALLED_VALUE := 0.5

# --- Plausibilitätsprüfung des Servers ---
## Erlaubtes Tempo = Lauftempo x diesen Faktor; der Vorrat fängt Netzwerkruckler ab.
const MOVE_TOLERANCE := 1.2
const MOVE_BUDGET := 6.0
const DASH_BUDGET := 5.0
## Höchste Abweichung der Schussrichtung vom sichtbaren Laser (Bogenmaß).
const AIM_TOLERANCE := 0.35
## Spielraum für Zeitprüfungen (Netzwerkschwankungen).
const TIME_GRACE := 0.15
