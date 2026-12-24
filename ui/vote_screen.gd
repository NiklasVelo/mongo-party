extends Control
## Abstimmung vor einer Runde: drei Karten, jeder klickt eine an. Alle sehen live, wer wofür stimmt.
## Jede Stimme ist ein Los (core/vote_draw.gd), die Karten zeigen live ihre Gewinnchance. Haben alle gewählt,
## lost der Server sofort aus (GameManager, Phase VOTE). Dann läuft ein Lichtrahmen über alle Karten mit
## Stimmen, wird langsamer und rastet auf dem Gewinner ein; der fliegt in die Mitte. Kann nur eine Karte
## gewinnen, entfällt die Auslosung. Alle Rechner zeigen denselben Weg zur selben Zeit: Er folgt aus dem
## Zustand des Servers, die Uhr ist die Restzeit der Phase (wer später dazukommt, steigt mittendrin ein).

const TITLE_FONT := preload("res://assets/fonts/title_font.tres")
const CmdLine := preload("res://core/cmdline.gd")
const BackShader := preload("res://core/shaders/vote_backdrop.gdshader")
const VoteCard := preload("res://ui/vote_card.gd")
const FaceThumbs := preload("res://ui/face_thumbs.gd")
const TimeRing := preload("res://ui/time_ring.gd")
const VoteDraw := preload("res://core/vote_draw.gd")
const VoteRays := preload("res://ui/vote_rays.gd")
const CardShader := preload("res://core/shaders/vote_card.gdshader")
const MenuPad := preload("res://ui/menu_pad.gd")
const TINTS: Array[Color] = [Color(1.0, 0.42, 0.36), Color(1.0, 0.8, 0.25), Color(0.32, 0.75, 1.0)]
const GAP := 44.0
## Kurzer Moment für den neuen Titel, bevor das Licht losläuft (Teil von GameManager.VOTE_DRAW_TIME)
const DRAW_LEAD := 0.35
## Platz fürs Glühen rings um den Lichtrahmen (mehr als an den Karten, sonst sieht man seine Kante)
const FRAME_GLOW := 90.0
## Gewinnerkarte: zwischen Titel und Satz darunter
const WINNER_SCALE := 1.12
const WINNER_OFFSET := Vector2(0, 27)
const GOLD := Color(1.0, 0.86, 0.35)

var _time := 0.0
var _cards: Array[VoteCard] = []
var _material := ShaderMaterial.new()
var _title: Label
var _hint: Label
var _ring := TimeRing.new()
var _weights := Vector3.ONE
var _own := -1
var _revealing := false
var _settled := false
var _reveal_time := 0.0 # Sekunden seit dem Auslosen
var _path: Array[int] = [] # Karten, über die das Licht läuft; leer = keine Auslosung
var _hop := -1
var _frame := ColorRect.new() # Lichtrahmen der Auslosung
var _frame_material := ShaderMaterial.new()
var _frame_pop := 0.0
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
	_title = _label("WAS SPIELEN WIR?", 62, GOLD)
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
		if i == 1:
			MenuPad.first(card)
	_place()
	# Karten fallen nacheinander von oben herein; wer erst zur Auslosung kommt, sieht sie gleich an ihrem Platz
	for i in _cards.size():
		if GameManager.vote.get("winner", -1) >= 0:
			_cards[i].position = _cards[i].target_position
			continue
		_cards[i].position = _cards[i].target_position + Vector2((i - 1) * 260.0, -760.0 - i * 260.0)
		_cards[i].rotation = (i - 1) * 0.6
	_build_frame()
	_ring.total = GameManager.PHASE_DURATIONS[GameManager.Phase.VOTE]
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
	var chances := VoteDraw.chances(VoteDraw.counts(vote))
	for i in _cards.size():
		_cards[i].set_voters(votes.keys().filter(func(id: int) -> bool: return votes[id] == i))
		_cards[i].chance = chances[i]
	var missing := NetworkManager.players.size() - votes.size()
	if vote["winner"] >= 0:
		if not _revealing:
			_begin_reveal()
	elif _own < 0:
		_hint.text = "Klick deine Karte an! Jede Stimme ist ein Los. Umentscheiden geht, bis alle gewählt haben."
	else:
		_hint.text = Loc.n("Noch %d Stimme fehlt …", "Noch %d Stimmen fehlen …", missing) % missing


func _begin_reveal() -> void:
	_revealing = true
	_hint.text = ""
	for card in _cards:
		card.clickable = false
		card.active = false
	var counts := VoteDraw.counts(GameManager.vote)
	var cards := VoteDraw.candidates(counts)
	if cards.size() < 2:
		_settle()
		return
	_path = VoteDraw.path(counts, GameManager.vote["winner"], GameManager.vote["first"])
	_title.text = "AUSLOSUNG!"
	_pop_title()
	_hint.text = "Jede Stimme ist ein Los" if not GameManager.vote["votes"].is_empty() \
			else "Keine Stimme abgegeben: Alle haben die gleiche Chance"
	for i in _cards.size():
		_cards[i].faded = not cards.has(i)
		_cards[i].target_scale = 1.0 if cards.has(i) else 0.9


