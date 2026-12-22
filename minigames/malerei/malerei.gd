extends Minigame
## Malerei-Arena: Wer über den Boden läuft, färbt die Felder in seiner Farbe (im Team-Modus
## in der Teamfarbe). Linksklick wirft eine Farbbombe vor sich: Sie färbt einen ganzen Kreis
## und schubst Gegner weg. Nach Ablauf der Zeit gewinnt, wem die meiste Fläche gehört.
##
## Netzwerk: Der Server bestimmt aus den (synchronisierten) Positionen, wer welches Feld
## färbt, und schickt alle Änderungen gebündelt an die Clients. Bomben fragen beim Server an.

const Teams := preload("res://core/teams.gd")
const FloorShader := preload("res://minigames/malerei/floor.gdshader")

const RainClouds := preload("res://minigames/malerei/rain_clouds.gd")
## Mutation „Regen“: Wolken waschen Farbe weg (rain_clouds.gd)
const RAIN := "regen"

const GAME_TIME := 38.0
## Felder je Seite; ab 9 Spielern ist die Arena größer, damit jeder gleich viel Platz hat.
const TILES := 30
const TILES_MANY := 36
const TILE_SIZE := 1.0
## Pinselradius beim Laufen und Bombenradius (Meter)
const BRUSH := 0.85
const BOMB_RADIUS := 2.6
const BOMB_DISTANCE := 2.8
const BOMB_COOLDOWN := 3.0
const KNOCK_SPEED := 9.0
const KNOCK_UP := 4.0
const SEND_INTERVAL := 0.1
const PAINT_INTERVAL := 0.05
## Item „Extra-Farbbombe“: erscheint zufällig, höchstens eins gleichzeitig
const ITEM_DELAY_MIN := 3.0
const ITEM_DELAY_MAX := 5.5
const ITEM_PICKUP := 1.1
const ITEM_MAX_STOCK := 3
## Feld-Werte: -1 frei, -2 blockiert (Hindernis), sonst Gruppen-Index
const FREE := -1
const BLOCKED := -2
## Hindernisse: [Mitte x, Mitte z, Breite, Tiefe, Höhe]
const OBSTACLES: Array = [
	[-7.0, -7.0, 3.0, 3.0, 1.6], [7.0, 7.0, 3.0, 3.0, 1.6], [7.0, -7.0, 2.0, 4.0, 1.2],
	[-7.0, 7.0, 4.0, 2.0, 1.2], [0.0, 0.0, 2.0, 2.0, 2.4],
]

@onready var _avatars: AvatarSync = $Avatars
@onready var _world: Node3D = $World
@onready var _effects: Node3D = $Effects
@onready var _hud: Control = %Hud

var _running := false
var _done := false
var _time_left := GAME_TIME
## Felder je Seite und halbe Kantenlänge in dieser Runde
var _size := TILES
var _half := TILES * TILE_SIZE / 2.0
var _tiles := PackedInt32Array()
var _paintable := 0
var _rain: RainClouds = null
## Gruppen: Solo = Index in players, Team = Team-Index
var _group_colors: Array[Color] = []

# Server
var _paint_timer := 0.0
var _send_timer := 0.0
var _dirty: Dictionary = {}
var _last_bomb: Dictionary = {}

