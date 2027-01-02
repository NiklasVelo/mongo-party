extends RefCounted
## Feste Tafeln der MOBA-Steuerung im Aussehen von PartyTheme (HudKit.Widget), gezeichnet aus dem Zustand der Arena:
##   Score      oben: je Team Wappen, Kern, Turm und Besiegte, dazwischen die Uhr; das eigene Team ist markiert
##   Abilities  unten: Wappen mit Stufe, Leben und die vier Fähigkeiten mit Bild, Taste und Abklingzeit
##   Feed       rechts oben: wer wen besiegt hat
##   Chart      rechts unten: kleine Karte mit allen Einheiten
##   Sheet      links: der eigene Champion mit seinen Fähigkeiten, in den ersten Sekunden

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const MobaActions := preload("res://minigames/liga_der_mongos/moba/moba_actions.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const Symbols := preload("res://minigames/liga_der_mongos/moba/moba_symbols.gd")

const TEAM_SYMBOLS: Array[String] = ["sonne", "mond"]


## Tafel, die jedes Bild aus der Arena gezeichnet wird, solange sie zu sehen ist.
class Tafel extends HudKit.Widget:
	const Draw := HudKit.Draw
	var arena: Node3D
	var hud: Control
	var _time := 0.0

	func _tick(delta: float) -> bool:
		_time += delta
		return arena != null

	func _team(team: int) -> Color:
		return hud.team_color(team)

	func _share(unit) -> float:
		return clampf(unit.hp / unit.max_hp, 0.0, 1.0) if unit and unit.alive else 0.0

	## Balken; from_right: füllt sich von rechts (rechtes Team).
	func _bar(place: Rect2, share: float, color: Color, from_right := false) -> void:
		draw_style_box(Draw.flat(PartyTheme.INK, 5), place.grow(2.0))
		var wide := place.size.x * share
		if wide < 1.0:
			return
		var part := Rect2(place.position + Vector2(place.size.x - wide if from_right else 0.0, 0.0), Vector2(wide, place.size.y))
		draw_rect(part, color)
		draw_rect(Rect2(part.position, Vector2(part.size.x, part.size.y * 0.38)), color.lightened(0.35))


# --- Spielstand -------------------------------------------------------------------------------------------------
class Score extends Tafel:
	const HALF := 262.0
	## Restzeit, vom Minispiel gesetzt; unter 0 = Tafel aus.
	var time_left := -1.0

	func _init() -> void:
		super()
		size = Vector2(HALF * 2.0, 58.0)
		visible = false

	func show_time(seconds: float) -> void:
		time_left = seconds
		visible = seconds >= 0.0

	func _draw() -> void:
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		var mine: int = arena.team_of(NetworkManager.local_id())
		for team in 2:
			_side(team, team == mine)
		# Uhr in einem eigenen Feld, die letzten 20 Sekunden rot
		var middle := size.x * 0.5
		var urgent := time_left <= 20.0
		var clock := Rect2(middle - 46.0, -3.0, 92.0, size.y + 6.0)
		draw_style_box(Draw.panel(HudKit.RED if urgent else PartyTheme.GOLD, Color(PartyTheme.NIGHT, 1.0), 2, 10), clock)
		var pulse := 1.0 + (0.08 * absf(sin(_time * 5.0)) if urgent else 0.0)
		Draw.title(self, Vector2(clock.position.x, 38.0), Draw.time_text(time_left), roundi(28 * pulse), HudKit.RED.lightened(0.25) if urgent else Color.WHITE,
				clock.size.x, HORIZONTAL_ALIGNMENT_CENTER)

	func _side(team: int, own: bool) -> void:
		var left := team == 0
		var color := _team(team)
		var x := func(offset: float) -> float: return offset if left else size.x - offset
		if own:
			var glow := Rect2(4.0 if left else size.x * 0.5 + 46.0, 4.0, size.x * 0.5 - 50.0, size.y - 8.0)
			draw_style_box(Draw.flat(Color(color, 0.2), 9), glow)
		Symbols.draw(self, TEAM_SYMBOLS[team], Vector2(x.call(28.0), size.y * 0.5), 15.0, color)
		var bars := Rect2(74.0 if left else size.x - 74.0 - 100.0, 13.0, 100.0, 13.0)
		var core = arena.cores.get(team)
		var tower = arena.towers.get(team)
		_bar(bars, _share(core), color, not left)
		_bar(Rect2(bars.position + Vector2(0.0, 22.0), Vector2(100.0, 9.0)), _share(tower), color.darkened(0.22), not left)
		var gone: bool = tower == null or not tower.alive
		Symbols.draw(self, "kern", Vector2(x.call(60.0), 19.5), 8.0, Color.WHITE)
		Symbols.draw(self, "turm", Vector2(x.call(60.0), 40.0), 7.5, Color(1, 1, 1, 0.35) if gone else Color.WHITE)
		var kills := Rect2(178.0 if left else size.x - 178.0 - 34.0, 0.0, 34.0, size.y)
		Draw.title(self, Vector2(kills.position.x, 38.0), str(arena.team_kills(team)), 24, Color.WHITE, kills.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if own: # Fähnchen unter der eigenen Seite
			var tag := Rect2(x.call(100.0) - 48.0, size.y - 3.0, 96.0, 19.0)
			draw_style_box(Draw.flat(color, 6), tag)
			Draw.text(self, tag.position + Vector2(4, 14), Loc.t("DEIN TEAM"), 13, PartyTheme.INK, tag.size.x - 8.0, HORIZONTAL_ALIGNMENT_CENTER)


# --- Fähigkeiten ----------------------------------------------------------------------------------------------------
class Abilities extends Tafel:
	const CARD := Vector2(84.0, 80.0)
	const GAP := 8.0
	const FACE := 92.0
	var _flash: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var _left: Array[float] = [0.0, 0.0, 0.0, 0.0]

	func _init() -> void:
		super()
		size = Vector2(FACE + CARD.x * 4.0 + GAP * 3.0 + 20.0, CARD.y + 46.0)

	func _tick(delta: float) -> bool:
		var me = arena.local_unit() if arena else null
		if me:
			for i in 4: # kurz aufleuchten, sobald sie wieder bereit ist
				if _left[i] > 0.0 and me.cd_left[i] <= 0.0:
					_flash[i] = 1.0
				_left[i] = me.cd_left[i]
				_flash[i] = maxf(0.0, _flash[i] - delta * 2.2)
		return super(delta)

	## Mitte der Karte (Bildschirm), für den Zeiger der Hilfe.
	func card_top(slot: int) -> Vector2:
		return global_position + Vector2(FACE + 10.0 + (CARD.x + GAP) * slot + CARD.x * 0.5, 36.0)

	func _draw() -> void:
		var me = arena.local_unit()
		if me == null or me.def == null:
			return
		var team := _team(me.team)
		draw_style_box(Draw.panel(Color(team, 0.55)), Rect2(0, 22.0, size.x, size.y - 22.0))
		# Leben über den Karten
		var life := Rect2(FACE + 10.0, 10.0, size.x - FACE - 20.0, 17.0)
		hud.life_on(self, life, me, team)
		Draw.title(self, Vector2(life.position.x, life.end.y - 3.0), "%d / %d" % [ceili(me.hp), roundi(me.max_hp)], 14, Color.WHITE, life.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		for slot in 4:
			_card(slot, me, Rect2(Vector2(FACE + 10.0 + (CARD.x + GAP) * slot, 36.0), CARD))
		# Wappen des Champions mit Stufe
		var face := Vector2(FACE * 0.5 + 2.0, size.y * 0.5 + 3.0)
		draw_circle(face, 44.0, PartyTheme.INK)
		draw_circle(face, 41.0, team)
		draw_circle(face, 36.5, me.def.color.darkened(0.5))
		draw_circle(face - Vector2(0, 3), 32.0, me.def.color.darkened(0.3))
		Symbols.draw(self, me.def.id, face - Vector2(0, 4), 21.0, Color.WHITE if me.alive else Color(1, 1, 1, 0.4))
		draw_style_box(Draw.flat(PartyTheme.INK, 9), Rect2(face.x - 34.0, face.y + 25.0, 68.0, 21.0))
		Draw.title(self, Vector2(face.x - 34.0, face.y + 41.0), Loc.t("Stufe %d", "Champion") % me.level, 14, PartyTheme.GOLD, 68.0, HORIZONTAL_ALIGNMENT_CENTER)
		_explain(me)

	func _card(slot: int, me, place: Rect2) -> void:
		var ability: AbilityDef = me.def.abilities[slot]
		var left: float = me.cd_left[slot]
		var ready: bool = left <= 0.0 and me.alive and not me.is_stunned()
		var held: bool = arena.held_slot() == slot
		if held:
			place = place.grow(3.0)
		var tone: Color = ability.color
		draw_style_box(Draw.flat(tone.darkened(0.72) if ready else Color(0.13, 0.11, 0.17), 9, tone if ready else Color(1, 1, 1, 0.18), 3 if held else 2), place)
		var middle := place.get_center() - Vector2(0, 8)
		if ready:
			draw_circle(middle, 27.0, Color(tone, 0.2 + 0.05 * sin(_time * 3.0 + slot)))
		Symbols.draw(self, Symbols.ability_key(me.def.id, slot, ability), middle, 20.0 * (1.0 + 0.3 * _flash[slot]), tone.lightened(0.35) if ready else Color(0.5, 0.48, 0.56))
		if left > 0.0:
			var share := clampf(left / maxf(me.cd_total[slot], 0.01), 0.0, 1.0)
			draw_rect(Rect2(place.position + Vector2(2, 2), Vector2(place.size.x - 4.0, (place.size.y - 4.0) * share)), Color(PartyTheme.INK, 0.62))
			var text := Loc.decimal("%.1f" % left) if left < 10.0 else str(ceili(left))
			Draw.title(self, Vector2(place.position.x, middle.y + 9.0), text, 27, Color.WHITE, place.size.x, HORIZONTAL_ALIGNMENT_CENTER)
		if _flash[slot] > 0.0:
			draw_style_box(Draw.flat(Color(1, 1, 1, 0.35 * _flash[slot]), 9), place)
		# Taste oben links, Name unten
		var key := MobaActions.ability_label(slot)
		var cap := Rect2(place.position + Vector2(-4.0, -6.0), Vector2(maxf(23.0, 12.0 + 10.0 * key.length()), 22.0))
		draw_style_box(Draw.flat(Color(0.95, 0.94, 0.98) if ready else Color(0.62, 0.6, 0.68), 5, Color(0.35, 0.3, 0.45), 1), cap)
		draw_string(PartyTheme.TitleFont, Vector2(cap.position.x, cap.end.y - 5.0), key, HORIZONTAL_ALIGNMENT_CENTER, cap.size.x, 16, PartyTheme.INK)
		if slot == 3: # die große Fähigkeit
			Symbols.draw(self, "star", Vector2(place.end.x - 9.0, place.position.y + 9.0), 6.5, PartyTheme.GOLD if ready else Color(0.6, 0.55, 0.4))
		var title := Loc.t(ability.name)
		var letters := 13
		while letters > 9 and ThemeDB.fallback_font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, letters).x > place.size.x - 6.0:
			letters -= 1
		Draw.text(self, Vector2(place.position.x + 3.0, place.end.y - 7.0), title, letters, Color(1, 1, 1, 0.95 if ready else 0.6), place.size.x - 6.0,
				HORIZONTAL_ALIGNMENT_CENTER)

	## Beschreibung der Fähigkeit, deren Taste gerade gehalten wird.
	func _explain(me) -> void:
		var slot: int = arena.held_slot()
		if slot < 0:
			return
		var ability: AbilityDef = me.def.abilities[slot]
		var text := Keybinds.fill(Loc.t(PadPlay.text(ability.description))) # loc
		var wide := minf(640.0, ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 32.0)
		var place := Rect2(size.x * 0.5 - wide * 0.5, -34.0, wide, 32.0)
		draw_style_box(Draw.panel(ability.color), place)
		Draw.text(self, place.position + Vector2(12, 22), text, 16, Color.WHITE, wide - 24.0, HORIZONTAL_ALIGNMENT_CENTER)


# --- Verlauf ----------------------------------------------------------------------------------------------------------
class Feed extends Tafel:
	const ROW := 28.0
	const SHOW := 7.0
	const MAX_ROWS := 5
	var _rows: Array = [] # { "killer", "killer_team", "killer_key", "victim", "victim_team", "victim_key", "own", "age" }

	func _init() -> void:
		super()
		size = Vector2(290.0, ROW * MAX_ROWS)

	func push(row: Dictionary) -> void:
		row["age"] = 0.0
		_rows.push_front(row)
		if _rows.size() > MAX_ROWS:
			_rows.pop_back()

	func count() -> int:
		return _rows.size()

	func _tick(delta: float) -> bool:
		for i in range(_rows.size() - 1, -1, -1):
			_rows[i]["age"] += delta
			if _rows[i]["age"] > SHOW:
				_rows.remove_at(i)
				touch()
		return super(delta) and not _rows.is_empty()

	func _draw() -> void:
		for i in _rows.size():
			var row: Dictionary = _rows[i]
			var fade := minf(1.0, (SHOW - row["age"]) * 2.0)
			var slide := 40.0 * pow(1.0 - minf(1.0, row["age"] / 0.25), 2.0)
			var place := Rect2(slide, i * ROW, size.x, ROW - 3.0)
			draw_style_box(Draw.flat(Color(PartyTheme.NIGHT, 0.82 * fade), 7, Color(PartyTheme.GOLD if row["own"] else Color.WHITE, (0.9 if row["own"] else 0.12) * fade), 1), place)
			_who(row["killer"], row["killer_key"], row["killer_team"], Vector2(place.position.x + 8.0, place.get_center().y), fade, false)
			_who(row["victim"], row["victim_key"], row["victim_team"], Vector2(place.end.x - 8.0, place.get_center().y), fade, true)
			Symbols.draw(self, "saebel", place.get_center(), 8.0, Color(1, 1, 1, fade), false)

	func _who(who: String, key: String, team: int, at: Vector2, fade: float, right: bool) -> void:
		var color := Color(_team(team), fade) if team >= 0 else Color(0.8, 0.8, 0.85, fade)
		var badge := at + Vector2(-9.0 if right else 9.0, 0.0)
		draw_circle(badge, 10.0, Color(color.darkened(0.45), fade))
		Symbols.draw(self, key, badge, 6.5, Color(1, 1, 1, fade), false)
		var wide := 96.0
		Draw.text(self, Vector2(at.x - 24.0 - wide if right else at.x + 24.0, at.y + 5.0), who, 14, color.lightened(0.35), wide,
				HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT)


# --- Kleine Karte --------------------------------------------------------------------------------------------------------
class Chart extends Tafel:
	const SCALE := 3.6
	const PAD := 9.0
	## Begehbare Fläche, Hindernisse, Bahn: vom Minispiel gesetzt.
	var bounds := Rect2(-28, -13, 56, 26)
	var blocks: Array = []
	var lane_half := 3.2

	func _init() -> void:
		super()
		size = bounds.size * SCALE + Vector2.ONE * PAD * 2.0

	func _at(pos: Vector3) -> Vector2:
		return (Vector2(pos.x, pos.z) - bounds.position) * SCALE + Vector2.ONE * PAD

	func _draw() -> void:
		if arena.picking:
			return # darunter liegt noch die Champion-Wahl
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		var inner := Rect2(Vector2.ONE * PAD, bounds.size * SCALE)
		var half := Vector2(inner.size.x * 0.5, inner.size.y)
		draw_rect(Rect2(inner.position, half), Color(0.38, 0.42, 0.18, 0.9))
		draw_rect(Rect2(inner.position + Vector2(half.x, 0), half), Color(0.13, 0.27, 0.38, 0.9))
		var lane := Rect2(inner.position + Vector2(0, inner.size.y * 0.5 - lane_half * SCALE), Vector2(half.x, lane_half * SCALE * 2.0))
		draw_rect(lane, Color(0.72, 0.6, 0.42))
		draw_rect(Rect2(lane.position + Vector2(half.x, 0), lane.size), Color(0.42, 0.48, 0.64))
		for rect: Rect2 in blocks:
			draw_rect(Rect2((rect.position - bounds.position) * SCALE + Vector2.ONE * PAD, rect.size * SCALE), Color(PartyTheme.INK, 0.55))
		if arena.lane:
			for pack: Dictionary in arena.lane.packs:
				if pack["active"]:
					Symbols.draw(self, "pflaster", _at(pack["pos"]), 4.0, HudKit.GREEN, false)
		for unit in arena.units.values():
			if not unit.alive or unit.kind == 0:
				continue
			var at := _at(arena._visual_pos(unit.id))
			if unit.kind == 1:
				draw_circle(at, 2.2, _team(unit.team))
			else:
				Symbols.draw(self, "turm" if unit.kind == 2 else "kern", at, 7.5, _team(unit.team))
		for unit in arena.champions():
			if not unit.alive or unit.def == null:
				continue
			var at := _at(arena._visual_pos(unit.id))
			var own: bool = unit.id == NetworkManager.local_id()
			draw_circle(at, 5.6 if own else 4.6, Color.WHITE if own else PartyTheme.INK)
			draw_circle(at, 3.8 if own else 3.6, _team(unit.team))


# --- Der eigene Champion ----------------------------------------------------------------------------------------------------
class Sheet extends Tafel:
	const WIDTH := 340.0
	var _left := 0.0

	func _init() -> void:
		super()
		size = Vector2(WIDTH, 60.0)
		visible = false

	func open(seconds: float) -> void:
		_left = seconds
		visible = true
		modulate.a = 1.0

	func close() -> void:
		_left = minf(_left, 0.3)

	func _tick(delta: float) -> bool:
		_left -= delta
		modulate.a = clampf(_left / 0.3, 0.0, 1.0)
		visible = _left > 0.0
		return super(delta)

	func _draw() -> void:
		var me = arena.local_unit()
		if me == null or me.def == null:
			return
		var font := ThemeDB.fallback_font
		var y := 62.0
		var rows: Array = []
		for slot in 4:
			var ability: AbilityDef = me.def.abilities[slot]
			var text := Keybinds.fill(Loc.t(PadPlay.text(ability.description))) # loc
			var tall := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 82.0, 14).y
			rows.append([ability, text, y])
			y += maxf(50.0, 26.0 + tall)
		size.y = y + 6.0
		draw_style_box(Draw.panel(me.def.color), Rect2(Vector2.ZERO, size))
		draw_circle(Vector2(32, 32), 22.0, me.def.color.darkened(0.45))
		Symbols.draw(self, me.def.id, Vector2(32, 32), 13.0, Color.WHITE)
		Draw.title(self, Vector2(64, 30), Loc.t("Du bist %s (%s)") % [Loc.t(me.def.display_name), Loc.t(me.def.role)], 21, me.def.color.lightened(0.35), WIDTH - 76.0)
		Draw.text(self, Vector2(64, 49), Keybinds.fill(Loc.t(PadPlay.text("Taste halten: zielen · loslassen: wirken"))), 13, PartyTheme.SOFT, WIDTH - 76.0) # loc
		for slot in 4:
			var ability: AbilityDef = rows[slot][0]
			var top: float = rows[slot][2]
			draw_style_box(Draw.flat(ability.color.darkened(0.7), 7, ability.color, 1), Rect2(12, top, 42, 42))
			Symbols.draw(self, Symbols.ability_key(me.def.id, slot, ability), Vector2(33, top + 21), 13.0, ability.color.lightened(0.35))
			var key := MobaActions.ability_label(slot)
			Draw.title(self, Vector2(66, top + 15), "%s  %s" % [key, Loc.t(ability.name)], 16, PartyTheme.GOLD, WIDTH - 78.0)
			draw_multiline_string(font, Vector2(66, top + 32), rows[slot][1], HORIZONTAL_ALIGNMENT_LEFT, WIDTH - 82.0, 14, -1, Color(1, 1, 1, 0.92))
