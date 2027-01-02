extends Node3D
## Ich-Sicht von Mongo Royale (unter der Erde, auch beim Zuschauen): beide Arme der Figur mit dem, was sie in der Hand hat, vor
## der Kamera. Farbe und Ärmel kommen von der Figur, die Arme sind dieselben Quader wie in der Außensicht, dazu kantige Hände.
## Nur Bild: keine Kollision, kein Einfluss aufs Zielen. Hängt an der Kamera; br_combat.gd ruft jedes Bild show_state() auf.
##
## Alles ist um NEAR verkleinert und entsprechend näher an der Kamera: Das sieht genau gleich aus, steckt aber nicht in
## Wänden und Türen, vor denen man steht.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const Mesher := preload("res://minigames/battle_royale/br_mesher.gd")
const Models := preload("res://minigames/battle_royale/br_models.gd")
const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")

const NEAR := 0.4
const ITEM_SCALE := 0.8
## Lage des Gegenstands vor der Kamera (m): Hüfte, im Anschlag
const HIP := Vector3(0.27, -0.3, -0.85)
const AIM := Vector3(0.0, -0.24, -0.85)
## Schultern und leere Hände vor der Kamera; links gespiegelt
const SHOULDER := Vector3(0.4, -0.72, 0.1)
const REST := Vector3(0.34, -0.4, -0.78)
## Dicke der Arme als Anteil der Figur (dort 18 cm)
const ARM_THICK := 0.66
## So weit ist es bei der Figur vom Schultergelenk bis zum Ende des Arms
const ARM_LONG := 0.57
const RAISE_TIME := 0.24

## Wie eine Hand greift: um einen Griff (Pistolengriff), von unten um den Vorderschaft oder von der Seite
enum Hold { GRIP, UNDER, SIDE }
## Je Art die Stellen am Modell: [rechte Hand, ihr Griff, linke Hand (INF = frei), ihr Griff]
const GRIPS := {
	"pistol": [Vector3(0, -0.13, 0.035), Hold.GRIP, Vector3(-0.03, -0.165, 0.0), Hold.GRIP],
	"smg": [Vector3(0, -0.14, 0.075), Hold.GRIP, Vector3(0, -0.035, -0.31), Hold.UNDER],
	"rifle": [Vector3(0, -0.14, 0.085), Hold.GRIP, Vector3(0, -0.055, -0.4), Hold.UNDER],
	"shotgun": [Vector3(0, -0.07, 0.15), Hold.GRIP, Vector3(0, -0.07, -0.38), Hold.UNDER],
	"sniper": [Vector3(0, -0.13, 0.115), Hold.GRIP, Vector3(0, -0.055, -0.42), Hold.UNDER],
	"rocket": [Vector3(0, -0.15, -0.1), Hold.GRIP, Vector3(0, -0.13, -0.36), Hold.GRIP],
	"grenade": [Vector3(0.03, -0.08, 0.07), Hold.SIDE, Vector3.INF, Hold.GRIP],
	"bandage": [Vector3(0.15, -0.03, 0.05), Hold.SIDE, Vector3(-0.15, -0.03, 0.05), Hold.SIDE],
	"medkit": [Vector3(0.23, -0.04, 0.05), Hold.SIDE, Vector3(-0.23, -0.04, 0.05), Hold.SIDE],
	"shield": [Vector3(0.13, -0.08, 0.05), Hold.SIDE, Vector3(-0.13, -0.12, 0.05), Hold.SIDE],
	"knife": [Vector3(0, 0, 0.09), Hold.UNDER, Vector3.INF, Hold.GRIP],
}
## Dorthin greift die linke Hand beim Nachladen; Farbe und Größe von dem, was sie hineinschiebt
const MAGAZINES := {
	"pistol": [Vector3(0, -0.25, 0.055), Vector3(0.05, 0.14, 0.07), Models.DARK],
	"smg": [Vector3(0, -0.24, -0.135), Vector3(0.056, 0.16, 0.066), Models.DARK],
	"rifle": [Vector3(0, -0.22, -0.16), Vector3(0.055, 0.17, 0.09), Models.DARK],
	"shotgun": [Vector3(0, -0.11, 0.0), Vector3(0.04, 0.1, 0.04), Color(0.85, 0.2, 0.16)],
	"sniper": [Vector3(0, -0.15, -0.1), Vector3(0.05, 0.1, 0.1), Models.DARK],
	"rocket": [Vector3(0, -0.06, -0.72), Vector3(0.14, 0.14, 0.3), Models.OLIVE],
}

