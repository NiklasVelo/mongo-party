extends Node3D
## Schaden an den Häusern von „Kaiju-Alarm“, nur Bild und Ton: Risse und dunkle Fenster, dann fehlende Ecken und Löcher,
## dann Rauch und Feuer, zuletzt der Einsturz mit Schutthaufen. Regeln, Lebenspunkte und Kollision kennt dieses Skript nicht.
##
## Alles folgt aus den Lebenspunkten, die ohnehin übertragen werden: set_hp() je Haus, danach einmal refresh(). Der Aufbau
## je Haus (plan_of) hängt nur vom Haus selbst ab, also sieht es auf jedem Rechner gleich aus, auch wenn Meldungen
## gebündelt oder verspätet kommen. Auf dem dedizierten Server entsteht der Knoten gar nicht.
##
## Kosten: Heile Häuser bleiben unverändert. Bruchstellen, Schutt, Rauch und Flammen sind je ein MultiMesh für die ganze
## Stadt und bewegen sich auf der Grafikkarte; Obergrenzen MAX_BURNING und MAX_FALLING.

const Parts := preload("res://minigames/kaiju_alarm/kaiju_teile.gd")
const Look := preload("res://minigames/kaiju_alarm/kaiju_look.gd")
const City := preload("res://minigames/kaiju_alarm/hafenstadt.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const HouseShader := preload("res://minigames/kaiju_alarm/shader/haus_schaden.gdshader")
const LightShader := preload("res://minigames/kaiju_alarm/shader/haus_licht.gdshader")
const RubbleShader := preload("res://minigames/kaiju_alarm/shader/truemmer.gdshader")
const SmokeShader := preload("res://minigames/kaiju_alarm/shader/rauch.gdshader")
const FlameShader := preload("res://minigames/kaiju_alarm/shader/flammen.gdshader")
const FallShader := preload("res://minigames/kaiju_alarm/shader/einsturz.gdshader")

enum Stage { INTACT, CRACKED, BROKEN, BURNING, DOWN }
## Ab diesem Rest der Lebenspunkte (Anteil) beginnt die Stufe
const CRACKED_AT := 0.92
const BROKEN_AT := 0.62
const BURNING_AT := 0.35
## So viele Häuser zeigen zugleich Flammen und Rauch; weitere sind nur verrußt mit Glut hinter den Fenstern
const MAX_BURNING := 8
const FLAMES := 12 # je brennendem Haus
const PUFFS := 12
## So viele Häuser zerbrechen zugleich in Stücke; beginnt ein weiteres, ist das älteste sofort fertig
const MAX_FALLING := 4
const PIECES := 5
const DUST := 26 # je Einsturz
const LUMPS := 10
const FALL_TIME := 3.8 # danach ist alles zur Ruhe gekommen
const SMOKE_FADE := 1.6
const GRAVITY := 13.0
const FAR := 99.0
const WARM_FRAMES := 8
const DUST_COLOR := Color(0.88, 0.82, 0.74)

var stages: PackedInt32Array = [] # Stufe je Haus
var plans: Array[Dictionary] = []

var _city: Array[Dictionary] = []
var _houses: Array[Node3D] = []
var _meshes: Array[MeshInstance3D] = []
var _wall: ShaderMaterial
var _light: ShaderMaterial
var _corners: MultiMeshInstance3D
var _holes: MultiMeshInstance3D
var _rubble: Array[MultiMeshInstance3D] = []
var _smoke: MultiMeshInstance3D
var _flames: MultiMeshInstance3D
var _dust: MultiMeshInstance3D
var _lumps: MultiMeshInstance3D
var _sample: MeshInstance3D
var _falls: Array[Dictionary] = [] # je Platz { "house": int (-1 = frei), "age": float, "base": Transform3D, "burnt": bool, "pieces": Array[MeshInstance3D], "moves": Array }
var _smoke_live := 0 # so viele Rauchwolken gehören zu brennenden Häusern, dahinter verwehende
var _warm := WARM_FRAMES
var _fx: Node3D


## houses: Knoten der Häuser (Index wie city), ihr erstes MeshInstance3D ist das Bild.
static func make(game: Node3D, city: Array[Dictionary], houses: Array[Node3D]) -> Node3D:
	var node: Node3D = new()
	node.name = "Schaden" # noloc
	node._city = city
	node._houses = houses
	node._fx = Fx.of(game)
	game.add_child(node)
	return node


## Stufe zu den Lebenspunkten.
static func stage_of(hp: float, full: float) -> Stage:
	if hp <= 0.0:
		return Stage.DOWN
	var rest := hp / maxf(full, 1.0)
	if rest <= BURNING_AT:
		return Stage.BURNING
	if rest <= BROKEN_AT:
		return Stage.BROKEN
	return Stage.CRACKED if rest <= CRACKED_AT else Stage.INTACT


## Wo und wie dieses Haus kaputtgeht (Lagen im Haus). Hängt nur vom Haus ab.
static func plan_of(building: Dictionary) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = Look.seed_of(building) + 977
	var size: Vector3 = building["size"]
	var w := size.x
	var h := size.y
	var first := rng.randi() % 4
	var small := Vector3(w * rng.randf_range(0.5, 0.6), clampf(h * 0.34, 2.5, 6.5), w * rng.randf_range(0.5, 0.6))
	var large := Vector3(w * rng.randf_range(0.66, 0.74), clampf(h * 0.45, 2.9, 9.5), w * rng.randf_range(0.66, 0.74))
	var other := Vector3(w * rng.randf_range(0.38, 0.46), clampf(h * rng.randf_range(0.2, 0.3), 1.8, 5.0), w * rng.randf_range(0.38, 0.46))
	var second := (first + 2) % 4 # gegenüber: So ist der Bruch von jeder Seite zu sehen
	var holes: Array[Transform3D] = []
	var side := rng.randi() % 4
	for i in 3: # jedes an einer anderen Wand, unter den herausgebrochenen Ecken
		var turn := Basis(Vector3.UP, (side + i) * PI / 2.0)
		var y := clampf(h * rng.randf_range(0.3, 0.5), 2.0, maxf(2.0, h - large.y - 1.2))
		var at := Vector3(rng.randf_range(-0.2, 0.2) * w, y, w / 2.0 + 0.14)
		var zoom := rng.randf_range(0.85, 1.2) * (0.8 if h < 9.0 else 1.0)
		holes.append(Transform3D(turn * Basis(Vector3.BACK, rng.randf_range(-0.5, 0.5)) * Basis.from_scale(Vector3(zoom, zoom, 1.0)), turn * at))
	var plan := { "small": _bite(first, small, w, h), "large": _bite(first, large, w, h), "other": _bite(second, other, w, h), "holes": holes,
			"pattern": rng.randf() * 50.0, "roof": FAR if City.has_gable(size, Look.seed_of(building)) else h + 0.34, "tint": Look.house_color(building), "variant": rng.randi() % 2,
			"yaw": rng.randi() % 4 * PI / 2.0, "rank": rng.randi() }
	# Feuer: in beiden offenen Ecken und in einem Loch
	var flames: Array = []
	for i in FLAMES:
		var place := Vector3.ZERO
		var tall := rng.randf_range(1.5, 2.9)
		if i < 9:
			var bite: Dictionary = plan["large"] if i < 6 else plan["other"]
			place = bite["at"] * Vector3(rng.randf_range(0.25, 0.8), 0.02, rng.randf_range(0.25, 0.8))
		else:
			var hole: Transform3D = holes[0]
			place = hole * Vector3(-0.6 + 0.6 * (i - 9), -0.3, 0.25)
			tall *= 0.65
		flames.append([Transform3D(Basis.from_scale(Vector3(tall * 0.8, tall, tall * 0.8)), place), rng.randf()])
	plan["flames"] = flames
	var puffs: Array = []
	for i in PUFFS:
		var bite: Dictionary = plan["large"] if i < 8 else plan["other"]
		var count := 8 if i < 8 else 4
		puffs.append([bite["at"] * Vector3(0.5, 0.25, 0.5), Color((i % 8 + 0.4 * rng.randf()) / count, rng.randf_range(8.0, 11.0), 1.75 if i < 8 else 1.15, rng.randf_range(0.03, 0.07))])
	plan["puffs"] = puffs
	return plan


## Herausgebrochene Ecke Nummer corner (0..3, im Uhrzeigersinn ab +x/+z): Grenzen für den Shader und Lage des Innenteils.
static func _bite(corner: int, size: Vector3, w: float, h: float) -> Dictionary:
	var turn := Basis(Vector3.UP, corner * PI / 2.0)
	var out := (turn * Vector3(1, 0, 1)).round()
	var inner := Vector3(out.x * (w / 2.0 - size.x), h - size.y, out.z * (w / 2.0 - size.z))
	var lo := Vector3(inner.x if out.x > 0.0 else -w, inner.y, inner.z if out.z > 0.0 else -w)
	var hi := Vector3(w if out.x > 0.0 else inner.x, h + 20.0, w if out.z > 0.0 else inner.z)
	var grown := Vector3(size.z, size.y, size.x) if corner % 2 else size # im gedrehten Teil sind Breite und Tiefe vertauscht
	return { "lo": lo, "hi": hi, "at": Transform3D(turn * Basis.from_scale(grown - Vector3(0.03, 0, 0.03)), inner) }


func _ready() -> void:
	for i in _city.size():
		plans.append(plan_of(_city[i]))
		stages.append(Stage.INTACT)
		_meshes.append(_houses[i].find_children("*", "MeshInstance3D", false, false)[0])
	_wall = _material(HouseShader)
	_light = _material(LightShader)
	var rubble_look := _material(RubbleShader)
	_corners = _many(Parts.corner(), _city.size() * 2, rubble_look, false) # Schatten wirft die Hauswand
	_holes = _many(Parts.hole(), _city.size() * 3, rubble_look, false)
	for i in 2:
		_rubble.append(_many(Parts.rubble(i), _city.size(), rubble_look))
	var puff := Parts.puff()
	_smoke = _many(puff, (MAX_BURNING + MAX_FALLING) * PUFFS, _material(SmokeShader), false)
	_flames = _many(Parts.flame(), MAX_BURNING * FLAMES, _material(FlameShader), false)
	_dust = _many(puff, MAX_FALLING * DUST, _material(FallShader), false, true)
	var lump_look := _material(FallShader)
	lump_look.set_shader_parameter("chunks", true)
	_lumps = _many(Parts.lump(), MAX_FALLING * LUMPS, lump_look, true, true)
	_sample = MeshInstance3D.new()
	_sample.mesh = Parts.sample()
	_sample.position.y = -3.0
	_dress(_sample)
	add_child(_sample)
	for i in MAX_FALLING:
		var pieces: Array[MeshInstance3D] = []
		for k in PIECES:
			var piece := MeshInstance3D.new()
			piece.visible = false
			add_child(piece)
			pieces.append(piece)
		_falls.append({ "house": -1, "age": -1.0, "base": Transform3D(), "burnt": false, "pieces": pieces, "moves": [] })


static func _material(shader: Shader) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = shader
	return mat


## Ein MultiMesh für die ganze Stadt. Beschrieben wird sofort alles: Ungefüllter Grafikspeicher zeigt sonst Müll.
func _many(mesh: Mesh, count: int, look: Material, shadow := true, colors := false) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.use_colors = colors
	many.mesh = mesh
	many.instance_count = count
	var hidden := Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3(0, -3.0, 0))
	for i in count:
		many.set_instance_transform(i, hidden)
		many.set_instance_custom_data(i, Color(0, 0, 0, 0))
		if colors:
			many.set_instance_color(i, Color.WHITE)
	many.visible_instance_count = 1 # zum Vorwärmen, siehe _process
	many.custom_aabb = AABB(Vector3(-70, -5, -70), Vector3(140, 50, 140))
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = look
	if not shadow:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _dress(house: MeshInstance3D) -> void:
	house.set_surface_override_material(0, _wall)
	if house.mesh.get_surface_count() > 1:
		house.set_surface_override_material(1, _light)


