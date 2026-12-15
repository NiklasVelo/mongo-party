extends Node3D
## Eine Imbissbude aus einfachen Formen: Tresen, Pfosten, gestreiftes Vordach in Spielerfarbe, Schild
## mit dem Budennamen, Menütafel mit Wurst, Pommes und Limo, Grill mit Rauch und Ratten, die über den
## Tresen flitzen. Die Bude schaut entlang +Z (zum Platz); dahinter steht die Spielfigur, davor die
## Schlange (queue_spot). Außerdem die Gerichte als kleine 3D-Symbole (make_item), auch für die
## Sprechblasen der Kunden.

const SurfaceMaterial := preload("res://core/surface_material.gd")
const Rules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")

## Der vorderste Kunde steht hier (lokal), jeder weitere QUEUE_GAP weiter vorn.
const FIRST_SPOT := Vector3(0, 0, 1.3)
const QUEUE_GAP := 0.72
const WIDTH := 2.0

var _rat_sign: Label3D
var _safe_sign: Label3D
var _rats: Array[Node3D] = []
var _smoke: Array[Node3D] = []
var _time := 0.0
var _rat_count := 0
var _bounce := 0.0
var _counter: Node3D


## Alle Materialien entstehen hier einmal (nie zur Laufzeit Features umschalten).
func build(color: Color, shop_text: String) -> void:
	var wood := SurfaceMaterial.make(Color(0.55, 0.36, 0.2), SurfaceMaterial.Kind.WOOD)
	var dark_wood := SurfaceMaterial.make(Color(0.32, 0.2, 0.12), SurfaceMaterial.Kind.WOOD)
	var stripe_a := flat(color)
	var stripe_b := flat(Color(0.96, 0.94, 0.88))
	var metal := flat(Color(0.25, 0.25, 0.27))
	_counter = Node3D.new()
	add_child(_counter)
	_box(_counter, Vector3(WIDTH, 1.0, 0.7), Vector3(0, 0.5, 0.35), wood)
	_box(_counter, Vector3(WIDTH + 0.1, 0.08, 0.85), Vector3(0, 1.04, 0.35), dark_wood)
	for i in 4: # Zierleiste vorn, gestreift
		_box(_counter, Vector3(WIDTH / 4.0, 0.16, 0.02), Vector3(-WIDTH * 3.0 / 8.0 + i * WIDTH / 4.0, 0.82, 0.71),
				stripe_a if i % 2 == 0 else stripe_b)
	for x: float in [-WIDTH / 2.0 + 0.06, WIDTH / 2.0 - 0.06]:
		_box(self, Vector3(0.1, 2.6, 0.1), Vector3(x, 1.3, 0.66), dark_wood)
		_box(self, Vector3(0.1, 2.6, 0.1), Vector3(x, 1.3, -0.9), dark_wood)
	_box(self, Vector3(WIDTH, 2.6, 0.08), Vector3(0, 1.3, -0.95), wood) # Rückwand
	# Grill auf dem Tresen (links) mit drei Würstchen
	_box(_counter, Vector3(0.55, 0.12, 0.4), Vector3(-0.62, 1.14, 0.3), metal)
	_box(_counter, Vector3(0.5, 0.02, 0.35), Vector3(-0.62, 1.21, 0.3), flat(Color(1.0, 0.45, 0.15)))
	for i in 3:
		_box(_counter, Vector3(0.36, 0.06, 0.06), Vector3(-0.62, 1.25, 0.2 + i * 0.1), flat(Rules.ITEM_COLORS[0].darkened(0.15)))
	var smoke_mat := flat(Color(0.88, 0.88, 0.9))
	for i in 3:
		var puff := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.09
		sphere.height = 0.18
		sphere.radial_segments = 8
		sphere.rings = 4
		puff.mesh = sphere
		puff.material_override = smoke_mat
		puff.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(puff)
		_smoke.append(puff)
	# Limo-Flaschen und Pommestüten rechts auf dem Tresen
	for i in 2:
		var bottle := make_item(Rules.Item.LIMO)
		bottle.position = Vector3(0.45 + i * 0.22, 1.08, 0.2)
		bottle.scale = Vector3.ONE * 0.8
		_counter.add_child(bottle)
	var fries := make_item(Rules.Item.POMMES)
	fries.position = Vector3(0.7, 1.08, 0.48)
	fries.scale = Vector3.ONE * 0.8
	_counter.add_child(fries)
	# Vordach: sechs Streifen, leicht nach vorn geneigt
	var awning := Node3D.new()
	awning.position = Vector3(0, 2.7, -0.1)
	awning.rotation.x = deg_to_rad(14.0)
	add_child(awning)
	var stripes := 6
	var w := (WIDTH + 0.3) / stripes
	for i in stripes:
		_box(awning, Vector3(w, 0.06, 1.9), Vector3(-((WIDTH + 0.3) - w) / 2.0 + i * w, 0, 0),
				stripe_a if i % 2 == 0 else stripe_b)
		_box(awning, Vector3(w, 0.22, 0.04), Vector3(-((WIDTH + 0.3) - w) / 2.0 + i * w, -0.12, 0.95),
				stripe_b if i % 2 == 0 else stripe_a)
	# Schild mit dem Budennamen auf dem Dach
	_box(self, Vector3(WIDTH + 0.2, 0.46, 0.06), Vector3(0, 3.18, 0.05), dark_wood)
	var sign_label := _text(shop_text, 40, Color(1, 0.95, 0.8))
	sign_label.position = Vector3(0, 3.18, 0.09)
	add_child(sign_label)
	# Menütafel an der Rückwand: die drei Gerichte
	_box(self, Vector3(1.4, 0.5, 0.04), Vector3(0, 2.05, -0.9), flat(Color(0.12, 0.14, 0.12)))
	for item in 3:
		var icon := make_item(item)
		icon.position = Vector3(-0.45 + item * 0.45, 1.93, -0.86)
		icon.scale = Vector3.ONE * 0.9
		add_child(icon)
	_rat_sign = _text("RATTEN!", 70, Color(1, 0.3, 0.25))
	_rat_sign.position = Vector3(0, 1.5, 0.78)
	_rat_sign.visible = false
	add_child(_rat_sign)
	_safe_sign = _text("rattensicher", 34, Color(0.5, 1, 0.6))
	_safe_sign.position = Vector3(0, 1.45, 0.78)
	_safe_sign.visible = false
	add_child(_safe_sign)
	for i in Rules.RAT_COUNT:
		var rat := make_rat()
		rat.visible = false
		add_child(rat)
		_rats.append(rat)


