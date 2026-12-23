extends RefCounted
## Emote „Kopfkreisel“ (effect "head_spin"): alles, was zum abgenommenen Kopf dazugehört. Den Kopf selbst bewegt die
## Emote-Datei (head_shift und head, gerechnet von tools/emote_posen/kopfkreisel.py).
##   - Hals: glatter Zapfen auf dem Rumpf und die passende glatte Scheibe unter dem Kopf, wie bei einer Steckfigur
##   - Finger: wächst aus der rechten Hand, zeigt immer nach oben, der Kopf dreht sich auf seiner Spitze
##   - lange Haare und Bärte fliegen beim Drehen nach außen (CosmeticMotion.whirl), sonst wickelten sie sich um
##     Arm und Rumpf; kreiselt der Kopf langsamer, sinken sie wieder
##   - Schwunglinien um den Kopf, je schneller, desto deutlicher
## Tempo und Abstand kommen aus der Emote-Datei selbst, einen eigenen Zeitplan hat nur der Finger. Farben sind die
## Materialien der Figur (Spielerfarbe, Geist, Treffer), zur Laufzeit ändern sich nur Lage, Größe und Sichtbarkeit.

const Emote := preload("res://core/emotes/emote.gd")
const CosmeticMotion := preload("res://core/cosmetics/cosmetic_motion.gd")

## Finger: ab und bis wann er da ist (s), mit tools/emote_posen/kopfkreisel.py zusammen ändern
const FINGER_FROM := 1.3
const FINGER_TO := 4.95
const GROW := 0.12
## Von der Mitte der Handfläche bis zur Fingerspitze (m), ebenfalls wie dort
const FINGER_LENGTH := 0.2
const FINGER_WIDTH := 0.06
## Mitte der Hand am Arm (Arm 0,57 m ab der Schulter)
const PALM_Y := -0.5
const TORSO_TOP := 1.35
const HEAD_BOTTOM := -0.25
const NECK_RADIUS := 0.13
const NECK_HEIGHT := 0.045
## Umdrehungen je Sekunde: ab wann Haare abheben und ab wann sie ganz draußen sind
const HAIR_FROM := 0.35
const HAIR_FULL := 1.0
## So schnell heben und senken sie sich (Anteil je Sekunde)
const HAIR_UP := 6.0
const HAIR_DOWN := 3.6
## Schwunglinien: ab wann, und ab wann ganz (Umdrehungen je Sekunde)
const LINES_FROM := 1.1
const LINES_FULL := 2.6
const LINE_COLOR := Color(0.97, 0.98, 1.0)

static var _line_material: StandardMaterial3D
static var _line_mesh: ArrayMesh

var neck: MeshInstance3D
var plate: MeshInstance3D
var finger: MeshInstance3D
var lines: Node3D
## Wie weit die Haare gerade draußen sind (0 bis 1)
var whirl := 0.0
var _figure: Node3D
var _head: Node3D
var _emote: Emote


func setup(figure: Node3D) -> void:
	_figure = figure
	_head = figure.get_node("Model/Head")
	_emote = figure.get("_emote")
	var parts := build(figure)
	neck = parts[0]
	plate = parts[1]
	finger = parts[2]
	lines = parts[3]
	update(0.0, 0.0)


## Baut Hals, Scheibe, Finger und Schwunglinien an die Figur (auch für Vorschaubilder).
static func build(figure: Node3D) -> Array[Node3D]:
	var model := figure.get_node("Model") as Node3D
	var head := figure.get_node("Model/Head") as MeshInstance3D
	var result: Array[Node3D] = []
	var stud := CylinderMesh.new()
	stud.top_radius = NECK_RADIUS - 0.012
	stud.bottom_radius = NECK_RADIUS
	stud.height = NECK_HEIGHT
	stud.radial_segments = 20
	stud.rings = 1
	result.append(_part(model, stud, head.material_override, Vector3(0, TORSO_TOP + NECK_HEIGHT / 2.0, 0)))
	var disc := CylinderMesh.new()
	disc.top_radius = NECK_RADIUS
	disc.bottom_radius = NECK_RADIUS
	disc.height = 0.008
	disc.radial_segments = 20
	disc.rings = 1
	result.append(_part(head, disc, (figure.get_node("Model/LegL/Mesh") as MeshInstance3D).material_override,
			Vector3(0, HEAD_BOTTOM - 0.003, 0)))
	var box := BoxMesh.new()
	box.size = Vector3(FINGER_WIDTH, FINGER_LENGTH, FINGER_WIDTH)
	result.append(_part(model, box, (figure.get_node("Model/ArmR/Mesh") as MeshInstance3D).material_override, Vector3.ZERO))
	var swoosh := Node3D.new()
	swoosh.name = "Schwunglinien"
	model.add_child(swoosh)
	if _line_material == null:
		_line_material = StandardMaterial3D.new()
		_line_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_line_material.vertex_color_use_as_albedo = true
		_line_mesh = _arc()
	for i in 3:
		var line := _part(swoosh, _line_mesh, _line_material, Vector3(0, [0.15, -0.02, -0.17][i], 0))
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		line.rotation.y = TAU * i / 3.0
	result.append(swoosh)
	return result


