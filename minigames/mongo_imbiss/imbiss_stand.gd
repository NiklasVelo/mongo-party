extends Node3D
## Eine Imbissbude aus einfachen Formen: Tresen, Pfosten, gestreiftes Vordach in Spielerfarbe,
## Schild mit dem Gericht, Preisschild, Werbeballon, „AUSVERKAUFT“ und herumflitzende Ratten.
## Die Bude schaut entlang +Z (zum Platz); dahinter steht die Spielfigur.

const SurfaceMaterial := preload("res://core/surface_material.gd")

## Wo der Kunde vor dem Tresen steht (lokal).
const CUSTOMER_SPOT := Vector3(0, 0, 1.25)
const WIDTH := 2.0

var _price_label: Label3D
var _sold_out: Label3D
var _rat_sign: Label3D
var _balloon: Node3D
var _rats: Array[Node3D] = []
var _time := 0.0
var _rats_on := false
var _bounce := 0.0
var _counter: Node3D


## Alle Materialien entstehen hier einmal (nie zur Laufzeit Features umschalten).
func build(color: Color, dish_text: String) -> void:
	var wood := SurfaceMaterial.make(Color(0.55, 0.36, 0.2), SurfaceMaterial.Kind.WOOD)
	var dark_wood := SurfaceMaterial.make(Color(0.32, 0.2, 0.12), SurfaceMaterial.Kind.WOOD)
	var stripe_a := _flat(color)
	var stripe_b := _flat(Color(0.96, 0.94, 0.88))
	_counter = Node3D.new()
	add_child(_counter)
	_box(_counter, Vector3(WIDTH, 1.0, 0.7), Vector3(0, 0.5, 0.35), wood)
	_box(_counter, Vector3(WIDTH + 0.1, 0.08, 0.85), Vector3(0, 1.04, 0.35), dark_wood)
	_box(_counter, Vector3(WIDTH, 0.12, 0.02), Vector3(0, 0.8, 0.71), stripe_a) # Zierleiste vorn
	for x: float in [-WIDTH / 2.0 + 0.06, WIDTH / 2.0 - 0.06]:
		_box(self, Vector3(0.1, 2.6, 0.1), Vector3(x, 1.3, 0.66), dark_wood)
		_box(self, Vector3(0.1, 2.6, 0.1), Vector3(x, 1.3, -0.9), dark_wood)
	_box(self, Vector3(WIDTH, 2.6, 0.08), Vector3(0, 1.3, -0.95), wood) # Rückwand
	# Vordach: sechs Streifen, leicht nach vorn geneigt
	var awning := Node3D.new()
	awning.position = Vector3(0, 2.7, -0.1)
	awning.rotation.x = deg_to_rad(14.0)
	add_child(awning)
	var stripes := 6
	for i in stripes:
		var w := (WIDTH + 0.3) / stripes
		_box(awning, Vector3(w, 0.06, 1.9), Vector3(-((WIDTH + 0.3) - w) / 2.0 + i * w, 0, 0),
				stripe_a if i % 2 == 0 else stripe_b)
	# Volant vorn am Dach
	for i in stripes:
		var w := (WIDTH + 0.3) / stripes
		_box(awning, Vector3(w, 0.22, 0.04), Vector3(-((WIDTH + 0.3) - w) / 2.0 + i * w, -0.12, 0.95),
				stripe_b if i % 2 == 0 else stripe_a)
	var sign_label := _text(dish_text, 56, Color(1, 0.95, 0.8))
	sign_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sign_label.width = (WIDTH + 0.4) / sign_label.pixel_size
	sign_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	sign_label.position = Vector3(0, 3.15, 0.3)
	add_child(sign_label)
	_price_label = _text("5 T", 110, Color(1, 0.9, 0.35))
	_price_label.position = Vector3(0, 0.5, 0.74)
	add_child(_price_label)
	_sold_out = _text("AUSVERKAUFT", 40, Color(1, 0.35, 0.3))
	_sold_out.position = Vector3(0, 1.45, 0.75)
	_sold_out.visible = false
	add_child(_sold_out)
	_rat_sign = _text("RATTEN!", 60, Color(1, 0.3, 0.25))
	_rat_sign.position = Vector3(0, 1.45, 0.78)
	_rat_sign.visible = false
	add_child(_rat_sign)
	# Werbeballon an einer Schnur
	_balloon = Node3D.new()
	_balloon.visible = false
	add_child(_balloon)
	var ball := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.38
	sphere.height = 0.9
	sphere.radial_segments = 12
	sphere.rings = 6
	ball.mesh = sphere
	ball.material_override = _flat(color.lightened(0.2))
	ball.position = Vector3(0, 4.3, 0)
	_balloon.add_child(ball)
	_box(_balloon, Vector3(0.02, 1.0, 0.02), Vector3(0, 3.5, 0), _flat(Color(0.9, 0.9, 0.9)))
	var ad_text := _text("WERBUNG!", 36, Color(1, 1, 0.5))
	ad_text.position = Vector3(0, 4.95, 0)
	ad_text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_balloon.add_child(ad_text)
	# Ratten: graue Klötzchen mit Schwanz
	var fur := _flat(Color(0.38, 0.36, 0.36))
	var pink := _flat(Color(0.95, 0.6, 0.65))
	for i in 3:
		var rat := Node3D.new()
		rat.visible = false
		rat.scale = Vector3.ONE * 1.6
		add_child(rat)
		_box(rat, Vector3(0.14, 0.12, 0.28), Vector3(0, 0.06, 0), fur)
		_box(rat, Vector3(0.1, 0.09, 0.12), Vector3(0, 0.07, 0.19), fur)
		_box(rat, Vector3(0.03, 0.03, 0.26), Vector3(0, 0.05, -0.26), pink)
		_rats.append(rat)


