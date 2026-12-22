extends Node
## Ein Rechner im Netztest des Inventars von Mongo Royale, gestartet von tools/royale_inventar_lauf.sh.
## Anna und Ben springen ab, der Server gibt ihnen Gegenstände, dann bedienen beide das Fenster mit
## echten Tasten und Klicks. Zum Schluss scheidet Anna mit offenem Inventar aus. Jeder schreibt
## seinen Stand auf (STAND), Prüfungen stehen als „ok“ oder „FEHLER“ im Log.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const Rules := preload("res://minigames/battle_royale/br_rules.gd")
const Models := preload("res://minigames/battle_royale/br_models.gd")

var _game: Node
var _combat: Node
var _given := false
var _started := false
var _jump_wait := 0.0
var _kill_at := -1.0
var _last := {}
var _seen := ""


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/royale_inventar_lauf.sh"):
		set_process(false)
		return
	if not CmdLine.has_flag("server"):
		# Anna und Ben bedienen das Fenster selbst, sind also keine Testbots (--bot). Ohne Konto zeigt das
		# Hauptmenü sonst das Anmeldefenster und sie treten nie bei; wie Testbots spielen sie als Gäste.
		Account.base_url = ""
	get_tree().root.add_child.call_deferred(MainScene.instantiate()) # der GameManager sucht /root/Main
	process_priority = 100
	# Software-Grafik ist zu langsam zum Mitspielen: gezeichnet wird nur für die Bilder
	RenderingServer.render_loop_enabled = DisplayServer.get_name() == "headless"


func _process(delta: float) -> void:
	var game := GameManager.minigame
	if not is_instance_valid(game) or game.get("_combat") == null:
		return
	_game = game
	_combat = game._combat
	if game._state != game.State.RUNNING:
		return
	if NetworkManager.is_dedicated_server():
		_server()
		return
	var own: int = NetworkManager.local_id()
	_note("eigen", _combat.own_slots, _combat.own_selected)
	_watch_other(own)
	_jump_wait -= delta
	if game._phase.get(own) == game.Phase.PLANE and game._clock > 8.0 and _jump_wait <= 0.0:
		_jump_wait = 2.0
		game.rpc_server(&"_rpc_jump")
	if not _started and _combat._hud.active and not _combat.own_slots[1].is_empty():
		_started = true
		if _name(own) == "Anna":
			_anna()
		else:
			_ben()


# --- Server ------------------------------------------------------------------------------------

func _server() -> void:
	var ids: Array = _game._alive
	if not _given:
		if ids.size() == 2 and ids.all(_game.on_ground):
			_given = true
			for id: int in ids:
				for item: Array in ([["rifle", 4], ["sniper", 3], ["grenade", -1, 2], ["shield", -1, 1]] if _name(id) == "Anna"
						else [["shotgun", 0], ["medkit", -1, 1]]):
					_combat.fighters[id].take_in(Rules.make_item(item[0], item[1], item[2] if item.size() > 2 else 1))
		return
	for id: int in _combat.fighters:
		var fighter: RefCounted = _combat.fighters[id]
		_note(_name(id), fighter.slots, fighter.selected)
		# Annas letzter Schritt: ein Schuss mit der Sniper; danach scheidet sie aus
		if _name(id) == "Anna" and fighter.item().get("kind") == "sniper" and fighter.item()["ammo"] == 4 and _kill_at < 0.0:
			_kill_at = _game._clock + 15.0
	if _kill_at > 0.0 and _game._clock >= _kill_at:
		_kill_at = INF
		for id: int in ids.duplicate():
			if _name(id) == "Anna":
				_game.server_damage(id, 500.0, _game.Cause.ZONE)


## Vorname: Mit Testkonto (--test-account Anna) heißt der Spieler „Anna 123“.
func _name(id: int) -> String:
	return NetworkManager.get_player_name(id).get_slice(" ", 0)


# --- Clients -----------------------------------------------------------------------------------

