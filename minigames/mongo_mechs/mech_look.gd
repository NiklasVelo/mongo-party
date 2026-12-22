extends Node3D
## Mongo-Mechs: Aussehen eines Mechs aus vielen kleinen Low-Poly-Teilen (Quader, Zylinder, Kegel). Alle Teile
## eines Gelenks mit demselben Material werden zu einem Mesh zusammengefasst (_commit_batches).
## Jedes Teil sieht anders aus: Läuferbeine mit Knie nach hinten, vier Spinnenbeine, Ketten mit
## Laufrollen, drei Räder, dicke Stampfer; Schild, Boxhandschuh, Düse, Schraubenschlüssel oder
## Munitionskiste am linken Arm; die Waffe rechts, das Modul auf dem Rücken. Der Rumpf trägt die Spielerfarbe, oben sitzt
## die Spielfigur (setzt das Minispiel). Nur Optik, blickt nach -Z.
##
##   var look := MechLook.new()
##   avatar.add_child(look)
##   look.build({ "legs": "spinne", "arm": "schild", "weapon": "mg", "module": "turbo" }, farbe)
##   look.animate(delta, tempo_0_bis_1)

const Parts := preload("res://minigames/mongo_mechs/mech_parts.gd")

var loadout: Dictionary = {}
var _color := Color.WHITE
var _hip := 1.4
var _time := 0.0
var _move := 0.0
## Rückstoß der Waffe (0..1) und Schwung von Hammer/Faust (Sekunden seit Beginn, -1 = keiner)
var _recoil := 0.0
var _swing := -1.0
var _punch := -1.0
var _thrust := 0.0
## Bewegliche Teile (je nach Beinen/Waffe unterschiedlich belegt)
var _legs: Array[Node3D] = []
var _wheels: Array[Node3D] = []
var _body: Node3D
var _weapon: Node3D
var _barrels: Node3D
var _arm: Node3D
var _flame: Node3D
var _wrecked := false
var _batches: Dictionary = {} # Gelenk -> { Material -> SurfaceTool }

static var _mats: Dictionary = {}

const SWING_TIME := 0.45


func build(new_loadout: Dictionary, color: Color) -> void:
	loadout = new_loadout.duplicate()
	_color = color
	for child in get_children():
		remove_child(child)
		child.queue_free()
	_legs.clear()
	_wheels.clear()
	_barrels = null
	_flame = null
	var s := Parts.stats(loadout)
	_hip = s["hip"]
	_build_legs(str(loadout.get("legs", "laeufer")))
	_body = Node3D.new()
	_body.position.y = _hip
	add_child(_body)
	_build_torso()
	_build_arm(str(loadout.get("arm", "schild")))
	_build_weapon(str(loadout.get("weapon", "mg")))
	_build_module(str(loadout.get("module", "")))
	_commit_batches()


## Ausgebrannt: dunkel, schief, ohne Bewegung.
func set_wrecked(value: bool) -> void:
	_wrecked = value
	if value:
		build(loadout, Color(0.12, 0.12, 0.12))
		_wrecked = true
		rotation.z = 0.12
		if _body:
			_body.rotation.x = 0.25
	else:
		rotation.z = 0.0


func recoil() -> void:
	_recoil = 1.0


func swing() -> void:
	_swing = 0.0


func punch() -> void:
	_punch = 0.0


func thrust() -> void:
	_thrust = 1.0


## Jedes Bild: Beine/Räder nach Tempo, Rückstoß und Schwünge abklingen lassen.
func animate(delta: float, move: float) -> void:
	if _wrecked:
		return
	_time += delta
	_move = lerpf(_move, clampf(move, 0.0, 1.5), 1.0 - exp(-8.0 * delta))
	var phase := _time * (5.0 + 4.0 * _move)
	var kind := str(loadout.get("legs", ""))
	match kind:
		"laeufer", "stampfer":
			for i in _legs.size():
				var side := 1.0 if i % 2 == 0 else -1.0
				_legs[i].rotation.x = sin(phase) * side * 0.55 * _move
			_body.position.y = _hip + absf(cos(phase)) * 0.08 * _move
		"spinne":
			for i in _legs.size():
				var lift := maxf(0.0, sin(phase * 1.3 + i * PI * 0.5)) * 0.35 * _move
				_legs[i].rotation.z = (-1.0 if _legs[i].position.x < 0.0 else 1.0) * lift
			_body.position.y = _hip + sin(phase * 2.6) * 0.04 * _move
		"ketten", "raeder":
			for wheel in _wheels:
				wheel.rotation.x -= delta * (2.0 + 10.0 * _move)
			_body.position.y = _hip + sin(_time * 30.0) * 0.012 * _move
	_recoil = maxf(0.0, _recoil - delta * 8.0)
	if _weapon:
		_weapon.position.z = 0.05 + _recoil * 0.25
		if _barrels:
			_barrels.rotation.z += delta * (2.0 + 30.0 * _recoil)
	if _swing >= 0.0:
		_swing += delta
		var p := _swing / SWING_TIME
		if _weapon:
			# Ausholen, dann kräftig nach vorn unten
			_weapon.rotation.x = -1.4 * sin(PI * minf(p * 2.0, 1.0)) if p < 0.35 else 1.3 * sin(PI * clampf((p - 0.35) / 0.65, 0.0, 1.0))
		if p >= 1.0:
			_swing = -1.0
			if _weapon:
				_weapon.rotation.x = 0.0
	if _punch >= 0.0:
		_punch += delta
		var q := _punch / 0.35
		if _arm:
			_arm.position.z = -sin(PI * clampf(q, 0.0, 1.0)) * 1.1
		if q >= 1.0:
			_punch = -1.0
	_thrust = maxf(0.0, _thrust - delta * 2.0)
	if _flame:
		_flame.scale = Vector3.ONE * (0.6 + _thrust * 1.6 + sin(_time * 40.0) * 0.08)