# --- Stufen ------------------------------------------------------------------------------------

## Neue Lebenspunkte eines Hauses. loud: mit Ton, Splittern und Einsturz (sonst steht es gleich so da).
func set_hp(index: int, hp: float, loud := true) -> void:
	var stage := stage_of(hp, float(_city[index]["hp"]))
	var old := stages[index]
	if stage == old:
		return
	var burnt := old == Stage.BURNING and burning().has(index)
	stages[index] = stage
	if stage == Stage.DOWN:
		if loud:
			_collapse(index, burnt)
		_houses[index].hide()
		return
	_houses[index].show()
	_paint(index)
	if loud and stage > old:
		_crack_fx(index, stage)


func _paint(index: int) -> void:
	var house := _meshes[index]
	var stage := stages[index]
	if stage == Stage.INTACT:
		for i in house.mesh.get_surface_count():
			house.set_surface_override_material(i, null)
		return
	_dress(house)
	_set_look(house, index, stage)


## Schaden an einem Hausnetz (auch an den Bruchstücken beim Einsturz).
func _set_look(node: MeshInstance3D, index: int, stage: int) -> void:
	var plan := plans[index]
	var none := { "lo": Vector3.ONE * FAR, "hi": Vector3.ONE * (FAR - 1.0) }
	var a: Dictionary = none
	var b: Dictionary = none
	if stage == Stage.BROKEN:
		a = plan["small"]
	elif stage >= Stage.BURNING:
		a = plan["large"]
	if stage >= Stage.BROKEN:
		b = plan["other"]
	node.set_instance_shader_parameter("bite_a_lo", a["lo"])
	node.set_instance_shader_parameter("bite_a_hi", a["hi"])
	node.set_instance_shader_parameter("bite_b_lo", b["lo"])
	node.set_instance_shader_parameter("bite_b_hi", b["hi"])
	node.set_instance_shader_parameter("roof_top", plan["roof"] if stage >= Stage.BROKEN else FAR)
	node.set_instance_shader_parameter("harm", Vector4([0.0, 0.4, 0.75, 1.0, 1.0][stage], 1.0 if stage >= Stage.BURNING else 0.0,
			_city[index]["size"].y, plan["pattern"]))