# Lokal
var _image: Image
var _texture: ImageTexture
var _image_dirty := false
var _camera: ThirdPersonCamera
var _bomb_cooldown := 0.0
var _status_label: Label
var _center_label: Label
var _hint_label: Label
var _score_label: RichTextLabel
var _bomb_label: Label
var _bot_goal := Vector3.ZERO
## Server: Zeit bis zum nächsten Item, Vorrat pro Spieler
var _item_timer := ITEM_DELAY_MIN
var _item_pos := Vector3.ZERO
var _item_active := false
var _extra_bombs: Dictionary = {}
## Alle: Item-Modell; lokal: eigener Vorrat
var _item_node: Node3D
var _own_extra := 0
var _bot_timer := 0.0


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	if is_team_mode():
		for t in teams.size():
			_group_colors.append(Teams.team_color(t))
	else:
		for id in p_players:
			_group_colors.append(NetworkManager.get_player_color(id))
	if p_players.size() > 8:
		_size = TILES_MANY
		_half = _size * TILE_SIZE / 2.0
	_tiles.resize(_size * _size)
	_tiles.fill(FREE)
	_build_arena()
	_paintable = _tiles.count(FREE)
	if has_mutation(RAIN):
		var seed_value := 77
		for id in p_players:
			seed_value = (seed_value * 31 + id) % 2147483647
		_rain = RainClouds.new()
		_effects.add_child(_rain)
		_rain.setup(3 if _size > TILES else 2, _half, seed_value, not NetworkManager.is_dedicated_server())
	# Item schon jetzt anlegen (Materialien beim Laden, nicht mitten im Spiel)
	_item_node = _build_item()
	_item_node.visible = false
	_effects.add_child(_item_node)
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		var angle := TAU * i / p_players.size() + 0.4
		var pos := Vector3(cos(angle), 0, sin(angle)) * (_half - 2.0) + Vector3(0, 0.05, 0)
		positions.append(pos)
		facings.append(atan2(pos.x, pos.z))
	_avatars.spawn(p_players, positions, facings)
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.collide_with_level = false
		_camera.distance = 9.0
		_camera.pitch = -0.7
		add_child(_camera)
		_camera.target = own if own else _avatars.get_avatar(p_players[0])
		if own:
			_camera.yaw = own.facing
		_camera.snap_to_target()
		_build_hud()


func start() -> void:
	_running = true
	if not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var own := _avatars.local_avatar
	if own:
		own.controls_enabled = true


func on_player_left(id: int) -> void:
	rpc_clients(&"_rpc_player_left", id)
	_avatars.remove(id)


## Mit mehr Spielern ist es anders schwer, deshalb je Besetzung ein eigener Rekord.
func record_variant() -> String:
	return lineup()


func force_finish() -> void:
	_finish_game()


func _process(delta: float) -> void:
	if _running:
		_time_left = maxf(0.0, _time_left - delta)
		Sfx.countdown(_time_left + delta, _time_left, self)
	_bomb_cooldown = maxf(0.0, _bomb_cooldown - delta)
	if _rain:
		_rain.move(GAME_TIME - _time_left)
	if _item_node and _item_node.visible:
		var t := Time.get_ticks_msec() / 1000.0
		var spin: Node3D = _item_node.get_node("Spin")
		spin.rotation.y = t * 2.0
		spin.position.y = 0.7 + sin(t * 3.0) * 0.12
	if _image_dirty and _texture:
		_texture.update(_image)
		_image_dirty = false
	if _camera:
		var own := _avatars.local_avatar
		if own:
			own.camera_yaw = _camera.yaw
		_update_hud()
	if is_server() and _running:
		_server_tick(delta)


# --- Felder ---------------------------------------------------------------------------

func _tile_index(x: float, z: float) -> int:
	var ix := floori((x + _half) / TILE_SIZE)
	var iz := floori((z + _half) / TILE_SIZE)
	if ix < 0 or iz < 0 or ix >= _size or iz >= _size:
		return -1
	return iz * _size + ix


func _tile_center(index: int) -> Vector3:
	return Vector3((index % _size + 0.5) * TILE_SIZE - _half, 0, (index / _size + 0.5) * TILE_SIZE - _half)


func _group_of(id: int) -> int:
	return get_team_of(id) if is_team_mode() else players.find(id)


