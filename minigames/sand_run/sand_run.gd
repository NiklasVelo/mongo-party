extends Minigame
## Sand Run: Alle rennen über drei Ebenen aus Sand. Jedes Feld bricht fast sofort hinter dem Läufer weg (0,25 s nach dem
## Betreten), wer stehen bleibt, fällt eine Ebene tiefer. Wer durch die letzte fällt, versinkt im Treibsand und ist raus.
## Der Letzte gewinnt, im Team-Modus das Team, von dem zuletzt noch jemand läuft. Ein Sprung hilft über ein Loch, muss
## danach aber JUMP_RECHARGE Sekunden laden: Springen ersetzt das Rennen nicht. Ob er geladen ist, zeigt der Ring und
## hört man: heller Ton = wieder bereit, dumpfer Ton = gedrückt, aber er lädt noch.
##
## Server: führt das Feld (sand_field.gd) aus den gemeldeten Positionen und schickt alle 0,05 s, welche Felder absacken
##         und welche weg sind. Kein Client entscheidet das selbst, auch nicht unter den eigenen Füßen: So ist die
##         Reihenfolge überall dieselbe, bei hohem Ping nur später.
## Clients: steuern ihre Figur und zeigen, was der Server meldet.

const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Field := preload("res://minigames/sand_run/sand_field.gd")
const View := preload("res://minigames/sand_run/sand_view.gd")
const Temple := preload("res://minigames/sand_run/wuestentempel.gd")
const SandHud := preload("res://minigames/sand_run/sand_hud.gd")
const Bot := preload("res://minigames/sand_run/sand_bot.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Finale := preload("res://minigames/shared/finale.gd")

## Nach „Los!“ trägt der Sand noch so lange, damit jeder loslaufen kann.
const GRACE := 1.0
## Reine Absicherung: Der Sand ist lange vorher aufgebraucht.
const TIME_LIMIT := 150.0
const JUMP_FACTOR := 0.85
const JUMP_RECHARGE := 3.0
## So lange nach dem Absprung (Flugzeit gut 0,55 s) bleibt ein Druck auf die Sprungtaste stumm.
const JUMP_QUIET := 0.6
## Mindestabstand zweier „lädt noch“-Töne, falls jemand auf die Taste hämmert.
const DENIED_GAP := 0.4
const SEND_INTERVAL := 0.05
const OUT_Y := Temple.QUICKSAND_Y + 0.4
const SAND_TONES: Array[Color] = [Color(0.93, 0.74, 0.42), Color(0.86, 0.45, 0.27), Color(0.6, 0.46, 0.7)]

@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud

var _field: Field
var _view: View
var _running := false
var _game_over := false
var _elapsed := 0.0
## Noch lebende Teilnehmer (auf allen Rechnern gepflegt).
var _alive: Array[int] = []
var _jump_left: Dictionary = {} # eigene Figuren: Peer-ID -> Sekunden bis zum nächsten Sprung
var _denied_quiet := 0.0 # bis zum nächsten „lädt noch“-Ton
var _spectate_index := 0
var _finale: Node
var _camera: ThirdPersonCamera
var _fx: Fx
var _clock: HudKit.Clock
var _heads: HudKit.Heads
var _maps: SandHud.Maps
var _jump_ring: HudKit.Ring
var _center_label: Label
var _hint_label: Label
var _feed: VBoxContainer
var _crumble_quiet := 0.0 # bis zum nächsten Bröselgeräusch

# Nur Server
var _last_report: Dictionary = {} # Peer-ID -> [Position, am Boden, Zeitstempel]
var _out_time: Dictionary = {} # Peer-ID -> Zeitpunkt des Ausscheidens
var _pressed := PackedInt32Array() # noch nicht verschickt
var _dropped := PackedInt32Array()
var _send_left := 0.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	PadPlay.make(self)
	_field = Field.new(p_players.size())
	_view = View.new()
	add_child(_view)
	_view.build(_field)
	var temple := Temple.new()
	add_child(temple)
	temple.build(_field.radius(Field.LAYERS - 1))
	_alive = p_players.duplicate()
	var positions := _field.start_positions(p_players.size())
	var facings: Array[float] = []
	for pos in positions:
		facings.append(atan2(pos.x, pos.z) if p_players.size() > 1 else 0.0) # Blick zur Mitte
	_avatars.spawn(p_players, positions, facings)
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.jump_factor = JUMP_FACTOR
		avatar.step_sound = "schritt_dumpf"
		if avatar.is_local and avatar.bot:
			make_bot(avatar)
	_finale = Finale.make(self)
	_finale.figure_of = func(id: int) -> Node3D:
		var avatar := _avatars.get_avatar(id)
		return avatar.character if avatar and _alive.has(id) else null # Versunkene zeigt es nicht
	if NetworkManager.is_dedicated_server():
		return
	_camera = ThirdPersonCamera.new()
	_camera.collide_with_level = false # sonst stieße sie unten an die oberen Ebenen
	_camera.pitch = -0.5
	_camera.distance = 8.0
	add_child(_camera)
	var own := _avatars.local_avatar
	_camera.target = own if own else _avatars.get_avatar(p_players[0])
	if own:
		_camera.yaw = own.facing
	_camera.snap_to_target()
	_fx = Fx.of(self)
	_build_hud()


func start() -> void:
	_running = true
	MinigameMusic.play(self, MinigameMusic.JUMP)
	if _center_label:
		_center_label.text = "Lauf!"
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func on_player_left(id: int) -> void:
	if _alive.has(id) and not _game_over:
		_eliminate([id])
	_alive.erase(id)
	rpc_clients(&"_rpc_player_left", id)
	_avatars.remove(id)


func force_finish() -> void:
	if _finale.finish_now():
		return
	_end_game()
	_finale.finish_now()


## Die Zeit hängt an der Größe des Felds, und die an der Spielerzahl.
func record_variant() -> String:
	return lineup()


func _physics_process(delta: float) -> void:
	if _running:
		_elapsed += delta
		for avatar: PlayerAvatar in _avatars.avatars.values():
			if avatar.is_local:
				_jump_tick(avatar, delta)
		if is_server():
			_server_tick(delta)


func _process(delta: float) -> void:
	_crumble_quiet -= delta
	if _camera:
		_update_camera()
		_update_hud()


## Nach einem Sprung ist die Sprungkraft weg, bis er wieder geladen ist.
func _jump_tick(avatar: PlayerAvatar, delta: float) -> void:
	var before: float = _jump_left.get(avatar.player_id, 0.0)
	var left := maxf(0.0, before - delta)
	if avatar == _avatars.local_avatar and not avatar.bot and _alive.has(avatar.player_id):
		_jump_sounds(before, left, delta)
	if left <= 0.0 and avatar.velocity.y > 2.0 and avatar.anim == "jump":
		left = JUMP_RECHARGE
	_jump_left[avatar.player_id] = left
	avatar.jump_factor = 0.0 if left > 0.0 else JUMP_FACTOR


## Nur für den Spieler an diesem Gerät, solange er noch läuft.
func _jump_sounds(before: float, left: float, delta: float) -> void:
	_denied_quiet -= delta
	if before > 0.0 and left <= 0.0:
		Sfx.play("sprung_bereit", -11.0, 0.0, self)
	elif left > 0.0 and left < JUMP_RECHARGE - JUMP_QUIET and _denied_quiet <= 0.0 \
			and not GameManager.local_menu_open and Input.is_action_just_pressed("jump"):
		_denied_quiet = DENIED_GAP
		Sfx.play("sprung_gesperrt", -3.0, 0.0, self)


func jump_ready(id: int) -> bool:
	return _jump_left.get(id, 0.0) <= 0.0


# --- Server-Logik ------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	var sunk: Array[int] = []
	for id in _alive:
		var report := _avatars.get_report(id)
		if report.is_empty():
			continue
		if (report[0] as Vector3).y < OUT_Y:
			sunk.append(id)
		elif _elapsed >= GRACE:
			_follow(id, report)
	if not sunk.is_empty():
		_eliminate(sunk) # im selben Augenblick versunken = gleicher Platz
	for index in _field.advance(delta):
		_dropped.append(index)
		_view.show_dropped(index)
		_on_tile_dropped(index)
	_send_left -= delta
	if _send_left <= 0.0:
		_send_left = SEND_INTERVAL
		_send_sand()
	var over := _alive.is_empty() if players.size() == 1 else _alive_groups() <= 1
	if over or _elapsed >= TIME_LIMIT:
		_end_game()


## Weg seit der letzten Meldung auswerten. Zählt jede Meldung einmal, ausgewertet wird die Strecke dazwischen: Auch bei
## verlorenen Paketen bleibt kein Feld aus, über das jemand gerannt ist.
func _follow(id: int, report: Array) -> void:
	var pos: Vector3 = report[0]
	var grounded: bool = report[1] not in ["jump", "fall"]
	var last: Array = _last_report.get(id, [])
	if not last.is_empty() and last[2] == report[2]:
		return
	_last_report[id] = [pos, grounded, report[2]]
	if not grounded:
		return
	var from: Vector3 = last[0] if not last.is_empty() and last[1] and absf(last[0].y - pos.y) < 1.0 else pos
	for index in _field.tread(from, pos):
		_pressed.append(index)
		_show_pressed(index)


func _send_sand() -> void:
	if _pressed.is_empty() and _dropped.is_empty():
		return
	rpc_clients(&"_rpc_sand", _pressed, _dropped)
	_pressed = PackedInt32Array()
	_dropped = PackedInt32Array()


## Wie viele Spieler (bzw. Teams im Team-Modus) laufen noch?
func _alive_groups() -> int:
	if not is_team_mode():
		return _alive.size()
	var alive_teams := {}
	for id in _alive:
		alive_teams[get_team_of(id)] = true
	return alive_teams.size()


func _eliminate(ids: Array[int]) -> void:
	for id in ids:
		_out_time[id] = _elapsed
		NetworkManager.log_info("Sand Run: %s ist raus (%.1f s)" % [get_player_name(id), _elapsed])
	_on_eliminated(ids)
	rpc_clients(&"_rpc_eliminated", ids)


func _end_game() -> void:
	if _game_over or not is_server():
		return
	_send_sand()
	var held := {} # Peer-ID -> durchgehaltene Sekunden; wer noch läuft, liegt vor allen anderen
	for id in players:
		held[id] = _out_time.get(id, TIME_LIMIT * 2.0)
	var safe := PackedInt32Array()
	for id in _alive:
		safe.append_array(_field.rescue(_avatars.get_report(id)[0]))
	_on_game_over(safe)
	rpc_clients(&"_rpc_game_over", safe)
	var ranking: Array
	if is_team_mode():
		# Ein Team ist so gut wie sein Mitglied, das am längsten durchhält.
		var best: Array = teams.map(func(team: Array) -> float:
			return team.map(func(id: int) -> float: return held[id]).max())
		ranking = make_team_ranking(best)
		for i in teams.size():
			report_record(teams[i], minf(best[i], _elapsed))
	else:
		ranking = make_ranking(held)
		for id in players:
			report_record([id], minf(held[id], _elapsed))
	_finale.play(ranking, Loc.msg_n("nach %d Sekunde", "nach %d Sekunden", roundi(_elapsed)))


# --- Ereignisse (Server ruft sie direkt auf, Clients per RPC) ------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_sand(pressed: PackedInt32Array, dropped: PackedInt32Array) -> void:
	for index in pressed:
		if index >= 0 and index < _field.states.size():
			_field.press(index)
			_show_pressed(index)
	for index in dropped:
		if index >= 0 and index < _field.states.size():
			_field.drop(index)
			_view.show_dropped(index)
			_on_tile_dropped(index)


@rpc("authority", "call_remote", "reliable")
func _rpc_eliminated(ids: Array) -> void:
	var typed: Array[int] = []
	typed.assign(ids)
	_on_eliminated(typed)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_alive.erase(id)
	_avatars.remove(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(safe: PackedInt32Array) -> void:
	_on_game_over(safe)


func _show_pressed(index: int) -> void:
	_view.show_pressed(index)
	if _maps:
		_maps.update_tile(index)


## Rieseln, aber höchstens alle 0,06 s eines: Bei zwölf Läufern brechen 70 Felder je Sekunde weg.
func _on_tile_dropped(index: int) -> void:
	if _maps == null:
		return
	_maps.update_tile(index)
	if _crumble_quiet <= 0.0:
		_crumble_quiet = 0.06
		Sfx.play_at("sand_rieseln", _field.center(index), -11.0, 6.0, 0.15)


func _on_eliminated(ids: Array[int]) -> void:
	for id in ids:
		_alive.erase(id)
		_add_feed(tr("%s ist im Treibsand versunken!") % get_player_name(id))
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		if _fx:
			var spot := Vector3(avatar.global_position.x, Temple.QUICKSAND_Y + 0.3, avatar.global_position.z)
			_fx.dust(spot, 2.2, Color(0.9, 0.72, 0.46))
			_fx.splinters(spot, Color(0.84, 0.6, 0.34), 18, 1.2)
			Sfx.play_at("versinken", spot, -4.0, 15.0)
		avatar.hide_model = true
		if avatar.is_local:
			avatar.controls_enabled = false
			avatar.set_physics_process.call_deferred(false) # sonst fiele sie endlos weiter
			avatar.character.visible = false
			if _center_label and avatar == _avatars.local_avatar:
				_center_label.text = "Versunken! Du schaust jetzt zu."
				var tween := create_tween()
				tween.tween_interval(3.0)
				tween.tween_callback(_center_label.set_text.bind(""))


## safe: Felder unter den Siegern. Sie kommen zurück, damit niemand beim Jubeln noch einbricht.
func _on_game_over(safe: PackedInt32Array) -> void:
	_running = false
	_game_over = true
	for index in safe:
		if index >= 0 and index < _field.states.size():
			_field.restore(index)
			_view.show_restored(index)
			if _maps:
				_maps.update_tile(index)
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		if avatar.is_local and _alive.has(avatar.player_id):
			_set_on_sand(avatar)
	if _center_label:
		_center_label.text = ""


## Wer beim Sieg gerade durch die unterste Ebene fällt oder über den Rand hinaus ist, steht wieder oben auf dem Sand.
func _set_on_sand(avatar: PlayerAvatar) -> void:
	var pos := avatar.global_position
	var layer := mini(Field.layer_below(pos.y), Field.LAYERS - 1)
	var flat := Vector2(pos.x, pos.z).limit_length(_field.radius(layer) - Field.TILE)
	if pos.y < Field.layer_y(layer) or flat != Vector2(pos.x, pos.z):
		avatar.teleport(Vector3(flat.x, maxf(pos.y, Field.layer_y(layer)) + 0.05, flat.y), avatar.facing)


# --- Kamera und HUD ----------------------------------------------------------------

func _update_camera() -> void:
	var own := _avatars.local_avatar
	if own:
		if own.bot: # dreht mit, sonst liefe der Bot in Vorschaufilmen meist aus dem Bild
			_camera.yaw = lerp_angle(_camera.yaw, own.facing, 1.0 - exp(-1.3 * get_process_delta_time()))
		own.camera_yaw = _camera.yaw
	if is_instance_valid(_camera.target):
		_view.look(_camera.camera.global_position, _camera.target.global_position + Vector3.UP)
	if _game_over or own and _alive.has(own.player_id) or _alive.is_empty():
		return
	# Zuschauer: einem Läufer folgen, Q/E wechselt
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	elif Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var id := _alive[posmod(_spectate_index, _alive.size())]
	show_spectating(id)
	_camera.target = _avatars.get_avatar(id)


func _build_hud() -> void:
	var kit := HudKit.make(self)
	_clock = HudKit.Clock.new("Sand Run") # noloc: steht nur bis zum ersten Bild
	_clock.urgent = -1.0 # zählt hoch
	kit.add(_clock, HudKit.TOP)
	_heads = HudKit.Heads.new()
	_heads.head = 34.0
	_heads.max_width = 460.0
	kit.add(_heads, HudKit.TOP, Vector2(0, 78))
	_maps = SandHud.Maps.new(_field)
	kit.add(_maps, HudKit.LEFT)
	_jump_ring = HudKit.Ring.new(&"arrow", &"jump")
	kit.add(_jump_ring, HudKit.BOTTOM_RIGHT)
	_jump_ring.visible = _avatars.local_avatar != null
	_center_label = _label(48, PartyTheme.GOLD)
	PartyTheme.make_title(_center_label, 48)
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -170)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	_center_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_center_label)
	_hint_label = _label(20, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-450, -44)
	_hint_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_hint_label)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-420, 20)
	_feed.custom_minimum_size = Vector2(400, 0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)
	_update_hud()


