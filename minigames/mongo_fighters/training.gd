extends Node3D
## Übungskampf für die Probe von Mongo Fighters: Jeder steht allein mit einem Sandsack auf einer Wippfeder in seiner Arena
## und probiert Schlag, starken Schlag, Spezial und Blocken durch (Schritte oben im Bild). Ist das Blocken dran, holt der
## Sack aus und schwingt zurück. Rechnet nur der eigene Rechner, mit denselben Trefferboxen wie der Server im Kampf
## (fighter_sim.gd). Danach bleibt nichts davon übrig.

const FighterSim := preload("res://minigames/mongo_fighters/fighter_sim.gd")
const FighterMove := preload("res://minigames/mongo_fighters/fighter_move.gd")
const FighterHero := preload("res://minigames/mongo_fighters/fighter_hero.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")

## Trefferzone des Sacks (Füße in der Mitte) und so weit reicht er beim Zurückschwingen.
const BODY := Vector2(0.8, 1.85)
const REACH := 2.4
## So lange holt der Sack aus (die Zeit zum Blocken), und so lange ist danach Pause.
const WIND_UP := 0.9
const SWING_PAUSE := 1.6
const SWING_STUN := 0.35
## Reihenfolge der Schritte; geschafft ist einer, sobald er einmal klappt, auch außer der Reihe.
const STEPS: Array[String] = ["light", "heavy", "special", "block"]
const ACTIONS := { "light": &"primary", "heavy": &"aim", "special": &"interact", "block": &"dash" }

signal step_done(key: String)
## Der Sack hat getroffen. blocked: Der Spieler hat geblockt.
signal swung(blocked: bool)
## Der eigene Angriff trifft: Angriff und Ort (Arena-Koordinaten).
signal struck(move: FighterMove, at: Vector2)
## Der Angriff wirft ein Geschoss ab diesem Ort.
signal thrown(at: Vector2, facing: int, key: String)

var done: Dictionary = {} # Schritt -> true
## Mitte des Sacks in der Arena (x).
var spot := 2.0

var _bag := Node3D.new() # pendelt um den Fuß
var _attack: Dictionary = {}
var _tilt := 0.0
var _tilt_speed := 0.0
var _swing := -1.0 # >= 0: holt gerade aus (Sekunden)
var _pause := 0.6


func build() -> void:
	position.x = spot
	add_child(_bag)
	var red := Color(0.8, 0.2, 0.17)
	var leather := Color(0.94, 0.9, 0.82)
	var dark := Color(0.2, 0.16, 0.2)
	var foot := LowPoly.new(5)
	foot.cone(0.62, 0.5, 0.16, Vector3.ZERO, dark, 16)
	for i in 4: # Feder
		foot.cone(0.2, 0.2, 0.05, Vector3(0, 0.18 + i * 0.09, 0), Color(0.75, 0.77, 0.82), 12)
	foot.commit(self)
	var poly := LowPoly.new(6)
	poly.cone(0.3, 0.42, 0.25, Vector3(0, 0.5, 0), red.darkened(0.15), 14)
	poly.cone(0.42, 0.42, 0.4, Vector3(0, 0.75, 0), red, 14)
	poly.cone(0.43, 0.43, 0.16, Vector3(0, 1.15, 0), leather, 14)
	poly.cone(0.42, 0.4, 0.35, Vector3(0, 1.31, 0), red, 14)
	poly.cone(0.4, 0.2, 0.2, Vector3(0, 1.66, 0), red.darkened(0.1), 14)
	# Grimmiges Gesicht zur Kamera
	for x: float in [-0.14, 0.14]:
		poly.block(Vector3(0.1, 0.1, 0.05), Vector3(x, 1.5, 0.4), Color.WHITE)
		poly.block(Vector3(0.045, 0.06, 0.06), Vector3(x - 0.02, 1.49, 0.405), Color(0.05, 0.03, 0.05))
		poly.block(Vector3(0.16, 0.035, 0.07), Vector3(x, 1.575, 0.4), dark, Vector3(0, 0, 0.35 * signf(x)))
	poly.block(Vector3(0.2, 0.04, 0.05), Vector3(0, 1.36, 0.41), dark)
	poly.commit(_bag)


## Ein Physikschritt. started: Angriff, der gerade begann ("" = keiner), p0/v0/crouched: Stand davor.
func step(delta: float, sim: FighterSim, started: String, p0: Vector2, v0: Vector2, crouched: bool) -> void:
	if started != "":
		_attack = { "key": started, "move": sim.hero.move(started), "p0": p0, "v0": v0, "face": sim.facing, "crouched": crouched, "t": 0.0 }
	_attack_step(delta, sim)
	_swing_step(delta, sim)
	# Pendel: Die Feder zieht den Sack wieder gerade
	if _swing < 0.0:
		_tilt_speed += (-90.0 * _tilt - 5.0 * _tilt_speed) * delta
		_tilt = clampf(_tilt + _tilt_speed * delta, -0.9, 0.9)
	_bag.rotation.z = -_tilt


func hurtbox() -> Rect2:
	return Rect2(spot - BODY.x / 2.0, 0.0, BODY.x, BODY.y)


