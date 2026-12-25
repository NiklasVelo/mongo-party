extends Node3D
## Zielscheiben für Neulinge am Gewehr: Bis der Durchgang beginnt, stehen drei auf der Strecke, und wer als Sniper noch nie eine
## getroffen hat, darf darauf schießen. Alles nur auf seinem Rechner: Kein anderer sieht die Scheiben oder hört den Schuss, und
## das Gewehr ist zum Start wieder frisch geladen (runner_sniper.gd, „Schießstand“).

const Props := preload("res://minigames/runner_sniper/course_props.gd")
const RADIUS := 1.6
const SPREAD := 6.5
## Vor den Deckungen, etwas unter der Blickrichtung am Anfang: man muss ein wenig zielen
const HEIGHT := 4.6
const DEPTH := 0.0

var _boards: Array[Node3D] = []


## x: Platz des Snipers auf dem Turm; die mittlere Scheibe steht ihm genau gegenüber.
func build(x: float) -> void:
	for i in 3:
		var board := Node3D.new()
		add_child(board)
		board.position = Vector3(x + (i - 1) * SPREAD, HEIGHT, DEPTH)
		_box(board, Vector3(0.22, HEIGHT, 0.22), Vector3(0, -HEIGHT / 2.0, 0.25), Props.WOOD)
		for ring in 4:
			var disc := MeshInstance3D.new()
			var mesh := CylinderMesh.new()
			mesh.top_radius = RADIUS * (1.0 - ring * 0.25)
			mesh.bottom_radius = mesh.top_radius
			mesh.height = 0.1
			mesh.radial_segments = 28
			mesh.rings = 1
			disc.mesh = mesh
			disc.material_override = _paint(Props.RED if ring % 2 == 0 else Props.WHITE)
			disc.rotation.x = PI / 2.0
			disc.position.z = -0.04 * ring # zum Turm hin
			board.add_child(disc)
		_boards.append(board)


## Schuss von origin nach dir, der erst nach reach Metern auf etwas Festes trifft: die getroffene Scheibe oder null.
func hit(origin: Vector3, dir: Vector3, reach: float) -> Node3D:
	for board in _boards:
		var to := board.global_position - origin
		var along := to.dot(dir)
		if along > 0.0 and along < reach and (to - dir * along).length() < RADIUS:
			_boards.erase(board)
			board.create_tween().tween_property(board, "rotation:x", PI / 2.0, 0.35).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			return board
	return null


func left() -> Array[Node3D]:
	return _boards


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> void:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.position = pos
	node.material_override = _paint(color)
	parent.add_child(node)


func _paint(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.85
	return mat
