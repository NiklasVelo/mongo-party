extends Control
## Siegerehrung am Ende einer Partie: Der Sieger sitzt mit Krone auf einem Thron
## in der Mitte, darüber steht sein Name. Die anderen Spieler stehen jubelnd daneben
## und erscheinen unten mit ihren Punkten. Bei Gleichstand gibt es mehrere Throne.
## Im Team-Modus sitzt das ganze Siegerteam auf Thronen, oben steht der Teamname, unten die anderen Teams mit
## ihren Mitgliedern.
## Der Spielleiter kann nach LOBBY_DELAY Sekunden eine neue Lobby öffnen.

const PlayerColors := preload("res://core/player_colors.gd")
const Teams := preload("res://core/teams.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const ArmchairScene := preload("res://core/props/armchair.tscn")
const TitleFont := preload("res://assets/fonts/title_font.tres")

## Erst nach dieser Zeit darf der Spielleiter die neue Lobby öffnen (wie auf dem Server).
const LOBBY_DELAY := 5.0

const GOLD := Color(0.95, 0.72, 0.18)
const VELVET := Color(0.62, 0.08, 0.14)

var _started_msec := Time.get_ticks_msec()
var _camera: Camera3D
## Team-Modus: So weit (m) stehen die Äußersten von der Mitte, die Kamera geht entsprechend zurück. 0 = fester Abstand.
var _outer := 0.0
## Team-Modus: So weit (m) steht jede weitere Reihe außen und hinten; die Kamera ist weiter weg, enger verdeckten sie sich.
const TEAM_STEP := Vector2(1.45, 0.5)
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
	if GameManager.team_match:
		_build_team_header(best)
		_build_other_teams(best)
	else:
		_build_header(winners, best)
		_build_others(others)
	_build_footer()
	Sfx.play("jubel", -4.0, 0.0, self)


func _process(_delta: float) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	# Langsame Kamerabewegung
	_place_camera(sin(t * 0.25) * 0.6, sin(t * 0.4) * 0.1)
	var left := LOBBY_DELAY - (Time.get_ticks_msec() - _started_msec) / 1000.0
	var leader := NetworkManager.is_local_leader()
	_lobby_button.visible = leader
	_lobby_button.disabled = left > 0.0
	_lobby_button.text = "Neue Lobby öffnen" if left <= 0.0 else tr("Neue Lobby öffnen (%d)") % ceili(left)
	_wait_label.visible = not leader
	_wait_label.text = tr("Warte auf %s, der eine neue Lobby öffnet …") % \
			NetworkManager.get_player_name(NetworkManager.get_leader_id())


func _place_camera(x: float, y: float) -> void:
	var back := 6.8
	var target := Vector3(0, 1.5, 0)
	if _outer > 0.0: # etwas höher gezielt: Unter dem Namen stehen noch die Mitglieder
		var half_width := tan(deg_to_rad(_camera.fov / 2.0)) * size.x / maxf(size.y, 1.0)
		back = clampf((_outer + 0.9) / half_width, 6.8, 18.0)
		target.y = 1.5 + back * 0.085
	_camera.position = Vector3(x, 2.5 + y, -back)
	_camera.look_at(target)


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
	var team_match := GameManager.team_match
	burst_material.set_shader_parameter(&"tint", Teams.fixed_color(winners[0]["team"]).lerp(GOLD, 0.3) if team_match else PlayerColors.get_color(winners[0]["color"]).lerp(GOLD, 0.45) if winners.size() == 1 else GOLD)
	burst.material_override = burst_material
	burst.position = Vector3(0, 2.2, 5.0)
	burst.rotation.y = PI
	stage.add_child(burst)

	# Boden, roter Teppich und Podest
	_add_cylinder(stage, 14.0, 0.1, Vector3(0, -0.05, 0), Color(0.16, 0.1, 0.24))
	_add_box(stage, Vector3(1.6, 0.04, 8), Vector3(0, 0.02, -4.5), VELVET)
	# Ein ganzes Siegerteam rückt zusammen, ab 7 sitzt die Hälfte erhöht dahinter
	var behind := winners.size() / 2 if team_match and winners.size() > 6 else 0
	var front := winners.size() - behind
	var spacing := 1.7 if team_match and front > 3 else 2.2
	var width := spacing * (front - 1)
	_add_box(stage, Vector3(width + 3.4, 0.25, 3.0), Vector3(0, 0.125, 0.2), Color(0.5, 0.45, 0.55))
	_add_box(stage, Vector3(width + 2.6, 0.25, 2.4), Vector3(0, 0.375, 0.3), Color(0.62, 0.56, 0.66))

	if behind > 0:
		_add_box(stage, Vector3(width + 2.6, 1.5, 2.2), Vector3(0, 0.75, 2.5), Color(0.55, 0.49, 0.6))
	for i in winners.size():
		var pos := Vector3(-width / 2.0 + i * spacing, 0.5, 0.4)
		if i >= front:
			pos = Vector3((i - front - (behind - 1) / 2.0) * spacing, 1.5, 2.5)
		if team_match:
			pos.x = -pos.x # die Kamera schaut von vorn: links sitzt, wer oben zuerst steht
		_add_throne(stage, winners[i], pos)
	if team_match:
		_outer = width / 2.0 + (1.0 if others.is_empty() else 2.3 + (others.size() - 1) / 2 * TEAM_STEP.x)

	# Die anderen stehen links und rechts gestaffelt (jede Reihe weiter außen und etwas
	# weiter hinten), damit sich von der Kamera aus niemand verdeckt.
	for i in others.size():
		var side := -1.0 if i % 2 == 0 else 1.0
		var row := i / 2
		var step := TEAM_STEP if team_match else Vector2.ONE
		var pos := Vector3(side * (2.3 + width / 2.0 + row * step.x), 0, 0.2 + row * step.y)
		var character := _make_character(others[i])
		character.position = pos
		character.rotation.y = atan2(pos.x, pos.z + 6.0) # schaut Richtung Kamera
		character.anim = "cheer"
		stage.add_child(character)

	_add_confetti(stage, width)

	_camera = Camera3D.new()
	_camera.fov = 55.0
	stage.add_child(_camera)
	_place_camera(0.0, 0.0)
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
	if GameManager.team_match:
		character.set_team_color(Teams.fixed_color(entry["team"]))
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
	var names: Array = winners.map(func(w: Dictionary) -> String: return w["name"])
	var color := PlayerColors.get_color(winners[0]["color"]).lightened(0.2) if winners.size() == 1 else GOLD
	_add_header(names, color, best)


## Team-Modus: Name des Siegerteams, darunter wer dabei war.
func _build_team_header(best: int) -> void:
	var first := GameManager.team_standings.filter(func(t: Dictionary) -> bool: return t["total"] == best)
	var names: Array = first.map(func(t: Dictionary) -> String: return tr(Teams.fixed_name(t["team"])))
	var members := "  ·  ".join(first.map(func(t: Dictionary) -> String:
		return ", ".join(t["members"].map(func(m: Dictionary) -> String: return m["name"]))))
	_add_header(names, Teams.fixed_color(first[0]["team"]).lightened(0.15) if first.size() == 1 else GOLD, best, members)


func _add_header(names: Array, color: Color, best: int, members := "") -> void:
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	box.position.y = 24
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)

	var crown_line := _label("SIEGER" if names.size() <= 1 else "GLEICHSTAND", 26, Color(1, 0.85, 0.35))
	box.add_child(crown_line)
	var points := Loc.n("%d Punkte", "%d Punkte", best) % best
	if members != "": # spart eine Zeile, die Figuren brauchen den Platz
		crown_line.text = "%s  ·  %s" % [tr(crown_line.text), points]
	var team_match := GameManager.team_match
	var name_label := _label(" & ".join(names), 84 if not team_match else [60, 60, 52, 44, 34][mini(names.size(), 4)], color)
	Loc.raw(name_label)
	name_label.add_theme_font_override("font", TitleFont)
	name_label.add_theme_constant_override("outline_size", 22)
	name_label.add_theme_color_override("font_outline_color", Color(0.12, 0.05, 0.2))
	box.add_child(name_label)
	if members != "":
		var who := _label(members, 20, Color(1, 1, 1, 0.95))
		Loc.raw(who)
		who.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		who.custom_minimum_size.x = 900
		box.add_child(who)
	else:
		box.add_child(_label(points, 24, Color(1, 1, 1, 0.9)))
	# Kleiner Auftritt: Name ploppt auf
	name_label.pivot_offset = name_label.get_combined_minimum_size() / 2.0
	name_label.scale = Vector2(0.2, 0.2)
	(func() -> void: PartyTheme.burst(self, Vector2(size.x / 2.0, 120.0), Vector2(260, 40), GOLD, 120)).call_deferred()
	create_tween().tween_property(name_label, "scale", Vector2.ONE, 0.6) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _build_others(others: Array) -> void:
	var row := _make_card_row()
	# Platz mit Gleichständen (der Sieger ist Platz 1)
	var place := 1
	var last_total := -1
	for i in others.size():
		var s: Dictionary = others[i]
		if s["total"] != last_total:
			place = GameManager.standings.find(s) + 1
			last_total = s["total"]
		_show_card(row, _make_card(place, s, others.size() > 7), others.size() - 1 - i, s["connected"])