## Server: alle Felder im Kreis färben (group FREE = Farbe abwaschen).
func _paint_circle(center: Vector3, radius: float, group: int) -> void:
	var r := ceili(radius / TILE_SIZE)
	var c := _tile_index(center.x, center.z)
	if c < 0:
		return
	var cx := c % _size
	var cz := c / _size
	for dz in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var ix := cx + dx
			var iz := cz + dz
			if ix < 0 or iz < 0 or ix >= _size or iz >= _size:
				continue
			var index := iz * _size + ix
			if _tiles[index] == BLOCKED or _tiles[index] == group:
				continue
			var tc := _tile_center(index)
			if Vector2(tc.x - center.x, tc.z - center.z).length() <= radius:
				_set_tile(index, group)
				_dirty[index] = group


func _set_tile(index: int, group: int) -> void:
	_tiles[index] = group
	if _image:
		var color := _group_colors[group] if group >= 0 else Color(0, 0, 0, 0)
		_image.set_pixel(index % _size, index / _size, color)
		_image_dirty = true


func _counts() -> Array[int]:
	var counts: Array[int] = []
	counts.resize(_group_colors.size())
	for t in _tiles:
		if t >= 0:
			counts[t] += 1
	return counts


# --- Server ------------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	_paint_timer -= delta
	if _paint_timer <= 0.0:
		_paint_timer = PAINT_INTERVAL
		for id: int in _avatars.avatars:
			var avatar := _avatars.get_avatar(id)
			# Nur wer am Boden ist, malt (Springen = kurz keine Spur)
			if avatar and avatar.global_position.y < 0.25 and _group_of(id) >= 0:
				_paint_circle(avatar.global_position, BRUSH, _group_of(id))
		if _rain:
			for i in _rain.count():
				_paint_circle(_rain.center(i, GAME_TIME - _time_left), RainClouds.RADIUS, FREE)
	_send_timer -= delta
	if _send_timer <= 0.0 and not _dirty.is_empty():
		_send_timer = SEND_INTERVAL
		var data := PackedInt32Array()
		for index: int in _dirty:
			data.append(index)
			data.append(_dirty[index])
		_dirty.clear()
		rpc_clients(&"_rpc_tiles", data)
	_server_items(delta)
	if _time_left <= 0.0:
		_finish_game()


## Item spawnen und einsammeln lassen.
func _server_items(delta: float) -> void:
	if not _item_active:
		_item_timer -= delta
		if _item_timer <= 0.0 and _time_left > 5.0:
			for attempt in 30:
				var index := randi() % _tiles.size()
				if _tiles[index] == BLOCKED:
					continue
				_item_pos = _tile_center(index)
				_item_active = true
				_on_item_spawned(_item_pos)
				rpc_clients(&"_rpc_item_spawned", _item_pos)
				break
		return
	for id: int in _avatars.avatars:
		var avatar := _avatars.get_avatar(id)
		if avatar == null:
			continue
		var offset := avatar.global_position - _item_pos
		if Vector2(offset.x, offset.z).length() < ITEM_PICKUP and offset.y < 1.5:
			_item_active = false
			_item_timer = randf_range(ITEM_DELAY_MIN, ITEM_DELAY_MAX)
			_extra_bombs[id] = mini(int(_extra_bombs.get(id, 0)) + 1, ITEM_MAX_STOCK)
			_on_item_taken(id, _extra_bombs[id])
			rpc_clients(&"_rpc_item_taken", id, _extra_bombs[id])
			break


