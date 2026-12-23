extends Minigame
## Heiße Kartoffel: Einer trägt eine glühende Kartoffel über dem Kopf. Berührt er jemanden,
## wandert sie weiter. Wer sie hält, wenn sie platzt, ist raus. Dann bekommt ein zufälliger
## Spieler eine neue, bis nur noch einer übrig ist. Nur solo, ab 5 Spielern.
## Wie lange die Lunte brennt, weiß nur der Server; die Kartoffel glüht und blinkt
## zum Ende hin immer schneller.
## Mutation „Doppelt heiß“: zwei Kartoffeln gleichzeitig (_spuds), solange mindestens SECOND_MIN Spieler
## übrig sind. Niemand trägt zwei; wer schon eine hat, kann keine zweite bekommen.

const Explosion := preload("res://core/explosion.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const RemoteMotionDebug := preload("res://core/remote_motion_debug.gd")

const FUSE_MIN := 13.0
const FUSE_MAX := 21.0
const PAUSE := 3.0
## Solange mehr als so viele mitspielen, geht es schneller, sonst warten die Ersten zu lange.
const CROWD := 8
const CROWD_FUSE := 0.6
const CROWD_PAUSE := 2.0
const PASS_DISTANCE := 2.0
## Direkt zurückgeben ist kurz gesperrt
const NO_RETURN := 2.0
const HOLDER_SPEED := 1.2
## Sprint (Shift): schneller, kostet Ausdauer. Leer -> erst ab SPRINT_MIN wieder sprinten.
const SPRINT_FACTOR := 1.45
const STAMINA_DRAIN := 38.0
const STAMINA_REGEN := 22.0
const STAMINA_DELAY := 0.6
const SPRINT_MIN := 30.0
const ARENA_RADIUS := 18.0
## Mutation „Doppelt heiß“
const TWO_POTATOES := "doppelt_heiss"
const SECOND_MIN := 4
## Die zweite Kartoffel kommt etwas später als die erste.
const SECOND_DELAY := 4.0


## Eine Kartoffel: oben, was der Server führt, unten die Anzeige.
class Spud:
	var holder := -1
	var last_giver := -1
	var pass_time := 0.0
	var fuse := 0.0
	var fuse_total := 1.0
	var pause := 0.0
	var heat := 0.0 # Glühen 0..1 (vom Server)
	var glowing := -1
	var node: Node3D
	var mat: StandardMaterial3D
	var fire: CPUParticles3D # Flammen am Träger (wandern mit der Kartoffel mit)
	var sound: AudioStreamPlayer3D # zischt schneller, je heißer die Kartoffel

var _alive: Array[int] = []
var _out_order: Array[int] = []
var _spuds: Array[Spud] = []
var _running := false
var _game_over := false
var _elapsed := 0.0
var _blast_view_until := 0 # ms: so lange bleibt die Kamera am Ort der eigenen Explosion
var _camera: ThirdPersonCamera
var _spectate_index := 0
var _status_label: Label
var _center_label: Label
var _warn_label: Label
var _hint_label: Label
var _feed: VBoxContainer
var _message_time := 0.0
var _sync_timer := 0.0
# Sprint (nur lokal; die Bewegung rechnet ohnehin jeder für seine eigene Figur)
var _stamina := 100.0
var _sprinting := false
var _exhausted := false
var _regen_wait := 0.0
var _stamina_bar: ProgressBar

@onready var _world: Node3D = $World
var _sync_debug: RemoteMotionDebug = null

@onready var _avatars: AvatarSync = $Avatars
@onready var _hud: Control = %Hud


# --- Lebenszyklus ------------------------------------------------------------------

func setup(p_players: Array[int], _p_teams: Array) -> void:
	_build_arena()
	_alive = p_players.duplicate()
	var positions: Array[Vector3] = []
	var facings: Array[float] = []
	for i in p_players.size():
		# Radius und Drehung so, dass bei keiner Spielerzahl jemand in einem Hindernis steht
		var angle := TAU * i / p_players.size() + 0.2
		var pos := Vector3(cos(angle) * 8.0, 0.05, sin(angle) * 8.0)
		positions.append(pos)
		facings.append(atan2(pos.x, pos.z))
	_avatars.spawn(p_players, positions, facings)
	# Netz-Sync: fremde Figuren über RemoteMotion (Standard Vorausrechnen, Spielleiter-Menü)
	_sync_debug = RemoteMotionDebug.new("hot_potato", self)
	add_child(_sync_debug)
	for id in p_players:
		var avatar := _avatars.get_avatar(id)
		if avatar and not avatar.is_local:
			avatar.remote_motion = RemoteMotion.new("hot_potato", 6.0)
			_sync_debug.track(id, avatar.remote_motion)
	var own := _avatars.local_avatar
	if own and own.bot:
		own.bot_brain = _bot_brain
	for k in 2 if has_mutation(TWO_POTATOES) else 1:
		var spud := Spud.new()
		_build_potato(spud)
		spud.sound = Sfx.attach_loop("zuendschnur", spud.node, -6.0, 6.0)
		spud.node.visible = false
		add_child(spud.node)
		spud.fire = _build_holder_fire()
		add_child(spud.fire)
		_spuds.append(spud)
	if not NetworkManager.is_dedicated_server():
		_camera = ThirdPersonCamera.new()
		_camera.collide_with_level = false
		_camera.distance = 9.0
		_camera.pitch = -0.6
		add_child(_camera)
		_camera.target = own if own else _avatars.get_avatar(p_players[0])
		if own:
			_camera.yaw = own.facing
		_camera.snap_to_target()
		_build_hud()


func start() -> void:
	_running = true
	if _avatars.local_avatar:
		_avatars.local_avatar.controls_enabled = true
		if can_capture_mouse():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_server():
		for k in _spuds.size():
			_spuds[k].pause = 1.0 + k * SECOND_DELAY


func on_player_left(id: int) -> void:
	if _alive.has(id):
		_alive.erase(id)
		_out_order.append(id)
	rpc_clients(&"_rpc_player_left", id)
	_on_player_left(id)
	var k := _spud_of(id)
	if k >= 0:
		_spuds[k].pause = PAUSE
		_set_holder(k, -1, -1)
	_drop_second()
	_check_end()


func force_finish() -> void:
	_end_game()


func _process(delta: float) -> void:
	if _running:
		_elapsed += delta
	if is_server() and _running and not _game_over:
		_server_tick(delta)
	for spud in _spuds:
		_update_potato(spud, delta)
	_update_sprint(delta)
	if _camera:
		_update_camera()
		_update_hud(delta)


# --- Server-Logik ------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	for k in _spuds.size():
		if _game_over:
			return
		_server_spud(k, delta)
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = 0.2
		for k in _spuds.size():
			if _spuds[k].holder >= 0:
				rpc_clients(&"_rpc_heat", k, _spuds[k].heat)


func _server_spud(k: int, delta: float) -> void:
	var spud := _spuds[k]
	if spud.holder < 0:
		spud.pause -= delta
		if spud.pause <= 0.0 and _alive.size() > 1 and (k == 0 or _alive.size() >= SECOND_MIN):
			# Neue Kartoffel für einen zufälligen Spieler; kürzere Lunte, je weniger übrig sind
			spud.fuse_total = randf_range(FUSE_MIN, FUSE_MAX) * lerpf(0.75, 1.0, clampf(_alive.size() / 8.0, 0.0, 1.0))
			if _alive.size() > CROWD:
				spud.fuse_total *= CROWD_FUSE
			spud.fuse = spud.fuse_total
			var free: Array[int] = _alive.filter(func(id: int) -> bool: return _spud_of(id) < 0)
			_set_holder(k, free.pick_random(), -1)
			_drop_second() # sind nur noch zwei da und einer trägt schon eine
		return
	spud.fuse -= delta
	spud.pass_time += delta
	# Weitergeben bei Berührung
	var holder := _avatars.get_avatar(spud.holder)
	if holder and spud.pass_time > 0.25:
		var best := -1
		var best_d := PASS_DISTANCE
		for id in _alive:
			if _spud_of(id) >= 0 or (id == spud.last_giver and spud.pass_time < NO_RETURN):
				continue
			var other := _avatars.get_avatar(id)
			if other == null:
				continue
			var d := _touch_position(spud.holder).distance_to(_touch_position(id))
			if d < best_d:
				best_d = d
				best = id
		if best >= 0:
			_set_holder(k, best, spud.holder)
	spud.heat = clampf(1.0 - spud.fuse / spud.fuse_total, 0.0, 1.0)
	if spud.fuse <= 0.0:
		var victim := spud.holder
		_alive.erase(victim)
		_out_order.append(victim)
		NetworkManager.log_info("Heiße Kartoffel: %s ist raus (%.1f s)" % [get_player_name(victim), _elapsed])
		spud.pause = CROWD_PAUSE if _alive.size() > CROWD else PAUSE
		_on_exploded(k, victim)
		rpc_clients(&"_rpc_exploded", k, victim)
		_drop_second()
		_check_end()


## Kartoffel, die dieser Spieler gerade trägt, oder -1.
func _spud_of(id: int) -> int:
	for k in _spuds.size():
		if _spuds[k].holder >= 0 and _spuds[k].holder == id:
			return k
	return -1


## Tragen die letzten beiden je eine Kartoffel, könnte keiner mehr weitergeben: Die zweite verpufft.
func _drop_second() -> void:
	if _spuds.size() > 1 and _alive.size() <= 2 and _spuds[0].holder >= 0 and _spuds[1].holder >= 0:
		_set_holder(1, -1, -1)


## Position für die Berührungsprüfung des Servers: gepuffert wie angezeigt (bisher) oder,
## mit „Server misst roh“ im Netz-Sync-Menü, die neueste gemeldete.
func _touch_position(id: int) -> Vector3:
	if RemoteMotion.settings_for("hot_potato").get("raw_server", false):
		return _avatars.get_raw_position(id)
	return _avatars.get_avatar(id).global_position


func _set_holder(k: int, id: int, giver: int) -> void:
	_spuds[k].last_giver = giver
	_spuds[k].pass_time = 0.0
	_on_holder(k, id, giver)
	rpc_clients(&"_rpc_holder", k, id, giver)


func _check_end() -> void:
	if _game_over or not is_server():
		return
	if _alive.size() <= 1:
		_end_game()


func _end_game() -> void:
	if _game_over or not is_server():
		return
	# Wer später rausflog, ist besser; der Letzte gewinnt
	var score := {}
	for i in _out_order.size():
		score[_out_order[i]] = i
	for id in _alive:
		score[id] = 1000
	for id in players:
		if not score.has(id):
			score[id] = -1
	_on_game_over(_alive.duplicate())
	rpc_clients(&"_rpc_game_over", _alive)
	finish(make_ranking(score))


# --- Ereignisse ------------------------------------------------------------------------

@rpc("authority", "call_remote", "reliable")
func _rpc_holder(k: int, id: int, giver: int) -> void:
	_on_holder(k, id, giver)


@rpc("authority", "call_remote", "unreliable_ordered")
func _rpc_heat(k: int, heat: float) -> void:
	_spuds[k].heat = heat


@rpc("authority", "call_remote", "reliable")
func _rpc_exploded(k: int, id: int) -> void:
	_on_exploded(k, id)


@rpc("authority", "call_remote", "reliable")
func _rpc_player_left(id: int) -> void:
	_on_player_left(id)


@rpc("authority", "call_remote", "reliable")
func _rpc_game_over(winners: Array) -> void:
	var typed: Array[int] = []
	typed.assign(winners)
	_on_game_over(typed)


func _on_holder(k: int, id: int, giver: int) -> void:
	var spud := _spuds[k]
	spud.holder = id
	if giver < 0:
		spud.heat = 0.0
	if id < 0:
		spud.node.visible = false
		spud.fire.emitting = false
		return
	spud.node.visible = true
	spud.node.scale = Vector3.ONE * 0.4
	spud.node.create_tween().tween_property(spud.node, "scale", Vector3.ONE, 0.25) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if giver >= 0:
		_add_feed("%s → %s" % [get_player_name(giver), get_player_name(id)])
	else:
		_add_feed("%s hat %s Kartoffel!" % [get_player_name(id), "die" if _spuds.size() == 1 else "eine"])
	if id == local_id():
		_show_message("Du hast %s Kartoffel!" % ("die" if _spuds.size() == 1 else "eine"), 1.2)
		if _camera:
			_camera.kick(0.35, 4.0)


func _on_exploded(k: int, id: int) -> void:
	_spuds[k].holder = -1
	_spuds[k].node.visible = false
	_alive.erase(id)
	var avatar := _avatars.get_avatar(id)
	_add_feed("BUMM! %s ist raus" % get_player_name(id))
	if avatar:
		if _camera:
			Explosion.spawn(_world, avatar.global_position + Vector3(0, 1.2, 0))
			if _camera.target and _camera.target.global_position.distance_to(avatar.global_position) < 8.0:
				_camera.kick(0.8, 8.0)
			avatar.character.burst(_world)
		avatar.hide_model = true
		if avatar.is_local:
			avatar.controls_enabled = false
			_blast_view_until = Time.get_ticks_msec() + 3500
			_show_message("BUMM! Du bist raus.", 3.0)


func _on_player_left(id: int) -> void:
	_alive.erase(id)
	if _sync_debug:
		_sync_debug.untrack(id)
	_avatars.remove(id)


func _on_game_over(winners: Array[int]) -> void:
	_running = false
	_game_over = true
	for spud in _spuds:
		spud.node.visible = false
	for avatar: PlayerAvatar in _avatars.avatars.values():
		avatar.controls_enabled = false
	for id in winners:
		var avatar := _avatars.get_avatar(id)
		if avatar:
			avatar.forced_anim = "cheer"
	if _center_label:
		_message_time = 99.0
		_center_label.text = ("%s gewinnt!" % get_player_name(winners[0])) if not winners.is_empty() else "Niemand übrig!"


# --- Sprint ---------------------------------------------------------------------------

func _update_sprint(delta: float) -> void:
	var own := _avatars.local_avatar
	if own == null:
		return
	var moving := Vector2(own.velocity.x, own.velocity.z).length() > 1.0
	var wants := false
	if own.controls_enabled and _running:
		if own.bot:
			wants = _bot_wants_sprint(own)
		elif not GameManager.local_menu_open:
			wants = Input.is_action_pressed("dash")
	if _exhausted and _stamina >= SPRINT_MIN:
		_exhausted = false
	_sprinting = wants and moving and not _exhausted and _stamina > 0.0
	if _sprinting:
		_stamina = maxf(0.0, _stamina - STAMINA_DRAIN * delta)
		_regen_wait = STAMINA_DELAY
		if _stamina <= 0.0:
			_exhausted = true
	else:
		_regen_wait -= delta
		if _regen_wait <= 0.0:
			_stamina = minf(100.0, _stamina + STAMINA_REGEN * delta)
	var factor := HOLDER_SPEED if _spud_of(own.player_id) >= 0 else 1.0
	own.speed_factor = factor * (SPRINT_FACTOR if _sprinting else 1.0)
	if _stamina_bar:
		_stamina_bar.value = _stamina
		_stamina_bar.visible = _alive.has(own.player_id) and not _game_over
		_stamina_bar.modulate = Color(1, 0.45, 0.35) if _exhausted else Color.WHITE


## Träger, der einer Stelle am nächsten ist (null = gerade keiner).
func _nearest_holder(pos: Vector3) -> PlayerAvatar:
	var best: PlayerAvatar = null
	for spud in _spuds:
		var avatar := _avatars.get_avatar(spud.holder)
		if avatar and (best == null or avatar.global_position.distance_to(pos) < best.global_position.distance_to(pos)):
			best = avatar
	return best


## Bot sprintet, wenn der Träger nah ist (Flucht) bzw. als Träger beim Jagen.
func _bot_wants_sprint(own: PlayerAvatar) -> bool:
	if _stamina < 25.0 and not _sprinting:
		return false
	if _spud_of(own.player_id) >= 0:
		return true
	var holder := _nearest_holder(own.global_position)
	return holder != null and holder.global_position.distance_to(own.global_position) < 6.0


# --- Kartoffel ------------------------------------------------------------------------

func _build_potato(spud: Spud) -> void:
	var root := Node3D.new()
	var body := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.32
	sphere.height = 0.5
	sphere.radial_segments = 12
	sphere.rings = 6
	body.mesh = sphere
	body.scale = Vector3(1.2, 1.0, 0.95)
	spud.mat = StandardMaterial3D.new()
	spud.mat.albedo_color = Color(0.72, 0.5, 0.28)
	spud.mat.roughness = 0.85
	spud.mat.emission_enabled = true
	spud.mat.emission = Color(1.0, 0.3, 0.05)
	body.material_override = spud.mat
	root.add_child(body)
	# Ein paar dunkle "Augen" der Kartoffel
	for p in [Vector3(0.2, 0.1, 0.22), Vector3(-0.18, 0.05, 0.24), Vector3(0.05, -0.12, 0.27)]:
		var eye := MeshInstance3D.new()
		var em := SphereMesh.new()
		em.radius = 0.04
		em.height = 0.08
		eye.mesh = em
		eye.position = p
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.35, 0.22, 0.12)
		eye.material_override = m
		root.add_child(eye)
	# Dampf
	var steam := CPUParticles3D.new()
	steam.amount = 14
	steam.lifetime = 0.9
	steam.direction = Vector3.UP
	steam.spread = 25.0
	steam.initial_velocity_min = 0.8
	steam.initial_velocity_max = 1.6
	steam.gravity = Vector3(0, 0.5, 0)
	steam.position.y = 0.25
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.5))
	curve.add_point(Vector2(1, 1.6))
	steam.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	steam.color_ramp = ramp
	var puff := SphereMesh.new()
	puff.radius = 0.1
	puff.height = 0.2
	puff.radial_segments = 6
	puff.rings = 3
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.vertex_color_use_as_albedo = true
	puff.material = pm
	steam.mesh = puff
	root.add_child(steam)
	var light := OmniLight3D.new()
	light.name = "Light"
	light.light_color = Color(1, 0.45, 0.15)
	light.omni_range = 4.0
	root.add_child(light)
	spud.node = root


