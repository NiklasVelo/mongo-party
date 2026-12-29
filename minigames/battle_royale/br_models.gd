extends RefCounted
## Modelle der Waffen, Gegenstände und Kisten von Mongo Royale. Je Art ein gemeinsames Netz (br_mesher.gd) mit dem Material der
## Insel, dazu bei Waffen ein zweites Netz, das in der Farbe der Stufe leuchtet. Mündung zeigt nach -Z.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const Mesher := preload("res://minigames/battle_royale/br_mesher.gd")
const Biplane := preload("res://minigames/flieger/biplane.gd")
const Kind := Mesher.Kind

const DARK := Color(0.2, 0.21, 0.25)
const STEEL := Color(0.46, 0.49, 0.55)
const WOOD := Color(0.56, 0.36, 0.2)
const OLIVE := Color(0.42, 0.47, 0.26)
const SAND := Color(0.74, 0.62, 0.42)
const WHITE := Color(0.95, 0.94, 0.91)
const GREEN := Color(0.16, 0.68, 0.32)
const GOLD := Color(1.0, 0.76, 0.2)
## So hoch ist die Lichtsäule einer Waffe am Boden je Stufe: Gold sieht man am weitesten.
const BEAM: Array[float] = [1.5, 1.9, 2.4, 3.2, 4.4]
const MODEL_RANGE := 60.0
const HALO_RANGE := 95.0
const FAR := -5.0 # Fußhöhe für den Schatten am Boden: Waffen haben keinen

static var _meshes: Dictionary = {}
static var _glows: Dictionary = {}
static var _halo_material: StandardMaterial3D


static func material() -> ShaderMaterial:
	return Mesher.material()