func _build_other_teams(best: int) -> void:
	var row := _make_card_row()
	var others := GameManager.team_standings.filter(func(t: Dictionary) -> bool: return t["total"] < best)
	for i in others.size():
		var t: Dictionary = others[i]
		var place := 1 + GameManager.team_standings.filter(func(o: Dictionary) -> bool: return o["total"] > t["total"]).size()
		_show_card(row, _make_team_card(place, t, 2 if others.size() > 2 else 3), others.size() - 1 - i,
				t["members"].any(func(m: Dictionary) -> bool: return m["connected"]))


func _make_card_row() -> Control:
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
	return row


## Karten ploppen nacheinander auf, der Letzte zuerst.
func _show_card(row: Control, card: Control, turn: int, connected: bool) -> void:
	row.add_child(card)
	card.modulate.a = 0.0
	var delay := 0.5 + turn * 0.08
	card.create_tween().tween_property(card, "modulate:a", 1.0 if connected else 0.5, 0.2).set_delay(delay)
	card.create_tween().tween_callback(PartyTheme.pop.bind(card, 0.4, 0.35)).set_delay(delay)


## Team auf Platz 2 bis 4: Name, Mitglieder (per_line je Zeile, damit alle Karten nebeneinander passen) und Punkte, dazu die Spezialpreise der Mitglieder.
func _make_team_card(place: int, entry: Dictionary, per_line: int) -> Control:
	var color := Teams.fixed_color(entry["team"])
	var panel := _make_card_frame(color)
	var box: Control = panel.get_child(0)
	box.add_child(_label(tr("%d. · %d Pkt.") % [place, entry["total"]], 17, Color.WHITE))
	box.add_child(_label(Teams.fixed_name(entry["team"]), 22, color.lightened(0.25)))
	var names: Array = entry["members"].map(func(m: Dictionary) -> String: return m["name"])
	for i in range(0, names.size(), per_line):
		var line := _label(", ".join(names.slice(i, i + per_line)), 15, Color(0.9, 0.9, 0.95))
		Loc.raw(line)
		box.add_child(line)
	for award: Dictionary in GameManager.awards:
		if names.has(award["name"]):
			var line := _label("%s: %s" % [award["name"], Loc.render(award["title"])], 12, Color(1.0, 0.82, 0.3))
			Loc.raw(line)
			box.add_child(line)
	return panel


func _make_card(place: int, entry: Dictionary, compact: bool) -> Control:
	var panel := _make_card_frame(PlayerColors.get_color(entry["color"]))
	var box: Control = panel.get_child(0)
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


func _make_card_frame(color: Color) -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.07, 0.16, 0.85)
	style.border_color = color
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