@rpc("any_peer", "call_remote", "reliable")
func _rpc_bomb() -> void:
	var id := get_sender_id()
	if not is_server() or not _running or not players.has(id):
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_bomb.get(id, -100000)) < (BOMB_COOLDOWN - 0.3) * 1000.0:
		# Abklingzeit läuft noch: nur mit einer Extra-Bombe aus dem Item
		if int(_extra_bombs.get(id, 0)) <= 0:
			return
		_extra_bombs[id] -= 1
		_on_extra_changed(id, _extra_bombs[id])
		rpc_clients(&"_rpc_extra_changed", id, _extra_bombs[id])
	else:
		_last_bomb[id] = now
	var avatar := _avatars.get_avatar(id)
	if avatar == null:
		return
	var forward := Vector3(-sin(avatar.facing), 0, -cos(avatar.facing))
	var center := avatar.global_position + forward * BOMB_DISTANCE
	center.y = 0.0
	var group := _group_of(id)
	_paint_circle(center, BOMB_RADIUS, group)
	_on_splat(center, group)
	rpc_clients(&"_rpc_splat", center, group)
	for other_id: int in _avatars.avatars:
		if other_id == id or (is_team_mode() and _group_of(other_id) == group):
			continue
		var other := _avatars.get_avatar(other_id)
		var offset := other.global_position - center
		offset.y = 0.0
		if offset.length() < BOMB_RADIUS + 0.4:
			var dir := offset.normalized() if offset.length() > 0.1 else forward
			var impulse := dir * KNOCK_SPEED + Vector3.UP * KNOCK_UP
			_on_bonk(other_id, impulse)
			rpc_clients(&"_rpc_bonk", other_id, impulse)


func _finish_game() -> void:
	if _done or not is_server():
		return
	_send_timer = 0.0
	if not _dirty.is_empty():
		var data := PackedInt32Array()
		for index: int in _dirty:
			data.append(index)
			data.append(_dirty[index])
		_dirty.clear()
		rpc_clients(&"_rpc_tiles", data)
	var counts := _counts()
	if all_players_present():
		for i in counts.size():
			report_record(teams[i] if is_team_mode() else [players[i]], counts[i])
	var ranking: Array
	if is_team_mode():
		ranking = make_team_ranking(counts)
	else:
		var by_player := {}
		for i in players.size():
			by_player[players[i]] = counts[i]
		ranking = make_ranking(by_player)
	var best: Array = ranking[0] if not ranking.is_empty() else []
	var names: Array = []
	for id: int in best:
		var n := Teams.team_name(get_team_of(id)) if is_team_mode() else get_player_name(id)
		if not names.has(n):
			names.append(n)
	var text := "%s %s!" % [" & ".join(names), "gewinnt" if names.size() == 1 else "gewinnen"]
	NetworkManager.log_info("Malerei-Arena: Felder %s" % str(counts))
	_on_game_over(text, best)
	rpc_clients(&"_rpc_game_over", text, best)
	finish(ranking)


# --- Ereignisse ------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_tiles(data: PackedInt32Array) -> void:
	for i in range(0, data.size() - 1, 2):
		_set_tile(data[i], data[i + 1])


@rpc("authority", "call_remote", "reliable")
func _rpc_splat(center: Vector3, group: int) -> void:
	_on_splat(center, group)


@rpc("authority", "call_remote", "reliable")
func _rpc_bonk(victim: int, impulse: Vector3) -> void:
	_on_bonk(victim, impulse)


@rpc("authority", "call_remote", "reliable")
func _rpc_item_spawned(pos: Vector3) -> void:
	_on_item_spawned(pos)


@rpc("authority", "call_remote", "reliable")
func _rpc_item_taken(id: int, stock: int) -> void:
	_on_item_taken(id, stock)


@rpc("authority", "call_remote", "reliable")
func _rpc_extra_changed(id: int, stock: int) -> void:
	_on_extra_changed(id, stock)


func _on_item_spawned(pos: Vector3) -> void:
	if _item_node == null:
		_item_node = _build_item()
		_effects.add_child(_item_node)
	_item_node.position = pos
	Sfx.play_at("item_da", pos, -12.0, 12.0)
	_item_node.visible = true
	_item_node.scale = Vector3.ONE * 0.1
	_item_node.create_tween().tween_property(_item_node, "scale", Vector3.ONE * 1.5, 0.35) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _on_item_taken(id: int, stock: int) -> void:
	Sfx.play("item", -10.0 if id == local_id() else -20.0, 0.0, self)
	if _item_node:
		_item_node.visible = false
		if _camera:
			_burst(_item_node.position + Vector3(0, 0.6, 0), 24, Color(1, 0.85, 0.3))
	_on_extra_changed(id, stock)