func _crack_fx(index: int, stage: int) -> void:
	var house := _houses[index]
	var plan := plans[index]
	var bite: Dictionary = plan["small"] if stage < Stage.BURNING else plan["other"]
	var place: Vector3 = house.transform * (bite["at"] as Transform3D * Vector3(0.7, 0.4, 0.7))
	if stage == Stage.CRACKED:
		place = house.transform * (plan["holes"][0] as Transform3D).origin
	_fx.dust(place, 1.6 + 0.7 * stage, DUST_COLOR)
	_fx.splinters(place, (plan["tint"] as Color).darkened(0.2), 12, 1.5)
	if stage >= Stage.BROKEN:
		Sfx.play_at("broeckeln", place, -3.0, 45.0, 0.08, 1.15)
	if stage == Stage.BURNING:
		Sfx.play_at("explosion", place, -9.0, 40.0, 0.08, 0.8)


## Welche Häuser Flammen zeigen: höchstens MAX_BURNING, feste Reihenfolge aus der Saat statt aus der Vorgeschichte.
func burning() -> PackedInt32Array:
	var found: Array[int] = []
	for i in stages.size():
		if stages[i] == Stage.BURNING:
			found.append(i)
	if found.size() > MAX_BURNING:
		found.sort_custom(func(a: int, b: int) -> bool: return plans[a]["rank"] < plans[b]["rank"])
		found.resize(MAX_BURNING)
	return PackedInt32Array(found)


