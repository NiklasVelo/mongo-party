extends RefCounted
## Modelle der Waffen, Gegenstände und Kisten. Je Art ein gemeinsames Mesh aus Quadern mit
## Vertexfarben, dazu je Seltenheit ein gemeinsames Leucht-Material. Mündung zeigt nach -Z.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const BrMap := preload("res://minigames/battle_royale/br_map.gd")
const Rifle := preload("res://minigames/runner_sniper/rifle.gd")

const Biplane := preload("res://minigames/flieger/biplane.gd")

const METAL := Color(0.16, 0.16, 0.18)
const STEEL := Color(0.34, 0.36, 0.4)
const WOOD := Color(0.42, 0.26, 0.14)
const OLIVE := Color(0.3, 0.36, 0.2)
const WHITE := Color(0.93, 0.92, 0.9)
const GREEN := Color(0.2, 0.7, 0.3)

## [Größe, Mitte, Farbe]; der Sniper nimmt das Gewehr aus „Sniper vs Runner“.
const PARTS := {
	"pistol": [
		[Vector3(0.06, 0.16, 0.08), Vector3(0, -0.09, 0.02), WOOD], [Vector3(0.06, 0.07, 0.26), Vector3(0, 0.02, -0.08), METAL],
		[Vector3(0.03, 0.03, 0.06), Vector3(0, 0.02, -0.23), STEEL],
	],
	"smg": [
		[Vector3(0.07, 0.1, 0.3), Vector3(0, 0, -0.08), METAL], [Vector3(0.05, 0.22, 0.06), Vector3(0, -0.15, -0.1), STEEL],
		[Vector3(0.05, 0.13, 0.06), Vector3(0, -0.1, 0.06), METAL], [Vector3(0.04, 0.04, 0.16), Vector3(0, 0.01, -0.3), STEEL],
		[Vector3(0.03, 0.06, 0.2), Vector3(0, 0, 0.16), STEEL],
	],
	"rifle": [
		[Vector3(0.07, 0.12, 0.26), Vector3(0, -0.03, 0.2), METAL], [Vector3(0.07, 0.11, 0.36), Vector3(0, 0, -0.1), STEEL],
		[Vector3(0.05, 0.2, 0.09), Vector3(0, -0.14, -0.14), METAL], [Vector3(0.06, 0.07, 0.26), Vector3(0, 0, -0.4), OLIVE],
		[Vector3(0.03, 0.03, 0.26), Vector3(0, 0.01, -0.64), METAL], [Vector3(0.03, 0.06, 0.12), Vector3(0, 0.09, -0.08), METAL],
	],
	"shotgun": [
		[Vector3(0.08, 0.13, 0.3), Vector3(0, -0.04, 0.2), WOOD], [Vector3(0.08, 0.1, 0.26), Vector3(0, 0, -0.06), METAL],
		[Vector3(0.05, 0.05, 0.5), Vector3(0, 0.03, -0.42), STEEL], [Vector3(0.08, 0.07, 0.2), Vector3(0, -0.03, -0.42), WOOD],
	],
	"rocket": [
		[Vector3(0.18, 0.18, 1.0), Vector3(0, 0.04, -0.15), OLIVE], [Vector3(0.24, 0.24, 0.12), Vector3(0, 0.04, 0.38), METAL],
		[Vector3(0.12, 0.12, 0.18), Vector3(0, 0.04, -0.7), Color(0.75, 0.2, 0.15)], [Vector3(0.06, 0.16, 0.07), Vector3(0, -0.12, -0.1), METAL],
	],
	"grenade": [
		[Vector3(0.16, 0.2, 0.16), Vector3(0, 0, 0), OLIVE], [Vector3(0.2, 0.12, 0.2), Vector3(0, 0, 0), OLIVE],
		[Vector3(0.07, 0.08, 0.07), Vector3(0, 0.13, 0), STEEL], [Vector3(0.03, 0.14, 0.05), Vector3(0.07, 0.08, 0), STEEL],
	],
	"bandage": [
		[Vector3(0.24, 0.2, 0.2), Vector3(0, 0, 0), WHITE], [Vector3(0.26, 0.1, 0.1), Vector3(0, 0, 0), Color(0.8, 0.75, 0.68)],
	],
	"medkit": [
		[Vector3(0.42, 0.28, 0.2), Vector3(0, 0, 0), WHITE], [Vector3(0.2, 0.06, 0.22), Vector3(0, 0, 0), GREEN],
		[Vector3(0.06, 0.2, 0.22), Vector3(0, 0, 0), GREEN], [Vector3(0.16, 0.05, 0.05), Vector3(0, 0.17, 0), METAL],
	],
	"shield": [
		[Vector3(0.18, 0.24, 0.18), Vector3(0, -0.03, 0), Color(0.2, 0.5, 1.0)], [Vector3(0.1, 0.1, 0.1), Vector3(0, 0.13, 0), Color(0.55, 0.75, 1.0)],
		[Vector3(0.08, 0.05, 0.08), Vector3(0, 0.2, 0), WOOD],
	],
	# Klinge nach -Z: Griff mit Wicklung, Parierstange, Klinge mit Schneide und Spitze
	"knife": [
		[Vector3(0.045, 0.055, 0.15), Vector3(0, 0, 0.09), METAL], [Vector3(0.05, 0.06, 0.025), Vector3(0, 0, 0.05), STEEL],
		[Vector3(0.05, 0.06, 0.025), Vector3(0, 0, 0.13), STEEL], [Vector3(0.12, 0.035, 0.03), Vector3(0, 0, 0.0), STEEL],
		[Vector3(0.018, 0.06, 0.22), Vector3(0, 0.005, -0.125), Color(0.78, 0.8, 0.84)],
		[Vector3(0.012, 0.018, 0.2), Vector3(0, -0.032, -0.115), Color(0.93, 0.95, 0.98)],
		[Vector3(0.016, 0.035, 0.06), Vector3(0, -0.005, -0.255), Color(0.78, 0.8, 0.84)],
		[Vector3(0.012, 0.015, 0.04), Vector3(0, -0.012, -0.295), Color(0.93, 0.95, 0.98)],
	],
	"chest": [
		[Vector3(1.0, 0.45, 0.62), Vector3(0, 0.225, 0), WOOD], [Vector3(1.04, 0.22, 0.66), Vector3(0, 0.56, 0), Color(0.5, 0.32, 0.17)],
		[Vector3(0.1, 0.7, 0.7), Vector3(-0.35, 0.35, 0), STEEL], [Vector3(0.1, 0.7, 0.7), Vector3(0.35, 0.35, 0), STEEL],
	],
	"chest_open": [
		[Vector3(1.0, 0.4, 0.62), Vector3(0, 0.2, 0), Color(0.34, 0.21, 0.11)], [Vector3(0.9, 0.04, 0.52), Vector3(0, 0.4, 0), Color(0.06, 0.05, 0.04)],
		[Vector3(1.04, 0.62, 0.18), Vector3(0, 0.6, 0.38), Color(0.4, 0.26, 0.14)],
	],
	"drop": [
		[Vector3(1.3, 1.0, 1.3), Vector3(0, 0.5, 0), Color(0.24, 0.3, 0.42)], [Vector3(1.36, 0.12, 1.36), Vector3(0, 0.12, 0), STEEL],
		[Vector3(1.36, 0.12, 1.36), Vector3(0, 0.9, 0), STEEL], [Vector3(0.14, 1.04, 1.38), Vector3(0, 0.52, 0), STEEL],
		[Vector3(1.38, 1.04, 0.14), Vector3(0, 0.52, 0), STEEL],
	],
}
## Leuchtstreifen an der Waffe in der Farbe der Stufe: [Größe, Mitte]
const GLOW_PARTS := {
	"pistol": [Vector3(0.066, 0.02, 0.2), Vector3(0, 0.045, -0.08)],
	"smg": [Vector3(0.076, 0.03, 0.24), Vector3(0, 0.03, -0.08)],
	"rifle": [Vector3(0.076, 0.03, 0.3), Vector3(0, 0.035, -0.1)],
	"shotgun": [Vector3(0.086, 0.03, 0.2), Vector3(0, 0.03, -0.06)],
	"sniper": [Vector3(0.076, 0.03, 0.3), Vector3(0, 0.03, -0.12)],
	"rocket": [Vector3(0.186, 0.186, 0.1), Vector3(0, 0.04, -0.4)],
	"knife": [Vector3(0.05, 0.062, 0.03), Vector3(0, 0, 0.165)],
}

