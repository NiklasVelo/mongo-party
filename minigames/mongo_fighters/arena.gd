extends Node3D
## Eine Kampfarena von Mongo Fighters: Bühne (Boden bei y = 0), Pfosten an den Wänden, hinten
## eine Zuschauerbank und eine Rückwand mit Fahnen. Die Kämpfer bewegen sich auf der Ebene z = 0
## zwischen x = -HALF_WIDTH und +HALF_WIDTH. Nur Optik, keine Kollision (die Bewegung rechnet
## fighter_sim.gd). Jede Arena hat je nach Nummer eine andere Farbe.

const FighterSim := preload("res://minigames/mongo_fighters/fighter_sim.gd")

## Abstand zwischen den Arenen (sie liegen nebeneinander auf der x-Achse).
const SPACING := 40.0
const BENCH_Z := -4.2
const BENCH_TOP := 0.45
const SEATS := 11
const SEAT_GAP := 1.2
## Farben je Arena: Boden, Rand, Fahnen
const THEMES := [
	[Color(0.62, 0.45, 0.28), Color(0.55, 0.12, 0.12), Color(0.95, 0.75, 0.2)],
	[Color(0.45, 0.47, 0.52), Color(0.12, 0.25, 0.55), Color(0.3, 0.85, 0.95)],
	[Color(0.5, 0.58, 0.32), Color(0.2, 0.4, 0.15), Color(0.95, 0.5, 0.2)],
	[Color(0.6, 0.4, 0.5), Color(0.4, 0.12, 0.4), Color(0.95, 0.4, 0.75)],
	[Color(0.55, 0.52, 0.45), Color(0.25, 0.25, 0.28), Color(0.6, 0.95, 0.35)],
	[Color(0.5, 0.35, 0.25), Color(0.45, 0.25, 0.08), Color(0.95, 0.9, 0.85)],
]

var index := 0


static func origin_of(p_index: int) -> Vector3:
	return Vector3(p_index * SPACING, 0.0, 0.0)


## Platz auf der Bank (in Arena-Koordinaten): Füße der sitzenden Figur.
static func seat(seat_index: int) -> Vector3:
	var i := seat_index % SEATS
	return Vector3((i - (SEATS - 1) / 2.0) * SEAT_GAP, BENCH_TOP - 0.15, BENCH_Z)


func build(p_index: int) -> void:
	index = p_index
	name = "Arena%d" % index
	position = origin_of(index)
	var theme: Array = THEMES[index % THEMES.size()]
	var half := FighterSim.HALF_WIDTH
	# Bühne: Boden mit Rand
	_box(Vector3(half * 2.0 + 2.0, 0.6, 5.0), Vector3(0, -0.3, 0.3), SurfaceMaterial.make(theme[0], SurfaceMaterial.Kind.WOOD))
	_box(Vector3(half * 2.0 + 2.2, 0.62, 0.25), Vector3(0, -0.3, 2.85), SurfaceMaterial.make(theme[1], SurfaceMaterial.Kind.PLASTER))
	# Boden ringsum
	_box(Vector3(SPACING, 0.2, 30.0), Vector3(0, -0.7, -2.0), SurfaceMaterial.make(Color(0.32, 0.36, 0.3), SurfaceMaterial.Kind.STONE))
	# Pfosten an den Wänden mit Seilen dazwischen
	var post_mat := SurfaceMaterial.make(theme[1], SurfaceMaterial.Kind.PLASTER)
	for side in [-1.0, 1.0]:
		_box(Vector3(0.35, 2.6, 0.35), Vector3(side * (half + 0.25), 1.3, -1.2), post_mat)
		_box(Vector3(0.35, 2.6, 0.35), Vector3(side * (half + 0.25), 1.3, 1.8), post_mat)
		for h in [0.8, 1.5, 2.2]:
			_box(Vector3(0.06, 0.06, 3.0), Vector3(side * (half + 0.25), h, 0.3), _flat(Color(0.95, 0.95, 0.9)))
	for h in [0.8, 1.5, 2.2]:
		_box(Vector3(half * 2.0 + 0.5, 0.06, 0.06), Vector3(0, h, -1.2), _flat(Color(0.95, 0.95, 0.9)))
	# Zuschauerbank und Rückwand mit Fahnen
	var wood := SurfaceMaterial.make(Color(0.45, 0.3, 0.18), SurfaceMaterial.Kind.WOOD)
	_box(Vector3(SEATS * SEAT_GAP + 0.6, 0.12, 0.7), Vector3(0, BENCH_TOP - 0.06, BENCH_Z), wood)
	for x in [-6.4, -2.1, 2.1, 6.4]:
		_box(Vector3(0.15, BENCH_TOP - 0.12, 0.5), Vector3(x, (BENCH_TOP - 0.12) / 2.0, BENCH_Z), wood)
	_box(Vector3(SPACING - 4.0, 7.0, 0.5), Vector3(0, 3.0, -6.2), SurfaceMaterial.make(theme[1].darkened(0.3), SurfaceMaterial.Kind.PLASTER))
	for i in 7:
		var x := (i - 3) * 2.6
		var banner := _box(Vector3(1.1, 2.4, 0.06), Vector3(x, 4.2, -5.9), _flat(theme[2] if i % 2 == 0 else theme[0].lightened(0.3)))
		banner.rotation.z = 0.0
	# Laternen über der Bühne (leuchten im Glow)
	for x in [-5.0, 0.0, 5.0]:
		var lamp := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.28
		sphere.height = 0.56
		lamp.mesh = sphere
		var mat := StandardMaterial3D.new()
		mat.albedo_color = theme[2]
		mat.emission_enabled = true
		mat.emission = theme[2]
		mat.emission_energy_multiplier = 2.5
		lamp.material_override = mat
		lamp.position = Vector3(x, 5.6, -3.0)
		lamp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lamp)
	# Großes Arena-Schild mit Nummer
	var sign := Label3D.new()
	sign.text = "ARENA %d" % (index + 1)
	sign.font_size = 160
	sign.pixel_size = 0.01
	sign.outline_size = 24
	sign.modulate = theme[2].lightened(0.2)
	sign.position = Vector3(0, 6.0, -5.9)
	add_child(sign)


func _box(size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = mat
	mesh.position = pos
	add_child(mesh)
	return mesh


func _flat(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	return mat