func _update_potato(spud: Spud, delta: float) -> void:
	# Träger brennt und blinkt orange (vorheriger Träger wieder normal)
	if spud.glowing != spud.holder or not spud.node.visible:
		var old := _avatars.get_avatar(spud.glowing)
		# Hat er inzwischen die andere Kartoffel, leuchtet er weiter
		if old and _spud_of(spud.glowing) < 0:
			old.character.set_glow(Color.BLACK, 0.0)
		spud.glowing = spud.holder if spud.node.visible else -1
	if not spud.node.visible:
		if spud.fire:
			spud.fire.emitting = false
		return
	var holder := _avatars.get_avatar(spud.holder)
	if holder:
		var target := holder.global_position + Vector3(0, 2.35, 0)
		spud.node.global_position = spud.node.global_position.lerp(target, 1.0 - exp(-25.0 * delta))
	# Blinken: Takt wird mit der Hitze schneller
	var t := Time.get_ticks_msec() / 1000.0
	var freq := lerpf(1.0, 9.0, spud.heat * spud.heat)
	var blink := 0.5 + 0.5 * sin(t * TAU * freq)
	spud.mat.emission_energy_multiplier = lerpf(0.2, 3.0, spud.heat) * lerpf(0.5, 1.0, blink)
	spud.mat.albedo_color = Color(0.72, 0.5, 0.28).lerp(Color(1, 0.35, 0.1), spud.heat)
	(spud.node.get_node("Light") as OmniLight3D).light_energy = spud.heat * 2.5 * blink
	spud.node.rotation.y += delta * 2.0
	if spud.sound:
		spud.sound.pitch_scale = lerpf(0.85, 1.5, spud.heat)
	if holder:
		holder.character.set_glow(Color(1.0, 0.45, 0.1), lerpf(0.25, 1.4, spud.heat) * (0.35 + 0.65 * blink))
		spud.fire.global_position = holder.global_position + Vector3(0, 0.9, 0)
		spud.fire.emitting = not holder.hide_model
	var wobble := 1.0 + spud.heat * 0.12 * sin(t * 30.0)
	spud.node.scale = spud.node.scale.lerp(Vector3.ONE * wobble, 0.3)