## Was gerade zu sehen ist, nur aus den Stufen und der Neigung der Häuser: je Art eine Liste aus [Lage, Farbe bzw. Werte].
func layout() -> Dictionary:
	var result := { "corners": [], "holes": [], "rubble0": [], "rubble1": [], "flames": [], "smoke": [] }
	for i in stages.size():
		var stage := stages[i]
		if stage < Stage.BROKEN:
			continue
		var plan := plans[i]
		var tint: Color = plan["tint"]
		var at := _houses[i].transform
		if stage == Stage.DOWN:
			var wide: float = _city[i]["size"].x / 6.4
			result["rubble%d" % plan["variant"]].append([Transform3D(Basis(Vector3.UP, plan["yaw"]).scaled(Vector3(wide, 1.0, wide)), _city[i]["pos"]), tint])
			continue
		var burns := stage == Stage.BURNING
		result["corners"].append([at * (plan["large" if burns else "small"]["at"] as Transform3D), tint])
		result["corners"].append([at * (plan["other"]["at"] as Transform3D), tint])
		for k: int in [0, 1, 2] if burns else [0, 2]: # 0 und 2 liegen sich gegenüber
			result["holes"].append([at * (plan["holes"][k] as Transform3D), tint])
	for i in burning():
		var at := _houses[i].transform
		for flame: Array in plans[i]["flames"]:
			result["flames"].append([at * (flame[0] as Transform3D), Color(flame[1], 0, 0, 0)])
		for k in _puffs_each():
			var puff: Array = plans[i]["puffs"][k]
			result["smoke"].append([Transform3D(Basis(), at * (puff[0] as Vector3)), puff[1]])
	return result


