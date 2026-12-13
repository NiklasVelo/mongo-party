extends RefCounted
## Testbot (--bot) für Mongo Fighters: läuft zum Gegner, schlägt in Reichweite zu, blockt
## manchmal, wenn der Gegner ausholt, springt über Bodenwellen, duckt sich unter Geschossen
## (wenn er klein genug ist) und setzt seinen Spezialangriff passend zur Art ein.
## Stärke über BotLevel (--bot-staerke).

const BotLevel := preload("res://core/bot_level.gd")
const FighterSim := preload("res://minigames/mongo_fighters/fighter_sim.gd")
const FighterMove := preload("res://minigames/mongo_fighters/fighter_move.gd")
const FighterHero := preload("res://minigames/mongo_fighters/fighter_hero.gd")

var _think := 0.0
var _block_left := 0.0
var _crouch_left := 0.0
var _plan := "" # nächster Angriff
var _seen_serial := -1
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


## Eingabe für diesen Schritt. opp: { "pos": Vector2, "flags": int, "hero": FighterHero,
## "move": String (laufender Angriff oder ""), "serial": int } oder leer.
## shots: Geschosse in der Arena [{ "pos": Vector2, "dir": int, "owner_is_me": bool, "height": float }].
func think(delta: float, me: FighterSim, opp: Dictionary, shots: Array) -> Dictionary:
	var input := { "x": 0.0, "jump": false, "crouch": false, "block": false, "attack": "" }
	if opp.is_empty() or me.frozen or me.ko:
		return input
	_think -= delta
	_block_left -= delta
	_crouch_left -= delta
	var opp_pos: Vector2 = opp["pos"]
	var dx := opp_pos.x - me.pos.x
	var dist := absf(dx)
	var dir := signf(dx) if dist > 0.01 else 1.0
	# Gegner holt aus: manchmal blocken
	var serial: int = opp.get("serial", -1)
	if serial != _seen_serial:
		_seen_serial = serial
		if opp.get("move", "") != "" and dist < 3.2 and _rng.randf() < BotLevel.hit_chance(0.35):
			var kind: int = (opp["hero"] as FighterHero).move(opp["move"]).kind
			if kind == FighterMove.Kind.SHOCKWAVE:
				input["jump"] = me.on_ground
			else:
				_block_left = BotLevel.reaction(0.45)
	# Geschoss kommt: ducken, wenn es drüber fliegt, sonst springen
	for shot: Dictionary in shots:
		if shot["owner_is_me"]:
			continue
		var sdx: float = me.pos.x - shot["pos"].x
		if signf(sdx) == float(shot["dir"]) and absf(sdx) < 3.0 and _rng.randf() < BotLevel.hit_chance(0.08):
			var crouch_top := FighterSim.CROUCH_HEIGHT * me.hero.body_scale.y
			if float(shot["bottom"]) > crouch_top:
				_crouch_left = 0.5
			else:
				input["jump"] = me.on_ground
	if _block_left > 0.0:
		input["block"] = true
		return input
	if _crouch_left > 0.0:
		input["crouch"] = true
		return input
	var reach := me.hero.light.hit_offset.x * me.hero.body_scale.x + me.hero.light.hit_size.x / 2.0 + 0.2
	var special := me.hero.special
	# Fernkampf: Spezial aus der Distanz
	if special.kind == FighterMove.Kind.PROJECTILE and dist > 3.5 and me.can_start("special") and _rng.randf() < 0.03:
		input["attack"] = "special"
		return input
	if special.kind == FighterMove.Kind.LUNGE and dist > 2.0 and dist < 5.0 and me.can_start("special") and _rng.randf() < 0.025:
		input["attack"] = "special"
		return input
	if dist > reach:
		input["x"] = dir * (1.0 if BotLevel.level() > 0 else 0.7)
		if me.on_ground and _rng.randf() < 0.006:
			input["jump"] = true
		return input
	# In Reichweite: nach kurzer Überlegung zuschlagen
	if _think <= 0.0:
		_think = BotLevel.reaction(_rng.randf_range(0.12, 0.35))
		var roll := _rng.randf()
		if special.kind in [FighterMove.Kind.SHOCKWAVE, FighterMove.Kind.MELEE] and roll < 0.15:
			_plan = "special"
		elif roll < 0.6:
			_plan = "light"
		else:
			_plan = "heavy"
		if _rng.randf() < 0.1:
			input["x"] = -dir # kurz zurückweichen
			return input
		if me.can_start(_plan):
			input["attack"] = _plan
		elif me.can_start("light"):
			input["attack"] = "light"
	return input
