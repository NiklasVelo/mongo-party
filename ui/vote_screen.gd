extends Control
## Abstimmung vor einer Runde: drei Karten, jeder klickt eine an. Alle sehen live, wer wofür stimmt.
## Haben alle gewählt, zählt der Server sofort aus (GameManager, Phase VOTE). Danach fliegt die
## Siegerkarte in die Mitte; bei Gleichstand springt vorher das Licht zwischen den Besten hin und her.

const TITLE_FONT := preload("res://assets/fonts/title_font.tres")
const CmdLine := preload("res://core/cmdline.gd")
const BackShader := preload("res://core/shaders/vote_backdrop.gdshader")
const VoteCard := preload("res://ui/vote_card.gd")
const FaceThumbs := preload("res://ui/face_thumbs.gd")
const TINTS: Array[Color] = [Color(1.0, 0.42, 0.36), Color(1.0, 0.8, 0.25), Color(0.32, 0.75, 1.0)]
const GAP := 44.0
## Dauer der Auslosung bei Gleichstand (Rest von GameManager.VOTE_REVEAL_TIE gehört dem Ergebnis)
const TIE_TIME := 1.9
const RING := 34.0

var _time := 0.0
var _cards: Array[VoteCard] = []
var _material := ShaderMaterial.new()
var _title: Label
var _hint: Label
var _ring := Control.new()
var _weights := Vector3.ONE
var _own := -1
var _reveal_at := -1.0
var _settled := false
var _tie_step := -1
var _last_left := 99.0
var _bot_at := -1.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	_material.shader = BackShader
	for i in 3:
		_material.set_shader_parameter([&"color_a", &"color_b", &"color_c"][i], TINTS[i])
	back.material = _material
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_title = _label("WAS SPIELEN WIR?", 62, Color(1.0, 0.86, 0.35))
	_title.add_theme_font_override("font", TITLE_FONT)
	_title.add_theme_constant_override("outline_size", 18)
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_top = 38
	_title.offset_bottom = 108
	add_child(_title)
	_hint = _label("", 21, Color(0.88, 0.86, 0.96))
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	_hint.offset_top = -52
	_hint.offset_bottom = -22
	add_child(_hint)
	var faces := FaceThumbs.new()
	add_child(faces)
	# Alle Gesichter gleich zeichnen, dann sind sie beim ersten Klick schon da
	for id: int in NetworkManager.players:
		var spare := TextureRect.new()
		faces.add_child(spare)
		spare.visible = false
		faces.fill(spare, id)
	var options: Array = GameManager.vote.get("options", [])
	for i in options.size():
		var info := GameManager.MinigameRegistry.get_info(options[i])
		if info == null:
			continue
		var card := VoteCard.new()
		card.faces = faces
		card.setup(info, TINTS[i % TINTS.size()])
		card.chosen.connect(_choose.bind(i))
		add_child(card)
		_cards.append(card)
	_place()
	# Karten fallen nacheinander von oben herein
	for i in _cards.size():
		_cards[i].position = _cards[i].target_position + Vector2((i - 1) * 260.0, -760.0 - i * 260.0)
		_cards[i].rotation = (i - 1) * 0.6
	_ring.size = Vector2.ONE * RING * 2.0
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	if CmdLine.has_flag("bot"):
		_bot_at = randf_range(1.0, 5.0)
	GameManager.state_changed.connect(_refresh)
	_refresh()
	Sfx.play("item_da", -4.0, 0.0, self)


func _choose(index: int) -> void:
	if GameManager.vote.get("winner", -1) >= 0 or index == _own:
		return
	_own = index
	_cards[index].flash = 0.7
	Sfx.play("einloggen", -4.0, 0.0, self)
	GameManager.request_vote(index)
	_show_own()


func _show_own() -> void:
	for i in _cards.size():
		_cards[i].active = i == _own


func _refresh() -> void:
	var vote := GameManager.vote
	if GameManager.phase != GameManager.Phase.VOTE or vote.is_empty():
		return
	var votes: Dictionary = vote["votes"]
	for i in _cards.size():
		_cards[i].set_voters(votes.keys().filter(func(id: int) -> bool: return votes[id] == i))
	var missing := NetworkManager.players.size() - votes.size()
	if vote["winner"] >= 0:
		if _reveal_at < 0.0:
			_begin_reveal()
	elif _own < 0:
		_hint.text = "Klick deine Karte an! Umentscheiden geht, bis alle gewählt haben."
	else:
		_hint.text = "Noch %d %s …" % [missing, "Stimme fehlt" if missing == 1 else "Stimmen fehlen"]


func _begin_reveal() -> void:
	_reveal_at = _time
	_hint.text = ""
	for card in _cards:
		card.clickable = false
		card.active = false
	if GameManager.vote["tied"].is_empty():
		_settle()
	else:
		_title.text = "GLEICHSTAND!"
		for i in _cards.size():
			_cards[i].faded = not GameManager.vote["tied"].has(i)


