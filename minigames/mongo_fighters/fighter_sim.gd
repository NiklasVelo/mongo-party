extends RefCounted
## Bewegung und Zustand eines Kämpfers in seiner Arena (2D von der Seite: x nach rechts, y nach
## oben, Boden bei y = 0, Mitte der Arena bei x = 0).
##
## Jeder Spieler rechnet seinen eigenen Kämpfer selbst (sofortige Steuerung, wie die Lauf-Spiele)
## und schickt den Zustand an den Server. Treffer, Lebenspunkte und Sieg entscheidet nur der
## Server (mongo_fighters.gd); ein Treffer kommt hier über apply_hit() an.
## Ohne Autoloads, damit der Test sie direkt prüfen kann.

const FighterHero := preload("res://minigames/mongo_fighters/fighter_hero.gd")
const FighterMove := preload("res://minigames/mongo_fighters/fighter_move.gd")

const GRAVITY := 28.0
## Wände der Arena (Füße höchstens so weit von der Mitte, minus halbe Körperbreite).
const HALF_WIDTH := 7.0
const BODY_HALF := 0.35
const STAND_HEIGHT := 1.9
const CROUCH_HEIGHT := 1.15
## So weit rückt die Trefferbox eines Nahkampfangriffs aus der Hocke nach unten.
const CROUCH_DROP := 0.6
## Näher kommen sich zwei Kämpfer nicht (sie schieben sich weg).
const PUSH_GAP := 0.8
## Bodenhaftung: so schnell bremst ein Kämpfer am Boden ohne Eingabe (m/s²).
const FRICTION := 30.0
## Steuerung in der Luft (Anteil vom Lauftempo).
const AIR_CONTROL := 0.75
const MOVE_KEYS: Array[String] = ["light", "heavy", "special"]

## Bits in flags() (für das Netz).
const FLAG_RIGHT := 1
const FLAG_GROUND := 2
const FLAG_CROUCH := 4
const FLAG_BLOCK := 8
const FLAG_STUN := 16
const FLAG_KO := 32

var hero: FighterHero
var pos := Vector2.ZERO
var vel := Vector2.ZERO
## Blickrichtung: 1 = rechts, -1 = links.
var facing := 1
var on_ground := true
var crouching := false
var blocking := false
## Laufender Angriff ("" = keiner), seit wann (Sekunden) und ob aus der Hocke.
var move_key := ""
var move_time := 0.0
var move_crouched := false
## Zählt jeden begonnenen Angriff (fremde Rechner erkennen daran einen neuen).
var move_serial := 0
## Restzeit der Benommenheit nach einem Treffer (auch Blocken).
var hitstun := 0.0
var stun_blocked := false
var jumps_left := 0
var ko := false
## Vor dem „KÄMPFT!“ und nach dem Kampf: keine Steuerung.
var frozen := true
## Eigene Uhr (Sekunden), für Abklingzeiten.
var time := 0.0
var _ready_at: Dictionary = {} # Angriff -> ab dieser Zeit wieder erlaubt


func _init(p_hero: FighterHero = null) -> void:
	hero = p_hero


func reset(x: float, p_facing: int) -> void:
	pos = Vector2(x, 0.0)
	vel = Vector2.ZERO
	facing = p_facing
	on_ground = true
	crouching = false
	blocking = false
	move_key = ""
	move_time = 0.0
	hitstun = 0.0
	ko = false
	jumps_left = hero.air_jumps if hero else 0
	_ready_at.clear()


func current_move() -> FighterMove:
	return hero.move(move_key) if hero and move_key != "" else null


## Ein Schritt. input: { "x": -1..1, "jump": bool (gerade gedrückt), "crouch": bool, "block": bool,
## "attack": "" oder "light"/"heavy"/"special" (gerade gedrückt) }.
## other: Füße des Gegners (null = keiner da). Liefert den gerade begonnenen Angriff oder "".
func tick(delta: float, input: Dictionary, other: Variant) -> String:
	time += delta
	var started := ""
	var x_in := clampf(float(input.get("x", 0.0)), -1.0, 1.0)
	var can_act := not frozen and not ko and hitstun <= 0.0
	hitstun = maxf(0.0, hitstun - delta)
	if hitstun <= 0.0:
		stun_blocked = false
	var move := current_move()
	if move:
		move_time += delta
		if move_time >= move.total():
			move_key = ""
			move = null
	if can_act and move == null:
		crouching = on_ground and bool(input.get("crouch", false))
		blocking = on_ground and bool(input.get("block", false))
		var attack := String(input.get("attack", ""))
		if attack != "" and can_start(attack):
			started = attack
			_start(attack)
			move = current_move()
		elif bool(input.get("jump", false)) and not blocking:
			if on_ground:
				vel.y = hero.jump_speed
				on_ground = false
				crouching = false
			elif jumps_left > 0:
				jumps_left -= 1
				vel.y = hero.jump_speed * 0.9
	elif not can_act:
		crouching = crouching and on_ground and not ko
		blocking = blocking and stun_blocked
	# Waagerecht
	if move:
		if on_ground:
			if move.kind == FighterMove.Kind.LUNGE and move.is_active_at(move_time):
				vel.x = facing * move.lunge_speed
			else:
				vel.x = move_toward(vel.x, 0.0, FRICTION * 2.0 * delta)
	elif can_act and not blocking and not crouching:
		var target := x_in * hero.walk_speed * (1.0 if on_ground else AIR_CONTROL)
		if on_ground:
			vel.x = target
		else:
			vel.x = move_toward(vel.x, target, hero.walk_speed * 4.0 * delta)
	elif on_ground:
		vel.x = move_toward(vel.x, 0.0, FRICTION * delta)
	# Senkrecht
	vel.y -= GRAVITY * delta
	pos += vel * delta
	if pos.y <= 0.0:
		pos.y = 0.0
		if vel.y < 0.0:
			vel.y = 0.0
		if not on_ground:
			on_ground = true
			jumps_left = hero.air_jumps
			# Landung bricht Luftangriffe ab
			if move and move_time < move.total() and not move.is_active_at(move_time) and move_time > move.startup:
				move_key = ""
	else:
		on_ground = false
	# Gegner nicht durchlaufen, Wände
	if other is Vector2:
		var o: Vector2 = other
		var dx := pos.x - o.x
		var gap := PUSH_GAP * width_scale()
		if absf(dx) < gap and absf(pos.y - o.y) < 1.5:
			var side := signf(dx) if absf(dx) > 0.01 else float(-facing)
			pos.x = o.x + side * gap
		if on_ground and move_key == "" and can_act:
			facing = 1 if o.x >= pos.x else -1
	var limit := HALF_WIDTH - BODY_HALF * width_scale()
	pos.x = clampf(pos.x, -limit, limit)
	return started