## Selbstleuchtend (über 1 = Glow). alpha < 1: durchscheinend.
static func glow_material(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var key := [color, alpha]
	if not _glows.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var bright := color * (1.7 if alpha >= 1.0 else 1.2)
		mat.albedo_color = Color(bright.r, bright.g, bright.b, alpha)
		if alpha < 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glows[key] = mat
	return _glows[key]


## Lichtsäulen und Ringe: Farbe und Durchsicht stecken in den Ecken (dieselbe Shader-Variante wie die Leuchtspuren).
static func halo_material() -> StandardMaterial3D:
	if _halo_material == null:
		_halo_material = StandardMaterial3D.new()
		_halo_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_halo_material.vertex_color_use_as_albedo = true
		_halo_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_halo_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _halo_material


static func mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		var part := Mesher.Part.new()
		_build(part, kind)
		_meshes[kind] = part.commit()
	return _meshes[kind]


## Teile in der Farbe der Stufe.
static func _glow_mesh(kind: String) -> ArrayMesh:
	var key := "glow_" + kind
	if not _meshes.has(key):
		var part := Mesher.Part.new()
		for block: Array in GLOW_PARTS[kind]:
			_b(part, block[0], block[1], Color.WHITE, Kind.PLAIN)
		_meshes[key] = part.commit()
	return _meshes[key]


## Leuchtstreifen: [Größe, Mitte]
const GLOW_PARTS := {
	"pistol": [[Vector3(0.078, 0.024, 0.2), Vector3(0, 0.03, -0.1)], [Vector3(0.076, 0.03, 0.05), Vector3(0, -0.15, 0.052)]],
	"smg": [[Vector3(0.094, 0.028, 0.26), Vector3(0, 0.035, -0.08)], [Vector3(0.066, 0.03, 0.074), Vector3(0, -0.23, -0.13)]],
	"rifle": [[Vector3(0.094, 0.03, 0.34), Vector3(0, 0.035, -0.08)], [Vector3(0.084, 0.024, 0.2), Vector3(0, 0.0, -0.42)], [Vector3(0.078, 0.1, 0.03), Vector3(0, -0.02, 0.31)]],
	"shotgun": [[Vector3(0.1, 0.03, 0.24), Vector3(0, 0.03, -0.04)], [Vector3(0.12, 0.03, 0.03), Vector3(0, 0.03, -0.6)]],
	"sniper": [[Vector3(0.09, 0.028, 0.34), Vector3(0, 0.02, -0.1)], [Vector3(0.09, 0.09, 0.02), Vector3(0, 0.15, -0.27)], [Vector3(0.06, 0.06, 0.05), Vector3(0, 0.025, -0.86)]],
	"rocket": [[Vector3(0.226, 0.226, 0.07), Vector3(0, 0.04, -0.42)], [Vector3(0.226, 0.226, 0.07), Vector3(0, 0.04, 0.12)]],
	"knife": [[Vector3(0.054, 0.066, 0.03), Vector3(0, 0, 0.165)]],
}


static func _b(part: Mesher.Part, size: Vector3, at: Vector3, color: Color, kind := Kind.METAL, turn := Vector3.ZERO) -> void:
	part.block(size, at, color, kind, turn, FAR)


## Rohr nach vorn (-Z): from = hinteres Ende.
static func _tube(part: Mesher.Part, r: float, length: float, from: Vector3, color: Color, kind := Kind.METAL, sides := 8, front := -1.0) -> void:
	part.cone(r, r if front < 0.0 else front, length, from, color, kind, sides, Vector3(-PI / 2.0, 0, 0), FAR)


static func _build(part: Mesher.Part, kind: String) -> void:
	match kind:
		"pistol":
			_b(part, Vector3(0.07, 0.075, 0.3), Vector3(0, 0.03, -0.1), DARK)
			_b(part, Vector3(0.062, 0.05, 0.24), Vector3(0, -0.03, -0.08), STEEL)
			_b(part, Vector3(0.066, 0.19, 0.09), Vector3(0, -0.12, 0.03), WOOD, Kind.PLAIN, Vector3(-0.22, 0, 0))
			_tube(part, 0.022, 0.07, Vector3(0, 0.035, -0.24), STEEL)
			_b(part, Vector3(0.02, 0.025, 0.03), Vector3(0, 0.08, 0.03), DARK)
			_b(part, Vector3(0.014, 0.025, 0.02), Vector3(0, 0.08, -0.23), GOLD)
			_b(part, Vector3(0.02, 0.012, 0.09), Vector3(0, -0.095, -0.06), DARK)
			_b(part, Vector3(0.02, 0.05, 0.012), Vector3(0, -0.07, -0.1), DARK)
		"smg":
			_b(part, Vector3(0.085, 0.1, 0.34), Vector3(0, 0.01, -0.08), DARK)
			_b(part, Vector3(0.075, 0.05, 0.2), Vector3(0, -0.055, 0.0), STEEL)
			_b(part, Vector3(0.056, 0.14, 0.066), Vector3(0, -0.12, -0.115), DARK, Kind.METAL, Vector3(0.1, 0, 0))
			_b(part, Vector3(0.056, 0.12, 0.066), Vector3(0, -0.235, -0.135), DARK.lightened(0.1), Kind.METAL, Vector3(0.24, 0, 0))
			_b(part, Vector3(0.06, 0.14, 0.07), Vector3(0, -0.13, 0.07), OLIVE.darkened(0.2), Kind.PLAIN, Vector3(-0.25, 0, 0))
			_tube(part, 0.036, 0.16, Vector3(0, 0.015, -0.25), STEEL, Kind.METAL, 6)
			_tube(part, 0.02, 0.08, Vector3(0, 0.015, -0.4), DARK)
			for i in 3:
				_b(part, Vector3(0.08, 0.016, 0.02), Vector3(0, 0.015, -0.28 - i * 0.04), DARK)
			for x: float in [-0.03, 0.03]: # Klappschulterstütze
				_b(part, Vector3(0.014, 0.016, 0.22), Vector3(x, 0.03, 0.19), STEEL)
			_b(part, Vector3(0.076, 0.13, 0.022), Vector3(0, -0.01, 0.3), STEEL)
			_b(part, Vector3(0.03, 0.035, 0.04), Vector3(0, 0.077, 0.03), DARK)
			_b(part, Vector3(0.02, 0.035, 0.02), Vector3(0, 0.077, -0.22), DARK)
		"rifle":
			_b(part, Vector3(0.085, 0.12, 0.36), Vector3(0, 0.0, -0.07), DARK)
			_b(part, Vector3(0.075, 0.085, 0.3), Vector3(0, 0.0, -0.39), SAND, Kind.PLAIN)
			for i in 4:
				_b(part, Vector3(0.079, 0.016, 0.03), Vector3(0, -0.02, -0.29 - i * 0.065), DARK)
			_b(part, Vector3(0.055, 0.13, 0.095), Vector3(0, -0.12, -0.13), DARK.lightened(0.07), Kind.METAL, Vector3(0.12, 0, 0))
			_b(part, Vector3(0.055, 0.12, 0.09), Vector3(0, -0.22, -0.16), DARK.lightened(0.07), Kind.METAL, Vector3(0.34, 0, 0))
			_b(part, Vector3(0.06, 0.15, 0.07), Vector3(0, -0.13, 0.08), SAND.darkened(0.25), Kind.PLAIN, Vector3(-0.28, 0, 0))
			_b(part, Vector3(0.07, 0.09, 0.2), Vector3(0, -0.015, 0.2), SAND, Kind.PLAIN)
			_b(part, Vector3(0.074, 0.17, 0.06), Vector3(0, -0.045, 0.32), SAND.darkened(0.1), Kind.PLAIN)
			_tube(part, 0.022, 0.24, Vector3(0, 0.012, -0.53), STEEL)
			_tube(part, 0.033, 0.07, Vector3(0, 0.012, -0.74), DARK, Kind.METAL, 6)
			_b(part, Vector3(0.05, 0.028, 0.22), Vector3(0, 0.075, -0.07), STEEL)
			_b(part, Vector3(0.06, 0.066, 0.075), Vector3(0, 0.12, -0.05), DARK)
			_b(part, Vector3(0.042, 0.044, 0.08), Vector3(0, 0.122, -0.05), Color(0.95, 0.3, 0.25), Kind.PLAIN)
			_b(part, Vector3(0.018, 0.06, 0.02), Vector3(0, 0.065, -0.5), DARK)
		"shotgun":
			_b(part, Vector3(0.09, 0.12, 0.28), Vector3(0, -0.005, -0.03), DARK)
			for x: float in [-0.024, 0.024]:
				_tube(part, 0.03, 0.52, Vector3(x, 0.034, -0.16), STEEL)
			_tube(part, 0.026, 0.4, Vector3(0, -0.028, -0.16), DARK)
			_b(part, Vector3(0.1, 0.085, 0.2), Vector3(0, -0.03, -0.38), WOOD, Kind.WOOD)
			for i in 4:
				_b(part, Vector3(0.104, 0.089, 0.012), Vector3(0, -0.03, -0.31 - i * 0.045), WOOD.darkened(0.35), Kind.PLAIN)
			_b(part, Vector3(0.07, 0.1, 0.13), Vector3(0, -0.05, 0.15), WOOD, Kind.PLAIN, Vector3(0.28, 0, 0))
			_b(part, Vector3(0.075, 0.14, 0.2), Vector3(0, -0.09, 0.28), WOOD, Kind.PLAIN, Vector3(0.12, 0, 0))
			_b(part, Vector3(0.08, 0.16, 0.025), Vector3(0, -0.1, 0.385), Color(0.2, 0.12, 0.1), Kind.PLAIN)
			for i in 4: # Patronen an der Seite
				_b(part, Vector3(0.03, 0.07, 0.03), Vector3(0.058, 0.0, 0.06 - i * 0.045), Color(0.85, 0.2, 0.16), Kind.PLAIN)
				_b(part, Vector3(0.032, 0.02, 0.032), Vector3(0.058, -0.035, 0.06 - i * 0.045), GOLD)
		"sniper":
			_b(part, Vector3(0.08, 0.1, 0.4), Vector3(0, -0.01, -0.1), OLIVE, Kind.PLAIN)
			_b(part, Vector3(0.066, 0.07, 0.26), Vector3(0, -0.015, -0.42), OLIVE.lightened(0.08), Kind.PLAIN)
			_b(part, Vector3(0.05, 0.12, 0.1), Vector3(0, -0.1, -0.1), DARK)
			_b(part, Vector3(0.06, 0.15, 0.07), Vector3(0, -0.12, 0.11), OLIVE.darkened(0.2), Kind.PLAIN, Vector3(-0.25, 0, 0))
			_b(part, Vector3(0.07, 0.085, 0.28), Vector3(0, -0.02, 0.24), OLIVE, Kind.PLAIN)
			_b(part, Vector3(0.066, 0.07, 0.16), Vector3(0, 0.05, 0.25), OLIVE.darkened(0.25), Kind.PLAIN)
			_b(part, Vector3(0.076, 0.2, 0.05), Vector3(0, -0.05, 0.39), DARK, Kind.PLAIN)
			_tube(part, 0.024, 0.42, Vector3(0, 0.025, -0.46), STEEL)
			_tube(part, 0.036, 0.09, Vector3(0, 0.025, -0.88), DARK, Kind.METAL, 6)
			_tube(part, 0.036, 0.2, Vector3(0, 0.15, 0.03), DARK) # Zielfernrohr
			_tube(part, 0.036, 0.09, Vector3(0, 0.15, -0.17), DARK, Kind.METAL, 8, 0.052)
			_tube(part, 0.048, 0.06, Vector3(0, 0.15, 0.09), DARK, Kind.METAL, 8, 0.036)
			_tube(part, 0.044, 0.01, Vector3(0, 0.15, -0.26), Color(0.4, 0.75, 1.0), Kind.PLAIN)
			for z: float in [-0.12, 0.0]:
				_b(part, Vector3(0.03, 0.07, 0.03), Vector3(0, 0.08, z), DARK)
			_b(part, Vector3(0.09, 0.02, 0.02), Vector3(0.06, 0.02, 0.05), STEEL) # Verschlusshebel
			_b(part, Vector3(0.036, 0.036, 0.036), Vector3(0.11, 0.0, 0.05), DARK)
			for x: float in [-1.0, 1.0]: # Zweibein, angelegt
				_b(part, Vector3(0.016, 0.018, 0.24), Vector3(x * 0.035, -0.065, -0.44), DARK)
		"rocket":
			_tube(part, 0.105, 0.95, Vector3(0, 0.04, 0.32), OLIVE, Kind.METAL, 10)
			_tube(part, 0.16, 0.18, Vector3(0, 0.04, 0.48), DARK, Kind.METAL, 10, 0.1)
			_tube(part, 0.13, 0.06, Vector3(0, 0.04, -0.6), DARK, Kind.METAL, 10)
			_tube(part, 0.085, 0.12, Vector3(0, 0.04, -0.64), Color(0.8, 0.2, 0.14), Kind.PLAIN, 10)
			_tube(part, 0.085, 0.16, Vector3(0, 0.04, -0.76), Color(0.93, 0.9, 0.84), Kind.PLAIN, 10, 0.012)
			_b(part, Vector3(0.05, 0.17, 0.07), Vector3(0, -0.14, -0.1), DARK, Kind.PLAIN, Vector3(-0.2, 0, 0))
			_b(part, Vector3(0.05, 0.13, 0.06), Vector3(0, -0.12, -0.36), DARK, Kind.PLAIN)
			_b(part, Vector3(0.14, 0.05, 0.24), Vector3(0, -0.07, 0.08), SAND.darkened(0.2), Kind.PLAIN)
			_b(part, Vector3(0.05, 0.1, 0.09), Vector3(-0.12, 0.13, -0.26), DARK)
			_b(part, Vector3(0.034, 0.05, 0.1), Vector3(-0.12, 0.14, -0.26), Color(0.4, 0.75, 1.0), Kind.PLAIN)
		"grenade":
			var own := RandomNumberGenerator.new()
			own.seed = 1
			part.rock(Vector3(0.12, 0.13, 0.12), Vector3.ZERO, OLIVE, Kind.PLAIN, own, 0.02, 10, 6, FAR)
			for y: float in [-0.045, 0.02]:
				part.cone(0.124, 0.124, 0.022, Vector3(0, y, 0), OLIVE.darkened(0.35), Kind.PLAIN, 10, Vector3.ZERO, FAR)
			part.cone(0.045, 0.04, 0.06, Vector3(0, 0.11, 0), STEEL, Kind.METAL, 8, Vector3.ZERO, FAR)
			_b(part, Vector3(0.03, 0.02, 0.12), Vector3(0.0, 0.17, 0.03), STEEL)
			_b(part, Vector3(0.03, 0.17, 0.02), Vector3(0.0, 0.1, 0.105), STEEL, Kind.METAL, Vector3(-0.25, 0, 0))
			for i in 8: # Ring
				var a := TAU * i / 8.0
				_b(part, Vector3(0.012, 0.034, 0.012), Vector3(-0.09 + cos(a) * 0.04, 0.14 + sin(a) * 0.04, 0), GOLD, Kind.METAL, Vector3(0, 0, a))
		"bandage":
			part.cone(0.14, 0.14, 0.24, Vector3(-0.12, 0, 0), WHITE, Kind.PLAIN, 12, Vector3(0, 0, -PI / 2.0), FAR)
			for k in 2:
				part.cone(0.09 - k * 0.045, 0.09 - k * 0.045, 0.26 + k * 0.01, Vector3(-0.13 - k * 0.005, 0, 0), WHITE.darkened(0.2 + 0.25 * k), Kind.PLAIN, 12, Vector3(0, 0, -PI / 2.0), FAR)
			_b(part, Vector3(0.23, 0.02, 0.2), Vector3(0, -0.13, 0.1), WHITE.darkened(0.06), Kind.PLAIN)
			_b(part, Vector3(0.04, 0.11, 0.02), Vector3(0, 0.03, -0.14), Color(0.9, 0.2, 0.2), Kind.PLAIN)
			_b(part, Vector3(0.11, 0.04, 0.02), Vector3(0, 0.03, -0.14), Color(0.9, 0.2, 0.2), Kind.PLAIN)
		"medkit":
			_b(part, Vector3(0.46, 0.3, 0.2), Vector3.ZERO, WHITE, Kind.PLAIN)
			_b(part, Vector3(0.48, 0.05, 0.22), Vector3(0, 0.02, 0), GREEN, Kind.PLAIN)
			for z: float in [-1.0, 1.0]:
				part.cone(0.115, 0.115, 0.012, Vector3(0, 0, z * 0.108), WHITE, Kind.PLAIN, 14, Vector3(z * PI / 2.0, 0, 0), FAR)
				_b(part, Vector3(0.055, 0.17, 0.02), Vector3(0, 0, z * 0.118), GREEN, Kind.PLAIN)
				_b(part, Vector3(0.17, 0.055, 0.02), Vector3(0, 0, z * 0.118), GREEN, Kind.PLAIN)
			for x: float in [-1.0, 1.0]:
				_b(part, Vector3(0.05, 0.31, 0.21), Vector3(x * 0.21, 0, 0), GREEN.darkened(0.25), Kind.PLAIN)
				_b(part, Vector3(0.025, 0.07, 0.03), Vector3(x * 0.07, 0.18, 0), DARK, Kind.PLAIN)
			_b(part, Vector3(0.17, 0.028, 0.035), Vector3(0, 0.215, 0), DARK, Kind.PLAIN)
		"shield":
			part.cone(0.12, 0.15, 0.07, Vector3(0, -0.17, 0), Color(0.16, 0.42, 0.95), Kind.GLOW, 9, Vector3.ZERO, FAR)
			part.cone(0.15, 0.13, 0.13, Vector3(0, -0.1, 0), Color(0.2, 0.5, 1.0), Kind.GLOW, 9, Vector3.ZERO, FAR)
			part.cone(0.13, 0.05, 0.09, Vector3(0, 0.03, 0), Color(0.72, 0.88, 1.0), Kind.METAL, 9, Vector3.ZERO, FAR)
			part.cone(0.05, 0.05, 0.08, Vector3(0, 0.12, 0), Color(0.72, 0.88, 1.0), Kind.METAL, 8, Vector3.ZERO, FAR)
			part.cone(0.06, 0.05, 0.07, Vector3(0, 0.19, 0), WOOD, Kind.PLAIN, 8, Vector3.ZERO, FAR)
			part.cone(0.156, 0.156, 0.03, Vector3(0, -0.105, 0), GOLD, Kind.METAL, 9, Vector3.ZERO, FAR)
			_b(part, Vector3(0.09, 0.11, 0.02), Vector3(0, -0.04, -0.142), WHITE, Kind.PLAIN) # Wappen
		"knife": # Klinge nach -Z: Griff mit Wicklung, Parierstange, Klinge mit Schneide und Spitze
			_b(part, Vector3(0.045, 0.055, 0.16), Vector3(0, 0, 0.09), WOOD, Kind.PLAIN)
			for z: float in [0.045, 0.085, 0.125]:
				_b(part, Vector3(0.05, 0.06, 0.018), Vector3(0, 0, z), DARK, Kind.PLAIN)
			_b(part, Vector3(0.13, 0.036, 0.03), Vector3(0, 0, 0.0), GOLD)
			_b(part, Vector3(0.02, 0.062, 0.22), Vector3(0, 0.005, -0.125), Color(0.8, 0.83, 0.88))
			_b(part, Vector3(0.012, 0.02, 0.2), Vector3(0, -0.032, -0.115), Color(0.97, 0.98, 1.0), Kind.PLAIN)
			_b(part, Vector3(0.017, 0.044, 0.07), Vector3(0, -0.002, -0.255), Color(0.8, 0.83, 0.88), Kind.METAL, Vector3(-0.3, 0, 0))
		"chest", "chest_open":
			_chest(part, kind == "chest_open")
		"drop":
			_drop_box(part)


## Truhe: Bretter, Beschläge, gewölbter Deckel mit Goldrand. So groß wie ihre Kollision (1,0 x 0,7 x 0,62 m).
static func _chest(part: Mesher.Part, open: bool) -> void:
	var wood := Color(0.52, 0.31, 0.16)
	part.block(Vector3(0.96, 0.4, 0.58), Vector3(0, 0.2, 0), wood, Kind.WOOD, Vector3.ZERO, 0.0)
	for x: float in [-0.36, 0.36]:
		part.block(Vector3(0.1, 0.42, 0.62), Vector3(x, 0.21, 0), GOLD.darkened(0.1), Kind.METAL, Vector3.ZERO, FAR)
	for x: float in [-0.48, 0.48]:
		for z: float in [-0.28, 0.28]:
			part.block(Vector3(0.07, 0.42, 0.07), Vector3(x, 0.21, z), GOLD.darkened(0.25), Kind.METAL, Vector3.ZERO, FAR)
	part.block(Vector3(1.0, 0.05, 0.62), Vector3(0, 0.4, 0), GOLD.darkened(0.15), Kind.METAL, Vector3.ZERO, FAR)
	var hinge := Transform3D(Basis(Vector3.RIGHT, 1.75 if open else 0.0), Vector3(0, 0.44, 0.29)) # öffnet nach hinten (+z)
	for i in 4:
		var y: float = [0.06, 0.15, 0.225, 0.15][i]
		var z: float = [-0.02, -0.07, -0.29, -0.51][i]
		var size: Vector3 = [Vector3(0.96, 0.16, 0.05), Vector3(0.96, 0.06, 0.24), Vector3(0.96, 0.06, 0.32), Vector3(0.96, 0.06, 0.24)][i]
		var tilt: float = [0.0, 0.62, 0.0, -0.62][i]
		part.box(hinge * Transform3D(Basis(Vector3.RIGHT, tilt), Vector3(0, y, z)), size, wood.lightened(0.08), Kind.WOOD, FAR)
	part.box(hinge * Transform3D(Basis.IDENTITY, Vector3(0, 0.05, -0.57)), Vector3(0.96, 0.14, 0.05), wood.lightened(0.08), Kind.WOOD, FAR)
	for x: float in [-1.0, 1.0]:
		part.box(hinge * Transform3D(Basis.IDENTITY, Vector3(x * 0.465, 0.1, -0.29)), Vector3(0.04, 0.2, 0.54), wood, Kind.WOOD, FAR)
		part.box(hinge * Transform3D(Basis.IDENTITY, Vector3(x * 0.36, 0.245, -0.29)), Vector3(0.1, 0.05, 0.36), GOLD.darkened(0.1), Kind.METAL, FAR)
		part.box(hinge * Transform3D(Basis.IDENTITY, Vector3(x * 0.36, 0.08, -0.59)), Vector3(0.1, 0.18, 0.04), GOLD.darkened(0.1), Kind.METAL, FAR)
	if open:
		part.block(Vector3(0.86, 0.02, 0.48), Vector3(0, 0.425, 0), Color(0.08, 0.05, 0.04), Kind.PLAIN, Vector3.ZERO, FAR)
	else:
		part.block(Vector3(0.18, 0.2, 0.05), Vector3(0, 0.42, -0.31), GOLD, Kind.METAL, Vector3.ZERO, FAR)
		part.block(Vector3(0.05, 0.08, 0.06), Vector3(0, 0.41, -0.315), DARK, Kind.PLAIN, Vector3.ZERO, FAR)


## Goldener Schein aus dem Spalt der geschlossenen Truhe.
static func chest_glow() -> ArrayMesh:
	if not _meshes.has("chest_glow"):
		var part := Mesher.Part.new()
		for x: float in [-0.2, 0.2]:
			_b(part, Vector3(0.2, 0.035, 0.03), Vector3(x, 0.44, -0.3), Color.WHITE, Kind.PLAIN)
		for x: float in [-1.0, 1.0]:
			_b(part, Vector3(0.03, 0.035, 0.36), Vector3(x * 0.487, 0.44, 0), Color.WHITE, Kind.PLAIN)
		_b(part, Vector3(0.56, 0.035, 0.03), Vector3(0, 0.44, 0.3), Color.WHITE, Kind.PLAIN)
		_meshes["chest_glow"] = part.commit()
	return _meshes["chest_glow"]


static func _drop_box(part: Mesher.Part) -> void:
	part.block(Vector3(1.3, 1.0, 1.3), Vector3(0, 0.5, 0), Color(0.24, 0.32, 0.5), Kind.RIBS, Vector3.ZERO, 0.0)
	for y: float in [0.07, 0.95]:
		for s: float in [-1.0, 1.0]:
			part.block(Vector3(1.4, 0.12, 0.1), Vector3(0, y, s * 0.65), GOLD, Kind.METAL, Vector3.ZERO, FAR)
			part.block(Vector3(0.1, 0.12, 1.4), Vector3(s * 0.65, y, 0), GOLD, Kind.METAL, Vector3.ZERO, FAR)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			part.block(Vector3(0.12, 1.0, 0.12), Vector3(x * 0.64, 0.5, z * 0.64), GOLD, Kind.METAL, Vector3.ZERO, FAR)
	for i in 4: # großes M auf jeder Seite
		var frame := Transform3D(Basis(Vector3.UP, i * PI / 2.0), Vector3(0, 0.5, 0)) * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.665))
		for bar: Array in [[-0.24, 0.0, 0.55, 0.0], [0.24, 0.0, 0.55, 0.0], [-0.115, 0.08, 0.42, 0.55], [0.115, 0.08, 0.42, -0.55]]:
			part.box(frame * Transform3D(Basis(Vector3.BACK, bar[3]), Vector3(bar[0], bar[1], 0)), Vector3(0.1, bar[2], 0.03), WHITE, Kind.PLAIN, FAR)
	part.block(Vector3(1.0, 0.03, 0.2), Vector3(0, 1.0, 0), WHITE, Kind.PLAIN, Vector3.ZERO, FAR)
	part.block(Vector3(0.2, 0.03, 1.0), Vector3(0, 1.0, 0), WHITE, Kind.PLAIN, Vector3.ZERO, FAR)


