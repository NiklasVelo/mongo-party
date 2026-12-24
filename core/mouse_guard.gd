extends Node
## Wächter für das Umschauen mit gefangener Maus, gilt für alle Minispiele (Knoten in main.gd).
##
## Unter Windows bekommt Godot die Bewegung der gefangenen Maus nur über „Raw Input“. Bleibt der aus, steht der Blick
## still, obwohl Klicks, Tasten und die Maus in Menüs gehen. Bekannt aus der Engine: In 4.7.2 versiegt er auf einzelnen
## Rechnern mitten im Spiel, oft nach einem Fensterwechsel (godot#126574, #126757), und über Fernzugriff kommt er gar
## nicht erst an (godot#95501). Der Mauszeiger des Systems bewegt sich dabei weiter, unsichtbar und im Fenster
## eingesperrt. Bewegt er sich, ohne dass ein Ereignis ankommt, macht der Wächter daraus selbst Mausbewegungen.
## Sobald wieder eine echte ankommt, hört er auf. Wo alles geht, greift er nie ein.
##
## Dazu kurze Zeilen im Protokoll (user://logs/godot.log), ohne persönliche Daten.

const MenuPad := preload("res://ui/menu_pad.gd")

## So lange, so oft und so weit muss sich der Zeiger ohne ein einziges Ereignis bewegt haben, bevor er einspringt.
const SILENT_TIME := 0.25
const SILENT_STEPS := 5
const SILENT_PIXELS := 40.0
## Weiter von der Fenstermitte weg (Anteil der halben Fenstergröße) kommt der Zeiger zurück in die Mitte.
const EDGE := 0.5
## Meldet das Protokoll eine Gefangenschaft ohne jede Bewegung, dann erst ab dieser Dauer (Sekunden).
const REPORT_AFTER := 15.0

## Springt er gerade ein?
var active := false
## Was das System liefert; Tests setzen eigene.
var enabled := OS.get_name() == "Windows" and DisplayServer.get_name() != "headless"
var read_cursor := func() -> Vector2: return Vector2(DisplayServer.mouse_get_position() - get_window().position)
var is_captured := func() -> bool: return Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and get_window().has_focus()
var recenter := _recenter

var _was_captured := false
var _last := Vector2.ZERO
var _silent := 0.0
var _steps := 0
var _travel := 0.0
var _jump := Vector2.ZERO # letztes Zurücksetzen in die Mitte: von hier weg
var _jumped := false
## Zeiger kommt nach dem Zurücksetzen an die alte Stelle zurück (Fernzugriff, Zeichentablett): nie mehr versetzen.
var _absolute := false
var _returns := 0
# Fürs Protokoll
var _described := false
var _time := 0.0
var _events := 0
var _helped := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -900 # vor den Minispielen, gleich nach dem Controller
	get_window().window_input.connect(_on_window_input)


## Alle echten Ereignisse, bevor irgendwer sie verbrauchen kann. (Die eigenen gehen hier nicht durch.)
func _on_window_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null or motion.relative == Vector2.ZERO or not _was_captured or not is_captured.call():
		return
	_events += 1
	_silent = 0.0
	_steps = 0
	_travel = 0.0
	if active:
		active = false
		_log("Mausbewegung kommt wieder an")


func _process(delta: float) -> void:
	var captured: bool = is_captured.call()
	if captured != _was_captured:
		_was_captured = captured
		if captured:
			_begin()
		else:
			_end()
		return
	if not captured:
		return
	_time += delta
	if enabled:
		_follow(delta)


func _begin() -> void:
	_time = 0.0
	_events = 0
	_helped = 0
	_silent = 0.0
	_steps = 0
	_travel = 0.0
	_jumped = false
	_returns = 0
	_absolute = false
	if enabled:
		_last = read_cursor.call()
	if not _described:
		_described = true
		_log("Maus gefangen")


func _end() -> void:
	if _time >= REPORT_AFTER and _events == 0:
		_log("%d s gefangen ohne eine einzige Mausbewegung, davon ersetzt: %d" % [roundi(_time), _helped])


func _follow(delta: float) -> void:
	var at: Vector2 = read_cursor.call()
	var moved := at - _last
	_last = at
	_silent += delta
	if moved == Vector2.ZERO:
		return
	if _jumped:
		_jumped = false
		if at.distance_to(_jump) < moved.length() * 0.5:
			_returns += 1 # Sprung zurück, keine Bewegung; einmal kann auch ein schneller Ruck sein
			_absolute = _returns >= 2
			return
		_returns = 0
	if not active:
		_steps += 1
		_travel += moved.length()
		if _silent < SILENT_TIME or _steps < SILENT_STEPS or _travel < SILENT_PIXELS:
			return
		active = true
		_log("Zeiger bewegt sich, aber es kommt keine Mausbewegung an; der Wächter springt ein")
	_send(moved)
	var half := Vector2(get_window().size) * 0.5
	var off := (at - half).abs()
	if not _absolute and (off.x > half.x * EDGE or off.y > half.y * EDGE):
		_jump = at
		_jumped = true
		recenter.call()
		_last = read_cursor.call()


## Wie ein echtes Ereignis bei gefangener Maus: steht in der Fenstermitte, nur relative zählt.
func _send(moved: Vector2) -> void:
	_helped += 1
	var event := InputEventMouseMotion.new()
	event.position = Vector2(get_window().size) * 0.5
	event.global_position = event.position
	event.relative = moved
	event.screen_relative = moved
	event.button_mask = Input.get_mouse_button_mask()
	get_window().push_input(event)


## Neu fangen setzt den Zeiger in die Mitte und meldet „Raw Input“ neu an (warp_mouse tut bei gefangener Maus nichts).
func _recenter() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _log(what: String) -> void:
	print("[Eingabe] %s · %s" % [what, describe()])


## Zustand der Eingabe in einer Zeile. Keine Namen, auch nicht die der Geräte.
static func describe() -> String:
	var pads := Input.get_connected_joypads()
	var kinds := pads.map(func(id: int) -> String:
		var info := Input.get_joy_info(id)
		return "%s/%s" % [info.get("vendor_id", "?"), info.get("product_id", "?")])
	var factors := Settings.MOUSE_KINDS.keys().map(func(kind: String) -> String: return "%s %.2f" % [kind, Settings.mouse(kind)])
	return "%s, Mausmodus %d, Fokus %s, Vollbild %s, Bildschirme %d, Steuerung %s, Controller %d %s (benutzt: %s), Empfindlichkeit %s" % [
			OS.get_name(), Input.mouse_mode, (Engine.get_main_loop() as SceneTree).root.has_focus(), Settings.fullscreen, DisplayServer.get_screen_count(),
			Settings.input_device, pads.size(), kinds, MenuPad.using, ", ".join(factors)]