# --- Teile ----------------------------------------------------------------------------

func _build_legs(kind: String) -> void:
	var metal := _mat("metal")
	var dark := _mat("dark")
	var paint := _paint()
	var shade := _paint_dark()
	# Becken, auf dem sich der Rumpf dreht
	_cylinder(self, 0.42, 0.22, Vector3(0, _hip - 0.08, 0), dark, Vector3.ZERO, 12)
	_cylinder(self, 0.5, 0.08, Vector3(0, _hip - 0.02, 0), metal, Vector3.ZERO, 12)
	match kind:
		"laeufer":
			# Zwei Beine mit Knie nach hinten (wie ein Laufvogel), Hydraulik, Zehen
			for side: float in [-1.0, 1.0]:
				var hip := _pivot(self, Vector3(side * 0.55, _hip, 0.0))
				var knee := Vector3(0, -_hip * 0.46, 0.4)
				var ankle := Vector3(0, -_hip + 0.24, -0.1)
				_cylinder(hip, 0.26, 0.4, Vector3.ZERO, dark, Vector3(0, 0, PI / 2.0), 10)
				_cylinder(hip, 0.15, 0.46, Vector3.ZERO, _mat("accent"), Vector3(0, 0, PI / 2.0), 8)
				_strut(hip, Vector3.ZERO, knee, 0.26, metal)
				_strut(hip, Vector3(side * 0.06, -0.1, -0.1), knee + Vector3(side * 0.06, 0.16, -0.14), 0.3, paint)
				_strut(hip, Vector3(side * 0.2, -0.12, 0.02), knee + Vector3(side * 0.18, 0.1, 0), 0.1, shade)
				_strut(hip, knee, ankle, 0.2, metal)
				_strut(hip, knee + Vector3(0, -0.12, -0.06), ankle + Vector3(0, 0.22, -0.02), 0.26, paint)
				_strut(hip, knee + Vector3(0, 0.02, 0.16), ankle + Vector3(0, 0.08, 0.18), 0.07, _mat("white")) # Kolben
				_strut(hip, knee + Vector3(0, -0.2, 0.13), ankle + Vector3(0, 0.1, 0.18), 0.12, dark)
				_cylinder(hip, 0.17, 0.44, knee, dark, Vector3(0, 0, PI / 2.0), 10)
				_cylinder(hip, 0.09, 0.5, knee, _mat("accent"), Vector3(0, 0, PI / 2.0), 6)
				_cylinder(hip, 0.12, 0.34, ankle, dark, Vector3(0, 0, PI / 2.0), 8)
				_foot(hip, Vector3(0, -_hip, -0.1), 0.44, 0.5, 3)
				_legs.append(hip)
		"spinne":
			# Vier Beine schräg nach außen: Gelenk, gepanzerter Oberschenkel, spitzer Fuß
			_cylinder(self, 0.62, 0.3, Vector3(0, _hip - 0.12, 0), shade, Vector3.ZERO, 8)
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var base := _pivot(self, Vector3(corner.x * 0.45, _hip, corner.y * 0.4))
				var out := Vector3(corner.x, 0, corner.y).normalized()
				var knee := out * 1.05 + Vector3(0, 0.42, 0)
				var ankle := out * 1.42 + Vector3(0, -_hip * 0.55, 0)
				var foot := out * 1.5 + Vector3(0, -_hip + 0.04, 0)
				_sphere(base, 0.2, Vector3.ZERO, dark)
				_strut(base, Vector3.ZERO, knee, 0.13, metal)
				_strut(base, out * 0.25 + Vector3(0, 0.16, 0), knee * 0.9 + Vector3(0, 0.08, 0), 0.22, paint)
				_strut(base, out * 0.2 - Vector3(0, 0.08, 0), knee - Vector3(0, 0.12, 0), 0.06, _mat("white"))
				_strut(base, knee, ankle, 0.15, paint)
				_strut(base, knee + out * 0.12, ankle + out * 0.1, 0.06, dark)
				_strut(base, ankle, foot, 0.09, metal)
				_sphere(base, 0.19, knee, dark)
				_sphere(base, 0.11, knee + Vector3(0, 0.12, 0), _mat("accent"))
				_sphere(base, 0.12, ankle, dark)
				_cone(base, 0.0, 0.14, 0.2, foot + Vector3(0, 0.1, 0), dark, Vector3(PI, 0, 0))
				_legs.append(base)
		"ketten":
			# Zwei Kettenkästen mit Gliedern, Laufrollen, Schutzblech und Warnstreifen
			for side: float in [-1.0, 1.0]:
				var x := side * 0.68
				_box(self, Vector3(0.42, 0.42, 1.5), Vector3(x, 0.38, 0), dark)
				for end: float in [-1.0, 1.0]:
					_cylinder(self, 0.31, 0.5, Vector3(x, 0.38, end * 0.82), dark, Vector3(0, 0, PI / 2.0), 10)
					_cylinder(self, 0.16, 0.56, Vector3(x, 0.38, end * 0.82), metal, Vector3(0, 0, PI / 2.0), 6)
				for i in 11: # Kettenglieder oben und unten
					var z := -0.85 + i * 0.17
					_box(self, Vector3(0.54, 0.07, 0.11), Vector3(x, 0.71, z), metal)
					_box(self, Vector3(0.54, 0.08, 0.11), Vector3(x, 0.05, z), metal)
				_box(self, Vector3(0.6, 0.07, 1.9), Vector3(x, 0.8, 0), paint)
				_box(self, Vector3(0.6, 0.07, 0.35), Vector3(x, 0.72, -1.08), paint, Vector3(-0.5, 0, 0))
				_box(self, Vector3(0.6, 0.07, 0.35), Vector3(x, 0.72, 1.08), paint, Vector3(0.5, 0, 0))
				for i in 5:
					_box(self, Vector3(0.03, 0.1, 0.16), Vector3(x + side * 0.3, 0.8, -0.72 + i * 0.36), _mat("accent"))
				_box(self, Vector3(0.18, 0.12, 0.08), Vector3(x, 0.92, -0.98), _mat("light"))
				for i in 4:
					var wheel := _pivot(self, Vector3(x, 0.27, -0.54 + i * 0.36))
					_cylinder(wheel, 0.17, 0.5, Vector3.ZERO, metal, Vector3(0, 0, PI / 2.0))
					_box(wheel, Vector3(0.52, 0.05, 0.26), Vector3.ZERO, dark)
					_wheels.append(wheel)
			_box(self, Vector3(1.0, 0.24, 0.9), Vector3(0, 0.6, 0), shade)
			_cylinder(self, 0.32, _hip - 0.6, Vector3(0, 0.6 + (_hip - 0.6) / 2.0, 0), metal, Vector3.ZERO, 10)
		"raeder":
			# Zwei große Stollenräder an Federbeinen, ein Stützrad hinten
			_box(self, Vector3(1.5, 0.2, 0.34), Vector3(0, 0.62, 0), metal)
			_box(self, Vector3(0.9, 0.26, 0.7), Vector3(0, 0.66, 0.1), shade)
			for side: float in [-1.0, 1.0]:
				var wheel := _pivot(self, Vector3(side * 0.92, 0.62, 0))
				_cylinder(wheel, 0.56, 0.34, Vector3.ZERO, dark, Vector3(0, 0, PI / 2.0), 14)
				_cylinder(wheel, 0.36, 0.37, Vector3.ZERO, paint, Vector3(0, 0, PI / 2.0), 10)
				_cylinder(wheel, 0.12, 0.44, Vector3.ZERO, _mat("accent"), Vector3(0, 0, PI / 2.0), 6)
				for i in 12: # Stollen
					var a := TAU * i / 12.0
					_box(wheel, Vector3(0.4, 0.12, 0.13), Vector3(0, cos(a) * 0.58, sin(a) * 0.58), dark, Vector3(a, 0, 0))
				for i in 5: # Radmuttern
					var a := TAU * i / 5.0
					_box(wheel, Vector3(0.4, 0.07, 0.07), Vector3(0, cos(a) * 0.24, sin(a) * 0.24), metal, Vector3(a, 0, 0))
				_wheels.append(wheel)
				_strut(self, Vector3(side * 0.62, 0.62, 0.1), Vector3(side * 0.4, _hip, 0.1), 0.1, _mat("white")) # Federbein
				for i in 4:
					_cylinder(self, 0.12, 0.05, Vector3(side * (0.58 - i * 0.05), 0.78 + i * 0.12, 0.1), _mat("red"), Vector3(0, 0, side * 0.45), 8)
				_box(self, Vector3(0.44, 0.06, 0.9), Vector3(side * 0.92, 1.3, 0.05), paint) # Kotflügel
				_box(self, Vector3(0.44, 0.06, 0.4), Vector3(side * 0.92, 1.18, 0.62), paint, Vector3(0.7, 0, 0))
			var small := _pivot(self, Vector3(0, 0.27, 0.85))
			_cylinder(small, 0.27, 0.24, Vector3.ZERO, dark, Vector3(0, 0, PI / 2.0), 10)
			_cylinder(small, 0.12, 0.28, Vector3.ZERO, metal, Vector3(0, 0, PI / 2.0), 6)
			_wheels.append(small)
			_strut(self, Vector3(0.17, 0.27, 0.85), Vector3(0.17, 0.75, 0.4), 0.08, metal)
			_strut(self, Vector3(-0.17, 0.27, 0.85), Vector3(-0.17, 0.75, 0.4), 0.08, metal)
			_box(self, Vector3(0.44, _hip - 0.6, 0.44), Vector3(0, 0.6 + (_hip - 0.6) / 2.0, 0), metal)
		"stampfer":
			# Dicke Säulenbeine mit Ringen, Knieplatten und breiten Füßen
			for side: float in [-1.0, 1.0]:
				var hip := _pivot(self, Vector3(side * 0.62, _hip, 0.0))
				_sphere(hip, 0.38, Vector3.ZERO, dark)
				_cylinder(hip, 0.37, _hip * 0.42, Vector3(0, -_hip * 0.27, 0), paint, Vector3.ZERO, 10)
				_cylinder(hip, 0.41, 0.09, Vector3(0, -_hip * 0.1, 0), shade, Vector3.ZERO, 10)
				_cylinder(hip, 0.41, 0.09, Vector3(0, -_hip * 0.45, 0), dark, Vector3.ZERO, 10)
				_cylinder(hip, 0.3, _hip * 0.36, Vector3(0, -_hip * 0.64, 0), metal, Vector3.ZERO, 10)
				for i in 3: # Faltenbalg
					_cylinder(hip, 0.34, 0.05, Vector3(0, -_hip * (0.54 + i * 0.09), 0), dark, Vector3.ZERO, 10)
				_box(hip, Vector3(0.5, 0.42, 0.14), Vector3(0, -_hip * 0.46, -0.36), paint, Vector3(0.12, 0, 0))
				_box(hip, Vector3(0.3, 0.1, 0.16), Vector3(0, -_hip * 0.46, -0.4), _mat("accent"), Vector3(0.12, 0, 0))
				for x: float in [-0.2, 0.2]:
					_strut(hip, Vector3(x, -_hip * 0.3, 0.36), Vector3(x, -_hip + 0.25, 0.34), 0.08, _mat("white"))
				_foot(hip, Vector3(0, -_hip, -0.05), 0.86, 0.95, 4)
				_box(hip, Vector3(0.66, 0.2, 0.66), Vector3(0, -_hip + 0.28, 0), shade)
				_legs.append(hip)


