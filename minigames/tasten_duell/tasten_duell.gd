extends Minigame
## Tasten-Duell: Wer in 20 Sekunden am häufigsten die Leertaste drückt, gewinnt.
## Kleinstes Minispiel, dient auch als Vorlage für neue.
## Jeder Spieler hat eine Säule, die mit jedem Tastendruck wächst.

const CmdLine := preload("res://core/cmdline.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const DURATION := 20.0
## So viel wächst die Säule pro Tastendruck (in Metern).
const HEIGHT_PER_PRESS := 0.12
## Kamera-Abstand zur verfolgten Figur (Höhe über ihr, Abstand nach hinten).
const CAMERA_OFFSET := Vector3(0, 3.5, 11)
const SYNC_INTERVAL := 0.2
## Schneller drückt kein Mensch (pro Sekunde, im Schnitt); alles darüber zählt nicht.
const MAX_PRESS_RATE := 25.0

@onready var _columns_root: Node3D = $Columns
@onready var _hud_label: Label = %HudLabel
@onready var _camera: Camera3D = $Camera

## Nur Server: id -> Anzahl Tastendrücke
var _counts: Dictionary = {}
var _columns: Dictionary = {} # id -> MeshInstance3D
var _characters: Dictionary = {} # id -> Character
var _running := false
var _time_left := DURATION
var _sync_timer := 0.0
var _my_count := 0
var _bot_timer := 0.0


func setup(p_players: Array[int], _p_teams: Array) -> void:
	# Eine Säule pro Teilnehmer nebeneinander aufstellen.
	var spacing := 1.6
	for i in p_players.size():
		var id := p_players[i]
		var column := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3(1, 1, 1)
		column.mesh = box
		var material := StandardMaterial3D.new()
		material.albedo_color = NetworkManager.get_player_color(id).darkened(0.45)
		column.material_override = material
		column.position = Vector3((i - (p_players.size() - 1) / 2.0) * spacing, 0, 0)
		_columns_root.add_child(column)
		_columns[id] = column

		# Der Charakter des Spielers sitzt oben auf seiner Säule und schaut zur Kamera.
		var character: Character = CharacterScene.instantiate()
		_columns_root.add_child(character)
		character.setup_for_player(id)
		var team := get_team_of(id)
		if team >= 0:
			character.set_display_name("%s\nTeam %d" % [get_player_name(id), team + 1])
		character.rotation.y = PI
		character.position = column.position
		character.anim = "sit"
		_characters[id] = character
		_counts[id] = 0
	_apply_counts(_counts)
	_update_hud()


func start() -> void:
	_running = true
	for character: Character in _characters.values():
		character.anim = "cheer"


func _process(delta: float) -> void:
	_follow_camera(delta)
	if not _running:
		return
	_time_left = maxf(0.0, _time_left - delta)
	Sfx.countdown(_time_left + delta, _time_left, self)
	_update_hud()

	# Testbots (--bot) drücken zufällig.
	if CmdLine.has_flag("bot") and is_participant():
		_bot_timer -= delta
		if _bot_timer <= 0.0:
			_bot_timer = randf_range(0.08, 0.3)
			_press()

	if is_server():
		_sync_timer -= delta
		if _sync_timer <= 0.0:
			_sync_timer = SYNC_INTERVAL
			_apply_counts(_counts)
			rpc_clients(&"_rpc_counts", _counts)
		if _time_left <= 0.0:
			_apply_counts(_counts)
			rpc_clients(&"_rpc_counts", _counts)
			for id: int in _counts:
				report_record([id], _counts[id])
			var ranking := make_ranking(_counts)
			_on_game_over(ranking[0] if not ranking.is_empty() else [])
			rpc_clients(&"_rpc_game_over", ranking[0] if not ranking.is_empty() else [])
			finish(ranking)


func _unhandled_input(event: InputEvent) -> void:
	if _running and is_participant() and event.is_action_pressed("jump") and not event.is_echo():
		_press()


func _press() -> void:
	_my_count += 1
	# Mit jedem Druck etwas höher
	Sfx.play("druck", -12.0, 0.03, self, 0.8 + 0.9 * minf(_my_count / 150.0, 1.0))
	rpc_server(&"_rpc_press")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_press() -> void:
	var id := get_sender_id()
	if _running and _counts.has(id) and _counts[id] < (DURATION - _time_left) * MAX_PRESS_RATE + 10.0:
		_counts[id] += 1


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	_on_game_over(winners)


## Gewinner jubeln, alle anderen setzen sich wieder hin.
func _on_game_over(winners: Array) -> void:
	_running = false
	Sfx.play("gong", -10.0, 0.0, self)
	for id: int in _characters:
		_characters[id].anim = "cheer" if winners.has(id) else "sit"


@rpc("authority", "call_remote", "reliable")
func _rpc_counts(counts: Dictionary) -> void:
	_apply_counts(counts)


func _apply_counts(counts: Dictionary) -> void:
	for id: int in counts:
		if _columns.has(id):
			var height: float = 0.2 + counts[id] * HEIGHT_PER_PRESS
			var column: MeshInstance3D = _columns[id]
			column.scale.y = height
			column.position.y = height / 2.0
			_characters[id].position.y = height


func on_player_left(id: int) -> void:
	# Säule bleibt stehen, Punkte zählen nicht mehr (Spieler wird nicht gewertet).
	_counts.erase(id)


## Die Kamera bleibt immer auf Höhe der eigenen Figur (Zuschauer: der höchsten).
func _follow_camera(delta: float) -> void:
	var target: Character = _characters.get(local_id())
	if target == null:
		for character: Character in _characters.values():
			if target == null or character.position.y > target.position.y:
				target = character
	if target == null:
		return
	var goal := _columns_root.position + target.position + CAMERA_OFFSET
	_camera.position = _camera.position.lerp(goal, 1.0 - exp(-6.0 * delta))


func _update_hud() -> void:
	if not is_participant():
		_hud_label.text = "Du schaust zu – %.1f s" % _time_left
	elif not _running and _time_left > 0.0:
		_hud_label.text = "Gleich geht's los: drück dann LEERTASTE so oft du kannst!"
	else:
		_hud_label.text = "LEERTASTE drücken! %d×   –   noch %.1f s" % [_my_count, _time_left]
