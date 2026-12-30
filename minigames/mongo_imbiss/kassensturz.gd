extends Control
## Kassensturz: Nach Feierabend zählt jede Bude ihr Geld, alle gleich schnell. Wer am längsten zählt, hat also am meisten;
## danach bekommt der Erste die Krone, und finale.gd zeigt ihn. Je Zeile, woher das Geld kam: Verkauf, Trinkgeld und Ratten
## (Beute minus Kosten und Gestohlenes). Im Team zählt die Summe, die Mitglieder stehen darunter.
## Zeigt nur an, was der Server am Ende schickt (imbiss_rules.gd, sheet()).

## Fertig gezählt: die Spieler auf Platz 1 (im Team das ganze Team).
signal counted(winners: Array)

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Teams := preload("res://core/teams.gd")
const ImbissHud := preload("res://minigames/mongo_imbiss/imbiss_hud.gd")
const Draw := HudKit.Draw

const LEAD := 0.5
const COUNT := 2.6
const HOLD := 0.9
## So lange steht die Tafel, bevor das Bild zum Sieger wechselt.
const TIME := LEAD + COUNT + HOLD
const WIDTH := 900.0
const HEAD := 92.0
const COLUMNS := [430.0, 560.0, 690.0, 872.0] # rechte Kanten: Verkauf, Trinkgeld, Ratten, Kasse

enum Part { SALES, TIPS, RATS, CASH }

## [{ "name", "color", "head": Teamzeile, "id" (nur Spieler), "me", "group", "parts": [Verkauf, Trinkgeld, Ratten, Kasse] }]
var _rows: Array = []
var _totals: Dictionary = {} # Gruppe -> Summe
var _best := 0.0
var _age := 0.0
var _tick := 0.0
var _crowned := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## sheet: Spieler -> [Verkauf, Trinkgeld, Ratten, Kasse] vom Server.
func begin(game: Minigame, sheet: Dictionary) -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rows.clear()
	_totals.clear()
	var groups: Array = game.teams if game.is_team_mode() else game.players.map(func(id: int) -> Array: return [id])
	for index in groups.size():
		var members: Array = groups[index].filter(func(id: int) -> bool: return sheet.has(id))
		if members.is_empty():
			continue
		var sum := [0.0, 0.0, 0.0, 0.0]
		var lines: Array = []
		for id: int in members:
			var parts: Array = sheet[id]
			for k in 4:
				sum[k] += float(parts[k])
			lines.append({ "name": game.get_player_name(id), "color": NetworkManager.get_player_color(id).lightened(0.3), "head": false, "id": id,
					"me": id == game.local_id(), "group": index, "parts": parts })
		_totals[index] = sum[Part.CASH]
		if game.is_team_mode():
			_rows.append({ "name": Loc.t(Teams.team_name(index)), "color": Teams.team_color(index).lightened(0.2), "head": true,
					"me": false, "group": index, "parts": sum })
		_rows.append_array(lines)
	_best = 0.0
	for group: int in _totals:
		_best = maxf(_best, _totals[group])
	_age = 0.0
	visible = true
	queue_redraw()


## Wie viel (0 bis 1) die Gruppe nach age Sekunden gezählt hat.
func share_at(group: int, age: float) -> float:
	var t := clampf((age - LEAD) / COUNT, 0.0, 1.0)
	var total: float = _totals.get(group, 0.0)
	return t if total <= 0.0 else minf(1.0, t * _best / total)


## Angezeigter Betrag einer Zeile nach age Sekunden.
func amount_at(row: Dictionary, part: int, age: float) -> int:
	return roundi(float(row["parts"][part]) * share_at(row["group"], age))


func is_first(row: Dictionary) -> bool:
	return is_equal_approx(_totals.get(row["group"], 0.0), _best)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_age += delta
	queue_redraw()
	_tick -= delta
	if _age > LEAD and _age < LEAD + COUNT and _tick <= 0.0:
		_tick = 0.09
		Sfx.play("pieps", -22.0, 0.02, self, 1.1 + (_age - LEAD) / COUNT * 0.8)
	if not _crowned and _age >= LEAD + COUNT:
		_crowned = true
		counted.emit(_rows.filter(func(row: Dictionary) -> bool: return not row["head"] and is_first(row)) \
				.map(func(row: Dictionary) -> int: return row["id"]))
		Sfx.play("antwort", -8.0, 0.0, self)


func _draw() -> void:
	var line := minf(38.0, (size.y - 150.0 - HEAD) / maxf(1.0, _rows.size()))
	var tall := HEAD + line * _rows.size() + 14.0
	var box := Rect2((size.x - WIDTH) * 0.5, maxf(HudKit.BELOW_ROUND + 8.0, (size.y - tall) * 0.5), WIDTH, tall)
	draw_style_box(Draw.panel(PartyTheme.GOLD), box)
	Draw.title(self, box.position + Vector2(0, 42), tr("KASSENSTURZ"), 32, PartyTheme.GOLD, WIDTH, HORIZONTAL_ALIGNMENT_CENTER)
	var heads := [tr("Verkauf"), tr("Trinkgeld"), tr("Ratten"), tr("Kasse")]
	for k in 4:
		_right(box.position + Vector2(COLUMNS[k], HEAD - 12.0), heads[k], 16, PartyTheme.SOFT)
	var done := _age >= LEAD + COUNT
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		var area := Rect2(box.position + Vector2(12, HEAD + i * line), Vector2(WIDTH - 24, line - 4.0))
		var crowned := done and is_first(row) and _best > 0.0
		var color: Color = row["color"]
		var leads: bool = row["head"] or _totals.size() == _rows.size() # Zeile, deren Summe zählt
		draw_style_box(Draw.flat(Color(1, 1, 1, 0.1 if row["me"] else 0.04), 6, PartyTheme.GOLD if crowned and leads else Color.TRANSPARENT, 2), area)
		if leads and _best > 0.0:
			var wide := area.size.x * float(row["parts"][Part.CASH]) * share_at(row["group"], _age) / _best
			if wide > 8.0:
				draw_style_box(Draw.flat(Color(color, 0.3), 6), Rect2(area.position, Vector2(wide, area.size.y)))
		var font_size := int(clampf(line * 0.56, 14.0, 21.0))
		var base := area.position.y + area.size.y * 0.5 + font_size * 0.36
		var left := area.position.x + (14.0 if leads else 34.0)
		if crowned and leads:
			Draw.symbol(self, &"crown", Vector2(left + 10.0, area.get_center().y), 11.0, PartyTheme.GOLD)
			left += 30.0
		var who := Draw.fit(row["name"], PartyTheme.TitleFont, font_size, box.position.x + COLUMNS[0] - 80.0 - left)
		Draw.title(self, Vector2(left, base), who, font_size, color)
		for k in 3:
			var amount := amount_at(row, k, _age)
			var sign := "+" if k == Part.RATS and amount > 0 else ""
			_right(Vector2(box.position.x + COLUMNS[k], base), sign + str(amount).replace("-", "−"), font_size - 2,
					HudKit.RED if amount < 0 else PartyTheme.SOFT)
		_right(Vector2(box.position.x + COLUMNS[3], base), ImbissHud.money(amount_at(row, Part.CASH, _age)), font_size + (2 if leads else 0),
				PartyTheme.GOLD if leads else PartyTheme.SOFT)


func _right(at: Vector2, text: String, font_size: int, color: Color) -> void:
	Draw.title(self, at - Vector2(200, 0), text, font_size, color, 200.0, HORIZONTAL_ALIGNMENT_RIGHT)