## Fuß: Sohle, Spann, Zehen vorn und ein Sporn hinten. pos = Mitte auf dem Boden.
func _foot(parent: Node3D, pos: Vector3, width: float, length: float, toes: int) -> void:
	_box(parent, Vector3(width, 0.12, length), pos + Vector3(0, 0.06, 0), _mat("dark"))
	_box(parent, Vector3(width * 0.8, 0.12, length * 0.7), pos + Vector3(0, 0.17, 0), _paint())
	for i in toes:
		var x := (i - (toes - 1) / 2.0) * width / toes
		_box(parent, Vector3(width / toes * 0.72, 0.13, 0.26), pos + Vector3(x, 0.07, -length / 2.0 - 0.08), _mat("metal"), Vector3(0.12, 0, 0))
	_box(parent, Vector3(width * 0.4, 0.1, 0.2), pos + Vector3(0, 0.06, length / 2.0 + 0.06), _mat("metal"))


func _build_torso() -> void:
	var paint := _paint()
	var shade := _paint_dark()
	var dark := _mat("dark")
	var metal := _mat("metal")
	var accent := _mat("accent")
	# Rumpf: Kern, abgeschrägte Brustplatten, Bauch, Seitenplatten
	_box(_body, Vector3(1.36, 0.72, 1.1), Vector3(0, 0.44, 0), shade)
	_box(_body, Vector3(0.9, 0.3, 0.8), Vector3(0, 0.08, 0), dark)
	for side: float in [-1.0, 1.0]:
		_box(_body, Vector3(0.62, 0.5, 0.14), Vector3(side * 0.36, 0.55, -0.6), paint, Vector3(-0.22, side * 0.2, 0))
		_box(_body, Vector3(0.12, 0.66, 1.0), Vector3(side * 0.7, 0.46, 0), paint)
		_box(_body, Vector3(0.05, 0.12, 0.7), Vector3(side * 0.775, 0.3, 0), accent)
		for i in 4: # Lüftungsschlitze
			_box(_body, Vector3(0.05, 0.05, 0.34), Vector3(side * 0.775, 0.48 + i * 0.09, 0.22), dark)
		for z: float in [-0.42, 0.42]: # Schrauben
			_cylinder(_body, 0.045, 0.05, Vector3(side * 0.775, 0.7, z), metal, Vector3(0, 0, PI / 2.0), 6)
		# Scheinwerfer im Gehäuse
		_box(_body, Vector3(0.3, 0.22, 0.12), Vector3(side * 0.48, 0.3, -0.63), dark)
		_box(_body, Vector3(0.22, 0.14, 0.04), Vector3(side * 0.48, 0.3, -0.705), _mat("light"))
		# Schultern: Gelenk und Panzer darüber
		_sphere(_body, 0.29, Vector3(side * 0.9, 0.55, 0), dark)
		_box(_body, Vector3(0.44, 0.14, 0.72), Vector3(side * 0.95, 0.88, 0), paint, Vector3(0, 0, -side * 0.22))
		_box(_body, Vector3(0.1, 0.34, 0.66), Vector3(side * 1.17, 0.7, 0), shade, Vector3(0, 0, -side * 0.12))
		_box(_body, Vector3(0.46, 0.05, 0.1), Vector3(side * 0.95, 0.96, -0.2), accent, Vector3(0, 0, -side * 0.22))
		# Doppelauspuff
		_cylinder(_body, 0.08, 0.62, Vector3(side * 0.56, 1.2, 0.56), metal, Vector3(0.15, 0, 0), 8)
		_cylinder(_body, 0.11, 0.14, Vector3(side * 0.56, 1.5, 0.61), dark, Vector3(0.15, 0, 0), 8)
	# Leuchtender Reaktor in der Brust, Kühlergrill darunter
	_cylinder(_body, 0.2, 0.12, Vector3(0, 0.6, -0.64), dark, Vector3(PI / 2.0, 0, 0), 10)
	_cylinder(_body, 0.13, 0.06, Vector3(0, 0.6, -0.71), _mat("plasma"), Vector3(PI / 2.0, 0, 0), 10)
	for i in 4:
		_box(_body, Vector3(0.44, 0.035, 0.05), Vector3(0, 0.18 + i * 0.07, -0.58), metal)
	# Deck mit offenem Cockpit (vorn niedrig, damit man die Figur sieht)
	_box(_body, Vector3(1.5, 0.12, 1.24), Vector3(0, 0.84, 0), dark)
	_box(_body, Vector3(1.0, 0.24, 0.1), Vector3(0, 0.98, -0.52), paint, Vector3(-0.2, 0, 0))
	_box(_body, Vector3(0.92, 0.05, 0.05), Vector3(0, 1.12, -0.55), metal)
	for side: float in [-1.0, 1.0]:
		_box(_body, Vector3(0.1, 0.3, 1.0), Vector3(side * 0.52, 1.0, 0), paint)
		_strut(_body, Vector3(side * 0.52, 1.2, -0.42), Vector3(side * 0.52, 1.2, 0.42), 0.05, metal)
	_box(_body, Vector3(1.0, 0.62, 0.14), Vector3(0, 1.12, 0.5), shade)
	_box(_body, Vector3(0.6, 0.4, 0.06), Vector3(0, 1.16, 0.41), dark)
	_box(_body, Vector3(0.56, 0.08, 0.22), Vector3(0, 1.02, -0.4), dark, Vector3(0.4, 0, 0)) # Armaturen
	for i in 3:
		_box(_body, Vector3(0.09, 0.03, 0.06), Vector3(-0.16 + i * 0.16, 1.07, -0.38), [_mat("green"), accent, _mat("red")][i], Vector3(0.4, 0, 0))
	# Funkantenne mit Kugel
	_strut(_body, Vector3(-0.66, 0.9, 0.5), Vector3(-0.74, 2.0, 0.66), 0.03, metal)
	_sphere(_body, 0.06, Vector3(-0.74, 2.02, 0.66), _mat("red"))