static func make_mesh_node(shape: Mesh, mat: Material, shadow := false) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = shape
	node.material_override = mat
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## Modell eines Gegenstands, Waffen mit Leuchtstreifen in der Farbe der Stufe.
static func make_item(kind: String, rarity: int) -> Node3D:
	var node := Node3D.new()
	node.add_child(make_mesh_node(mesh(kind), material()))
	if GLOW_PARTS.has(kind) and rarity >= 0:
		node.add_child(make_mesh_node(_glow_mesh(kind), glow_material(Rules.RARITY_COLORS[rarity])))
	return node


## Für die Welt: Modell über einem leuchtenden Ring, Waffen dazu mit Lichtsäule, je seltener, desto höher. „Spin“ dreht sich.
static func make_pickup(item: Dictionary) -> Node3D:
	var weapon := Rules.is_weapon(item)
	var color: Color = Rules.color(item) if weapon else Rules.ITEMS[item["kind"]]["color"]
	var node := Node3D.new()
	var spin := make_item(item["kind"], item["rarity"])
	spin.name = "Spin"
	spin.position.y = 0.62
	spin.scale = Vector3.ONE * 1.4
	node.add_child(spin)
	for part: GeometryInstance3D in spin.get_children():
		part.visibility_range_end = MODEL_RANGE
	var halo := make_mesh_node(_halo(color, BEAM[item["rarity"]] if weapon else 0.0), halo_material())
	halo.visibility_range_end = HALO_RANGE
	node.add_child(halo)
	return node