static var _meshes: Dictionary = {}
static var _glows: Dictionary = {}
static var _mat: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.55
	return _mat


## Selbstleuchtend (über 1 = Glow). alpha < 1: durchscheinend.
static func glow_material(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var key := [color, alpha]
	if not _glows.has(key):
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var bright := color * (1.8 if alpha >= 1.0 else 1.2)
		mat.albedo_color = Color(bright.r, bright.g, bright.b, alpha)
		if alpha < 1.0:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glows[key] = mat
	return _glows[key]


static func mesh(kind: String) -> ArrayMesh:
	if not _meshes.has(kind):
		var parts: Array = PARTS.get(kind, [])
		if kind == "sniper":
			parts = Rifle.PARTS.map(func(p: Array) -> Array: return [p[0], p[1], WOOD if p[2] else METAL])
		var buffer := BrMap.MeshBuffer.new()
		for part: Array in parts:
			_add_box(buffer, part[0], part[1], part[2])
		_meshes[kind] = buffer.commit()
	return _meshes[kind]


static func _add_box(buffer: BrMap.MeshBuffer, size: Vector3, center: Vector3, color: Color) -> void:
	var e := size / 2.0
	var linear := color.srgb_to_linear()
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s * e[axis]
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = e[(axis + 1) % 3]
			var v := Vector3.ZERO
			v[(axis + 2) % 3] = e[(axis + 2) % 3]
			buffer.tri(center + n - u - v, center + n + u - v, center + n + u + v, center, linear)
			buffer.tri(center + n - u - v, center + n + u + v, center + n - u + v, center, linear)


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
		var key := "glow_" + kind
		if not _meshes.has(key):
			var box := BoxMesh.new()
			box.size = GLOW_PARTS[kind][0]
			_meshes[key] = box
		var band := make_mesh_node(_meshes[key], glow_material(Rules.RARITY_COLORS[rarity]))
		band.position = GLOW_PARTS[kind][1]
		node.add_child(band)
	return node


## Für die Welt: Modell über einem leuchtenden Ring, Waffen dazu mit Lichtsäule. „Spin“ dreht sich.
static func make_pickup(item: Dictionary) -> Node3D:
	var color := Rules.color(item)
	if not Rules.is_weapon(item):
		color = Rules.ITEMS[item["kind"]]["color"]
	var node := Node3D.new()
	var spin := make_item(item["kind"], item["rarity"])
	spin.name = "Spin"
	spin.position.y = 0.55
	spin.scale = Vector3.ONE * 1.35
	node.add_child(spin)
	if not _meshes.has("ring"):
		var ring := CylinderMesh.new()
		ring.top_radius = 0.42
		ring.bottom_radius = 0.42
		ring.height = 0.03
		ring.radial_segments = 18
		ring.rings = 0
		_meshes["ring"] = ring
		var beam := CylinderMesh.new()
		beam.top_radius = 0.1
		beam.bottom_radius = 0.16
		beam.height = 2.4
		beam.radial_segments = 8
		beam.rings = 0
		beam.cap_top = false
		beam.cap_bottom = false
		_meshes["beam"] = beam
	var disc := make_mesh_node(_meshes["ring"], glow_material(color))
	disc.position.y = 0.03
	node.add_child(disc)
	if Rules.is_weapon(item):
		var column := make_mesh_node(_meshes["beam"], glow_material(color, 0.35))
		column.position.y = 1.2
		node.add_child(column)
	return node


## Lootdrop: Kiste am Fallschirm („Falling“), Rauchsäule („Smoke“) und Lichtsäule („Glow“) am Landeplatz.
static func make_drop() -> Node3D:
	var gold := Rules.RARITY_COLORS[Rules.Rarity.GOLD]
	var node := Node3D.new()
	var falling := Node3D.new()
	falling.name = "Falling"
	node.add_child(falling)
	falling.add_child(make_mesh_node(mesh("drop"), material(), true))
	var dome := CylinderMesh.new()
	dome.top_radius = 0.5
	dome.bottom_radius = 2.6
	dome.height = 1.3
	dome.radial_segments = 12
	dome.rings = 0
	var chute := make_mesh_node(dome, glow_material(gold))
	chute.name = "Chute"
	chute.position.y = 4.2
	falling.add_child(chute)
	var beam := CylinderMesh.new()
	beam.top_radius = 0.25
	beam.bottom_radius = 0.4
	beam.height = 70.0
	beam.radial_segments = 8
	beam.rings = 0
	var column := make_mesh_node(beam, glow_material(gold, 0.35))
	column.name = "Glow"
	column.position.y = 35.0
	node.add_child(column)
	node.add_child(_make_smoke(Color(0.75, 0.45, 0.95)))
	return node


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