## count: Ratten in der Bude, safe: noch rattensicher (Sekunden).
func show_rats(count: int, safe: float) -> void:
	_rat_count = count
	_rat_sign.visible = count > 0
	_safe_sign.visible = count <= 0 and safe > 0.0
	for i in _rats.size():
		_rats[i].visible = i < count


## Kleiner Hüpfer des Tresens bei einem Verkauf.
func pop() -> void:
	_bounce = 1.0


## Wo der k-te Kunde der Schlange steht (global).
func queue_spot(k: int) -> Vector3:
	return to_global(FIRST_SPOT + Vector3(0, 0, QUEUE_GAP * k))


func _process(delta: float) -> void:
	_time += delta
	if _bounce > 0.0:
		_bounce = maxf(0.0, _bounce - delta * 5.0)
		_counter.scale = Vector3(1.0, 1.0 + 0.06 * sin(_bounce * PI), 1.0)
	for i in _smoke.size():
		var t := fmod(_time * 0.6 + i / 3.0, 1.0)
		_smoke[i].position = Vector3(-0.62 + sin(_time + i) * 0.06, 1.3 + t * 1.1, 0.3)
		_smoke[i].scale = Vector3.ONE * (0.6 + t * 1.6) * (1.0 - t * t)
	if _rat_count > 0:
		for i in _rats.size():
			var t := _time * (2.4 + i * 0.5) + i * 2.1
			var a := Vector3(cos(t) * 0.75, 1.08, 0.35 + sin(t * 1.7) * 0.25)
			if i == 2: # eine Ratte rennt am Boden vor der Bude herum
				a = Vector3(cos(t) * 1.1, 0.0, 0.95 + sin(t) * 0.3)
			_rats[i].position = a
			_rats[i].rotation.y = PI - t # ungefähr in Laufrichtung


