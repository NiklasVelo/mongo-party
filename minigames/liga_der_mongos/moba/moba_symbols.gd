extends RefCounted
## Symbole der MOBA-Steuerung, aus Flächen gezeichnet (keine Bilddateien): je Champion ein Wappen und je Fähigkeit ein
## eigenes Bild. Schlüssel wie bei den Effekten (moba_fx.gd): Champion-ID, bei Fähigkeiten mit der Nummer der Taste dahinter.
## Ein neuer Champion ohne eigenes Bild bekommt eins nach Art der Fähigkeit.
##
##   Symbols.draw(self, "zunder3", mitte, 24.0, Color.WHITE)

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")

## Formen in Koordinaten von -1 bis 1 (y nach unten). Ein Bild darf aus mehreren Teilen bestehen.
const SHAPES := {
	"brocken": [[-0.75, -0.8, 0.75, -0.8, 0.75, 0.05, 0.42, 0.6, 0.0, 0.92, -0.42, 0.6, -0.75, 0.05]],
	"saebel": [[-0.86, 0.6, 0.42, -0.68, 0.86, -0.86, 0.68, -0.42, -0.6, 0.86], [-0.72, 0.1, -0.5, -0.1, 0.1, 0.5, -0.1, 0.72]],
	"zunder": [[0.0, -0.95, 0.3, -0.45, 0.62, -0.05, 0.62, 0.42, 0.34, 0.8, 0.0, 0.92, -0.34, 0.8, -0.62, 0.42, -0.6, 0.0, -0.36, -0.28, -0.22, 0.02]],
	"schleuder": [[-0.13, 0.95, -0.13, 0.2, -0.62, -0.42, -0.62, -0.8, -0.38, -0.8, -0.38, -0.5, 0.0, 0.0, 0.38, -0.5, 0.38, -0.8, 0.62, -0.8,
			0.62, -0.42, 0.13, 0.2, 0.13, 0.95]],
	"pflaster": [[-0.27, -0.85, 0.27, -0.85, 0.27, -0.27, 0.85, -0.27, 0.85, 0.27, 0.27, 0.27, 0.27, 0.85, -0.27, 0.85, -0.27, 0.27, -0.85, 0.27,
			-0.85, -0.27, -0.27, -0.27]],
	# Zunder
	"zunder0": [[0.9, 0.0, 0.62, 0.42, 0.2, 0.5, -0.95, 0.3, -0.5, 0.12, -0.95, -0.02, -0.5, -0.14, -0.95, -0.32, 0.2, -0.5, 0.62, -0.42]],
	"zunder1": [[-0.95, 0.9, -0.95, 0.62, 0.95, 0.62, 0.95, 0.9], [-0.78, 0.5, -0.86, 0.0, -0.6, -0.5, -0.36, 0.0, -0.44, 0.5],
			[-0.24, 0.5, -0.34, -0.2, 0.0, -0.9, 0.34, -0.2, 0.24, 0.5], [0.44, 0.5, 0.36, 0.0, 0.6, -0.5, 0.86, 0.0, 0.78, 0.5]],
	"zunder2": [[0.3, -0.95, -0.55, 0.12, -0.05, 0.12, -0.3, 0.95, 0.6, -0.2, 0.08, -0.2]],
	"zunder3": [[0.0, 0.92, -0.42, 0.74, -0.6, 0.35, -0.5, 0.0, -0.18, -0.2, 0.2, -0.16, 0.48, 0.08, 0.55, 0.46, 0.36, 0.8],
			[0.12, -0.3, 0.6, -0.95, 0.5, -0.12], [0.6, 0.02, 0.98, -0.5, 0.68, 0.34], [-0.2, -0.36, 0.12, -0.95, 0.04, -0.34]],
	# Brocken
	"brocken0": [[0.05, -0.62, 0.62, -0.42, 0.9, 0.0, 0.62, 0.42, 0.05, 0.62, -0.1, 0.0], [-0.95, -0.42, -0.2, -0.42, -0.2, -0.24, -0.95, -0.24],
			[-0.75, -0.09, -0.25, -0.09, -0.25, 0.09, -0.75, 0.09], [-0.95, 0.24, -0.2, 0.24, -0.2, 0.42, -0.95, 0.42]],
	"brocken1": [[-0.8, -0.75, -0.08, -0.85, -0.08, -0.08, -0.8, -0.02], [0.08, -0.85, 0.8, -0.75, 0.8, -0.02, 0.08, -0.08],
			[-0.76, 0.12, -0.08, 0.08, -0.08, 0.92, -0.5, 0.62], [0.08, 0.08, 0.76, 0.12, 0.5, 0.62, 0.08, 0.92]],
	"brocken2": [[-0.3, -0.95, 0.3, -0.95, 0.3, -0.1, 0.62, -0.1, 0.0, 0.42, -0.62, -0.1, -0.3, -0.1], [-0.95, 0.62, -0.4, 0.45, -0.2, 0.72, -0.9, 0.92],
			[0.95, 0.62, 0.4, 0.45, 0.2, 0.72, 0.9, 0.92]],
	"brocken3": [[-0.95, 0.85, -0.3, -0.35, 0.0, 0.1, 0.3, -0.75, 0.95, 0.85], [-0.86, -0.35, -0.6, -0.62, -0.4, -0.42, -0.6, -0.12], [-0.3, -0.72, -0.08, -0.95, 0.08, -0.75, -0.1, -0.52]],
	# Säbel
	"saebel0": [[0.95, 0.0, 0.55, -0.72, -0.1, -0.92, -0.62, -0.68, -0.05, -0.6, 0.4, -0.3, 0.55, 0.05], [-0.95, 0.0, -0.55, 0.72, 0.1, 0.92, 0.62, 0.68, 0.05, 0.6, -0.4, 0.3, -0.55, -0.05]],
	"saebel1": [[0.0, -0.95, 0.36, -0.3, 0.6, 0.2, 0.5, 0.65, 0.2, 0.9, -0.2, 0.9, -0.5, 0.65, -0.6, 0.2, -0.36, -0.3]],
	"saebel2": [[-0.95, 0.75, -0.8, 0.05, -0.35, -0.5, 0.2, -0.62, 0.2, -0.92, 0.95, -0.35, 0.2, 0.2, 0.2, -0.12, -0.2, 0.0, -0.55, 0.35]],
	"saebel3": [[-0.17, -0.3, 0.17, -0.3, 0.17, 0.55, 0.0, 0.95, -0.17, 0.55], [-0.55, -0.5, 0.55, -0.5, 0.55, -0.32, -0.55, -0.32], [-0.1, -0.95, 0.1, -0.95, 0.1, -0.5, -0.1, -0.5]],
	# Schleuder
	"schleuder0": [[-0.95, -0.12, 0.35, -0.12, 0.35, -0.42, 0.95, 0.0, 0.35, 0.42, 0.35, 0.12, -0.95, 0.12], [-0.42, -0.62, -0.22, -0.62, -0.22, -0.24, -0.42, -0.24],
			[-0.42, 0.24, -0.22, 0.24, -0.22, 0.62, -0.42, 0.62]],
	"schleuder1": [[-0.9, -0.7, -0.2, 0.0, -0.9, 0.7, -0.9, 0.3, -0.6, 0.0, -0.9, -0.3], [-0.3, -0.7, 0.4, 0.0, -0.3, 0.7, -0.3, 0.3, 0.0, 0.0, -0.3, -0.3],
			[0.3, -0.7, 1.0, 0.0, 0.3, 0.7, 0.3, 0.3, 0.6, 0.0, 0.3, -0.3]],
	"schleuder2": [[0.95, 0.1, 0.55, 0.62, 0.42, 0.26, 0.1, 0.5, -0.4, 0.42, -0.68, 0.02, -0.6, -0.45, -0.2, -0.78, 0.3, -0.68, 0.12, -0.42, -0.16, -0.46,
			-0.38, -0.22, -0.36, 0.08, -0.12, 0.22, 0.2, 0.08, 0.32, -0.02, 0.18, -0.2]],
	"schleuder3": [[-0.2, -0.85, 0.35, -0.82, 0.78, -0.45, 0.88, 0.1, 0.62, 0.62, 0.1, 0.88, -0.45, 0.76, -0.82, 0.32, -0.8, -0.25]],
	# Pflaster
	"pflaster0": [[0.0, 0.92, -0.85, 0.05, -0.88, -0.42, -0.55, -0.78, -0.18, -0.7, 0.0, -0.42, 0.18, -0.7, 0.55, -0.78, 0.88, -0.42, 0.85, 0.05]],
	"pflaster1": [[-0.95, 0.6, -0.86, 0.05, -0.55, -0.45, 0.0, -0.68, 0.55, -0.45, 0.86, 0.05, 0.95, 0.6, 0.68, 0.6, 0.6, 0.12, 0.36, -0.22, 0.0, -0.38, -0.36, -0.22,
			-0.6, 0.12, -0.68, 0.6], [-0.13, -0.05, 0.13, -0.05, 0.13, 0.15, 0.33, 0.15, 0.33, 0.4, 0.13, 0.4, 0.13, 0.6, -0.13, 0.6, -0.13, 0.4, -0.33, 0.4, -0.33, 0.15, -0.13, 0.15]],
	"pflaster2": [[-0.95, -0.35, -0.35, -0.62, 0.35, -0.35, 0.95, -0.62, 0.95, -0.35, 0.35, -0.08, -0.35, -0.35, -0.95, -0.08],
			[-0.95, 0.35, -0.35, 0.08, 0.35, 0.35, 0.95, 0.08, 0.95, 0.35, 0.35, 0.62, -0.35, 0.35, -0.95, 0.62]],
	"pflaster3": [[-0.3, -0.75, 0.72, -0.95, 0.72, 0.45, 0.52, 0.72, 0.18, 0.68, 0.12, 0.38, 0.5, 0.22, 0.5, -0.4, -0.08, -0.28, -0.08, 0.68, -0.28, 0.95, -0.62, 0.9, -0.68, 0.6, -0.3, 0.44]],
	"turm": [[-0.7, -0.9, -0.36, -0.9, -0.36, -0.62, -0.17, -0.62, -0.17, -0.9, 0.17, -0.9, 0.17, -0.62, 0.36, -0.62, 0.36, -0.9, 0.7, -0.9, 0.62, -0.3, 0.42, -0.2, 0.5, 0.7,
			0.7, 0.92, -0.7, 0.92, -0.5, 0.7, -0.42, -0.2, -0.62, -0.3]],
	"kern": [[0.0, -0.95, 0.58, -0.15, 0.0, 0.95, -0.58, -0.15]],
	"vasall": [[-0.55, 0.9, -0.55, 0.1, -0.35, -0.05, -0.5, -0.4, -0.3, -0.8, 0.0, -0.92, 0.3, -0.8, 0.5, -0.4, 0.35, -0.05, 0.55, 0.1, 0.55, 0.9]],
	"sonne": [],
	"mond": [[0.28, -0.9, -0.3, -0.82, -0.75, -0.35, -0.82, 0.25, -0.45, 0.75, 0.15, 0.92, 0.6, 0.72, 0.1, 0.55, -0.22, 0.15, -0.22, -0.3, 0.0, -0.68]],
}