## Was gerade gezeigt wird (Art und Stufe)
var held: Array = []
var hand_r: Node3D
var hand_l: Node3D
var arm_r: Node3D
var arm_l: Node3D

var _item := Node3D.new()
var _magazine: MeshInstance3D
var _look: Array = [] # Farbe und Kleidung der gezeigten Figur
var _raise := 0.0 # 0 = unten, 1 = vor der Kamera
var _time := 0.0
var _steps := 0.0
var _walk := 0.0
var _aim := 0.0
var _kick := 0.0
var _last_wait := 0.0


func _init() -> void:
	name = "FirstPerson"
	scale = Vector3.ONE * NEAR
	visible = false
	_item.scale = Vector3.ONE * ITEM_SCALE
	add_child(_item)
	hand_r = _make_node("HandR", self)
	hand_l = _make_node("HandL", self)
	arm_r = _make_node("ArmR", self)
	arm_l = _make_node("ArmL", self)
	_magazine = MeshInstance3D.new()
	_magazine.visible = false
	hand_l.add_child(_magazine)


static func _make_node(title: String, parent: Node3D) -> Node3D:
	var node := Node3D.new()
	node.name = title
	parent.add_child(node)
	return node


## Ein Bild weiter. avatar: gezeigte Figur, oder null = nichts zeigen. state (alles freiwillig): "kind", "rarity", "aiming",
## "wait" (Sekunden bis zum nächsten Schuss), "reload" und "use" (Anteil 0 bis 1, -1 = nein), "throwing", "helping", "down".
func show_state(delta: float, avatar: PlayerAvatar, state: Dictionary) -> void:
	visible = avatar != null
	if avatar == null:
		_raise = 0.0
		_aim = 0.0
		return
	_dress(avatar)
	var down: bool = state.get("down", false)
	var bare: bool = down or state.get("helping", false)
	var key: Array = ["", -1] if bare else [state.get("kind", ""), state.get("rarity", -1)]
	if key != held:
		_take(key)
		_raise = 0.0
	_raise = move_toward(_raise, 1.0, delta / RAISE_TIME)
	_time += delta
	_aim = move_toward(_aim, 1.0 if state.get("aiming", false) else 0.0, delta / 0.14)
	var speed := Vector2(avatar.velocity.x, avatar.velocity.z).length() if avatar.is_local else (4.0 if "run" in avatar.character.anim or "walk" in avatar.character.anim else 0.0)
	_walk = lerpf(_walk, clampf(speed / 5.0, 0.0, 1.0), 1.0 - exp(-8.0 * delta))
	_steps += delta * (5.0 + 5.0 * _walk)
	var wait: float = state.get("wait", 0.0)
	if wait > _last_wait + 0.01:
		_kick = 1.0
	_last_wait = wait
	_kick = move_toward(_kick, 0.0, delta * 6.0)
	_pose_item(key[0], state)
	_pose_hands(key[0], state)


## Gegenstand wechseln: Modell tauschen, die Hände kommen gleich von unten hoch.
func _take(key: Array) -> void:
	held = key
	for child in _item.get_children():
		_item.remove_child(child)
		child.queue_free()
	if key[0] != "":
		_item.add_child(Models.make_item(key[0], key[1]))
	if MAGAZINES.has(key[0]):
		var part := Mesher.Part.new()
		part.block(MAGAZINES[key[0]][1], Vector3.ZERO, MAGAZINES[key[0]][2], Mesher.Kind.METAL, Vector3.ZERO, Models.FAR)
		_magazine.mesh = part.commit()
		_magazine.position.y = 0.1 # oben aus der Hand
		_magazine.material_override = Models.material()
		_magazine.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


# --- Haltung ------------------------------------------------------------------------------------------------