static func _puffs_each() -> int:
	return PUFFS if Settings.quality > 0 else PUFFS / 2


## Nach set_hp() aufrufen: zeigt layout(). Auch nötig, wenn sich ein Haus neigt.
func refresh() -> void:
	var now := layout()
	var nodes := { "corners": _corners, "holes": _holes, "rubble0": _rubble[0], "rubble1": _rubble[1], "flames": _flames, "smoke": _smoke }
	for kind: String in nodes:
		var list: Array = now[kind]
		for k in list.size():
			_put(nodes[kind], k, list[k][0], list[k][1])
		_count(nodes[kind], list.size())
	_smoke_live = now["smoke"].size()
	_fade_smoke()


## Der Rauch eines brennenden Hauses verweht nach dem Einsturz, statt auf einen Schlag zu fehlen.
func _fade_smoke() -> void:
	var count := _smoke_live
	for fall in _falls:
		var left := 1.0 - float(fall["age"]) / SMOKE_FADE
		if float(fall["age"]) < 0.0 or left <= 0.0 or not fall["burnt"]:
			continue
		for k in _puffs_each():
			var puff: Array = plans[fall["house"]]["puffs"][k]
			var look: Color = puff[1]
			look.b *= left
			_put(_smoke, count, Transform3D(Basis(), fall["base"] as Transform3D * (puff[0] as Vector3)), look)
			count += 1
	_count(_smoke, count)


static func _put(node: MultiMeshInstance3D, index: int, at: Transform3D, custom: Color) -> void:
	node.multimesh.set_instance_transform(index, at)
	node.multimesh.set_instance_custom_data(index, custom)


func _count(node: MultiMeshInstance3D, count: int) -> void:
	node.multimesh.visible_instance_count = maxi(count, 1 if _warm > 0 else 0)
	node.visible = _warm > 0 or count > 0


# --- Einsturz ----------------------------------------------------------------------------------