static var _polygons: Dictionary = {}
static var _triangles: Dictionary = {}


## Zeichnet das Symbol um at. Ohne dunklen Rand, wenn border falsch ist.
static func draw(node: CanvasItem, key: String, at: Vector2, radius: float, color: Color, border := true) -> void:
	if key == "sonne":
		_sun(node, at, radius, color, border)
		return
	if not SHAPES.has(key):
		HudKit.Draw.symbol(node, StringName(key), at, radius, color)
		return
	var parts: Array = []
	for shape: PackedVector2Array in _shapes(key):
		var points := PackedVector2Array()
		for p in shape:
			points.append(at + p * radius)
		parts.append(points)
		if border:
			var edge := points.duplicate()
			edge.append(points[0])
			node.draw_polyline(edge, Color(PartyTheme.INK, color.a), maxf(2.0, radius * 0.24), true)
	# In Dreiecke zerlegt wird nur einmal je Symbol: draw_colored_polygon täte es in jedem Bild und scheitert bei kleinen
	# Symbolen gelegentlich an Rundungsfehlern
	for i in parts.size():
		RenderingServer.canvas_item_add_triangle_array(node.get_canvas_item(), _triangles[key][i], parts[i], PackedColorArray([color]))


## Bild einer Fähigkeit: das eigene, sonst eins nach ihrer Art.
static func ability_key(champion_id: String, slot: int, ability: AbilityDef) -> String:
	var key := "%s%d" % [champion_id, slot]
	if SHAPES.has(key):
		return key
	match ability.targeting:
		AbilityDef.Targeting.DIRECTION:
			return "arrow"
		AbilityDef.Targeting.BLINK, AbilityDef.Targeting.DASH:
			return "saebel2"
	return "heart" if ability.helps_allies() else ("shield" if ability.self_shield > 0.0 else "star")