func _build_arm(kind: String) -> void:
	var paint := _paint()
	var shade := _paint_dark()
	var dark := _mat("dark")
	var metal := _mat("metal")
	var accent := _mat("accent")
	_arm = _pivot(_body, Vector3(-1.05, 0.45, 0))
	# Oberarm, Ellbogen, Unterarm mit Kolben
	_strut(_arm, Vector3(0, 0.05, 0), Vector3(-0.08, -0.16, -0.22), 0.24, metal)
	_cylinder(_arm, 0.17, 0.34, Vector3(-0.08, -0.16, -0.24), dark, Vector3(0, 0, PI / 2.0), 10)
	_cylinder(_arm, 0.08, 0.4, Vector3(-0.08, -0.16, -0.24), accent, Vector3(0, 0, PI / 2.0), 6)
	_box(_arm, Vector3(0.24, 0.24, 0.52), Vector3(-0.05, -0.08, -0.5), paint)
	_strut(_arm, Vector3(-0.05, 0.12, -0.05), Vector3(-0.05, 0.08, -0.62), 0.06, _mat("white"))
	match kind:
		"schild":
			# Gewölbter Turmschild aus drei Platten mit Rand, Buckel und Sichtschlitz
			_box(_arm, Vector3(0.12, 1.5, 0.56), Vector3(-0.28, -0.08, -0.55), paint)
			_box(_arm, Vector3(0.12, 1.36, 0.46), Vector3(-0.2, -0.08, -1.0), shade, Vector3(0, -0.4, 0))
			_box(_arm, Vector3(0.12, 1.36, 0.46), Vector3(-0.2, -0.08, -0.1), shade, Vector3(0, 0.4, 0))
			for y: float in [-0.84, 0.68]:
				_box(_arm, Vector3(0.18, 0.1, 1.1), Vector3(-0.28, y, -0.55), metal)
			_box(_arm, Vector3(0.05, 1.3, 0.1), Vector3(-0.36, -0.08, -0.55), accent)
			_cylinder(_arm, 0.22, 0.1, Vector3(-0.37, -0.08, -0.55), metal, Vector3(0, 0, PI / 2.0), 10)
			_cylinder(_arm, 0.11, 0.14, Vector3(-0.39, -0.08, -0.55), accent, Vector3(0, 0, PI / 2.0), 6)
			_box(_arm, Vector3(0.05, 0.06, 0.36), Vector3(-0.355, 0.45, -0.55), dark)
		"faust":
			# Boxhandschuh mit Daumen, Manschette und Teleskop
			_cylinder(_arm, 0.15, 0.3, Vector3(0, -0.05, -0.82), metal, Vector3(PI / 2.0, 0, 0), 10)
			_cylinder(_arm, 0.28, 0.18, Vector3(0, -0.05, -0.96), _mat("white"), Vector3(PI / 2.0, 0, 0), 10)
			_box(_arm, Vector3(0.64, 0.6, 0.5), Vector3(0, -0.05, -1.28), _mat("red"))
			_box(_arm, Vector3(0.56, 0.5, 0.2), Vector3(0, -0.03, -1.58), _mat("red"))
			_box(_arm, Vector3(0.2, 0.26, 0.4), Vector3(0.36, 0.06, -1.3), _mat("red"), Vector3(0, 0.25, 0))
			_box(_arm, Vector3(0.66, 0.05, 0.06), Vector3(0, 0.0, -1.5), dark)
			for i in 4:
				_box(_arm, Vector3(0.1, 0.1, 0.08), Vector3(-0.2 + i * 0.133, 0.12, -1.69), metal)
		"duese":
			# Strahltriebwerk mit Lufteinlass, Finnen und Flamme
			_cylinder(_arm, 0.32, 0.8, Vector3(-0.1, 0.12, 0.02), paint, Vector3(PI / 2.0, 0, 0), 12)
			_cylinder(_arm, 0.36, 0.1, Vector3(-0.1, 0.12, -0.4), metal, Vector3(PI / 2.0, 0, 0), 12)
			_cylinder(_arm, 0.27, 0.06, Vector3(-0.1, 0.12, -0.44), dark, Vector3(PI / 2.0, 0, 0), 12)
			_cone(_arm, 0.0, 0.12, 0.2, Vector3(-0.1, 0.12, -0.5), accent, Vector3(-PI / 2.0, 0, 0))
			_cylinder(_arm, 0.34, 0.07, Vector3(-0.1, 0.12, 0.2), accent, Vector3(PI / 2.0, 0, 0), 12)
			for i in 3:
				var a := TAU * i / 3.0 + 0.5
				_box(_arm, Vector3(0.05, 0.3, 0.36), Vector3(-0.1 - sin(a) * 0.42, 0.12 + cos(a) * 0.42, 0.28), shade, Vector3(0, 0, a))
			_cone(_arm, 0.24, 0.36, 0.32, Vector3(-0.1, 0.12, 0.58), dark, Vector3(PI / 2.0, 0, 0))
			_flame = _pivot(_arm, Vector3(-0.1, 0.12, 0.78))
			_cone(_flame, 0.0, 0.22, 0.65, Vector3(0, 0, 0.32), _mat("flame"), Vector3(PI / 2.0, 0, 0))
		"reparatur":
			# Schraubenschlüssel, Schweißbrenner und Werkzeugkasten mit Kreuz
			_box(_arm, Vector3(0.16, 0.12, 0.7), Vector3(0, -0.08, -1.05), metal)
			for x: float in [-0.17, 0.17]:
				_box(_arm, Vector3(0.14, 0.13, 0.32), Vector3(x, -0.08, -1.5), metal, Vector3(0, x * 1.2, 0))
			_box(_arm, Vector3(0.42, 0.13, 0.14), Vector3(0, -0.08, -1.34), metal)
			_cylinder(_arm, 0.05, 0.5, Vector3(0.2, 0.1, -0.9), _mat("brass"), Vector3(PI / 2.0, 0, 0), 6)
			_cone(_arm, 0.0, 0.05, 0.16, Vector3(0.2, 0.1, -1.22), _mat("plasma"), Vector3(-PI / 2.0, 0, 0))
			_box(_arm, Vector3(0.24, 0.5, 0.56), Vector3(-0.28, 0.12, -0.36), _mat("white"))
			_box(_arm, Vector3(0.27, 0.06, 0.6), Vector3(-0.28, 0.24, -0.36), dark)
			_box(_arm, Vector3(0.05, 0.3, 0.1), Vector3(-0.41, 0.06, -0.36), _mat("green"))
			_box(_arm, Vector3(0.05, 0.1, 0.3), Vector3(-0.41, 0.06, -0.36), _mat("green"))
		"lader":
			# Munitionskiste mit Deckel, Trommel und Patronengurt hinüber zum Rumpf
			_box(_arm, Vector3(0.56, 0.46, 0.74), Vector3(-0.18, -0.06, -0.5), _mat("olive"))
			_box(_arm, Vector3(0.6, 0.08, 0.78), Vector3(-0.18, 0.2, -0.5), dark)
			_box(_arm, Vector3(0.05, 0.1, 0.5), Vector3(-0.47, 0.0, -0.5), accent)
			_cylinder(_arm, 0.24, 0.3, Vector3(-0.18, 0.4, -0.5), _mat("olive"), Vector3(0, 0, PI / 2.0), 12)
			_cylinder(_arm, 0.1, 0.34, Vector3(-0.18, 0.4, -0.5), metal, Vector3(0, 0, PI / 2.0), 8)
			for i in 11:
				var t := i / 10.0
				var at := Vector3(0.05 + t * 0.95, 0.42 - sin(t * PI) * 0.22 + t * 0.06, -0.5)
				_cylinder(_arm, 0.032, 0.24, at, _mat("brass"), Vector3(PI / 2.0, 0, 0), 6)
				_cone(_arm, 0.0, 0.032, 0.08, at + Vector3(0, 0, -0.16), _mat("red"), Vector3(-PI / 2.0, 0, 0))