func _pose_item(kind: String, state: Dictionary) -> void:
	var aim := smoothstep(0.0, 1.0, _aim)
	var pos := HIP.lerp(AIM, aim)
	var turn := Vector3.ZERO
	var wait: float = state.get("wait", 0.0)
	var use: float = state.get("use", -1.0)
	var reload: float = state.get("reload", -1.0)
	match kind:
		"knife":
			turn = Vector3(0.5 - 1.2 * clampf(wait / 0.5, 0.0, 1.0), 0.2, 0)
		"grenade":
			pos = Vector3(0.3, -0.24, -0.72)
			if state.get("throwing", false): # ausgeholt
				pos = Vector3(0.36, -0.1, -0.62)
				turn.x = 0.5
			else:
				pos += Vector3(-0.12, 0.05, -0.3) * _kick
		"bandage", "medkit":
			pos = Vector3(0.0, -0.36, -0.82)
			turn = Vector3(0.35, 0, 0)
			if use >= 0.0:
				turn.z = 0.16 * sin(use * 40.0)
				pos.y += 0.02 * sin(use * 27.0)
		"shield":
			pos = Vector3(0.06, -0.33, -0.75)
			if use >= 0.0: # trinken: zur Kamera kippen, bleibt aber unter der Bildmitte
				var sip := smoothstep(0.0, 0.25, use)
				turn.x = 0.7 * sip
				pos += Vector3(-0.06, 0.02, 0.06) * sip
		_:
			pos.z += 0.05 * _kick
			turn.x = 0.12 * minf(wait, 0.4) + 0.05 * _kick
	if reload >= 0.0: # Waffe kippt, damit man das Magazin sieht
		var tilt := smoothstep(0.0, 0.18, reload) * (1.0 - smoothstep(0.82, 1.0, reload))
		turn += Vector3(0.28, 0.12, -0.42) * tilt
		pos += Vector3(-0.05, -0.02, 0.0) * tilt
	# Schritte und Atem, beim Zielen kaum
	var calm := 1.0 - 0.85 * aim
	pos += Vector3(sin(_steps) * 0.014, -absf(cos(_steps)) * 0.016, 0) * _walk * calm
	pos.y += sin(_time * 1.7) * 0.003 * calm
	# Wechsel: von unten hoch
	var low := 1.0 - smoothstep(0.0, 1.0, _raise)
	_item.position = pos + Vector3(0.02, -0.42, 0.1) * low
	_item.rotation = turn + Vector3(-0.7, 0, 0) * low


func _pose_hands(kind: String, state: Dictionary) -> void:
	var grip: Array = GRIPS.get(kind, [Vector3.INF, Hold.GRIP, Vector3.INF, Hold.GRIP])
	var right := _at_item(grip[0], grip[1], 1.0) if grip[0] != Vector3.INF else _free_hand(1.0, state)
	var left := _at_item(grip[2], grip[3], -1.0) if grip[2] != Vector3.INF else _free_hand(-1.0, state)
	var reload: float = state.get("reload", -1.0)
	_magazine.visible = false
	if reload >= 0.0 and MAGAZINES.has(kind):
		var at: Vector3 = MAGAZINES[kind][0]
		var there := _at_item(at, Hold.GRIP, -1.0)
		var out := _at_item(at + Vector3(-0.12, -0.34, 0.08), Hold.GRIP, -1.0)
		if reload < 0.2:
			left = left.interpolate_with(there, smoothstep(0.0, 0.2, reload))
		elif reload < 0.45:
			left = there.interpolate_with(out, smoothstep(0.2, 0.45, reload))
		elif reload < 0.7:
			left = out.interpolate_with(there, smoothstep(0.45, 0.7, reload))
		else:
			left = there.interpolate_with(left, smoothstep(0.74, 0.95, reload))
		_magazine.visible = reload > 0.2 and reload < 0.7
	hand_r.transform = right
	hand_l.transform = left
	_stretch(arm_r, right, 1.0)
	_stretch(arm_l, left, -1.0)


## Hand am Modell. side: 1 rechts, -1 links.
func _at_item(at: Vector3, hold: Hold, side: float) -> Transform3D:
	var turn := Basis.IDENTITY
	match hold:
		Hold.GRIP:
			turn = Basis(Vector3.RIGHT, -0.22)
		Hold.UNDER: # Handfläche unten, die Finger liegen nebeneinander am Schaft
			turn = Basis(Vector3(0, -side, 0), Vector3(0, 0, -1), Vector3(side, 0, 0))
		Hold.SIDE:
			turn = Basis(Vector3.UP, side * 0.25) * Basis(Vector3.RIGHT, -0.35)
	var place := _item.transform * Transform3D(turn, at)
	return Transform3D(place.basis.orthonormalized() * ITEM_SCALE, place.origin)


