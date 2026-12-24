extends Control
## Siegerehrung am Ende einer Partie: Der Sieger sitzt mit Krone auf einem Thron
## in der Mitte, darüber steht sein Name. Die anderen Spieler stehen jubelnd daneben
## und erscheinen unten mit ihren Punkten. Bei Gleichstand gibt es mehrere Throne.
## Der Spielleiter kann nach LOBBY_DELAY Sekunden eine neue Lobby öffnen.

const PlayerColors := preload("res://core/player_colors.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const ArmchairScene := preload("res://core/props/armchair.tscn")
const TitleFont := preload("res://assets/fonts/title_font.tres")

## Erst nach dieser Zeit darf der Spielleiter die neue Lobby öffnen (wie auf dem Server).
const LOBBY_DELAY := 5.0

const GOLD := Color(0.95, 0.72, 0.18)
const VELVET := Color(0.62, 0.08, 0.14)

var _started_msec := Time.get_ticks_msec()
var _camera: Camera3D
var _lobby_button: Button
var _wait_label: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var winners: Array = []
	var others: Array = []
	var best: int = GameManager.standings[0]["total"] if not GameManager.standings.is_empty() else 0
	for s: Dictionary in GameManager.standings:
		(winners if s["total"] == best else others).append(s)
	_build_stage(winners, others)
	_build_header(winners, best)
	_build_others(others)
	_build_footer()
	Sfx.play("jubel", -4.0, 0.0, self)


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# Langsame Kamerabewegung
	_camera.position = Vector3(sin(t * 0.25) * 0.6, 2.5 + sin(t * 0.4) * 0.1, -6.8)
	_camera.look_at(Vector3(0, 1.5, 0))
	var left := LOBBY_DELAY - (Time.get_ticks_msec() - _started_msec) / 1000.0
	var leader := NetworkManager.is_local_leader()
	_lobby_button.visible = leader
	_lobby_button.disabled = left > 0.0
	_lobby_button.text = "Neue Lobby öffnen" if left <= 0.0 else tr("Neue Lobby öffnen (%d)") % ceili(left)
	_wait_label.visible = not leader
	_wait_label.text = tr("Warte auf %s, der eine neue Lobby öffnet …") % \
			NetworkManager.get_player_name(NetworkManager.get_leader_id())


# --- 3D-Bühne ------------------------------------------------------------------

func _build_stage(winners: Array, others: Array) -> void:
	# In echter Bildschirmauflösung rendern (siehe NativeViewport)
	var container := NativeViewport.new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(container)
	var viewport := container.viewport
	viewport.own_world_3d = true
	var stage := Node3D.new()
	viewport.add_child(stage)

	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.07, 0.04, 0.13)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.4, 0.55)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	stage.add_child(world_env)

	var spot := SpotLight3D.new()
	spot.position = Vector3(0, 7, -3)
	spot.light_energy = 6.0
	spot.spot_range = 14.0
	spot.spot_angle = 28.0
	spot.light_color = Color(1, 0.93, 0.8)
	spot.shadow_enabled = true
	spot.shadow_bias = 0.15
	spot.shadow_normal_bias = 2.0
	stage.add_child(spot)
	spot.look_at(Vector3(0, 0.8, 0))
	for side in [-1.0, 1.0]:
		var omni := OmniLight3D.new()
		omni.position = Vector3(side * 4.0, 2.5, -1.5)
		omni.omni_range = 7.0
		omni.light_energy = 1.4
		omni.light_color = Color(0.9, 0.4, 1.0) if side < 0 else Color(0.3, 0.7, 1.0)
		stage.add_child(omni)

	# Strahlenkranz in der Farbe des Siegers
	var burst := MeshInstance3D.new()
	var quad := QuadMesh.new()
	quad.size = Vector2(17, 17)
	burst.mesh = quad
	var burst_material := ShaderMaterial.new()
	burst_material.shader = preload("res://core/shaders/sunburst.gdshader")
	burst_material.set_shader_parameter(&"tint", PlayerColors.get_color(winners[0]["color"]).lerp(GOLD, 0.45) if winners.size() == 1 else GOLD)
	burst.material_override = burst_material
	burst.position = Vector3(0, 2.2, 5.0)
	burst.rotation.y = PI
	stage.add_child(burst)

	# Boden, roter Teppich und Podest
	_add_cylinder(stage, 14.0, 0.1, Vector3(0, -0.05, 0), Color(0.16, 0.1, 0.24))
	_add_box(stage, Vector3(1.6, 0.04, 8), Vector3(0, 0.02, -4.5), VELVET)
	var width := 2.2 * (winners.size() - 1)
	_add_box(stage, Vector3(width + 3.4, 0.25, 3.0), Vector3(0, 0.125, 0.2), Color(0.5, 0.45, 0.55))
	_add_box(stage, Vector3(width + 2.6, 0.25, 2.4), Vector3(0, 0.375, 0.3), Color(0.62, 0.56, 0.66))

	for i in winners.size():
		_add_throne(stage, winners[i], Vector3(-width / 2.0 + i * 2.2, 0.5, 0.4))

	# Die anderen stehen links und rechts gestaffelt (jede Reihe weiter außen und etwas
	# weiter hinten), damit sich von der Kamera aus niemand verdeckt.
	for i in others.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		var row := i / 2
		var pos := Vector3(side * (2.3 + width / 2.0 + row * 1.0), 0, 0.2 + row * 1.0)
		var character := _make_character(others[i])
		character.position = pos
		character.rotation.y = atan2(pos.x, pos.z + 6.0) # schaut Richtung Kamera
		character.anim = "cheer"
		stage.add_child(character)

	_add_confetti(stage, width)

	_camera = Camera3D.new()
	_camera.fov = 55.0
	stage.add_child(_camera)
	_camera.position = Vector3(0, 2.5, -6.8)
	_camera.look_at(Vector3(0, 1.5, 0))
	_camera.current = true