## Flammen, die vom Träger aufsteigen (Weltkoordinaten: ziehen beim Laufen eine Spur).
func _build_holder_fire() -> CPUParticles3D:
	var fire := CPUParticles3D.new()
	fire.amount = 36
	fire.lifetime = 0.6
	fire.local_coords = false
	fire.emitting = false
	fire.direction = Vector3.UP
	fire.spread = 20.0
	fire.initial_velocity_min = 1.2
	fire.initial_velocity_max = 2.4
	fire.gravity = Vector3(0, 2, 0)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	fire.emission_box_extents = Vector3(0.3, 0.6, 0.2)
	var curve := Curve.new()
	curve.add_point(Vector2(0, 1.0))
	curve.add_point(Vector2(1, 0.1))
	fire.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color(1, 0.95, 0.5), Color(1, 0.45, 0.08), Color(0.5, 0.12, 0.05, 0.0)])
	fire.color_ramp = ramp
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.18
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(2.2, 2.2, 2.2)
	mesh.material = mat
	fire.mesh = mesh
	return fire


# --- Grillplatz -------------------------------------------------------------------------

func _build_arena() -> void:
	var G := SurfaceMaterial.Kind
	_static_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80), SurfaceMaterial.make(Color(0.45, 0.66, 0.3), G.GRASS))
	# Runder Sandplatz
	var sand := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = ARENA_RADIUS
	disc.bottom_radius = ARENA_RADIUS
	disc.height = 0.04
	disc.radial_segments = 48
	sand.mesh = disc
	sand.position.y = 0.0
	sand.material_override = SurfaceMaterial.make(Color(0.78, 0.68, 0.48), G.DIRT)
	_world.add_child(sand)
	# Zaun aus Pfählen ringsum (Kollision als Ring aus Boxen)
	var wood := SurfaceMaterial.make(Color(0.6, 0.42, 0.26), G.WOOD)
	var segments := 48
	for i in segments:
		var a := TAU * i / segments
		var p := Vector3(cos(a), 0, sin(a)) * (ARENA_RADIUS + 0.4)
		var post := _static_box(p + Vector3(0, 0.6, 0), Vector3(0.25, 1.2, 0.25), wood)
		var rail := _static_box(p + Vector3(0, 0.8, 0), Vector3(0.12, 0.14, TAU * (ARENA_RADIUS + 0.4) / segments + 0.1), wood)
		rail.rotation.y = -a
		post.rotation.y = -a
		# Unsichtbare höhere Wand, damit niemand drüberspringt
		var wall := StaticBody3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.4, 4.0, TAU * (ARENA_RADIUS + 0.4) / segments + 0.2)
		var col := CollisionShape3D.new()
		col.shape = shape
		wall.add_child(col)
		wall.position = p + Vector3(0, 2.0, 0)
		wall.rotation.y = -a
		_world.add_child(wall)
	# Lagerfeuer in der Mitte (Hindernis)
	var stone := SurfaceMaterial.make(Color(0.5, 0.5, 0.52), G.STONE)
	for i in 10:
		var a := TAU * i / 10.0
		_static_box(Vector3(cos(a) * 1.3, 0.2, sin(a) * 1.3), Vector3(0.5, 0.4, 0.5), stone).rotation.y = a
	var fire := CPUParticles3D.new()
	fire.amount = 40
	fire.lifetime = 0.8
	fire.direction = Vector3.UP
	fire.spread = 15.0
	fire.initial_velocity_min = 1.5
	fire.initial_velocity_max = 3.0
	fire.gravity = Vector3(0, 1, 0)
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = 0.5
	var fcurve := Curve.new()
	fcurve.add_point(Vector2(0, 1.0))
	fcurve.add_point(Vector2(1, 0.1))
	fire.scale_amount_curve = fcurve
	var framp := Gradient.new()
	framp.colors = PackedColorArray([Color(1, 0.9, 0.4), Color(1, 0.35, 0.05), Color(0.3, 0.1, 0.05, 0.0)])
	fire.color_ramp = framp
	var fm := BoxMesh.new()
	fm.size = Vector3.ONE * 0.3
	var fmat := StandardMaterial3D.new()
	fmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fmat.vertex_color_use_as_albedo = true
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fmat.albedo_color = Color(2.2, 2.2, 2.2)
	fm.material = fmat
	fire.mesh = fm
	fire.position.y = 0.3
	_world.add_child(fire)
	var block := StaticBody3D.new()
	var bshape := CylinderShape3D.new()
	bshape.radius = 1.4
	bshape.height = 3.0
	var bcol := CollisionShape3D.new()
	bcol.shape = bshape
	block.add_child(bcol)
	block.position.y = 1.5
	_world.add_child(block)
	var fire_light := OmniLight3D.new()
	fire_light.light_color = Color(1, 0.55, 0.2)
	fire_light.light_energy = 2.0
	fire_light.omni_range = 9.0
	fire_light.position.y = 1.2
	_world.add_child(fire_light)
	# Hindernisse: Baumstämme, Zelte, Holzstapel, Felsen, Kistenstapel (feste Lage)
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	for i in 6:
		var a := TAU * i / 6.0 + 0.5
		var log_body := _static_box(Vector3(cos(a), 0, sin(a)) * 5.2 + Vector3(0, 0.3, 0), Vector3(2.4, 0.6, 0.6), wood)
		log_body.rotation.y = -a + PI / 2.0
	var tent_colors := [Color(0.85, 0.35, 0.25), Color(0.3, 0.55, 0.75), Color(0.9, 0.75, 0.3)]
	for i in 3:
		var a := TAU * i / 3.0 + 0.2
		_tent(Vector3(cos(a), 0, sin(a)) * 13.5, -a + PI / 2.0, tent_colors[i])
	for i in 3:
		var a := TAU * i / 3.0 + 1.25
		_woodpile(Vector3(cos(a), 0, sin(a)) * 9.5, -a)
	var crate := SurfaceMaterial.make(Color(0.68, 0.5, 0.3), G.WOOD)
	for i in 4:
		var a := TAU * i / 4.0 + 0.75
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(14.0, 15.5)
		_static_box(p + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, 1.0), crate).rotation.y = rng.randf() * TAU
		_static_box(p + Vector3(1.05, 0.5, 0.2), Vector3(1.0, 1.0, 1.0), crate).rotation.y = rng.randf() * TAU
		_static_box(p + Vector3(0.5, 1.45, 0.1), Vector3(0.9, 0.9, 0.9), crate).rotation.y = rng.randf() * TAU
	for i in 5:
		var a := TAU * i / 5.0 + 0.95
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(6.5, 15.0)
		for k in 3:
			var size := rng.randf_range(0.6, 1.2)
			_static_box(p + Vector3(rng.randf_range(-0.7, 0.7), size / 2.0, rng.randf_range(-0.7, 0.7)),
					Vector3(size, size, size * 1.1), stone).rotation = Vector3(0, rng.randf() * TAU, 0)
	# Bäume außen
	var leaves := SurfaceMaterial.make(Color(0.3, 0.55, 0.26), G.FOLIAGE)
	for i in 14:
		var a := TAU * i / 14.0 + rng.randf() * 0.2
		var p := Vector3(cos(a), 0, sin(a)) * rng.randf_range(22.0, 30.0)
		_static_box(p + Vector3(0, 1.3, 0), Vector3(0.5, 2.6, 0.5), wood)
		var crown := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(2.6, 2.2, 2.6)
		crown.mesh = cm
		crown.position = p + Vector3(0, 3.4, 0)
		crown.material_override = leaves
		_world.add_child(crown)