func _pop_title() -> void:
	_title.pivot_offset = _title.size / 2.0
	_title.scale = Vector2(1.5, 1.5)
	create_tween().tween_property(_title, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _process(delta: float) -> void:
	_time += delta
	var left := GameManager.get_phase_time_left()
	var open := not _revealing
	if _bot_at >= 0.0 and _time >= _bot_at:
		_bot_at = -1.0
		_choose(randi() % _cards.size())
	if open:
		Sfx.countdown(_last_left, left, self, 3)
		_last_left = left
	elif not _settled:
		# Bei jeder neuen Nachricht des Servers springt die Restzeit etwas; das Licht läuft nie zurück
		_reveal_time = maxf(_reveal_time, GameManager.vote_reveal_time() - left)
		_run_draw()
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
	_move_frame(delta)


## Drei Karten nebeneinander, leicht aufgefächert und sanft schwebend.
func _place() -> void:
	var step := VoteCard.SIZE.x + GAP
	var start := (size.x - step * _cards.size() + GAP) / 2.0
	for i in _cards.size():
		var middle := i - (_cards.size() - 1) / 2.0
		_cards[i].target_position = Vector2(start + i * step,
				(size.y - VoteCard.SIZE.y) / 2.0 + 24.0 + absf(middle) * 12.0 + sin(_time * 1.4 + i * 1.9) * 5.0)
		_cards[i].target_turn = middle * 0.028


## Auslosung: Das Licht springt von Karte zu Karte, wird langsamer und bleibt auf dem Gewinner stehen.
func _run_draw() -> void:
	if _reveal_time >= GameManager.VOTE_DRAW_TIME:
		_settle()
		return
	if _reveal_time < DRAW_LEAD:
		return
	var hop := VoteDraw.hop_at((_reveal_time - DRAW_LEAD) / (GameManager.VOTE_DRAW_TIME - DRAW_LEAD), _path.size())
	if hop == _hop:
		return
	_hop = hop
	var progress := float(hop) / (_path.size() - 1)
	for i in _cards.size():
		_cards[i].active = i == _path[hop]
	_cards[_path[hop]].nudge(0.4 + 0.6 * progress)
	_frame_pop = 1.0
	Sfx.play("lampe_tick", lerpf(-10.0, -4.0, progress), 0.0, self, 1.0 + progress * 0.5)


func _build_frame() -> void:
	_frame.size = VoteCard.SIZE + Vector2.ONE * FRAME_GLOW * 2.0
	_frame.pivot_offset = _frame.size / 2.0
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_material.shader = CardShader
	_frame_material.set_shader_parameter(&"rect_size", _frame.size)
	_frame_material.set_shader_parameter(&"margin", FRAME_GLOW)
	_frame_material.set_shader_parameter(&"tint", GOLD)
	_frame_material.set_shader_parameter(&"active", 1.0)
	_frame.material = _frame_material
	_frame.visible = false
	add_child(_frame)


## Der Lichtrahmen klebt etwas größer als die Karte an der, auf der das Licht gerade steht.
func _move_frame(delta: float) -> void:
	_frame.visible = _hop >= 0
	if _hop < 0:
		return
	var card := _cards[_path[_hop]]
	_frame_pop = maxf(0.0, _frame_pop - delta * 6.0)
	_frame.position = card.position - Vector2.ONE * FRAME_GLOW
	_frame.rotation = card.rotation
	_frame.scale = card.scale * (1.05 + 0.09 * _frame_pop)
	_frame_material.set_shader_parameter(&"time", _time * 2.0)
	_frame_material.set_shader_parameter(&"flash", _frame_pop * 0.3)


func _settle() -> void:
	_settled = true
	var winner: int = GameManager.vote["winner"]
	_title.text = "GEWÄHLT!" if _path.is_empty() else "AUSGELOST!"
	_pop_title()
	_hint.text = _verdict(winner)
	if not _path.is_empty():
		_hop = _path.size() - 1 # wer spät dazukommt, hat den Rahmen noch nicht gesehen
	for i in _cards.size():
		var card := _cards[i]
		card.active = i == winner
		if i == winner:
			card.faded = false
			card.flash = 1.0
			card.target_position = (size - VoteCard.SIZE) / 2.0 + WINNER_OFFSET
			card.target_scale = WINNER_SCALE
			card.target_turn = 0.0
			move_child(card, -1)
		else:
			# Verlierer kippen weg und fallen aus dem Bild
			var side := -1.0 if i < winner else 1.0
			card.faded = true
			card.target_alpha = 0.0
			card.target_position += Vector2(side * 220.0, 620.0)
			card.target_turn = side * 0.7
	move_child(_frame, -1)
	move_child(_hint, -1)
	var middle := size / 2.0 + WINNER_OFFSET
	var tint := TINTS[winner % TINTS.size()]
	var rays := VoteRays.new()
	rays.tint = tint
	rays.position = middle
	add_child(rays)
	move_child(rays, _title.get_index()) # über dem Hintergrund, unter allem anderen
	_burst(middle, tint)
	Sfx.play("ziel", -4.0, 0.0, self)
	Sfx.play("gong", -10.0, 0.0, self)


## Satz unter dem Gewinner.
func _verdict(winner: int) -> String:
	var counts := VoteDraw.counts(GameManager.vote)
	var total: int = GameManager.vote["votes"].size()
	if total == 0:
		return tr("Niemand hat gewählt, das Los hat entschieden.")
	if counts[winner] == total:
		return tr("Einstimmig!") if total > 1 else ""
	var percent := roundi(100.0 * counts[winner] / total)
	if counts[winner] < counts.max():
		return tr("Außenseitersieg mit nur %d %% Chance!") % percent
	return tr("Gewonnen mit %d %% Chance") % percent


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