## Das Haus zerbricht: Dasselbe Netz steht in mehreren Stücken da, jedes zeigt nur seinen Teil, fällt und kippt für sich.
func _collapse(index: int, burnt: bool) -> void:
	var slot := 0
	for i in MAX_FALLING:
		if float(_falls[i]["age"]) < 0.0:
			slot = i
			break
		if float(_falls[i]["age"]) > float(_falls[slot]["age"]):
			slot = i
	var fall := _falls[slot]
	var plan := plans[index]
	var at := _houses[index].transform
	var size: Vector3 = _city[index]["size"]
	var rng := RandomNumberGenerator.new()
	rng.seed = int(plan["rank"])
	fall["house"] = index
	fall["age"] = 0.0
	fall["base"] = at
	fall["burnt"] = burnt
	fall["moves"] = moves_of(_city[index], rng)
	var pieces: Array[MeshInstance3D] = fall["pieces"]
	for k in PIECES:
		var piece := pieces[k]
		piece.visible = k < fall["moves"].size()
		if not piece.visible:
			continue
		var move: Dictionary = fall["moves"][k]
		piece.mesh = _meshes[index].mesh
		_dress(piece)
		_set_look(piece, index, Stage.DOWN)
		piece.set_instance_shader_parameter("keep_lo", move["lo"])
		piece.set_instance_shader_parameter("keep_hi", move["hi"])
		piece.transform = at
	var ground: Vector3 = _city[index]["pos"]
	for k in DUST: # unten ein Ring nach außen, dazu Wolken, die an der Fassade aufsteigen
		var high := k >= 14
		var turn := Basis(Vector3.UP, TAU * k / (6.0 if high else 14.0) + rng.randf() * 0.4)
		var start := turn * Vector3(size.x * (0.3 if high else 0.45), 0, 0) + Vector3(0, rng.randf_range(1.5, size.y * 0.35) if high else 0.6, 0)
		var n := slot * DUST + k
		_put(_dust, n, Transform3D(turn, ground + start), Color(rng.randf_range(1.0, 2.0) if high else rng.randf_range(3.0, 5.5),
				rng.randf_range(1.0, 2.5) if high else rng.randf_range(0.3, 1.3), rng.randf_range(1.5, 2.3), slot + rng.randf() * (0.45 if not high else 0.8)))
		_dust.multimesh.set_instance_color(n, DUST_COLOR.darkened(rng.randf() * 0.12).lerp(plan["tint"], 0.15))
	for k in LUMPS:
		var turn := Basis(Vector3.UP, TAU * k / LUMPS + rng.randf() * 0.5)
		var n := slot * LUMPS + k
		_put(_lumps, n, Transform3D(turn, ground + turn * Vector3(size.x * 0.45, 0, 0) + Vector3(0, rng.randf_range(0.25, 0.8) * size.y, 0)),
				Color(rng.randf_range(2.0, 5.0), rng.randf_range(0.5, 4.0), rng.randf_range(0.5, 1.25), slot + rng.randf() * 0.85))
		_lumps.multimesh.set_instance_color(n, (plan["tint"] as Color).darkened(0.25) if k % 3 else Color(0.5, 0.48, 0.47))
	_dust.multimesh.visible_instance_count = MAX_FALLING * DUST
	_lumps.multimesh.visible_instance_count = MAX_FALLING * LUMPS
	_dust.show()
	_lumps.show()
	_push_ages()
	Sfx.play_at("broeckeln", ground, 6.0, 90.0)
	Sfx.play_at("faellt", ground, 0.0, 70.0)