# --- Bausteine (auch für Kunden und Ratten auf dem Platz) ----------------------------------------

## Ein Gericht als kleines Symbol (etwa 0,3 m), steht auf y = 0.
static func make_item(item: int) -> Node3D:
	var root := Node3D.new()
	match item:
		Rules.Item.WURST: # Würstchen im Brötchen mit Senf
			_static_box(root, Vector3(0.32, 0.08, 0.14), Vector3(0, 0.04, 0), flat(Color(0.93, 0.72, 0.42)))
			_static_box(root, Vector3(0.38, 0.08, 0.08), Vector3(0, 0.11, 0), flat(Rules.ITEM_COLORS[0]))
			_static_box(root, Vector3(0.26, 0.02, 0.03), Vector3(0, 0.16, 0), flat(Color(1, 0.85, 0.1)))
		Rules.Item.POMMES: # rote Tüte mit gelben Stäbchen
			_static_box(root, Vector3(0.2, 0.18, 0.12), Vector3(0, 0.09, 0), flat(Color(0.85, 0.15, 0.15)))
			for i in 5:
				_static_box(root, Vector3(0.035, 0.16, 0.035), Vector3(-0.07 + i * 0.035, 0.22 + (i % 2) * 0.03, 0),
						flat(Rules.ITEM_COLORS[1]))
		_: # blauer Becher mit Deckel und Strohhalm
			var cup := MeshInstance3D.new()
			var cylinder := CylinderMesh.new()
			cylinder.top_radius = 0.09
			cylinder.bottom_radius = 0.07
			cylinder.height = 0.26
			cylinder.radial_segments = 10
			cylinder.rings = 1
			cup.mesh = cylinder
			cup.material_override = flat(Rules.ITEM_COLORS[2])
			cup.position.y = 0.13
			root.add_child(cup)
			_static_box(root, Vector3(0.2, 0.025, 0.2), Vector3(0, 0.27, 0), flat(Color(0.95, 0.95, 0.95)))
			var straw := _static_box(root, Vector3(0.025, 0.16, 0.025), Vector3(0.03, 0.34, 0), flat(Color(1, 0.3, 0.4)))
			straw.rotation.z = -0.3
	return root


## Eine Ratte: graues Klötzchen mit Kopf, Ohren und rosa Schwanz (Blick entlang +Z).
static func make_rat() -> Node3D:
	var rat := Node3D.new()
	rat.scale = Vector3.ONE * 2.1
	var fur := flat(Color(0.38, 0.36, 0.36))
	var pink := flat(Color(0.95, 0.6, 0.65))
	_static_box(rat, Vector3(0.14, 0.12, 0.28), Vector3(0, 0.06, 0), fur)
	_static_box(rat, Vector3(0.1, 0.09, 0.12), Vector3(0, 0.07, 0.19), fur)
	_static_box(rat, Vector3(0.04, 0.05, 0.02), Vector3(-0.04, 0.13, 0.16), pink)
	_static_box(rat, Vector3(0.04, 0.05, 0.02), Vector3(0.04, 0.13, 0.16), pink)
	_static_box(rat, Vector3(0.03, 0.03, 0.26), Vector3(0, 0.05, -0.26), pink)
	return rat


func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	return _static_box(parent, size, pos, material)


static func _static_box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = material
	mesh.position = pos
	parent.add_child(mesh)
	return mesh


func _text(text: String, size: int, color: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font_size = size
	label.pixel_size = 0.006
	label.modulate = color
	label.outline_size = 10
	label.outline_modulate = Color(0.1, 0.05, 0.02)
	label.shaded = false
	return label


static var _flat_cache: Dictionary = {}


## Ein schlichtes Material je Farbe (gemeinsam genutzt, gleiche Shader-Variante).
static func flat(color: Color) -> StandardMaterial3D:
	if _flat_cache.has(color):
		return _flat_cache[color]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	_flat_cache[color] = material
	return material