## row: Spalten wie in imbiss_rules.gd (Col).
func show_state(price: int, stock: int, ad_left: float, rats_left: float) -> void:
	_price_label.text = "%d T" % price
	_rats_on = rats_left > 0.0
	_sold_out.visible = stock <= 0 and not _rats_on
	_rat_sign.visible = _rats_on
	_balloon.visible = ad_left > 0.0
	for rat in _rats:
		rat.visible = _rats_on


## Kleiner Hüpfer des Tresens bei einem Verkauf.
func pop() -> void:
	_bounce = 1.0


func customer_spot() -> Vector3:
	return to_global(CUSTOMER_SPOT)


func _process(delta: float) -> void:
	_time += delta
	if _balloon.visible:
		_balloon.position.y = 0.12 * sin(_time * 2.0)
		_balloon.rotation.z = 0.08 * sin(_time * 1.3)
	if _bounce > 0.0:
		_bounce = maxf(0.0, _bounce - delta * 5.0)
		_counter.scale = Vector3(1.0, 1.0 + 0.05 * sin(_bounce * PI), 1.0)
	if _rats_on:
		for i in _rats.size():
			var t := _time * (2.2 + i * 0.4) + i * 2.1
			var a := Vector3(cos(t) * 0.75, 1.08, 0.35 + sin(t * 1.7) * 0.25)
			if i == 2: # eine Ratte rennt am Boden vor der Bude herum
				a = Vector3(cos(t) * 1.1, 0.0, 1.0 + sin(t) * 0.35)
			_rats[i].position = a
			_rats[i].rotation.y = PI - t # ungefähr in Laufrichtung


func _box(parent: Node3D, size: Vector3, pos: Vector3, material: Material) -> MeshInstance3D:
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


static func _flat(color: Color) -> StandardMaterial3D:
	if _flat_cache.has(color):
		return _flat_cache[color]
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.85
	_flat_cache[color] = material
	return material