## Darf dieser Angriff jetzt beginnen (Abklingzeit, Boden/Luft)?
func can_start(key: String) -> bool:
	var move := hero.move(key) if hero else null
	if move == null or move_key != "" or hitstun > 0.0 or ko or frozen:
		return false
	if not on_ground and not move.air_ok:
		return false
	return time >= float(_ready_at.get(key, 0.0))


## Restliche Abklingzeit eines Angriffs (für die Anzeige).
func cooldown_left(key: String) -> float:
	return maxf(0.0, float(_ready_at.get(key, 0.0)) - time)


func _start(key: String) -> void:
	var move := hero.move(key)
	move_key = key
	move_time = 0.0
	move_crouched = crouching
	move_serial += 1
	blocking = false
	_ready_at[key] = time + maxf(move.cooldown, move.total())


## Treffer vom Server: Angriff abbrechen, wegstoßen, benommen.
func apply_hit(knockback: Vector2, stun: float, blocked: bool) -> void:
	move_key = ""
	vel = knockback * (hero.knockback_taken if hero else 1.0)
	hitstun = stun
	stun_blocked = blocked
	blocking = blocked
	if vel.y > 0.0:
		on_ground = false


func knock_out(from_dir: int) -> void:
	ko = true
	move_key = ""
	blocking = false
	crouching = false
	vel = Vector2(from_dir * 5.0, 6.0)
	on_ground = false


func flags() -> int:
	var f := 0
	if facing > 0:
		f |= FLAG_RIGHT
	if on_ground:
		f |= FLAG_GROUND
	if crouching:
		f |= FLAG_CROUCH
	if blocking:
		f |= FLAG_BLOCK
	if hitstun > 0.0:
		f |= FLAG_STUN
	if ko:
		f |= FLAG_KO
	return f


func width_scale() -> float:
	return hero.body_scale.x if hero else 1.0


# --- Geometrie (gleich auf Server und Clients) ----------------------------------------

## Trefferzone eines Kämpfers (Füße bei pos).
static func hurtbox(p_hero: FighterHero, feet: Vector2, crouched: bool) -> Rect2:
	var s := p_hero.body_scale if p_hero else Vector3.ONE
	var h := (CROUCH_HEIGHT if crouched else STAND_HEIGHT) * s.y
	var w := BODY_HALF * s.x
	return Rect2(feet.x - w, feet.y, w * 2.0, h)


## Trefferbox eines Angriffs, ausgehend von den Füßen origin (y nach oben).
static func hitbox(p_hero: FighterHero, move: FighterMove, origin: Vector2, p_facing: int, crouched: bool) -> Rect2:
	var s := p_hero.body_scale if p_hero else Vector3.ONE
	var center := Vector2(origin.x + move.hit_offset.x * s.x * p_facing, origin.y + move.hit_offset.y * s.y)
	if crouched and move.kind in [FighterMove.Kind.MELEE, FighterMove.Kind.LUNGE]:
		center.y = maxf(origin.y + 0.35, center.y - CROUCH_DROP)
	var size := Vector2(move.hit_size.x * s.x, move.hit_size.y * s.y)
	return Rect2(center - size / 2.0, size)


## Wo die Füße des Angreifers t Sekunden nach Beginn sind (Start p0, Tempo v0): am Boden
## stehen sie (außer beim Vorstoß), in der Luft fliegen sie weiter. Server und Werfer rechnen so.
static func move_origin(move: FighterMove, p0: Vector2, v0: Vector2, p_facing: int, t: float, half_width := BODY_HALF) -> Vector2:
	var p := p0
	if p0.y > 0.01 or v0.y > 0.01:
		p = p0 + v0 * t + Vector2(0.0, -0.5 * GRAVITY * t * t)
		p.y = maxf(0.0, p.y)
	elif move.kind == FighterMove.Kind.LUNGE:
		p.x += p_facing * move.lunge_speed * clampf(t - move.startup, 0.0, move.active)
	var limit := HALF_WIDTH - half_width
	p.x = clampf(p.x, -limit, limit)
	return p