## Nächster Schritt, "" = alles geschafft.
func next_step() -> String:
	for key in STEPS:
		if not done.has(key):
			return key
	return ""


func is_winding_up() -> bool:
	return _swing >= 0.0


## Treffer auf den Sack, auch durch ein Geschoss (dir: wohin er kippt).
func take_hit(key: String, move: FighterMove, dir: int, at: Vector2) -> void:
	_tilt_speed = dir * (4.0 + move.damage * 0.35)
	_swing = -1.0
	_pause = maxf(_pause, 0.7)
	struck.emit(move, at)
	_finish(key)


func _finish(key: String) -> void:
	if not done.has(key):
		done[key] = true
		step_done.emit(key)


func _attack_step(delta: float, sim: FighterSim) -> void:
	if _attack.is_empty():
		return
	var move: FighterMove = _attack["move"]
	_attack["t"] += delta
	var t: float = _attack["t"]
	if t > move.total() or sim.hitstun > 0.0:
		_attack = {}
		return
	var origin := FighterSim.move_origin(move, _attack["p0"], _attack["v0"], _attack["face"], t, FighterSim.BODY_HALF * sim.width_scale())
	if move.kind == FighterMove.Kind.PROJECTILE:
		if t >= move.startup:
			thrown.emit(Vector2(origin.x + _attack["face"] * 0.6 * sim.width_scale(), origin.y + move.projectile_height), _attack["face"], _attack["key"])
			_attack = {}
		return
	if not move.is_active_at(t):
		return
	var box := FighterSim.hitbox(sim.hero, move, origin, _attack["face"], _attack["crouched"])
	if box.intersects(hurtbox()):
		var key: String = _attack["key"]
		var dir := 1 if origin.x < spot else -1
		_attack = {}
		take_hit(key, move, dir, box.intersection(hurtbox()).get_center())


## Schwingt zurück, sobald das Blocken dran ist: deutlich nach hinten ausholen, dann zuschlagen.
func _swing_step(delta: float, sim: FighterSim) -> void:
	var side := 1 if sim.pos.x < spot else -1 # der Sack kippt vom Spieler weg und schwingt zu ihm hin
	if _swing < 0.0:
		_pause -= delta
		if _pause <= 0.0 and next_step() == "block":
			_swing = 0.0
		return
	_swing += delta
	_tilt = side * 0.62 * sin(minf(_swing / (WIND_UP * 0.7), 1.0) * PI / 2.0)
	if _swing < WIND_UP:
		return
	_swing = -1.0
	_pause = SWING_PAUSE
	_tilt_speed = -side * 13.0
	if absf(sim.pos.x - spot) > REACH or sim.pos.y > BODY.y:
		return
	var blocked := sim.blocking and (sim.facing > 0) == (sim.pos.x < spot)
	sim.apply_hit(Vector2(-side * (2.0 if blocked else 6.0), 0.0 if blocked else 2.5), SWING_STUN * (0.6 if blocked else 1.0), blocked)
	swung.emit(blocked)
	if blocked:
		_finish("block")


# --- Anzeige ------------------------------------------------------------------------------------

## Leiste mit den vier Schritten: Taste und Name, der nächste pulsiert, was geklappt hat, bekommt einen Haken.
class Steps extends HudKit.Widget:
	const CELL := Vector2(190, 86)
	const GAP := 12.0
	const NAMES := { "light": "Schlag", "heavy": "Starker Schlag", "special": "Spezial", "block": "Blocken" } # loc
	var training: Node3D
	var _time := 0.0

	func _init() -> void:
		super()
		size = Vector2(4.0 * CELL.x + 3.0 * GAP, CELL.y)

	func _tick(delta: float) -> bool:
		_time += delta
		return true

	func _draw() -> void:
		if training == null:
			return
		var next: String = training.next_step()
		for i in STEPS.size():
			var key := STEPS[i]
			var ok: bool = training.done.has(key)
			var at := Vector2(i * (CELL.x + GAP), 0)
			var color := HudKit.GREEN if ok else PartyTheme.GOLD if key == next else Color(0.6, 0.55, 0.7)
			var pulse := 0.5 + 0.5 * sin(_time * 6.0) if key == next else 0.0
			draw_style_box(HudKit.Draw.panel(color, Color(PartyTheme.NIGHT.lerp(PartyTheme.GOLD, snappedf(pulse, 0.25) * 0.2), 0.92), 4 if key == next else 2), Rect2(at, CELL))
			if ok:
				HudKit.Draw.symbol(self, &"check", at + Vector2(CELL.x / 2.0, 30), 18.0, color)
			else:
				HudKit.Draw.title(self, at + Vector2(6, 42), Keybinds.label(ACTIONS[key]), 26, Color.WHITE, CELL.x - 12, HORIZONTAL_ALIGNMENT_CENTER)
			HudKit.Draw.text(self, at + Vector2(6, 72), Loc.t(NAMES[key]), 18, color.lightened(0.3), CELL.x - 12, HORIZONTAL_ALIGNMENT_CENTER)