func _process(delta: float) -> void:
	_time += delta
	var left := GameManager.get_phase_time_left()
	var open := _reveal_at < 0.0
	if _bot_at >= 0.0 and _time >= _bot_at:
		_bot_at = -1.0
		_choose(randi() % _cards.size())
	if open:
		Sfx.countdown(_last_left, left, self, 3)
		_last_left = left
	elif not _settled:
		_run_tie()
	if not _settled:
		_place()
	var urgency := clampf(1.0 - left / 3.0, 0.0, 1.0) if open else 0.0
	var goal := Vector3.ONE
	if not open:
		for i in _cards.size():
			goal[i] = 2.0 if _cards[i].active else 0.12
	_weights = _weights.lerp(goal, 1.0 - exp(-8.0 * delta))
	_material.set_shader_parameter(&"time", _time)
	_material.set_shader_parameter(&"aspect", size.x / maxf(size.y, 1.0))
	_material.set_shader_parameter(&"weights", _weights)
	_material.set_shader_parameter(&"urgency", urgency)
	_ring.visible = open
	_ring.position = Vector2(size.x - RING * 2.0 - 34.0, 34.0)
	_ring.queue_redraw()


## Drei Karten nebeneinander, leicht aufgefächert und sanft schwebend.
func _place() -> void:
	var step := VoteCard.SIZE.x + GAP
	var start := (size.x - step * _cards.size() + GAP) / 2.0
	for i in _cards.size():
		var middle := i - (_cards.size() - 1) / 2.0
		_cards[i].target_position = Vector2(start + i * step,
				(size.y - VoteCard.SIZE.y) / 2.0 + 24.0 + absf(middle) * 12.0 + sin(_time * 1.4 + i * 1.9) * 5.0)
		_cards[i].target_turn = middle * 0.028


## Gleichstand: Das Licht springt zwischen den Karten, wird langsamer und bleibt auf dem Sieger stehen.
func _run_tie() -> void:
	var tied: Array = GameManager.vote["tied"]
	var t := _time - _reveal_at
	if t >= TIE_TIME:
		_settle()
		return
	const STEPS := 13
	var step := int(STEPS * (1.0 - pow(1.0 - t / TIE_TIME, 2.2)))
	if step == _tie_step:
		return
	_tie_step = step
	var last := tied.find(GameManager.vote["winner"])
	var lit: int = tied[posmod(last - (STEPS - 1 - step), tied.size())]
	for i in _cards.size():
		_cards[i].active = i == lit
	Sfx.play("lampe_tick", -8.0, 0.0, self, 1.0 + step * 0.03)


func _settle() -> void:
	_settled = true
	var winner: int = GameManager.vote["winner"]
	_title.text = "GEWÄHLT!"
	_title.pivot_offset = _title.size / 2.0
	_title.scale = Vector2(1.5, 1.5)
	create_tween().tween_property(_title, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in _cards.size():
		var card := _cards[i]
		card.active = i == winner
		if i == winner:
			card.faded = false
			card.flash = 1.0
			card.target_position = (size - VoteCard.SIZE) / 2.0 + Vector2(0, 40)
			card.target_scale = 1.2
			card.target_turn = 0.0
			move_child(card, -1)
		else:
			# Verlierer kippen weg und fallen aus dem Bild
			var side := -1.0 if i < winner else 1.0
			card.faded = true
			card.target_alpha = 0.0
			card.target_position += Vector2(side * 220.0, 620.0)
			card.target_turn = side * 0.7
	_burst((size / 2.0) + Vector2(0, 40), TINTS[winner % TINTS.size()])
	Sfx.play("ziel", -4.0, 0.0, self)


func _burst(at: Vector2, tint: Color) -> void:
	var sparks := CPUParticles2D.new()
	sparks.emitting = false
	sparks.one_shot = true
	sparks.explosiveness = 0.95
	sparks.amount = 90
	sparks.lifetime = 1.3
	sparks.position = at
	sparks.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	sparks.emission_rect_extents = VoteCard.SIZE * 0.5
	sparks.spread = 180.0
	sparks.gravity = Vector2(0, 620)
	sparks.initial_velocity_min = 180.0
	sparks.initial_velocity_max = 640.0
	sparks.angular_velocity_min = -400.0
	sparks.angular_velocity_max = 400.0
	sparks.scale_amount_min = 4.0
	sparks.scale_amount_max = 9.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	ramp.colors = PackedColorArray([Color.WHITE, tint, Color(1.0, 0.86, 0.35)])
	sparks.color_initial_ramp = ramp
	add_child(sparks)
	move_child(sparks, _cards[0].get_index()) # hinter der Siegerkarte
	sparks.emitting = true


## Restzeit als Ring oben rechts.
func _draw_ring() -> void:
	var left := GameManager.get_phase_time_left()
	var share := clampf(left / GameManager.PHASE_DURATIONS[GameManager.Phase.VOTE], 0.0, 1.0)
	var color := Color(1.0, 0.86, 0.35).lerp(Color(1.0, 0.25, 0.25), clampf(1.0 - left / 3.0, 0.0, 1.0))
	var middle := Vector2.ONE * RING
	_ring.draw_circle(middle, RING, Color(0.05, 0.02, 0.1, 0.75))
	_ring.draw_arc(middle, RING - 5.0, 0.0, TAU, 48, Color(1, 1, 1, 0.14), 6.0, true)
	if share > 0.005:
		_ring.draw_arc(middle, RING - 5.0, -PI / 2.0, -PI / 2.0 + TAU * share, 48, color, 6.0, true)
	var text := str(ceili(left))
	var width := TITLE_FONT.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
	_ring.draw_string(TITLE_FONT, middle + Vector2(-width / 2.0, 28 * 0.21), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.1))
	label.add_theme_constant_override("outline_size", 6)
	return label