## Ring am Boden mit weichem Schein, darüber die Säule, nach oben auslaufend.
static func _halo(color: Color, tall: float) -> ArrayMesh:
	var key := ["halo", color, tall]
	if _meshes.has(key):
		return _meshes[key]
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var strong := Color.from_hsv(color.h, minf(1.0, color.s * 1.25), minf(1.0, color.v * 1.05)) if color.s > 0.2 else color
	var bright := strong.srgb_to_linear() # satt statt hell: Die Stufe muss man auch auf Schnee und Eis erkennen
	var sides := 20
	var ribbon := func(a0: Vector3, a1: Vector3, b0: Vector3, b1: Vector3, low: float, high: float) -> void:
		for point: Array in [[a0, low], [a1, low], [b1, high], [a0, low], [b1, high], [b0, high]]:
			tool.set_color(Color(bright, point[1]))
			tool.add_vertex(point[0])
	for i in sides:
		var d0 := Vector3(cos(TAU * i / sides), 0, sin(TAU * i / sides))
		var d1 := Vector3(cos(TAU * (i + 1) / sides), 0, sin(TAU * (i + 1) / sides))
		var y := Vector3(0, 0.04, 0)
		ribbon.call(d0 * 0.4 + y, d1 * 0.4 + y, d0 * 0.54 + y, d1 * 0.54 + y, 1.0, 1.0)
		ribbon.call(d0 * 0.4 + y, d1 * 0.4 + y, y, y, 0.62, 0.3)
		ribbon.call(d0 * 0.54 + y, d1 * 0.54 + y, d0 * 0.85 + y, d1 * 0.85 + y, 0.5, 0.0)
		if tall > 0.0 and i % 2 == 0:
			var d2 := Vector3(cos(TAU * (i + 2) / sides), 0, sin(TAU * (i + 2) / sides))
			var up := Vector3(0, tall, 0)
			ribbon.call(d0 * 0.2 + y, d2 * 0.2 + y, d0 * 0.13 + up, d2 * 0.13 + up, 0.72, 0.0)
	_meshes[key] = tool.commit()
	return _meshes[key]