func _on_extra_changed(id: int, stock: int) -> void:
	if id == local_id():
		_own_extra = stock


## Schwebender Farbeimer mit Regenbogen-Klecks und Lichtkegel.
func _build_item() -> Node3D:
	var root := Node3D.new()
	var spin := Node3D.new()
	spin.name = "Spin"
	root.add_child(spin)
	var bucket := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.32
	cyl.bottom_radius = 0.26
	cyl.height = 0.45
	cyl.radial_segments = 14
	bucket.mesh = cyl
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.82, 0.84, 0.88)
	metal.metallic = 0.7
	metal.roughness = 0.3
	bucket.material_override = metal
	spin.add_child(bucket)
	var colors := [Color(1, 0.3, 0.3), Color(1, 0.85, 0.2), Color(0.3, 0.9, 0.4), Color(0.3, 0.6, 1)]
	for i in colors.size():
		var blob := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.radius = 0.14
		sphere.height = 0.2
		blob.mesh = sphere
		var a := TAU * i / colors.size()
		blob.position = Vector3(cos(a) * 0.14, 0.25, sin(a) * 0.14)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = colors[i]
		mat.emission_enabled = true
		mat.emission = colors[i]
		mat.emission_energy_multiplier = 1.4
		blob.material_override = mat
		spin.add_child(blob)
	# Lichtsäule, damit man es von weitem sieht
	var beam := MeshInstance3D.new()
	var beam_mesh := CylinderMesh.new()
	beam_mesh.top_radius = 0.05
	beam_mesh.bottom_radius = 0.45
	beam_mesh.height = 4.0
	beam.mesh = beam_mesh
	beam.position.y = 2.0
	var beam_mat := StandardMaterial3D.new()
	beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	beam_mat.albedo_color = Color(1, 0.95, 0.6, 0.18)
	beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	beam.material_override = beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(beam)
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.9, 0.6)
	light.light_energy = 1.5
	light.omni_range = 3.0
	light.position.y = 0.8
	root.add_child(light)
	return root


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_avatars.remove(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(text: String, winners: Array) -> void:
	_on_game_over(text, winners)


func _on_splat(center: Vector3, group: int) -> void:
	if _camera:
		_burst(center + Vector3(0, 0.3, 0), 40, _group_colors[group])
		Sfx.play_at("farbe", center, -3.0, 10.0, 0.1)


func _on_bonk(victim: int, impulse: Vector3) -> void:
	var avatar := _avatars.get_avatar(victim)
	if avatar:
		Sfx.play_at("rempler", avatar.global_position, -10.0, 8.0)
	if avatar and avatar.is_local:
		avatar.knockback(impulse)


func _on_game_over(text: String, winners: Array) -> void:
	_running = false
	_done = true
	Sfx.play("gong", -10.0, 0.0, self)
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
		avatar.forced_anim = "cheer" if winners.has(avatar.player_id) else "idle"
	if _center_label:
		_center_label.text = text


# --- Lokal ----------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED or GameManager.local_menu_open:
		return
	if event.is_action_pressed("primary"):
		_try_bomb()


func _try_bomb() -> void:
	var own := _avatars.local_avatar
	if own == null or not _running:
		return
	if _bomb_cooldown > 0.0:
		# Extra-Bombe aus dem Item (der Server zieht sie ab und meldet den neuen Vorrat)
		if _own_extra <= 0:
			return
		_own_extra -= 1
	else:
		_bomb_cooldown = BOMB_COOLDOWN
	own.forced_anim = "cheer"
	_after(0.3, func() -> void:
		if not _done:
			own.forced_anim = "")
	rpc_server(&"_rpc_bomb")


## Testbot: läuft zu einem Feld, das ihm noch nicht gehört, und wirft ab und zu eine Bombe.
func _bot_brain(pos: Vector3) -> Vector2:
	_bot_timer -= get_physics_process_delta_time()
	var own := _avatars.local_avatar
	var group := _group_of(own.player_id)
	var to := Vector2(_bot_goal.x - pos.x, _bot_goal.z - pos.z)
	if _bot_timer <= 0.0 or to.length() < 1.0:
		_bot_timer = randf_range(1.5, 3.5)
		for attempt in 12:
			var index := randi() % _tiles.size()
			if _tiles[index] != BLOCKED and _tiles[index] != group:
				_bot_goal = _tile_center(index)
				break
	if _item_node and _item_node.visible and randf() < 0.5:
		_bot_goal = _item_node.position
	if (_bomb_cooldown <= 0.0 or _own_extra > 0) and randf() < 0.02:
		_try_bomb()
	return to.normalized()


# --- Arena ----------------------------------------------------------------------------

func _build_arena() -> void:
	# Boden mit Mal-Textur
	if not NetworkManager.is_dedicated_server():
		_image = Image.create(_size, _size, false, Image.FORMAT_RGBA8)
		_image.fill(Color(0, 0, 0, 0))
		_texture = ImageTexture.create_from_image(_image)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var shape := BoxShape3D.new()
	shape.size = Vector3(_size * TILE_SIZE, 1, _size * TILE_SIZE)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = -0.5
	floor_body.add_child(col)
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(_size * TILE_SIZE, _size * TILE_SIZE)
	mi.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = FloorShader
	mat.set_shader_parameter("tiles", float(_size))
	if _texture:
		mat.set_shader_parameter("paint", _texture)
	mi.material_override = mat
	floor_body.add_child(mi)
	_world.add_child(floor_body)
	# Sockel unter dem Boden
	_box(Vector3(0, -1.5, 0), Vector3(_size + 0.4, 2.0, _size + 0.4), Color(0.35, 0.32, 0.4), false)
	# Bande ringsum
	for side in [-1.0, 1.0]:
		_box(Vector3(0, 0.4, side * (_half + 0.25)), Vector3(_size + 1.0, 0.8, 0.5), Color(0.95, 0.95, 0.97), true)
		_box(Vector3(side * (_half + 0.25), 0.4, 0), Vector3(0.5, 0.8, _size + 1.0), Color(0.95, 0.95, 0.97), true)
	# Hindernisse (Felder darunter zählen nicht)
	var colors := [Color(0.95, 0.75, 0.3), Color(0.4, 0.75, 0.9), Color(0.9, 0.5, 0.7), Color(0.6, 0.85, 0.5), Color(0.98, 0.98, 0.98)]
	for i in OBSTACLES.size():
		var o: Array = OBSTACLES[i]
		_box(Vector3(o[0], o[4] / 2.0, o[1]), Vector3(o[2], o[4], o[3]), colors[i % colors.size()], true)
		for index in _tiles.size():
			var c := _tile_center(index)
			if absf(c.x - o[0]) < o[2] / 2.0 and absf(c.z - o[1]) < o[3] / 2.0:
				_tiles[index] = BLOCKED
	# Farbeimer als Deko außerhalb der Bande
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for i in 16:
		var angle := TAU * i / 16.0
		var pos := Vector3(cos(angle), 0, sin(angle)) * (_half + 3.0)
		var bucket := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.7
		mesh.bottom_radius = 0.6
		mesh.height = 1.2
		mesh.radial_segments = 12
		bucket.mesh = mesh
		var bmat := StandardMaterial3D.new()
		bmat.albedo_color = Color.from_hsv(rng.randf(), 0.6, 0.95)
		bucket.material_override = bmat
		bucket.position = pos + Vector3(0, -0.4, 0)
		_world.add_child(bucket)


func _box(center: Vector3, size: Vector3, color: Color, solid: bool) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.7
	mi.material_override = mat
	if not solid:
		mi.position = center
		_world.add_child(mi)
		return
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = center
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)