func _anna() -> void:
	var window: Control = _combat._inventory
	_combat.primary(_combat._aim_point())
	await _wait(0.6)
	_key(KEY_R)
	await _wait(0.5)
	var yaw: float = _combat._camera.yaw
	_key(KEY_TAB)
	_check(window.is_open() and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "Tab öffnet, Maus frei")
	await _drag(1, 5)
	await _wait(3.5)
	_check(_kinds() == ["knife", "", "sniper", "grenade", "shield", "rifle"] and _combat.own_selected == 5, "Gewehr in der Hand auf Platz 6: %s" % [_kinds()])
	_check(_combat.own_slots[5].get("ammo") == 30, "Nachladen lief nach dem Umsortieren weiter, kein Schuss abgegeben")
	_check(_combat._camera.yaw == yaw, "Kamera dreht sich nicht")
	# Was ein veränderter Client schicken könnte
	for bad: Array in [[1, 99], [-1, 3], [3, 3], [6, 1], [-99, 99], [0, 5], [5, 0]]:
		_combat._rpc_swap.rpc_id(1, bad[0], bad[1])
	await _wait(1.0)
	_check(_kinds() == ["knife", "", "sniper", "grenade", "shield", "rifle"], "ungültige Tausche ändern nichts")
	await _drag(5, 2)
	await _wait(0.5)
	await _shot("inventar")
	_key(KEY_TAB)
	_check(not window.is_open() and (DisplayServer.get_name() == "headless" or Input.mouse_mode == Input.MOUSE_MODE_CAPTURED),
			"Tab schließt, Maus gefangen")
	await _wait(0.5)
	await _shot("leiste")
	_key(KEY_G)
	await _wait(1.0)
	_check(_kinds() == ["knife", "", "", "grenade", "shield", "sniper"], "G legt ab, was man hält: %s" % [_kinds()])
	_key(KEY_5)
	await _wait(1.0)
	_combat.primary(_combat._aim_point())
	await _wait(1.0)
	_check(_combat.own_selected == 5 and _combat.own_slots[5].get("ammo") == 4, "Taste 5 nimmt, was jetzt auf Platz 6 (fünfter Beuteplatz) liegt")
	_key(KEY_TAB)
	_mouse(window.slot_rect(3).get_center(), true) # mitten im Ziehen
	_check(window.is_open(), "Inventar offen beim Ausscheiden")
	while _game._alive.has(NetworkManager.local_id()):
		await get_tree().process_frame
	await _wait(0.3)
	_check(not window.is_open(), "Ausscheiden schließt das Inventar")


func _ben() -> void:
	var window: Control = _combat._inventory
	_key(KEY_TAB)
	await _drag(1, 3)
	await _wait(1.0)
	_check(_kinds() == ["knife", "", "medkit", "shotgun", "", ""] and _combat.own_selected == 3, "Ben sortiert unabhängig: %s" % [_kinds()])
	_check(window.is_open(), "Inventar offen beim Rundenende")
	while is_instance_valid(_game) and _game._state == _game.State.RUNNING:
		await get_tree().process_frame
	await _wait(0.3)
	_check(not is_instance_valid(window) or not window.is_open(), "Rundenende schließt das Inventar")
	while GameManager.phase == GameManager.Phase.PLAYING:
		await get_tree().process_frame
	await get_tree().process_frame
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "nach der Runde ist die Maus frei")


## Was der andere in der Hand hat.
func _watch_other(own: int) -> void:
	for id: int in _combat._holders:
		if id == own or not is_instance_valid(_combat._holders[id]):
			continue
		var kind := "nichts"
		for child: Node in _combat._holders[id].get_children():
			if not child.is_queued_for_deletion():
				for item_kind: String in Rules.KINDS:
					if (child.get_child(0) as MeshInstance3D).mesh == Models.mesh(item_kind):
						kind = item_kind
		if kind != _seen:
			_seen = kind
			print("SIEHT %s %s" % [_name(id), kind])


func _kinds() -> Array:
	return _combat.own_slots.map(func(i: Dictionary) -> String: return i.get("kind", ""))


func _drag(from: int, to: int) -> void:
	var window: Control = _combat._inventory
	await _wait(0.2)
	_mouse(window.slot_rect(from).get_center(), true)
	await _wait(0.2)
	_mouse(window.slot_rect(to).get_center(), false)
	await _wait(0.2)


func _key(code: Key) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = code
		key.keycode = code
		key.pressed = pressed
		get_viewport().push_input(key, true)


func _mouse(pos: Vector2, pressed: bool) -> void:
	var move := InputEventMouseMotion.new()
	move.position = pos
	move.global_position = pos
	move.relative = Vector2(50, 20)
	get_viewport().push_input(move, true)
	var click := InputEventMouseButton.new()
	click.position = pos
	click.global_position = pos
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = pressed
	get_viewport().push_input(click, true)


func _shot(shot_name: String) -> void:
	var folder := CmdLine.get_value("bilder", "")
	if folder != "" and DisplayServer.get_name() != "headless":
		RenderingServer.render_loop_enabled = true
		for i in 5:
			await get_tree().process_frame
		get_viewport().get_texture().get_image().save_png("%s/%s.png" % [folder, shot_name])
		RenderingServer.render_loop_enabled = false


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _note(who: String, slots: Array, selected: int) -> void:
	var text := "%s gewählt %d" % [slots.map(func(i: Dictionary) -> String:
		return "-" if i.is_empty() else "%s:%d:%d:%d" % [i["kind"], i["rarity"], i["ammo"], i["count"]]), selected]
	if _last.get(who) != text:
		_last[who] = text
		print("STAND %s %s" % [who, text])


func _check(ok: bool, what: String) -> void:
	print(("ok      " if ok else "FEHLER  ") + what)