## Bruchstücke: Erdgeschoss, darüber je Lage zwei Hälften. Grenzen im Haus, Verzögerung, Drehung und Weg nach außen.
static func moves_of(building: Dictionary, rng: RandomNumberGenerator) -> Array:
	var h: float = building["size"].y
	var cuts: Array = [-FAR, 3.0, 3.0 + (h - 3.0) * rng.randf_range(0.42, 0.58), FAR] if h >= 9.0 else [-FAR, 3.0, FAR]
	var result: Array = []
	for level in cuts.size() - 1:
		var bottom := maxf(cuts[level], 0.0)
		var top := minf(cuts[level + 1], h)
		var along_x := (level + rng.randi() % 2) % 2 == 0
		var middle := rng.randf_range(-0.8, 0.8)
		for half in 1 if level == 0 else 2:
			var lo := Vector3(-FAR, cuts[level], -FAR)
			var hi := Vector3(FAR, cuts[level + 1], FAR)
			var out := Vector3.ZERO
			if level > 0:
				var way := -1.0 if half == 0 else 1.0
				out = Vector3(way, 0, 0) if along_x else Vector3(0, 0, way)
				var axis := 0 if along_x else 2
				if half == 0:
					hi[axis] = middle
				else:
					lo[axis] = middle
			var lean := rng.randf_range(0.18, 0.4) * (0.5 if level == 0 else 1.0)
			result.append({ "lo": lo, "hi": hi, "pivot": out * 1.5 + Vector3(0, (bottom + top) / 2.0, 0), "delay": 0.1 + 0.1 * level + rng.randf() * 0.08,
					"axis": out.cross(Vector3.DOWN).normalized() if level > 0 else Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized(),
					"lean": lean, "out": out * rng.randf_range(0.6, 1.4), "depth": top + 1.5 })
	return result


## Lage eines Bruchstücks nach age Sekunden, gegenüber dem Haus. Unter dem Boden ist es verschwunden.
static func pose_of(move: Dictionary, age: float) -> Transform3D:
	var pivot: Vector3 = move["pivot"]
	var t := maxf(age - float(move["delay"]), 0.0)
	var drop := 0.5 * GRAVITY * t * t
	var turn := Basis(move["axis"], float(move["lean"]) * t * t)
	var jitter := Vector3(sin(age * 70.0), 0, cos(age * 57.0)) * 0.07 * clampf(1.0 - t * 4.0, 0.0, 1.0)
	return Transform3D(turn, pivot + (move["out"] as Vector3) * t * t - Vector3(0, drop, 0) + jitter - turn * pivot)


func _process(delta: float) -> void:
	if _warm > 0:
		_warm -= 1
		if _warm == 0: # Shader sind übersetzt: Leeres nicht mehr zeichnen
			_sample.hide()
			refresh()
			if falling() == 0:
				_dust.hide()
				_lumps.hide()
	var active := false
	for fall in _falls:
		if float(fall["age"]) < 0.0:
			continue
		active = true
		fall["age"] = float(fall["age"]) + delta
		var over: bool = fall["age"] > FALL_TIME
		for k in fall["moves"].size():
			var move: Dictionary = fall["moves"][k]
			var piece: MeshInstance3D = fall["pieces"][k]
			var t := float(fall["age"]) - float(move["delay"])
			if over or (t > 0.0 and 0.5 * GRAVITY * t * t > float(move["depth"])):
				piece.hide()
			elif piece.visible:
				piece.transform = fall["base"] as Transform3D * pose_of(move, fall["age"])
		if over:
			fall["age"] = -1.0
			fall["house"] = -1
	if active:
		_push_ages()
		_fade_smoke()
		if falling() == 0:
			_dust.hide()
			_lumps.hide()


func _push_ages() -> void:
	var ages := Vector4(_falls[0]["age"], _falls[1]["age"], _falls[2]["age"], _falls[3]["age"])
	(_dust.material_override as ShaderMaterial).set_shader_parameter("ages", ages)
	(_lumps.material_override as ShaderMaterial).set_shader_parameter("ages", ages)


## Wie viele Häuser gerade zusammenbrechen.
func falling() -> int:
	return _falls.reduce(func(sum: int, fall: Dictionary) -> int: return sum + (1 if float(fall["age"]) >= 0.0 else 0), 0)
