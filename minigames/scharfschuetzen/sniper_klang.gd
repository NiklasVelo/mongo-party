extends Node
## Leise Umgebung je Karte: ferner, dumpfer Wind überall, dazu Vögel (Bauernhof), Kirchenglocke (Bergdorf), Möwen, Boje und Schiffshorn
## (Hafen); außerdem die Trefferglocke. Bis auf Wind und
## Schiffshorn gerechnet aus Code, keine Dateien. Ohne Bildschirm und auf dem Server stumm.

const RATE := 22050
## Wind je Karte: [Lautstärke in dB, Tonhöhe]. Er läuft die ganze Partie, darum nur eine Ahnung im Hintergrund und nie
## der Fahrtwind („wind“): Dessen Zischeln nervt als Dauerton.
const WIND := { "bauernhof": [-38.0, 1.0], "bergdorf": [-33.0, 0.85], "hafen": [-36.0, 0.7] }

var _map_id := ""
var _wait := 4.0
var _count := 0
var _cache: Dictionary = {}
var _wind: AudioStreamPlayer


static func make(game: Node, map_id: String) -> Node:
	var node: Node = new()
	node.name = "Klang"
	node._map_id = map_id
	game.add_child(node)
	return node


func _ready() -> void:
	if _quiet():
		set_process(false)
		return
	_wind = Sfx.loop("wind_leise", self)
	if _wind:
		var wind: Array = WIND[_map_id]
		_wind.volume_db = wind[0]
		_wind.pitch_scale = wind[1]


static func _quiet() -> bool:
	return NetworkManager.is_dedicated_server() or DisplayServer.get_name() == "headless"


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_count += 1
	match _map_id:
		"bauernhof":
			_wait = randf_range(2.5, 6.0)
			_play("vogel%d" % (randi() % 3), -24.0, randf_range(0.9, 1.15))
		"bergdorf":
			_wait = randf_range(16.0, 26.0)
			_play("glocke", -23.0, 0.5)
		"hafen":
			_wait = randf_range(4.0, 9.0)
			if _count % 6 == 3:
				Sfx.play("schiffshupe", -26.0, 0.0, self, 0.7)
			else:
				_play("moewe" if randi() % 3 > 0 else "boje", -25.0, randf_range(0.92, 1.08))


## Heller Doppelton für den eigenen Treffer.
func hit_bell() -> void:
	if not _quiet():
		_play("treffer", -8.0, 1.0)


func _play(what: String, volume: float, pitch: float) -> void:
	var player := AudioStreamPlayer.new()
	player.stream = sound(what)
	player.bus = &"Effekte"
	player.volume_db = volume
	player.pitch_scale = pitch
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()


func sound(what: String) -> AudioStreamWAV:
	if _cache.has(what):
		return _cache[what]
	var data := PackedFloat32Array()
	match what:
		"vogel0": # Meise: zwei Töne im Wechsel
			data.resize(int(RATE * 1.1))
			for i in 6:
				_sweep(data, i * 0.16, 0.11, 4300.0 if i % 2 == 0 else 3300.0, 4200.0 if i % 2 == 0 else 3250.0, 0.5)
		"vogel1": # Triller
			data.resize(int(RATE * 1.0))
			for i in 11:
				_sweep(data, i * 0.07, 0.05, 3000.0 + i * 90.0, 3700.0 + i * 60.0, 0.45)
		"vogel2": # Kuckuck, weit weg
			data.resize(int(RATE * 1.2))
			_sweep(data, 0.0, 0.2, 690.0, 670.0, 0.5)
			_sweep(data, 0.34, 0.34, 550.0, 540.0, 0.5)
		"moewe":
			data.resize(int(RATE * 1.6))
			for i in 4:
				_sweep(data, i * 0.33, 0.24, 1900.0 - i * 110.0, 1150.0 - i * 60.0, 0.34, 0.5)
		"boje":
			data.resize(int(RATE * 2.2))
			_bell(data, 0.0, 620.0, 0.5, 0.5)
			_bell(data, 0.55, 620.0, 0.35, 0.5)
		"glocke":
			data.resize(int(RATE * 5.0))
			for i in 3:
				_bell(data, i * 1.4, 440.0, 0.45, 1.3)
		_:
			data.resize(int(RATE * 0.9))
			_bell(data, 0.0, 1318.0, 0.4, 0.22)
			_bell(data, 0.09, 1976.0, 0.45, 0.28)
	var bytes := PackedByteArray()
	bytes.resize(data.size() * 2)
	for i in data.size():
		bytes.encode_s16(i * 2, int(clampf(data[i], -1.0, 1.0) * 30000.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = RATE
	stream.data = bytes
	_cache[what] = stream
	return stream


## Ton, der von einer Höhe zur anderen gleitet; rough mischt Obertöne dazu (Möwe).
static func _sweep(data: PackedFloat32Array, at: float, length: float, from: float, to: float, loud: float, rough := 0.0) -> void:
	var start := int(at * RATE)
	var phase := 0.0
	for i in int(length * RATE):
		if start + i >= data.size():
			return
		var t := i / (length * RATE)
		phase += TAU * lerpf(from, to, t) / RATE
		data[start + i] += (sin(phase) + rough * sin(phase * 2.0) + rough * 0.6 * sin(phase * 3.0)) * sin(PI * t) * loud


static func _bell(data: PackedFloat32Array, at: float, tone: float, loud: float, fade: float) -> void:
	var start := int(at * RATE)
	for i in data.size() - start:
		var t := float(i) / RATE
		var part := 0.0
		for over: Array in [[1.0, 1.0, 1.0], [2.0, 0.5, 0.7], [2.76, 0.35, 0.45], [5.4, 0.15, 0.2], [0.5, 0.3, 1.3]]:
			part += sin(TAU * tone * over[0] * t) * over[1] * exp(-t / (fade * over[2]))
		data[start + i] += part * loud * 0.5 * minf(1.0, t / 0.003)