func _update_hud() -> void:
	_clock.set_caption(tr("noch %d dabei") % _alive.size())
	_clock.set_time(floorf(_elapsed))
	_heads.show_players(self, players.filter(func(id: int) -> bool: return not _alive.has(id)))
	if _running and _elapsed > 2.0 and _center_label.text == "Lauf!":
		_center_label.text = ""
	var playing := _alive.has(local_id())
	_jump_ring.set_cooldown(_jump_left.get(local_id(), 0.0), JUMP_RECHARGE)
	_jump_ring.set_enabled(playing)
	if _game_over:
		_hint_label.text = ""
	elif not playing:
		_hint_label.text = Keybinds.fill(tr("{spectate_prev}/{spectate_next}: anderen zuschauen"))
	elif _elapsed < 12.0:
		_hint_label.text = Keybinds.fill(tr("Nie stehen bleiben! {jump} springt über Löcher, lädt danach 3 Sekunden."))
	else:
		_hint_label.text = ""
	var dots: Array = []
	for id in _alive:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			dots.append([avatar.global_position, NetworkManager.get_player_color(id), id == local_id()])
	_maps.set_dots(dots, mini(Field.layer_below(_camera.target.global_position.y), Field.LAYERS - 1) if is_instance_valid(_camera.target) else -1)


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _label(20, Color(1, 0.86, 0.6))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.text = text
	_feed.add_child(label)
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", PartyTheme.INK)
	label.add_theme_constant_override("outline_size", 8)
	return label


# --- Testbots ------------------------------------------------------------------------

## Lässt eine eigene Figur vom Bot steuern (--bot, Messläufe).
func make_bot(avatar: PlayerAvatar) -> void:
	var bot := Bot.new(_field, randi())
	avatar.bot = true
	avatar.bot_brain = func(pos: Vector3) -> Vector2:
		var others: Array[Vector3] = []
		for id in _alive:
			var other := _avatars.get_avatar(id)
			if other and other != avatar:
				others.append(other.global_position)
		var way := bot.steer(pos, avatar.is_on_floor(), others, jump_ready(avatar.player_id))
		avatar.bot_wants_jump = bot.wants_jump
		return way