func _add_throne(stage: Node3D, entry: Dictionary, pos: Vector3) -> void:
	var throne: Armchair = ArmchairScene.instantiate()
	throne.position = pos
	throne.scale = Vector3.ONE * 1.2
	stage.add_child(throne)
	throne.set_colors(GOLD, VELVET)
	# Hohe Rückenlehne mit Samt-Einlage und goldenen Kugeln
	_add_box(throne, Vector3(1.1, 1.9, 0.14), Vector3(0, 1.3, 0.44), GOLD)
	_add_box(throne, Vector3(0.74, 1.35, 0.04), Vector3(0, 1.3, 0.36), VELVET)
	for x in [-0.5, 0.0, 0.5]:
		_add_sphere(throne, 0.11 if x != 0.0 else 0.16, Vector3(x, 2.3 + (0.08 if x == 0.0 else 0.0), 0.44), GOLD)

	var character := _make_character(entry)
	character.position = Armchair.SIT_OFFSET
	character.anim = "sit"
	character.set_name_visible(false)
	throne.add_child(character)
	character.set_cosmetics(entry.get("cosmetics", {}), true)
	_add_crown(character.get_node("Model/Head"))


## Goldene Krone mit Zacken und roten Steinen, sitzt auf dem Kopf.
func _add_crown(head: Node3D) -> void:
	var crown := Node3D.new()
	crown.position = Vector3(0, 0.33, 0)
	crown.rotation.z = 0.12 # etwas schief, wirkt lustiger
	head.add_child(crown)
	_add_cylinder(crown, 0.2, 0.12, Vector3.ZERO, GOLD, 0.21)
	for i in 6:
		var a := TAU * i / 6.0
		var spike := _add_box(crown, Vector3(0.07, 0.16, 0.07), Vector3(cos(a) * 0.17, 0.1, sin(a) * 0.17), GOLD)
		spike.rotation = Vector3(0, -a, PI / 4.0)
		_add_sphere(crown, 0.035, Vector3(cos(a) * 0.2, 0.0, sin(a) * 0.2), Color(0.9, 0.1, 0.2) if i % 2 == 0 else Color(0.2, 0.5, 1.0))


func _add_confetti(stage: Node3D, width: float) -> void:
	var confetti := CPUParticles3D.new()
	confetti.position = Vector3(0, 6, 0)
	confetti.amount = 160
	confetti.lifetime = 4.5
	confetti.preprocess = 2.0
	confetti.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	confetti.emission_box_extents = Vector3(4.0 + width / 2.0, 0.2, 3.0)
	confetti.direction = Vector3.DOWN
	confetti.spread = 20.0
	confetti.gravity = Vector3(0, -1.6, 0)
	confetti.initial_velocity_min = 0.2
	confetti.initial_velocity_max = 0.8
	confetti.angular_velocity_min = -300.0
	confetti.angular_velocity_max = 300.0
	confetti.particle_flag_rotate_y = true
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.09, 0.01, 0.06)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mesh.material = mat
	confetti.mesh = mesh
	var ramp := Gradient.new()
	ramp.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CONSTANT
	ramp.offsets = PackedFloat32Array([0.0, 0.2, 0.4, 0.6, 0.8])
	ramp.colors = PackedColorArray([Color(1, 0.3, 0.4), Color(1, 0.85, 0.2), Color(0.3, 0.9, 0.5),
			Color(0.3, 0.6, 1.0), Color(0.9, 0.4, 1.0)])
	confetti.color_initial_ramp = ramp
	stage.add_child(confetti)


func _make_character(entry: Dictionary) -> Character:
	var character: Character = CharacterScene.instantiate()
	character.set_color(PlayerColors.get_color(entry["color"]))
	character.set_display_name(entry["name"])
	character.set_cosmetics(entry.get("cosmetics", {}))
	for id: int in NetworkManager.players:
		if NetworkManager.get_player_name(id).to_lower() == String(entry["name"]).to_lower():
			character.follow_emotes(id)
	return character