static func has_shape(key: String) -> bool:
	return key == "sonne" or not SHAPES.get(key, []).is_empty()


static func _shapes(key: String) -> Array:
	if not _polygons.has(key):
		var list: Array = []
		_triangles[key] = []
		for flat: Array in SHAPES[key]:
			var points := PackedVector2Array()
			for i in range(0, flat.size(), 2):
				points.append(Vector2(flat[i], flat[i + 1]))
			list.append(points)
			_triangles[key].append(Geometry2D.triangulate_polygon(points))
		_polygons[key] = list
	return _polygons[key]


static func _sun(node: CanvasItem, at: Vector2, radius: float, color: Color, border: bool) -> void:
	for pass_ in (2 if border else 1):
		var ink := border and pass_ == 0
		for i in 8:
			var way := Vector2.from_angle(TAU * i / 8.0)
			var side := way.orthogonal() * radius * (0.26 if ink else 0.17)
			node.draw_colored_polygon(PackedVector2Array([at + way * radius * (1.12 if ink else 0.98), at + way * radius * 0.5 + side, at + way * radius * 0.5 - side]),
					Color(PartyTheme.INK, color.a) if ink else color)
		node.draw_circle(at, radius * (0.68 if ink else 0.54), Color(PartyTheme.INK, color.a) if ink else color)
