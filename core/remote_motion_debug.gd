extends Node
## Debug-Anzeige zum Netz-Sync (Tickets 1997 und 2099): Messwerte je fremdem Spieler oben links
## und ein gelber Pfosten („Geist“) dort, wo der neueste empfangene Zustand liegt. Sichtbar,
## solange der Spielleiter für dieses Minispiel „Messwerte“ eingeschaltet hat; dann stehen die
## Werte auch alle LOG_INTERVAL Sekunden im Log (für Botläufe).
## Einbinden: var dbg := RemoteMotionDebug.new("kartrennen", world); add_child(dbg); dbg.track(id, motion)

const RemoteMotion := preload("res://core/remote_motion.gd")
const LOG_INTERVAL := 5.0

var game_id := ""
var _world: Node3D
var _motions: Dictionary = {} # id -> RemoteMotion
var _ghosts: Dictionary = {} # id -> MeshInstance3D
var _label: Label
var _layer: CanvasLayer
var _log_timer := LOG_INTERVAL
var _ghost_material: StandardMaterial3D


func _init(p_game_id := "", world: Node3D = null) -> void:
	game_id = p_game_id
	_world = world


func track(id: int, motion: RemoteMotion) -> void:
	_motions[id] = motion


func untrack(id: int) -> void:
	_motions.erase(id)
	if _ghosts.has(id):
		_ghosts[id].queue_free()
		_ghosts.erase(id)


func _ready() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 50
	add_child(_layer)
	_label = Label.new()
	_label.position = Vector2(12, 110)
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 4)
	_layer.add_child(_label)
	# Nur Farbe ändern, keine Material-Features (siehe AGENTS.md: Shader-Varianten)
	_ghost_material = StandardMaterial3D.new()
	_ghost_material.albedo_color = Color(1.0, 0.85, 0.1)


func _process(delta: float) -> void:
	var settings := RemoteMotion.settings_for(game_id)
	var on: bool = settings["debug"]
	_layer.visible = on
	for id: int in _ghosts:
		_ghosts[id].visible = on
	if not on:
		_log_timer = LOG_INTERVAL
		return
	var mode := RemoteMotion.mode_of(game_id)
	var lines: Array[String] = [Loc.t("Netz-Sync: %s") % Loc.t(RemoteMotion.MODE_NAMES[mode])]
	if mode != RemoteMotion.Mode.OFF:
		lines[0] += Loc.t(" · Verzögerung %d ms · Horizont %d ms · Glättung %.0f") % [
				roundi(settings["delay"] * 1000.0), roundi(settings["horizon"] * 1000.0), settings["smoothing"]]
	if settings.get("raw_server", false):
		lines[0] += Loc.t(" · Server misst roh")
	_log_timer -= delta
	var log_now := _log_timer <= 0.0
	if log_now:
		_log_timer = LOG_INTERVAL
	var sum := { "age": 0.0, "lag": 0.0, "error": 0.0, "error_max": 0.0 }
	var count := 0
	for id: int in _motions:
		var motion: RemoteMotion = _motions[id]
		if motion.is_empty():
			continue
		var st := motion.stats(log_now)
		count += 1
		for key: String in sum:
			sum[key] = maxf(sum[key], st[key]) if key == "error_max" else sum[key] + st[key]
		lines.append(Loc.t("%s: Alter %d ms · Rückstand %d ms · Fehler %.2f m (max %.2f)") % [
				NetworkManager.get_player_name(id), roundi(st["age"] * 1000.0), roundi(st["lag"] * 1000.0),
				st["error"], st["error_max"]])
		_update_ghost(id, motion)
	_label.text = "\n".join(lines)
	if log_now and count > 0 and not NetworkManager.is_dedicated_server():
		NetworkManager.log_info("Netz-Sync %s [%s]: Alter Ø %d ms, Rückstand Ø %d ms, Fehler Ø %.3f m, max %.2f m, %d Fremde" % [
				game_id, RemoteMotion.MODE_KEYS[mode], roundi(sum["age"] / count * 1000.0),
				roundi(sum["lag"] / count * 1000.0), sum["error"] / count, sum["error_max"], count])


func _update_ghost(id: int, motion: RemoteMotion) -> void:
	if _world == null:
		return
	var ghost: MeshInstance3D = _ghosts.get(id)
	if ghost == null:
		ghost = MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.25, 2.8, 0.25)
		ghost.mesh = mesh
		ghost.material_override = _ghost_material
		ghost.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_world.add_child(ghost)
		_ghosts[id] = ghost
	ghost.global_position = (motion.newest()[1] as Vector3) + Vector3(0, 1.4, 0)


func _exit_tree() -> void:
	for id: int in _ghosts:
		if is_instance_valid(_ghosts[id]):
			_ghosts[id].queue_free()