func _build_weapon(kind: String) -> void:
	var dark := _mat("dark")
	var metal := _mat("metal")
	var paint := _paint()
	var shade := _paint_dark()
	var accent := _mat("accent")
	_weapon = _pivot(_body, Vector3(1.05, 0.45, 0.05))
	if kind != "rakete":
		_strut(_weapon, Vector3.ZERO, Vector3(0.05, -0.1, -0.1), 0.26, metal)
	match kind:
		"mg":
			# Sechs Läufe in zwei Ringen, Motorgehäuse, Trommelmagazin, Visier
			_box(_weapon, Vector3(0.46, 0.46, 0.66), Vector3(0, 0, 0), paint)
			_box(_weapon, Vector3(0.5, 0.1, 0.5), Vector3(0, 0.2, 0.02), shade)
			_cylinder(_weapon, 0.27, 0.3, Vector3(0.1, -0.32, 0.02), _mat("olive"), Vector3(0, 0, PI / 2.0), 12)
			_box(_weapon, Vector3(0.05, 0.14, 0.05), Vector3(0, 0.32, -0.24), accent)
			_cylinder(_weapon, 0.23, 0.12, Vector3(0, 0, -0.38), dark, Vector3(PI / 2.0, 0, 0), 12)
			_barrels = _pivot(_weapon, Vector3(0, 0, -0.4))
			for i in 6:
				var a := TAU * i / 6.0
				_cylinder(_barrels, 0.048, 1.2, Vector3(cos(a) * 0.13, sin(a) * 0.13, -0.6), dark, Vector3(PI / 2.0, 0, 0), 6)
				_cylinder(_barrels, 0.06, 0.08, Vector3(cos(a) * 0.13, sin(a) * 0.13, -1.18), metal, Vector3(PI / 2.0, 0, 0), 6)
			for z: float in [-0.45, -0.95]:
				_cylinder(_barrels, 0.2, 0.07, Vector3(0, 0, z), metal, Vector3(PI / 2.0, 0, 0), 12)
		"rakete":
			# Raketenkasten auf der Schulter: sechs Rohre, Klappen, Zielgerät
			_weapon.position = Vector3(0.98, 1.05, 0.1)
			_box(_weapon, Vector3(0.18, 0.4, 0.3), Vector3(0, -0.5, 0), dark)
			_box(_weapon, Vector3(0.86, 0.66, 1.1), Vector3.ZERO, paint)
			_box(_weapon, Vector3(0.9, 0.08, 0.9), Vector3(0, 0.34, 0), shade)
			_box(_weapon, Vector3(0.9, 0.12, 0.08), Vector3(0, 0, 0.3), accent)
			for x: float in [-0.27, 0.0, 0.27]:
				for y: float in [-0.16, 0.16]:
					_cylinder(_weapon, 0.125, 0.14, Vector3(x, y, -0.56), dark, Vector3(PI / 2.0, 0, 0), 10)
					_cone(_weapon, 0.0, 0.09, 0.22, Vector3(x, y, -0.62), _mat("red"), Vector3(-PI / 2.0, 0, 0))
					_cylinder(_weapon, 0.1, 0.08, Vector3(x, y, 0.57), dark, Vector3(PI / 2.0, 0, 0), 8)
			_box(_weapon, Vector3(0.92, 0.05, 0.3), Vector3(0, 0.44, -0.62), shade, Vector3(-0.45, 0, 0))
			_box(_weapon, Vector3(0.16, 0.16, 0.3), Vector3(0.5, 0.1, -0.3), dark)
			_box(_weapon, Vector3(0.1, 0.1, 0.03), Vector3(0.5, 0.1, -0.46), _mat("plasma"))
		"schrot":
			# Doppelläufige Schrotkanone mit Vorderschaft und Patronenhalter
			_box(_weapon, Vector3(0.5, 0.42, 0.66), Vector3.ZERO, paint)
			_box(_weapon, Vector3(0.54, 0.1, 0.44), Vector3(0, 0.24, -0.06), metal)
			for x: float in [-0.13, 0.13]:
				_cylinder(_weapon, 0.125, 0.86, Vector3(x, 0.03, -0.72), dark, Vector3(PI / 2.0, 0, 0), 10)
				_cylinder(_weapon, 0.155, 0.12, Vector3(x, 0.03, -1.12), metal, Vector3(PI / 2.0, 0, 0), 10)
			_box(_weapon, Vector3(0.44, 0.18, 0.36), Vector3(0, -0.13, -0.68), shade)
			for i in 4:
				_box(_weapon, Vector3(0.46, 0.03, 0.03), Vector3(0, -0.13, -0.56 - i * 0.08), dark)
			for i in 5:
				_cylinder(_weapon, 0.05, 0.2, Vector3(0.29, 0.02, -0.22 + i * 0.11), _mat("red"), Vector3.ZERO, 6)
				_cylinder(_weapon, 0.052, 0.06, Vector3(0.29, -0.1, -0.22 + i * 0.11), _mat("brass"), Vector3.ZERO, 6)
		"plasma":
			# Plasmawerfer: Glaskolben, Spulen, Kabel und gespaltene Mündung
			_box(_weapon, Vector3(0.42, 0.42, 0.6), Vector3.ZERO, paint)
			_cylinder(_weapon, 0.17, 0.42, Vector3(0, 0.34, 0.02), _mat("plasma"), Vector3(PI / 2.0, 0, 0), 10)
			for z: float in [-0.2, 0.24]:
				_cylinder(_weapon, 0.2, 0.07, Vector3(0, 0.34, z), dark, Vector3(PI / 2.0, 0, 0), 10)
			_cylinder(_weapon, 0.1, 1.1, Vector3(0, 0, -0.8), metal, Vector3(PI / 2.0, 0, 0), 10)
			for i in 4:
				_cylinder(_weapon, 0.19, 0.06, Vector3(0, 0, -0.45 - i * 0.22), _mat("plasma"), Vector3(PI / 2.0, 0, 0), 12)
				_cylinder(_weapon, 0.16, 0.08, Vector3(0, 0, -0.56 - i * 0.22), dark, Vector3(PI / 2.0, 0, 0), 12)
			for y: float in [-0.13, 0.13]:
				_box(_weapon, Vector3(0.1, 0.07, 0.42), Vector3(0, y, -1.46), shade)
			_sphere(_weapon, 0.08, Vector3(0, 0, -1.4), _mat("plasma"))
			_strut(_weapon, Vector3(0.2, 0.3, 0.2), Vector3(0.16, 0.02, -0.5), 0.05, _mat("red"))
		"hammer":
			# Riesenhammer mit Raketenantrieb hinten und gezackter Schlagfläche
			_box(_weapon, Vector3(0.32, 0.32, 0.5), Vector3.ZERO, metal)
			_cylinder(_weapon, 0.09, 1.6, Vector3(0, 0, -0.9), dark, Vector3(PI / 2.0, 0, 0), 8)
			for i in 5:
				_cylinder(_weapon, 0.115, 0.06, Vector3(0, 0, -0.4 - i * 0.14), accent, Vector3(PI / 2.0, 0, 0), 8)
			_box(_weapon, Vector3(0.62, 0.78, 0.62), Vector3(0, 0, -1.75), paint)
			_box(_weapon, Vector3(0.7, 0.16, 0.7), Vector3(0, -0.42, -1.75), metal)
			_box(_weapon, Vector3(0.7, 0.1, 0.7), Vector3(0, 0.36, -1.75), accent)
			for x: float in [-0.22, 0.0, 0.22]:
				for z: float in [-0.22, 0.0, 0.22]:
					_cone(_weapon, 0.0, 0.1, 0.16, Vector3(x, -0.57, -1.75 + z), dark, Vector3(PI, 0, 0))
			_cone(_weapon, 0.2, 0.12, 0.22, Vector3(0, 0.52, -1.75), dark)