# --- Effekte und HUD ----------------------------------------------------------------------

func _burst(pos: Vector3, amount: int, color: Color) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false # erst am Zielort starten, sonst pufft es am Ursprung (Kartenmitte)
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = 0.8
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3(0, -16, 0)
	var mesh := SphereMesh.new()
	mesh.radius = 0.12
	mesh.height = 0.24
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = color
	mesh.material = mat
	p.mesh = mesh
	_effects.add_child(p)
	p.global_position = pos
	p.emitting = true
	_after(1.3, p.queue_free)


func _after(seconds: float, callback: Callable) -> void:
	var tween := create_tween()
	tween.tween_interval(seconds)
	tween.tween_callback(callback)


func _build_hud() -> void:
	_status_label = _make_label(26, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-300, 12)
	_status_label.custom_minimum_size = Vector2(600, 0)
	_hud.add_child(_status_label)

	_center_label = _make_label(40, Color(1, 0.85, 0.35))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-450, -150)
	_center_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_center_label)

	_bomb_label = _make_label(26, Color.WHITE)
	_bomb_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	_bomb_label.position = Vector2(-340, -100)
	_bomb_label.custom_minimum_size = Vector2(320, 0)
	_bomb_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud.add_child(_bomb_label)

	_hint_label = _make_label(20, Color(0.92, 0.92, 0.92))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-450, -40)
	_hint_label.custom_minimum_size = Vector2(900, 0)
	_hud.add_child(_hint_label)

	_score_label = RichTextLabel.new()
	_score_label.bbcode_enabled = true
	_score_label.fit_content = true
	_score_label.scroll_active = false
	_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_label.add_theme_font_size_override("normal_font_size", 22)
	_score_label.add_theme_constant_override("outline_size", 6)
	_score_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_score_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_score_label.position = Vector2(-316, 12)
	_score_label.custom_minimum_size = Vector2(300, 0)
	_hud.add_child(_score_label)


