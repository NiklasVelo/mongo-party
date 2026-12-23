extends Control
## „Nähe spüren“ für die Gejagten von Tung Tung Tung Sahur: Ab START Metern zum Jäger glüht der Bildrand rot und
## das Herz klopft, je näher, desto kräftiger und schneller. Nur Bild und Ton des eigenen Rechners.

const START := 14.0
## Bei diesem Abstand (m) sind Rand und Herzschlag am stärksten.
const FULL := 4.0
const EDGE_COLOR := Color(0.85, 0.03, 0.05)
const EDGE_MIN := 0.3
const EDGE_MAX := 0.95
## Sekunden zwischen zwei Herzschlägen, weit weg und ganz nah.
const BEAT_SLOW := 1.05
const BEAT_FAST := 0.42
const VOLUME_FAR := -15.0
const VOLUME_NEAR := -4.0
const RATE := 22050

var _edge: TextureRect
var _heart: AudioStreamPlayer
var _near := 0.0 # 0 = weiter weg als START, 1 = ganz nah; wird geglättet
var _level := 0.0 # Deckkraft des Rands ohne den Pulsschlag
var _pulse := 0.0
var _next_beat := 0.0
## Zahl der Herzschläge bisher (für den Test).
var beats := 0


## 0 = der Jäger ist weiter weg als START, 1 = höchstens FULL Meter.
static func closeness(distance: float) -> float:
	return clampf((START - distance) / (START - FULL), 0.0, 1.0)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.68, 0.95, 1.0])
	ramp.colors = PackedColorArray([Color(EDGE_COLOR, 0.0), Color(EDGE_COLOR, 0.0), Color(EDGE_COLOR, 0.55), Color(EDGE_COLOR, 0.8)])
	var texture := GradientTexture2D.new()
	texture.gradient = ramp
	texture.width = 320
	texture.height = 180
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.08, 0.5)
	_edge = TextureRect.new()
	_edge.texture = texture
	_edge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge.modulate.a = 0.0
	add_child(_edge)
	_edge.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if DisplayServer.get_name() != "headless":
		_heart = AudioStreamPlayer.new()
		_heart.stream = _heartbeat()
		_heart.bus = Sfx.BUS
		add_child(_heart)


## Jedes Bild aufrufen. distance: Meter bis zum Jäger, INF = kein Herzschlag (selbst Jäger, raus, Runde vorbei).
func update(distance: float, delta: float) -> void:
	var near := distance <= START
	_near = move_toward(_near, closeness(distance), delta * 2.5)
	_level = move_toward(_level, lerpf(EDGE_MIN, EDGE_MAX, _near) if near else 0.0, delta * 2.0)
	_pulse = maxf(0.0, _pulse - delta * 3.5)
	_edge.modulate.a = _level * (0.72 + 0.28 * _pulse)
	_edge.visible = _level > 0.0
	if not near:
		_next_beat = 0.0
		return
	_next_beat -= delta
	if _next_beat > 0.0:
		return
	_next_beat = lerpf(BEAT_SLOW, BEAT_FAST, _near)
	_pulse = 1.0
	beats += 1
	if _heart:
		_heart.volume_db = lerpf(VOLUME_FAR, VOLUME_NEAR, _near)
		_heart.play()


## Deckkraft des roten Rands (0 = unsichtbar).
func strength() -> float:
	return _edge.modulate.a


## „Bu-bumm“: zwei dumpfe Schläge, mit Obertönen, damit man sie auch aus kleinen Lautsprechern hört.
static func _heartbeat() -> AudioStreamWAV:
	var data := PackedFloat32Array()
	data.resize(int(RATE * 0.36))
	for beat: Array in [[0.0, 58.0, 1.0], [0.17, 70.0, 0.7]]: # Beginn (s), Tonhöhe (Hz), Stärke
		var start := int(float(beat[0]) * RATE)
		var phase := 0.0
		for i in int(0.19 * RATE):
			if start + i >= data.size():
				break
			var t := float(i) / RATE
			phase += TAU * float(beat[1]) * (1.0 + 0.9 * exp(-t * 60.0)) / RATE
			var loud := minf(t / 0.004, 1.0) * exp(-t * 24.0) * float(beat[2]) * clampf((0.19 - t) / 0.03, 0.0, 1.0)
			data[start + i] += tanh(sin(phase) * 2.2) * loud * 0.75
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 30000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = bytes
	return wav