## Modul auf dem Rücken (Wirkung: mech_modules.gd).
func _build_module(kind: String) -> void:
	var dark := _mat("dark")
	var metal := _mat("metal")
	var paint := _paint()
	var accent := _mat("accent")
	var pack := _pivot(_body, Vector3(0, 0.5, 0.72))
	_box(pack, Vector3(0.9, 0.62, 0.2), Vector3(0, 0, 0), dark)
	match kind:
		"kuppel": # Schirmgenerator mit Schüssel
			_cylinder(pack, 0.26, 0.4, Vector3(0, 0, 0.26), paint, Vector3(PI / 2.0, 0, 0), 12)
			_cone(pack, 0.42, 0.14, 0.18, Vector3(0, 0, 0.54), metal, Vector3(PI / 2.0, 0, 0))
			_sphere(pack, 0.13, Vector3(0, 0, 0.64), _mat("plasma"))
		"schock": # Zwei Spulen mit Blitzkugeln
			for side: float in [-1.0, 1.0]:
				for i in 5:
					_cylinder(pack, 0.17 - i * 0.012, 0.06, Vector3(side * 0.26, -0.1 + i * 0.14, 0.26), _mat("brass") if i % 2 == 0 else dark, Vector3.ZERO, 10)
				_cylinder(pack, 0.06, 0.8, Vector3(side * 0.26, 0.2, 0.26), metal, Vector3.ZERO, 8)
				_sphere(pack, 0.14, Vector3(side * 0.26, 0.66, 0.26), _mat("plasma"))
		"drohne": # Landeplatz mit Leitstrahl
			_box(pack, Vector3(0.8, 0.08, 0.6), Vector3(0, 0.36, 0.3), metal)
			_box(pack, Vector3(0.5, 0.02, 0.08), Vector3(0, 0.41, 0.3), accent)
			_box(pack, Vector3(0.08, 0.02, 0.5), Vector3(0, 0.41, 0.3), accent)
			_box(pack, Vector3(0.5, 0.4, 0.3), Vector3(0, 0.05, 0.25), paint)
			_box(pack, Vector3(0.12, 0.12, 0.04), Vector3(0, 0.08, 0.42), _mat("green"))
		"minen": # Drei Minen im Gestell
			for i in 3:
				var y := -0.22 + i * 0.24
				_cylinder(pack, 0.3, 0.12, Vector3(0, y, 0.34), _mat("olive"), Vector3.ZERO, 12)
				_cylinder(pack, 0.12, 0.16, Vector3(0, y + 0.02, 0.34), _mat("red"), Vector3.ZERO, 8)
			for side: float in [-1.0, 1.0]:
				_box(pack, Vector3(0.07, 0.8, 0.4), Vector3(side * 0.34, 0.02, 0.28), accent)
		"turbo": # Kompressor mit zwei Zusatztanks
			for side: float in [-1.0, 1.0]:
				_cylinder(pack, 0.17, 0.62, Vector3(side * 0.28, 0.02, 0.26), _mat("red"), Vector3.ZERO, 10)
				_sphere(pack, 0.17, Vector3(side * 0.28, 0.33, 0.26), _mat("red"))
				_cylinder(pack, 0.18, 0.06, Vector3(side * 0.28, 0.1, 0.26), _mat("white"), Vector3.ZERO, 10)
			_box(pack, Vector3(0.24, 0.36, 0.3), Vector3(0, 0, 0.24), metal)
			_strut(pack, Vector3(-0.28, 0.48, 0.26), Vector3(0.28, 0.48, 0.26), 0.07, _mat("brass"))


