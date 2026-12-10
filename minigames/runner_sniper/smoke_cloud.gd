extends Node3D
## Rauchwolke aus weichen Kugeln. Für den Sniper dicht (er sieht nicht hindurch), für die
## Runner durchscheinend, damit sie sich darin zurechtfinden. Schüsse gehen hindurch.

const Rules := preload("res://minigames/runner_sniper/rules.gd")

static var _dense: StandardMaterial3D
static var _thin: StandardMaterial3D

var _dense_view := false
var _puffs: Array[MeshInstance3D] = []
var _age := 0.0


## Materialien beim Laden anlegen (nicht erst mitten im Spiel).
static func make_material(dense: bool) -> StandardMaterial3D:
	if _dense == null:
		_dense = StandardMaterial3D.new()
		_dense.albedo_color = Color(0.82, 0.83, 0.85)
		_dense.roughness = 1.0
		_thin = StandardMaterial3D.new()
		_thin.albedo_color = Color(0.85, 0.86, 0.88, 0.3)
		_thin.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_thin.roughness = 1.0
	return _dense if dense else _thin


func _init(dense := false) -> void:
	_dense_view = dense


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 10
	mesh.rings = 6
	for i in 22:
		var puff := MeshInstance3D.new()
		puff.mesh = mesh
		puff.material_override = make_material(_dense_view)
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var angle := i * 2.4
		var r := Rules.SMOKE_RADIUS * 0.8 * sqrt(i / 22.0)
		puff.position = Vector3(cos(angle) * r, rng.randf_range(0.5, 2.2), sin(angle) * r)
		puff.set_meta("size", rng.randf_range(1.2, 1.7))
		puff.scale = Vector3.ONE * 0.01
		add_child(puff)
		_puffs.append(puff)


func _process(delta: float) -> void:
	_age += delta
	if _age >= Rules.SMOKE_DURATION:
		queue_free()
		return
	var k := minf(smoothstep(0.0, 0.6, _age), smoothstep(Rules.SMOKE_DURATION, Rules.SMOKE_DURATION - 0.8, _age))
	for i in _puffs.size():
		var size: float = _puffs[i].get_meta("size")
		_puffs[i].scale = Vector3.ONE * maxf(0.01, size * k * (1.0 + 0.06 * sin(_age * 2.0 + i)))