## Lootdrop: Kiste am Fallschirm („Falling“), Rauchsäule („Smoke“) und Lichtsäule („Glow“) am Landeplatz.
static func make_drop() -> Node3D:
	var node := Node3D.new()
	var falling := Node3D.new()
	falling.name = "Falling"
	node.add_child(falling)
	falling.add_child(make_mesh_node(mesh("drop"), material(), true))
	var chute := make_mesh_node(canopy(GOLD, Color(0.95, 0.93, 0.88), 2.7, 0.7, 1.0), material())
	chute.name = "Chute"
	falling.add_child(chute)
	var column := make_mesh_node(_halo(GOLD, 0.0), halo_material())
	column.name = "Glow"
	node.add_child(column)
	var beam := make_mesh_node(_tall_beam(), halo_material())
	column.add_child(beam)
	node.add_child(_make_smoke(Color(0.75, 0.45, 0.95)))
	return node


static func _tall_beam() -> ArrayMesh:
	if not _meshes.has("tall"):
		var tool := SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 10:
			var d0 := Vector3(cos(TAU * i / 10.0), 0, sin(TAU * i / 10.0)) * 0.45
			var d1 := Vector3(cos(TAU * (i + 1) / 10.0), 0, sin(TAU * (i + 1) / 10.0)) * 0.45
			for point: Array in [[d0, 0.5], [d1, 0.5], [d1 + Vector3(0, 70, 0), 0.0], [d0, 0.5], [d1 + Vector3(0, 70, 0), 0.0], [d0 + Vector3(0, 70, 0), 0.0]]:
				tool.set_color(Color(GOLD.srgb_to_linear(), point[1]))
				tool.add_vertex(point[0])
		_meshes["tall"] = tool.commit()
	return _meshes["tall"]