# --- Bausteine ------------------------------------------------------------------------

func _paint() -> Material:
	return _mat("paint:" + _color.to_html(false))


## Zweite Lackfarbe für Kanten und Nebenflächen: dunkler, damit die Platten sich abheben.
func _paint_dark() -> Material:
	return _mat("paint:" + _color.darkened(0.35).to_html(false))


## Materialien einmal anlegen und teilen (keine Material-Features zur Laufzeit umschalten).
func _mat(key: String) -> Material:
	if _mats.has(key):
		return _mats[key]
	var mat := StandardMaterial3D.new()
	mat.roughness = 0.55
	mat.metallic = 0.35
	match key:
		"metal":
			mat.albedo_color = Color(0.55, 0.57, 0.6)
			mat.metallic = 0.6
		"dark":
			mat.albedo_color = Color(0.16, 0.17, 0.19)
		"accent":
			mat.albedo_color = Color(0.95, 0.75, 0.12)
		"white":
			mat.albedo_color = Color(0.92, 0.92, 0.9)
		"green":
			mat.albedo_color = Color(0.2, 0.85, 0.35)
		"olive":
			mat.albedo_color = Color(0.35, 0.4, 0.22)
		"brass":
			mat.albedo_color = Color(0.85, 0.65, 0.25)
			mat.metallic = 0.8
		"red":
			mat.albedo_color = Color(0.9, 0.15, 0.1)
		"light":
			mat.albedo_color = Color(2.2, 2.1, 1.6)
		"plasma":
			mat.albedo_color = Color(0.4, 2.0, 2.4)
		"flame":
			mat.albedo_color = Color(2.5, 1.2, 0.3)
		_:
			var c := Color.html(key.trim_prefix("paint:"))
			mat.albedo_color = c
			mat.metallic = 0.3
	_mats[key] = mat
	return mat


