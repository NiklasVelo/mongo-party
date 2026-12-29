extends Node3D
## Der Zug, der bei Tung Tung Tung Sahur auf dem freien Gleis (Gleis 2, z = +TRACK_Z) durchfährt: erst WARN Sekunden
## Warnung (blinkende Kanten), dann PASS Sekunden Durchfahrt. Wann er kommt und wen er trifft, entscheidet nur der
## Server (tung_sahur.gd); start() ruft jeder Rechner beim Ereignis auf, den Rest rechnet diese Datei aus der Zeit.

const Map := preload("res://minigames/tung_sahur/tung_map.gd")
const Modell := preload("res://minigames/tung_sahur/zug_modell.gd")
const LowPoly := preload("res://minigames/shared/low_poly.gd")

## Alle so viele Sekunden ist der Zug da (der erste bei 25 s); die Warnung kommt WARN Sekunden vorher.
const INTERVAL := 25.0
const WARN := 3.0
const PASS := 2.0
const WAGONS := 3
const WAGON_STEP := 10.4
const LENGTH := WAGONS * WAGON_STEP - 1.4
const SPEED := (Map.WALL_X * 2.0 + LENGTH) / PASS
const HALF_WIDTH := 1.4
## Getroffen wird, was so nah an der Gleismitte steht (Zug und halbe Figur), höchstens bis zum Dach.
const HIT_Z := HALF_WIDTH + 0.45
const ROOF := 3.05
## Wurf auf den Bahnsteig: Ziel in z, Absprung nach oben und Schub in Fahrtrichtung (m/s)
const THROW_TO_Z := 4.5
const THROW_UP := 11.0
const THROW_ALONG := 3.0

## Fahrtrichtung: 1 nach +x, -1 nach -x
var dir := 1.0

var _time := INF # seit Beginn der Warnung; INF = kein Zug unterwegs
var _train: Node3D
var _wagons: Array[Node3D] = []
var _edges: Node3D


func _ready() -> void:
	if NetworkManager.is_dedicated_server():
		return # zeigt nichts an
	_build_train()
	_build_edges()


func start(direction: float) -> void:
	dir = signf(direction)
	_time = 0.0
	_show()


func stop() -> void:
	_time = INF
	_show()


## Jedes Bild aufrufen. true, wenn der Zug gerade in diesem Bild einfährt.
func advance(delta: float) -> bool:
	if not is_coming():
		return false
	var before := _time
	_time += delta
	_show()
	return before < WARN and _time >= WARN


func is_warning() -> bool:
	return _time < WARN


func is_passing() -> bool:
	return _time >= WARN and _time < WARN + PASS


## Warnung oder Durchfahrt: Jetzt gehört niemand aufs Gleis.
func is_coming() -> bool:
	return _time < WARN + PASS


## x der Zugspitze.
func front() -> float:
	return dir * (SPEED * (_time - WARN) - Map.WALL_X)


## Steht jemand so nah am Gleis, dass der Zug ihn trifft (egal, wo der Zug gerade ist)?
static func on_track(pos: Vector3, margin := 0.0) -> bool:
	return absf(pos.z - Map.TRACK_Z) < HIT_Z + margin and pos.y < ROOF


## Trifft der Zug in diesem Augenblick eine Figur mit den Füßen an pos?
func hits(pos: Vector3) -> bool:
	if not is_passing() or not on_track(pos):
		return false
	var behind := (front() - pos.x) * dir
	return behind >= 0.0 and behind <= LENGTH


## Stoß, der die Figur vom Gleis auf den Bahnsteig wirft: je weiter weg, desto kräftiger (Luftwiderstand der
## Figur eingerechnet, sie landet auch ohne Steuern oben).
func impulse(pos: Vector3) -> Vector3:
	return Vector3(dir * THROW_ALONG, THROW_UP, -((pos.z - THROW_TO_Z) * 1.33 + 2.9))


func _show() -> void:
	if _train == null:
		return
	_train.visible = is_passing()
	_edges.visible = is_coming() and (is_passing() or fmod(_time, 0.5) < 0.3)
	if not is_passing():
		return
	_train.rotation.y = 0.0 if dir > 0.0 else PI
	_train.position = Vector3(front(), 0.0, Map.TRACK_Z)
	for wagon in _wagons: # hinter der Mauer nichts zeigen
		wagon.visible = absf(front() + dir * wagon.position.x) < Map.WALL_X + 4.0


## Der Nachtexpress: dasselbe Modell wie auf Gleis 1 (zug_modell.gd), aber feuerrot, die Lok vorn bei +x mit Scheinwerfer;
## der Ursprung ist die Zugspitze.
func _build_train() -> void:
	_train = Node3D.new()
	add_child(_train)
	var windows := Modell.window_material()
	windows.set_shader_parameter(&"scare", 0.5)
	for i in WAGONS:
		var wagon := Modell.wagon(Color(0.86, 0.17, 0.1) if i == 0 else Color(0.74, 0.15, 0.12), Color(1.0, 0.8, 0.4), i == 0, windows, 20 + i)
		wagon.position.x = -4.5 - i * WAGON_STEP
		_train.add_child(wagon)
		_wagons.append(wagon)
	var beam := SpotLight3D.new()
	beam.position = Vector3(0.4, 1.2, 0)
	beam.rotation.y = -PI / 2.0
	beam.light_color = Color(1.0, 0.92, 0.7)
	beam.light_energy = 9.0
	beam.spot_range = 34.0
	beam.spot_angle = 34.0
	_train.add_child(beam)
	_train.visible = false


## Rote Streifen an der Bahnsteigkante und hinter dem Gleis, zwischen ihnen ist es gefährlich; dazu Pfeile im Gleisbett,
## die sagen: weg da.
func _build_edges() -> void:
	_edges = Node3D.new()
	add_child(_edges)
	var poly := LowPoly.new()
	poly.block(Vector3(Map.HALF_X * 2.0, 0.06, 0.24), Vector3(0, 0.05, Map.HALF_Z - 0.12), Color.WHITE)
	poly.block(Vector3(Map.WALL_X * 2.0 - 1.0, 0.06, 0.24), Vector3(0, Map.GROUND_Y + 0.13, Map.TRACK_Z + HIT_Z + 0.2), Color.WHITE)
	for i in 15:
		for side: float in [-1.0, 1.0]:
			poly.block(Vector3(0.12, 0.04, 0.75), Vector3(-31.5 + i * 4.5 + side * 0.24, Map.GROUND_Y + 0.36, Map.TRACK_Z), Color.WHITE, Vector3(0, side * 0.7, 0))
	poly.commit(_edges, false).material_override = _glow(Color(2.4, 0.25, 0.15))
	_edges.visible = false


func _glow(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	return material