func _add_box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	return _add_mesh(parent, mesh, pos, color)


func _add_cylinder(parent: Node3D, radius: float, height: float, pos: Vector3, color: Color,
		bottom_radius := -1.0) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = bottom_radius if bottom_radius > 0.0 else radius
	mesh.height = height
	mesh.radial_segments = 24
	return _add_mesh(parent, mesh, pos, color)


func _add_sphere(parent: Node3D, radius: float, pos: Vector3, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 12
	mesh.rings = 6
	return _add_mesh(parent, mesh, pos, color)


func _add_mesh(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.4
	if color == GOLD:
		mat.metallic = 0.6
	instance.material_override = mat
	parent.add_child(instance)
	return instance


# --- Oberfläche ------------------------------------------------------------------

func _build_header(winners: Array, best: int) -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	box.position.y = 24
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)

	var crown_line := _label("SIEGER" if winners.size() <= 1 else "GLEICHSTAND", 26, Color(1, 0.85, 0.35))
	box.add_child(crown_line)
	var names: Array = winners.map(func(w: Dictionary) -> String: return w["name"])
	var name_label := _label(" & ".join(names), 84, GOLD)
	Loc.raw(name_label)
	if winners.size() == 1:
		name_label.add_theme_color_override("font_color", PlayerColors.get_color(winners[0]["color"]).lightened(0.2))
	name_label.add_theme_font_override("font", TitleFont)
	name_label.add_theme_constant_override("outline_size", 22)
	name_label.add_theme_color_override("font_outline_color", Color(0.12, 0.05, 0.2))
	box.add_child(name_label)
	box.add_child(_label(Loc.n("%d Punkte", "%d Punkte", best) % best, 24, Color(1, 1, 1, 0.9)))
	# Kleiner Auftritt: Name ploppt auf
	name_label.pivot_offset = name_label.get_combined_minimum_size() / 2.0
	name_label.scale = Vector2(0.2, 0.2)
	(func() -> void: PartyTheme.burst(self, Vector2(size.x / 2.0, 120.0), Vector2(260, 40), GOLD, 120)).call_deferred()
	create_tween().tween_property(name_label, "scale", Vector2.ONE, 0.6) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_others(others: Array) -> void:
	# Passen nicht alle Karten nebeneinander, brechen sie in eine zweite Reihe um
	var row := HFlowContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_left = 20
	row.offset_right = -20
	row.offset_top = -150
	row.offset_bottom = -150
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(row)
	# Platz mit Gleichständen (der Sieger ist Platz 1)
	var place := 1
	var last_total := -1
	for i in others.size():
		var s: Dictionary = others[i]
		if s["total"] != last_total:
			place = GameManager.standings.find(s) + 1
			last_total = s["total"]
		var card := _make_card(place, s, others.size() > 7)
		row.add_child(card)
		# Karten ploppen nacheinander auf, der Letzte zuerst
		card.modulate.a = 0.0
		var delay := 0.5 + (others.size() - 1 - i) * 0.08
		card.create_tween().tween_property(card, "modulate:a", 1.0 if s["connected"] else 0.5, 0.2).set_delay(delay)
		get_tree().create_timer(delay).timeout.connect(func() -> void:
			if is_instance_valid(card):
				PartyTheme.pop(card, 0.4, 0.35))


func _make_card(place: int, entry: Dictionary, compact: bool) -> Control:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.07, 0.16, 0.85)
	style.border_color = PlayerColors.get_color(entry["color"])
	style.set_border_width_all(2)
	style.border_width_bottom = 5
	style.set_corner_radius_all(12)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", style)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	panel.add_child(box)
	if not compact:
		box.add_child(_label(tr("%d. Platz") % place, 15, Color(0.8, 0.8, 0.9)))
	var player := _label(entry["name"], 17 if compact else 22, PlayerColors.get_color(entry["color"]).lightened(0.3))
	Loc.raw(player)
	box.add_child(player)
	box.add_child(_label(tr("%d Pkt.") % entry["total"] if not compact else tr("%d. · %d Pkt.") % [place, entry["total"]],
			15 if compact else 18, Color.WHITE))
	for award: Dictionary in GameManager.awards:
		if award["name"] == entry["name"]:
			box.add_child(_label(Loc.render(award["title"]), 12 if compact else 14, Color(1.0, 0.82, 0.3)))
	return panel


func _build_footer() -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	box.position.y -= 70
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(box)
	_lobby_button = Button.new()
	_lobby_button.custom_minimum_size = Vector2(300, 48)
	_lobby_button.add_theme_font_override("font", TitleFont)
	_lobby_button.add_theme_font_size_override("font_size", 22)
	PartyTheme.glow(_lobby_button, GOLD, 0.7, 10.0)
	_lobby_button.pressed.connect(GameManager.request_new_lobby)
	box.add_child(_lobby_button)
	_wait_label = _label("", 20, Color(0.85, 0.85, 0.9))
	box.add_child(_wait_label)


func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
