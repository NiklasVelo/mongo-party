extends Minigame
## Tasten-Duell: Wer in 10 Sekunden am häufigsten die Leertaste drückt, gewinnt.
## Kleines Beispiel- und Test-Minispiel für das Framework (auch im Team-Modus).
## Jeder Spieler hat eine Säule, die mit jedem Tastendruck wächst.

const CmdLine := preload("res://core/cmdline.gd")
const DURATION := 10.0
const SYNC_INTERVAL := 0.2

@onready var _columns_root: Node3D = $Columns
@onready var _hud_label: Label = %HudLabel

## Nur Server: id -> Anzahl Tastendrücke
var _counts: Dictionary = {}
var _columns: Dictionary = {} # id -> MeshInstance3D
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
		material.albedo_color = NetworkManager.get_player_color(id)
		column.material_override = material
		column.position = Vector3((i - (p_players.size() - 1) / 2.0) * spacing, 0, 0)
		_columns_root.add_child(column)
		_columns[id] = column

		var label := Label3D.new()
		label.text = NetworkManager.get_player_name(id)
		var team := get_team_of(id)
		if team >= 0:
			label.text += "\nTeam %d" % (team + 1)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = column.position + Vector3(0, 0.35, 0.9)
		label.font_size = 48
		label.outline_size = 12
		_columns_root.add_child(label)
		_counts[id] = 0
	_apply_counts(_counts)
	_update_hud()


func start() -> void:
	_running = true


func _process(delta: float) -> void:
	if not _running:
		return
	_time_left = maxf(0.0, _time_left - delta)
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
			_running = false
			_apply_counts(_counts)
			rpc_clients(&"_rpc_counts", _counts)
			finish(make_ranking(_counts))


func _unhandled_input(event: InputEvent) -> void:
	if _running and is_participant() and event.is_action_pressed("jump") and not event.is_echo():
		_press()


func _press() -> void:
	_my_count += 1
	rpc_server(&"_rpc_press")


@rpc("any_peer", "call_remote", "reliable")
func _rpc_press() -> void:
	var id := get_sender_id()
	if _running and _counts.has(id):
		_counts[id] += 1


@rpc("authority", "call_remote", "reliable")
func _rpc_counts(counts: Dictionary) -> void:
	_apply_counts(counts)


func _apply_counts(counts: Dictionary) -> void:
	for id: int in counts:
		if _columns.has(id):
			var height: float = 0.2 + counts[id] * 0.08
			var column: MeshInstance3D = _columns[id]
			column.scale.y = height
			column.position.y = height / 2.0


func on_player_left(id: int) -> void:
	# Säule bleibt stehen, Punkte zählen nicht mehr (Spieler wird nicht gewertet).
	_counts.erase(id)


func _update_hud() -> void:
	if not is_participant():
		_hud_label.text = "Du schaust zu – %.1f s" % _time_left
	elif not _running and _time_left > 0.0:
		_hud_label.text = "Gleich geht's los: drück dann LEERTASTE so oft du kannst!"
	else:
		_hud_label.text = "LEERTASTE drücken! %d×   –   noch %.1f s" % [_my_count, _time_left]