## Zelt: Dach aus zwei schrägen Platten, Kollision als Block.
func _tent(pos: Vector3, yaw: float, color: Color) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	_world.add_child(root)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	for side in [-1.0, 1.0]:
		var panel := MeshInstance3D.new()
		var m := BoxMesh.new()
		m.size = Vector3(0.08, 2.4, 3.2)
		panel.mesh = m
		panel.position = Vector3(side * 0.75, 0.95, 0)
		panel.rotation.z = side * 0.62
		panel.material_override = mat
		root.add_child(panel)
	var door := MeshInstance3D.new()
	var dm := BoxMesh.new()
	dm.size = Vector3(0.7, 1.0, 0.05)
	door.mesh = dm
	door.position = Vector3(0, 0.5, 1.58)
	var dmat := StandardMaterial3D.new()
	dmat.albedo_color = color.darkened(0.55)
	door.material_override = dmat
	root.add_child(door)
	var body := StaticBody3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.6, 2.0, 3.2)
	var col := CollisionShape3D.new()
	col.shape = shape
	col.position.y = 1.0
	body.add_child(col)
	root.add_child(body)


## Holzstapel: gestapelte Scheite.
func _woodpile(pos: Vector3, yaw: float) -> void:
	var wood := SurfaceMaterial.make(Color(0.55, 0.36, 0.2), SurfaceMaterial.Kind.WOOD)
	for row in 3:
		for k in 4 - row:
			var log_mesh := _static_box(Vector3.ZERO, Vector3(0.32, 0.32, 2.0), wood)
			var local := Vector3((k - (3 - row) / 2.0) * 0.36, 0.16 + row * 0.3, 0)
			log_mesh.position = pos + local.rotated(Vector3.UP, yaw)
			log_mesh.rotation.y = yaw


