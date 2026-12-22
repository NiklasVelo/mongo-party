extends Node3D
## Mutation „Regen“ der Malerei-Arena: Regenwolken ziehen über das Feld und waschen die Farbe ab.
## Wo eine Wolke ist, folgt allein aus Saat und Spielzeit, jeder Rechner kommt also auf dasselbe.
## Welche Felder sauber werden, entscheidet der Server (malerei.gd, _server_tick).

const RADIUS := 3.0
const HEIGHT := 5.2
## Ein Umlauf quer über das Feld (s)
const PERIOD := 15.0

var _half := 15.0
var _paths: Array[Vector4] = [] # je Wolke: Phasen und Taktfaktoren für x und z
var _clouds: Array[Node3D] = []


func setup(count: int, half: float, seed_value: int, show: bool) -> void:
	_half = half
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in count:
		_paths.append(Vector4(rng.randf() * TAU, rng.randf() * TAU, rng.randf_range(0.8, 1.05), rng.randf_range(1.1, 1.4)))
		if show:
			var cloud := _build_cloud(rng)
			add_child(cloud)
			_clouds.append(cloud)
	move(0.0)


## Mitte der Wolke index am Boden zur Spielzeit time.
func center(index: int, time: float) -> Vector3:
	var p := _paths[index]
	var w := TAU / PERIOD * time
	return Vector3(sin(w * p.z + p.x), 0, sin(w * p.w + p.y)) * (_half - 1.5)


func count() -> int:
	return _paths.size()


func move(time: float) -> void:
	for i in _clouds.size():
		_clouds[i].position = center(i, time)


func _build_cloud(rng: RandomNumberGenerator) -> Node3D:
	var root := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.54, 0.64, 0.62)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	# Nah an der Kamera unsichtbar, sonst verdeckt eine Wolke die eigene Figur
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 9.0
	mat.distance_fade_max_distance = 17.0
	for i in 9:
		var puff := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = rng.randf_range(0.8, 1.25)
		sphere.height = sphere.radius * 1.5
		sphere.radial_segments = 14
		sphere.rings = 7
		puff.mesh = sphere
		puff.material_override = mat
		var angle := TAU * i / 8.0
		puff.position = Vector3(cos(angle), 0, sin(angle)) * RADIUS * 0.6 + Vector3(0, HEIGHT + rng.randf_range(-0.15, 0.3), 0) \
				if i < 8 else Vector3(0, HEIGHT + 0.35, 0)
		root.add_child(puff)
	# Nasser Fleck am Boden: genau hier geht die Farbe ab
	var spot := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = RADIUS
	disc.bottom_radius = RADIUS
	disc.height = 0.02
	disc.radial_segments = 40
	spot.mesh = disc
	spot.position.y = 0.04
	spot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var wet := StandardMaterial3D.new()
	wet.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wet.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wet.albedo_color = Color(0.45, 0.65, 0.95, 0.3)
	spot.material_override = wet
	root.add_child(spot)
	var rain := CPUParticles3D.new()
	rain.amount = 90
	rain.lifetime = 0.45
	rain.local_coords = false
	rain.position.y = HEIGHT - 0.3
	rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	rain.emission_ring_axis = Vector3.UP
	rain.emission_ring_radius = RADIUS * 0.95
	rain.emission_ring_inner_radius = 0.0
	rain.emission_ring_height = 0.2
	rain.direction = Vector3.DOWN
	rain.spread = 0.0
	rain.gravity = Vector3.ZERO
	rain.initial_velocity_min = 10.0
	rain.initial_velocity_max = 11.0
	var drop := BoxMesh.new()
	drop.size = Vector3(0.035, 0.5, 0.035)
	var blue := StandardMaterial3D.new()
	blue.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	blue.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	blue.albedo_color = Color(0.7, 0.86, 1.0, 0.75)
	drop.material = blue
	rain.mesh = drop
	root.add_child(rain)
	return root