func _pivot(parent: Node3D, pos: Vector3) -> Node3D:
	var node := Node3D.new()
	node.position = pos
	parent.add_child(node)
	return node


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material, rot := Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add(parent, mesh, pos, mat, rot)


func _cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, mat: Material, rot := Vector3.ZERO,
		sides := 8) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	_add(parent, mesh, pos, mat, rot)


func _cone(parent: Node3D, top: float, bottom: float, height: float, pos: Vector3, mat: Material,
		rot := Vector3.ZERO) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 8
	mesh.rings = 1
	_add(parent, mesh, pos, mat, rot)


func _sphere(parent: Node3D, radius: float, pos: Vector3, mat: Material) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 8
	mesh.rings = 4
	_add(parent, mesh, pos, mat, Vector3.ZERO)


## Stab von a nach b (Streben, Kolben, Beine).
func _strut(parent: Node3D, a: Vector3, b: Vector3, thickness: float, mat: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(thickness, a.distance_to(b), thickness)
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	_batch(parent, mesh, mat, Transform3D(Basis(side, up, side.cross(up)).orthonormalized(), (a + b) / 2.0))


func _add(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material, rot: Vector3) -> void:
	_batch(parent, mesh, mat, Transform3D(Basis.from_euler(rot), pos))


func _batch(parent: Node3D, mesh: Mesh, mat: Material, at: Transform3D) -> void:
	if not _batches.has(parent):
		_batches[parent] = {}
	var tools: Dictionary = _batches[parent]
	if not tools.has(mat):
		tools[mat] = SurfaceTool.new()
		tools[mat].begin(Mesh.PRIMITIVE_TRIANGLES)
	(tools[mat] as SurfaceTool).append_from(mesh, 0, at)


func _commit_batches() -> void:
	for parent: Node3D in _batches:
		for mat: Material in _batches[parent]:
			var node := MeshInstance3D.new()
			node.mesh = (_batches[parent][mat] as SurfaceTool).commit()
			node.material_override = mat
			parent.add_child(node)
	_batches.clear()