func _update_hud() -> void:
	_status_label.text = "Malerei-Arena   ·   %d s" % ceili(_time_left)
	# Live-Wertung (aus den lokal bekannten Feldern)
	var counts := _counts()
	var groups := range(counts.size())
	groups.sort_custom(func(a: int, b: int) -> bool: return counts[a] > counts[b])
	var own_group := _group_of(local_id())
	var lines: Array[String] = []
	for g: int in groups:
		var name := Teams.team_name(g) if is_team_mode() else get_player_name(players[g])
		var pct := 100.0 * counts[g] / maxf(1.0, _paintable)
		var mark := "▶ " if g == own_group else ""
		lines.append("[color=#%s]%s%s  %d %%[/color]" % [_group_colors[g].lightened(0.2).to_html(false),
				mark, name, roundi(pct)])
	_score_label.text = "[right]%s[/right]" % "\n".join(lines)
	if _avatars.local_avatar == null:
		_bomb_label.text = ""
	elif _bomb_cooldown > 0.0:
		var filled := roundi((1.0 - _bomb_cooldown / BOMB_COOLDOWN) * 10.0)
		_bomb_label.text = "Farbbombe  " + "▮".repeat(filled) + "▯".repeat(10 - filled)
	else:
		_bomb_label.text = "Farbbombe bereit!"
	if _own_extra > 0 and _avatars.local_avatar:
		_bomb_label.text += "\nExtra-Bomben: " + "●".repeat(_own_extra)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _done:
		_hint_label.text = "Klicken, um zu spielen"
	elif _time_left > GAME_TIME - 5.0:
		_hint_label.text = Keybinds.fill("Laufen = malen  ·  {primary}: Farbbombe  ·  Farbeimer einsammeln = Extra-Bombe  ·  in der Luft malst du nicht")
	else:
		_hint_label.text = ""


func _make_label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