## Fallschirm: gewölbte Bahnen in zwei Farben, gezackter Rand, Leinen bis zu den Schultern (hands auseinander, foot hoch).
## Radius 2,2 m wie bisher; die Kappe sitzt bei gut 4 m.
static func canopy(color: Color, second: Color, radius := 2.3, hands := 0.32, foot := 1.6) -> ArrayMesh:
	var key := ["schirm", color, second, radius]
	if _meshes.has(key):
		return _meshes[key]
	var part := Mesher.Part.new()
	var gores := 12
	var rings := [[1.0, 0.0], [0.9, 0.42], [0.66, 0.86], [0.34, 1.14], [0.0, 1.26]] # [Radius, Höhe] als Anteil
	for i in gores:
		var a := TAU * i / gores
		var b := TAU * (i + 1) / gores
		var m := (a + b) / 2.0
		var tone := color if i % 2 == 0 else second
		for r in rings.size() - 1:
			var lo: Array = rings[r]
			var hi: Array = rings[r + 1]
			# Jede Bahn wölbt sich in der Mitte nach außen: zwei Flächen je Bahn
			for half: Array in [[a, m, 1.0, 1.07], [m, b, 1.07, 1.0]]:
				var p := func(angle: float, ring: Array, bulge: float) -> Vector3:
					var out := radius * float(ring[0]) * bulge
					return Vector3(cos(angle) * out, 4.0 + radius * 0.52 * float(ring[1]) + (bulge - 1.0) * 1.2, sin(angle) * out)
				var q0: Vector3 = p.call(half[0], lo, half[2])
				var q1: Vector3 = p.call(half[1], lo, half[3])
				var q2: Vector3 = p.call(half[1], hi, half[3] if hi[0] > 0.0 else 1.0)
				var q3: Vector3 = p.call(half[0], hi, half[2] if hi[0] > 0.0 else 1.0)
				var under := tone.darkened(0.3)
				part.tri_out(q0, q1, q2, Vector3(0, 3.0, 0), tone, Kind.PLAIN, FAR)
				part.tri_out(q0, q1, q2, Vector3(0, 60.0, 0), under, Kind.PLAIN, FAR)
				if hi[0] > 0.0:
					part.tri_out(q0, q2, q3, Vector3(0, 3.0, 0), tone, Kind.PLAIN, FAR)
					part.tri_out(q0, q2, q3, Vector3(0, 60.0, 0), under, Kind.PLAIN, FAR)
		if i % 2 == 0:
			var top := Vector3(cos(a) * radius, 4.0, sin(a) * radius)
			var low := Vector3(signf(top.x + 0.01) * hands, foot, 0)
			var way := top - low
			part.box(Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())), (top + low) / 2.0), Vector3(0.025, way.length(), 0.025), Color(0.9, 0.9, 0.86), Kind.PLAIN, FAR)
	part.cone(radius * 0.09, radius * 0.07, 0.08, Vector3(0, 4.0 + radius * 0.52 * 1.24, 0), GOLD, Kind.METAL, 8, Vector3.ZERO, FAR)
	_meshes[key] = part.commit()
	return _meshes[key]


## Aufsteigende Rauchsäule, gut 30 m hoch.
static func _make_smoke(color: Color) -> CPUParticles3D:
	var smoke := CPUParticles3D.new()
	smoke.name = "Smoke"
	smoke.amount = 48
	smoke.lifetime = 7.0
	smoke.preprocess = 5.0
	smoke.direction = Vector3.UP
	smoke.spread = 6.0
	smoke.gravity = Vector3(0.25, 0.0, 0.1)
	smoke.initial_velocity_min = 4.0
	smoke.initial_velocity_max = 5.0
	smoke.scale_amount_min = 1.2
	smoke.scale_amount_max = 2.2
	smoke.visibility_aabb = AABB(Vector3(-10, -2, -10), Vector3(20, 50, 20))
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(color, 0.75), Color(color.lightened(0.3), 0.0)])
	smoke.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = Biplane.soft_circle()
	quad.material = mat
	smoke.mesh = quad
	return smoke