## Hand ohne Gegenstand: locker vor dem Körper, beim Aufhelfen nach vorn gestreckt, am Boden abwechselnd vorwärts.
func _free_hand(side: float, state: Dictionary) -> Transform3D:
	var at := Vector3(REST.x * side, REST.y, REST.z)
	var turn := Basis.from_euler(Vector3(-0.9, side * 0.3, 0))
	if state.get("helping", false):
		at = Vector3(0.17 * side, -0.34 + 0.02 * sin(_time * 7.0 + side), -0.95)
		turn = Basis.from_euler(Vector3(-1.2, side * 0.2, 0))
	elif state.get("down", false):
		at = Vector3(0.28 * side, -0.42, -0.85 + 0.16 * sin(_steps * 0.5) * side * _walk)
		turn = Basis.from_euler(Vector3(-1.35, side * 0.25, 0))
	else:
		at.y -= 0.02 * sin(_steps + side) * _walk + 0.003 * sin(_time * 1.7)
	at.y -= 0.4 * (1.0 - smoothstep(0.0, 1.0, _raise))
	return Transform3D(turn * ITEM_SCALE, at)


## Arm vom Handgelenk zur Schulter: Quader und Ärmel der Figur, nur in der Länge gezogen.
func _stretch(arm: Node3D, hand: Transform3D, side: float) -> void:
	var wrist := hand * Vector3(0.03 * side, 0.0, 0.05)
	var shoulder := Vector3(SHOULDER.x * side, SHOULDER.y, SHOULDER.z)
	var up := (shoulder - wrist).normalized()
	var across := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.DOWN).normalized()
	var long := wrist.distance_to(shoulder) / ARM_LONG
	arm.transform = Transform3D(Basis(across * ARM_THICK, up * long, across.cross(up) * ARM_THICK), shoulder)


# --- Aussehen -----------------------------------------------------------------------------------------------

## Farbe und Kleidung der gezeigten Figur übernehmen (Zuschauen wechselt sie).
func _dress(avatar: PlayerAvatar) -> void:
	var character := avatar.character
	var clothes: String = CosmeticMesh.CosmeticRegistry.sanitize(NetworkManager.get_player_cosmetics(avatar.player_id)).get(Cosmetic.BODY_SLOT, "")
	var look := [character._color, clothes]
	if look == _look:
		return
	_look = look
	# Dieselben Stoffe wie an der Figur, nur ohne Umriss: So nah an der Kamera wäre er viel zu dick
	var cloth: StandardMaterial3D = character._body_mat.duplicate()
	cloth.next_pass = null
	cloth.albedo_color = character._color
	var skin: StandardMaterial3D = character._head_mat.duplicate()
	skin.next_pass = null
	skin.albedo_color = character._color.lightened(0.25)
	for side: float in [1.0, -1.0]:
		var hand := hand_r if side > 0.0 else hand_l
		var arm := arm_r if side > 0.0 else arm_l
		for old in hand.get_children() + arm.get_children():
			if old != _magazine:
				old.get_parent().remove_child(old)
				old.queue_free()
		hand.add_child(Models.make_mesh_node(_hand_mesh(side), skin))
		var box := Mesher.Part.new()
		box.block(Vector3(0.18, 0.6, 0.18), Vector3(0, -0.27, 0), Color.WHITE, Mesher.Kind.PLAIN)
		arm.add_child(Models.make_mesh_node(box.commit(), cloth))
		var sleeve := CosmeticMesh.make_sleeve(clothes, side < 0.0) if clothes != "" else null
		if sleeve:
			arm.add_child(sleeve)
			for part: GeometryInstance3D in sleeve.find_children("*", "GeometryInstance3D", true, false):
				part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static var _hands: Dictionary = {}


## Geschlossene Hand um einen senkrechten Griff im Ursprung: Handballen außen und hinten, vier Finger vorn herum, Daumen innen.
static func _hand_mesh(side: float) -> ArrayMesh:
	if not _hands.has(side):
		var part := Mesher.Part.new()
		var add := func(size: Vector3, at: Vector3) -> void:
			part.block(size, Vector3(at.x * side, at.y, at.z), Color.WHITE, Mesher.Kind.PLAIN)
		add.call(Vector3(0.05, 0.16, 0.14), Vector3(0.066, 0, 0.012)) # Handrücken
		add.call(Vector3(0.14, 0.16, 0.045), Vector3(0.021, 0, 0.072)) # Ballen
		for i in 4:
			var y := 0.061 - i * 0.041
			var thin: float = [0.037, 0.038, 0.037, 0.033][i]
			add.call(Vector3(0.118, thin, 0.042), Vector3(0.024, y, -0.066))
			add.call(Vector3(0.04, thin, 0.062), Vector3(-0.053, y, -0.05))
		add.call(Vector3(0.042, 0.044, 0.1), Vector3(-0.056, 0.05, 0.03)) # Daumen
		_hands[side] = part.commit()
	return _hands[side]