func _static_box(center: Vector3, size: Vector3, mat: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.position = center
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	body.add_child(mi)
	var shape := BoxShape3D.new()
	shape.size = size
	var col := CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	_world.add_child(body)
	return body


# --- Kamera, Bot, HUD ------------------------------------------------------------------

func _update_camera() -> void:
	var own := _avatars.local_avatar
	if own:
		own.camera_yaw = _camera.yaw
	if own and _alive.has(own.player_id) or _alive.is_empty():
		return
	if Time.get_ticks_msec() < _blast_view_until:
		return # erst die eigene Explosion zu Ende sehen, dann anderen zuschauen
	if Input.is_action_just_pressed("spectate_next"):
		_spectate_index += 1
	elif Input.is_action_just_pressed("spectate_prev"):
		_spectate_index -= 1
	var target := _avatars.get_avatar(_alive[posmod(_spectate_index, _alive.size())])
	show_spectating(_alive[posmod(_spectate_index, _alive.size())])
	if target and _camera.target != target:
		_camera.target = target


## Testbot: Mit Kartoffel zum Nächsten rennen, sonst vor dem Träger weglaufen.
func _bot_brain(pos: Vector3) -> Vector2:
	var own := _avatars.local_avatar
	if _spud_of(own.player_id) >= 0:
		var best: PlayerAvatar = null
		var best_d := INF
		for id in _alive:
			if _spud_of(id) >= 0:
				continue
			var other := _avatars.get_avatar(id)
			if other and other.global_position.distance_to(pos) < best_d:
				best_d = other.global_position.distance_to(pos)
				best = other
		if best:
			return Vector2(best.global_position.x - pos.x, best.global_position.z - pos.z).normalized()
		return Vector2.ZERO
	var holder := _nearest_holder(pos)
	if holder == null:
		return Vector2(-pos.x, -pos.z).normalized() * 0.3 if Vector2(pos.x, pos.z).length() > 7.0 else Vector2.ZERO
	var away := Vector2(pos.x - holder.global_position.x, pos.z - holder.global_position.z)
	# Weg vom Träger, aber nicht in den Zaun: zur Mitte hin abknicken
	var to_center := Vector2(-pos.x, -pos.z)
	var dir := away.normalized()
	if to_center.length() > ARENA_RADIUS - 3.0:
		dir = (dir + to_center.normalized() * 1.2).normalized()
	return dir


func _show_message(text: String, seconds: float) -> void:
	if _center_label:
		_center_label.text = text
		_message_time = seconds


func _update_hud(delta: float) -> void:
	_message_time -= delta
	if _message_time <= 0.0 and not _game_over:
		_center_label.text = ""
	if not _game_over:
		var holders: Array[String] = []
		for spud in _spuds:
			if spud.holder >= 0:
				holders.append(get_player_name(spud.holder))
		var holder_text := "Gleich kommt eine neue Kartoffel …"
		if holders.size() == 1:
			holder_text = "%s hat %s Kartoffel" % [holders[0], "die" if _spuds.size() == 1 else "eine"]
		elif holders.size() == 2:
			holder_text = "Kartoffeln: %s + %s" % holders
		_status_label.text = "Noch %d%s  ·  %s" % [_alive.size(), "" if _spuds.size() > 1 else " im Spiel", holder_text]
	var own_spud := _spud_of(local_id())
	_warn_label.visible = own_spud >= 0 and not _game_over
	if _warn_label.visible:
		_warn_label.modulate.a = 0.6 + 0.4 * sin(Time.get_ticks_msec() / 1000.0 * TAU * lerpf(1.5, 6.0, _spuds[own_spud].heat))
	if _avatars.local_avatar and not _alive.has(local_id()) and not _game_over:
		_hint_label.text = Keybinds.fill("{spectate_prev}/{spectate_next}: anderen zuschauen")
	elif _elapsed < 10.0:
		_hint_label.text = Keybinds.fill("{move} laufen · {dash} sprinten (Ausdauer) · {jump} springen · Kartoffel weitergeben: jemanden berühren")
	else:
		_hint_label.text = ""


func _build_hud() -> void:
	_status_label = _label(28, Color.WHITE)
	_status_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_status_label.position = Vector2(-370, 16)
	_status_label.custom_minimum_size = Vector2(740, 0)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hud.add_child(_status_label)
	_center_label = _label(52, Color(1, 0.85, 0.4))
	_center_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_center_label.position = Vector2(-500, -170)
	_center_label.custom_minimum_size = Vector2(1000, 0)
	_hud.add_child(_center_label)
	_warn_label = _label(34, Color(1, 0.35, 0.2))
	_warn_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_warn_label.position = Vector2(-500, -150)
	_warn_label.custom_minimum_size = Vector2(1000, 0)
	_warn_label.text = "Du hast %s Kartoffel – berühr jemanden!" % ("die" if _spuds.size() == 1 else "eine")
	_warn_label.visible = false
	_hud.add_child(_warn_label)
	_hint_label = _label(20, Color(1, 1, 1, 0.9))
	_hint_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_hint_label.position = Vector2(-600, -40)
	_hint_label.custom_minimum_size = Vector2(1200, 0)
	_hud.add_child(_hint_label)
	_stamina_bar = ProgressBar.new()
	_stamina_bar.show_percentage = false
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_stamina_bar.position = Vector2(-150, -78)
	_stamina_bar.custom_minimum_size = Vector2(300, 14)
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(1.0, 0.75, 0.2)
	fill.set_corner_radius_all(5)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0, 0, 0, 0.5)
	back.set_corner_radius_all(5)
	_stamina_bar.add_theme_stylebox_override("fill", fill)
	_stamina_bar.add_theme_stylebox_override("background", back)
	_hud.add_child(_stamina_bar)
	_feed = VBoxContainer.new()
	_feed.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	_feed.position = Vector2(-420, 60)
	_feed.custom_minimum_size = Vector2(400, 0)
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_feed)


func _add_feed(text: String) -> void:
	if _feed == null:
		return
	var label := _label(20, Color(1, 0.85, 0.6))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.text = text
	_feed.add_child(label)
	while _feed.get_child_count() > 5:
		_feed.get_child(0).free()
	var tween := label.create_tween()
	tween.tween_interval(4.0)
	tween.tween_property(label, "modulate:a", 0.0, 1.0)
	tween.tween_callback(label.queue_free)


func _label(font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_constant_override("outline_size", 7)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
