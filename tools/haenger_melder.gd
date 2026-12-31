extends Node
## Für Tests: Steht der Hauptthread still, schreibt ein eigener Thread die Stelle ins Log, statt dass der Test stumm bis zum
## Zeitlimit hängt. Ändert nichts am Ergebnis des Tests und bricht nichts ab.
##   var watch := HaengerMelder.start(self)      im _ready des Tests (const HaengerMelder := preload("res://tools/haenger_melder.gd"))
##   watch.step = "Kategorie hair"               woran der Test gerade arbeitet, steht dann dabei
## Gemeldet wird einmal je Hänger: seit wann, bei welchem Bild und Schritt, und unter Linux je Thread Name, Zustand, verbrauchte
## Rechenzeit, Systemaufruf und beim Hauptthread die Adressen im Godot-Programm, die auf seinem Stapel liegen. Lesen: docs/tests.md.

const STALL_SEC := 40.0 ## länger als jedes Laden auf einem vollen Rechner, weit unter jedem Zeitlimit
const STEP_SEC := 200.0 ## so lange darf ein Schritt dauern, bevor steht, dass er noch läuft (Bilder laufen, der Test wartet oder ist langsam)
const STACK_BYTES := 16384
const MAX_ADDRESSES := 40

var _mutex := Mutex.new() # vor step, dessen Setter ihn braucht
var step := "": # der Thread liest mit, deshalb nur mit Sperre
	set(value):
		_mutex.lock()
		step = value
		_step_beat = _beat
		_step_msec = Time.get_ticks_msec()
		_mutex.unlock()
	get:
		_mutex.lock()
		var value := step
		_mutex.unlock()
		return value
var stall_sec := STALL_SEC
var step_sec := STEP_SEC
var report := "": ## letzte Meldung (für den Test des Melders)
	get:
		_mutex.lock()
		var value := report
		_mutex.unlock()
		return value
var _beat := 0
var _step_beat := 0
var _step_msec := 0
var _stop := false
var _thread := Thread.new()


static func start(parent: Node, after_sec := STALL_SEC) -> Node:
	var node: Node = new()
	node.name = "HaengerMelder"
	node.stall_sec = after_sec
	node.step = ""
	node.process_mode = Node.PROCESS_MODE_ALWAYS
	parent.add_child(node)
	return node


func _ready() -> void:
	_thread.start(_watch)


func _process(_delta: float) -> void:
	_mutex.lock()
	_beat += 1
	_mutex.unlock()


func _exit_tree() -> void:
	_mutex.lock()
	_stop = true
	_mutex.unlock()
	if _thread.is_started():
		_thread.wait_to_finish()


# --- Eigener Thread, fasst keinen Knoten an -------------------------------------------------------------

func _watch() -> void:
	var last := -1
	var since := Time.get_ticks_msec()
	var told := false
	var step_told := -1
	while true:
		OS.delay_msec(100)
		_mutex.lock()
		var beat := _beat
		var stop := _stop
		var step_msec := _step_msec
		var step_beats := _beat - _step_beat
		_mutex.unlock()
		if stop:
			return
		var step_time := (Time.get_ticks_msec() - step_msec) / 1000.0
		if step_time > step_sec and step_told != step_msec:
			step_told = step_msec
			_tell("LANGSAM ODER WARTET: Schritt „%s“ läuft seit %.0f s, in der Zeit %d Bilder" % [step, step_time, step_beats])
		if beat != last:
			last = beat
			since = Time.get_ticks_msec()
			told = false
		elif not told and Time.get_ticks_msec() - since > stall_sec * 1000.0:
			told = true
			_tell("HÄNGER: Hauptthread steht seit %.0f s, Bild %d, Schritt „%s“\n%s" % [
					(Time.get_ticks_msec() - since) / 1000.0, beat, step, _threads()])


func _tell(text: String) -> void:
	_mutex.lock()
	report = text
	_mutex.unlock()
	printerr(text)


static func _threads() -> String:
	if OS.get_name() != "Linux":
		return ""
	var before := {}
	var ids := DirAccess.get_directories_at("/proc/self/task")
	for id in ids:
		before[id] = _cpu_ticks(id)
	OS.delay_msec(500)
	var lines := PackedStringArray()
	for id in ids:
		var call := _line("/proc/self/task/%s/syscall" % id)
		lines.append("  %s %s %s, %d Takte in 0,5 s, wartet in %s, syscall %s" % [id, _line("/proc/self/task/%s/comm" % id),
				_stat(id, 0), _cpu_ticks(id) - int(before[id]), _line("/proc/self/task/%s/wchan" % id), call])
		if id.to_int() == OS.get_process_id():
			lines.append("  Hauptthread, Adressen auf dem Stapel: " + _stack(call))
	return "\n".join(lines)


## /proc-Dateien haben die Länge 0, get_file_as_string liest dort nichts.
static func _line(path: String) -> String:
	var file := FileAccess.open(path, FileAccess.READ)
	return file.get_line() if file else "?"


## Feld nach dem Namen in /proc/…/stat: 0 = Zustand (R rechnet, S wartet), 11 und 12 = Rechenzeit
static func _stat(id: String, field: int) -> String:
	var parts := _line("/proc/self/task/%s/stat" % id).get_slice(") ", 1).split(" ")
	return parts[field] if parts.size() > field else "?"


static func _cpu_ticks(id: String) -> int:
	return _stat(id, 11).to_int() + _stat(id, 12).to_int()


## syscall endet auf „Stapelzeiger Befehlszeiger“. Alles auf dem Stapel, was in den Programmcode von Godot zeigt, ist
## (fast immer) eine Rücksprungadresse. „running“: Der Thread rechnet, dann gibt es keinen Stapelzeiger.
static func _stack(syscall: String) -> String:
	var parts := syscall.split(" ")
	var code := _code_range()
	var file := FileAccess.open("/proc/self/mem", FileAccess.READ)
	if parts.size() < 3 or code[1] == 0 or file == null:
		return "keine (rechnet gerade oder nicht lesbar)"
	file.seek(parts[-2].hex_to_int())
	var bytes := file.get_buffer(STACK_BYTES)
	var found := PackedStringArray()
	for at in range(0, bytes.size() - 7, 8):
		var value := bytes.decode_s64(at)
		if value >= code[0] and value < code[1] and found.size() < MAX_ADDRESSES:
			found.append("%x" % value)
	return " ".join(found)


## Ausführbarer Bereich des Godot-Programms
static func _code_range() -> Array[int]:
	var exe := OS.get_executable_path().get_file()
	var file := FileAccess.open("/proc/self/maps", FileAccess.READ)
	while file and not file.eof_reached():
		var line := file.get_line()
		if line.contains(" r-xp ") and line.contains(exe):
			var span := line.get_slice(" ", 0).split("-")
			return [span[0].hex_to_int(), span[1].hex_to_int()]
	return [0, 0]