static func _part(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	parent.add_child(node)
	return node


## Schwunglinie: flacher Bogen um den Kopf, vorn dick, nach hinten spitz (dreht mit dem Kopf nach rechts herum).
static func _arc() -> ArrayMesh:
	const STEPS := 14
	const RADIUS := 0.47
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_color(LINE_COLOR)
	var before: Array[Vector3] = []
	for i in STEPS + 1:
		var f := float(i) / STEPS
		var angle := f * 1.75
		var half := 0.024 * sin(PI * minf(1.0, 0.12 + 0.88 * (1.0 - f)))
		var out := Vector3(sin(angle), 0, cos(angle))
		var ring: Array[Vector3] = [out * RADIUS + Vector3(0, half, 0), out * (RADIUS + half), out * RADIUS - Vector3(0, half, 0),
				out * (RADIUS - half)]
		if i > 0:
			for k in 4:
				var n := (k + 1) % 4
				for p: Vector3 in [before[k], ring[k], ring[n], before[k], ring[n], before[n]]:
					tool.add_vertex(p)
		before = ring
	return tool.commit()


## Umdrehungen je Sekunde zum Zeitpunkt time
static func rate_at(emote: Emote, time: float) -> float:
	var from := clampf(time - 0.04, 0.0, emote.duration - 0.081)
	return (emote.sample("head", from + 0.08).y - emote.sample("head", from).y) / 360.0 / 0.08


## Läuft jedes Bild, nachdem die Figur bewegt ist.
func update(time: float, delta: float) -> void:
	if _emote == null or not is_instance_valid(neck):
		return
	var rate := rate_at(_emote, time)
	place(_figure, _emote, time, [neck, plate, finger, lines])
	var goal := smoothstep(HAIR_FROM, HAIR_FULL, absf(rate))
	whirl = move_toward(whirl, goal, (HAIR_UP if goal > whirl else HAIR_DOWN) * delta)
	_whirl_hair(smoothstep(0.0, 1.0, whirl), rate)


## Stellt alles an seinen Platz: Finger auf die Hand, Linien um den Kopf.
static func place(figure: Node3D, emote: Emote, time: float, parts: Array) -> void:
	var head := figure.get_node("Model/Head") as Node3D
	var away := emote.sample("head_shift", time).length() > 0.004
	(parts[0] as Node3D).visible = away
	(parts[1] as Node3D).visible = away
	var grown := smoothstep(FINGER_FROM, FINGER_FROM + GROW, time) * (1.0 - smoothstep(FINGER_TO - GROW, FINGER_TO, time))
	var thumb := parts[2] as Node3D
	thumb.visible = grown > 0.01
	thumb.scale = Vector3(1, maxf(grown, 0.01), 1)
	thumb.position = palm(figure) + Vector3(0, FINGER_LENGTH * grown / 2.0, 0)
	var rate := rate_at(emote, time)
	var strength := smoothstep(LINES_FROM, LINES_FULL, absf(rate)) if away else 0.0
	var swoosh := parts[3] as Node3D
	swoosh.visible = strength > 0.02
	swoosh.position = head.position
	# langsamer als der Kopf: Bei voller Drehung flimmerten sie nur
	swoosh.rotation = Vector3(0, deg_to_rad(emote.sample("head", time).y) * 0.6, 0)
	swoosh.scale = Vector3(1, maxf(strength, 0.01), 1)


## Mitte der rechten Hand (Koordinaten von „Model“), auch wenn der Arm aus der Schulter geschoben ist.
static func palm(figure: Node3D) -> Vector3:
	var arm := figure.get_node("Model/ArmR") as Node3D
	var reach := -0.27 - (arm.get_node("Mesh") as Node3D).position.y
	return arm.transform * Vector3(0, PALM_Y - reach, 0)


func _whirl_hair(amount: float, rate: float) -> void:
	var worn := _head.get_node_or_null("Cosmetics") # kann mittendrin neu gebaut werden (umgezogen)
	if worn == null:
		return
	for group in worn.get_children():
		if group is CosmeticMotion:
			group.whirl = amount
			if absf(rate) > HAIR_FROM:
				group.whirl_turn = signf(rate)


## Emote vorbei oder abgebrochen: alles sofort weg, die Haare hängen wieder.
func clear() -> void:
	if is_instance_valid(_head):
		_whirl_hair(0.0, 0.0)
	for node: Variant in [neck, plate, finger, lines]:
		if is_instance_valid(node):
			node.visible = false
			node.queue_free()
