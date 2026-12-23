extends RefCounted
## Emote „Jonglieren“ (effect "juggle"): Die Figur zieht drei Bälle (rot, gelb, grün) hinter der Hüfte
## hervor und jongliert sie als Kaskade (abwechselnd rechts und links geworfen, jeder Ball landet in der anderen
## Hand), bis der Spieler abbricht; dann sind die Bälle sofort weg. Nur Optik, keine Kollision.
## Jeder Rechner spielt das selbst ab (das Emote kommt schon übers Netz), also ohne eigene Nachricht.
##
## Die Lage jedes Balls ist eine reine Funktion der Zeit (ball_at): In der Hand folgt er der Armhaltung aus
## assets/emotes/jonglieren.json, dazwischen fliegt er eine Wurfparabel von der werfenden zur fangenden Hand.
## Der Zeitplan hier und die Haltepunkte dort gehören zusammen: beide zusammen ändern. Nach sechs Würfen
## (drei Bälle mal zwei Hände, 1,8 s) steht alles wieder gleich: So lang ist die Schleife (loop_from bis duration).
## Materialien: beleuchtet ohne Extras (shader_warmup.gd), zur Laufzeit ändern sich nur Lage und Größe.

const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")

const EMOTE_ID := "jonglieren"
const COLORS: Array[Color] = [Color(0.95, 0.12, 0.1), Color(1.0, 0.82, 0.05), Color(0.15, 0.8, 0.25)]
const RADIUS := 0.09

## Zeitplan in Sekunden ab Start des Emotes
const OUT_FROM := 0.22 ## Hände hinter der Hüfte: Bälle kommen zum Vorschein
const OUT_TO := 0.36
const FIRST_THROW := 0.9
const BEAT := 0.3 ## alle BEAT ein Wurf, abwechselnd rechts und links; Wurf k wirft Ball k % 3
const FLIGHT := 0.56

const HEIGHT := 0.65 ## Höhe des Bogens über den Händen (m)
## Rechte Würfe laufen so weit vor den linken vorbei, sonst streifen sich die Bälle in der Mitte (m)
const DEPTH := 0.12

## Ball auf der Hand in Arm-Koordinaten (Arm 0,6 m lang, -Z zeigt bei vorgestrecktem Arm nach oben).
## Liegen zwei in einer Hand, sitzt der zweite um SLOT weiter hinten auf dem Unterarm.
const PALM := Vector3(0, -0.5, -0.18)
const SLOT := Vector3(0, 0.185, 0)
## Schultergelenk rechts (character.tscn); links gespiegelt
const SHOULDER := Vector3(0.41, 1.3, 0)
## So weit hinkt der Arm der Haltung nach (weiche Überblendung in Character._process)
const ARM_LAG := 0.027

static var _materials: Array[StandardMaterial3D] = []

var balls: Node3D
var _figure: Node3D
var _emote: Emote


## figure: die Spielfigur (Character).
func setup(figure: Node3D) -> void:
	_figure = figure
	_emote = EmoteRegistry.get_emote(EMOTE_ID)
	var model := figure.get_node_or_null("Model") as Node3D
	if model == null or _emote == null:
		return
	balls = _build()
	model.add_child(balls)
	_place(balls, _emote, 0.0)


## Läuft jedes Bild, t = Sekunden seit Start des Emotes.
func update(t: float) -> void:
	if not is_instance_valid(balls):
		return
	_place(balls, _emote, t - ARM_LAG)
	balls.visible = not _figure.get("holds_item") # mit vollen Händen kann man nicht jonglieren


## Emote vorbei oder abgebrochen: Bälle sofort weg.
func clear() -> void:
	if is_instance_valid(balls):
		balls.queue_free()
	balls = null


## Die drei Bälle im Augenblick t, für Vorschaubilder (Kind von „Model“).
static func build_balls(emote: Emote, t: float) -> Node3D:
	var root := _build()
	_place(root, emote, t)
	return root


static func throw_time(k: int) -> float:
	return FIRST_THROW + k * BEAT


static func catch_time(k: int) -> float:
	return throw_time(k) + FLIGHT


## Größe der Bälle: 0 = noch nicht da.
static func size_at(t: float) -> float:
	return smoothstep(OUT_FROM, OUT_TO, t)


## Letzter Wurf von Ball ball bis zum Zeitpunkt t, -1 = noch keiner.
static func last_throw(ball: int, t: float) -> int:
	var k := ball + 3 * floori((t - throw_time(ball)) / (3.0 * BEAT))
	return k if k >= 0 else -1


## Fliegt der Ball gerade?
static func is_flying(ball: int, t: float) -> bool:
	var k := last_throw(ball, t)
	return k >= 0 and t < catch_time(k)


## Mitte des Balls (Koordinaten von „Model“) nach t Sekunden.
static func ball_at(emote: Emote, ball: int, t: float) -> Vector3:
	var k := last_throw(ball, t)
	if k < 0: # Start: Ball 0 und 2 rechts (2 dahinter, rutscht nach dem ersten Wurf vor), Ball 1 links
		var behind := 1.0 - smoothstep(FIRST_THROW, FIRST_THROW + 0.25, t) if ball == 2 else 0.0
		return hand_at(emote, ball % 2 == 0, t, behind)
	var from_right := k % 2 == 0
	var landing := catch_time(k)
	if t < landing:
		var f := (t - throw_time(k)) / (landing - throw_time(k))
		return hand_at(emote, from_right, throw_time(k)).lerp(hand_at(emote, not from_right, landing), f) \
				+ Vector3(0, HEIGHT, -DEPTH if from_right else 0.0) * (4.0 * f * (1.0 - f))
	return hand_at(emote, not from_right, t)


## Ball auf der Hand: gleiche Rechnung wie Character._emote_limb und das Armgelenk.
static func hand_at(emote: Emote, right: bool, t: float, slot := 0.0) -> Vector3:
	var pose := emote.sample("arm_r" if right else "arm_l", maxf(t, 0.0))
	var side := 1.0 if right else -1.0
	var turn := Basis.from_euler(Vector3(deg_to_rad(pose.x), 0.0, deg_to_rad(pose.y) * side))
	return SHOULDER * Vector3(side, 1, 1) + turn * (PALM + SLOT * slot)


static func _place(root: Node3D, emote: Emote, t: float) -> void:
	var s := size_at(t)
	for i in COLORS.size():
		var ball: MeshInstance3D = root.get_child(i)
		ball.visible = s > 0.0
		ball.scale = Vector3.ONE * maxf(s, 0.01)
		ball.position = ball_at(emote, i, t)


static func _build() -> Node3D:
	if _materials.is_empty():
		for color in COLORS:
			var mat := StandardMaterial3D.new()
			mat.albedo_color = color
			mat.roughness = 0.5
			_materials.append(mat)
	var mesh := SphereMesh.new()
	mesh.radius = RADIUS
	mesh.height = RADIUS * 2.0
	mesh.radial_segments = 14
	mesh.rings = 7
	var root := Node3D.new()
	root.name = "Jonglierbaelle"
	for i in COLORS.size():
		var ball := MeshInstance3D.new()
		ball.name = "Ball%d" % i
		ball.mesh = mesh
		ball.material_override = _materials[i]
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(ball)
	return root
