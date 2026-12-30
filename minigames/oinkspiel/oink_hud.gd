extends RefCounted
## Anzeigen des Oinkspiels. Jede hat ihren festen Platz, nie stehen zwei Texte an derselben Stelle:
##   oben Mitte     Uhr, darunter die Tafel (Einpegeln, Countdown), die im Spiel verschwindet
##   oben rechts    nur im Team: Durchschnitt je Team
##   unten Mitte    Mikrofon an oder aus, Pegel mit Schwelle bzw. Atem, was man tun kann

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Draw := HudKit.Draw

var clock: HudKit.Clock
var board: Banner
var meter: Meter
var teams: HudKit.Board


func _init(game: Minigame) -> void:
	var layer := HudKit.make(game)
	clock = layer.add(HudKit.Clock.new(), HudKit.TOP)
	board = layer.add(Banner.new(), HudKit.TOP, Vector2(0, 60))
	meter = layer.add(Meter.new(), HudKit.BOTTOM)
	if game.is_team_mode():
		teams = layer.add(HudKit.Board.new(), HudKit.TOP_RIGHT)
		teams.width = 250.0
		teams.title = "Schnitt je Kopf" # loc


## Tafel oben: eine große Zeile, eine kleine, bei der Frage nach dem Mikrofon dazu zwei Tasten.
class Banner extends HudKit.Widget:
	var _big := ""
	var _small := ""
	var _choices: Array = []
	var _pop := 0.0

	func _init() -> void:
		super()
		size = Vector2(780, 100)
		hide()

	## Fertig übersetzte Texte; Tasten als Platzhalter ({jump}). big = "": weg.
	func show_text(big: String, small := "", choices: Array = []) -> void:
		visible = big != ""
		if big == _big and small == _small and choices == _choices:
			return
		if big != _big:
			_pop = 1.0
		_big = big
		_small = small
		_choices = choices
		size.y = 64.0 + (34.0 if small != "" else 0.0) + (40.0 if not choices.is_empty() else 0.0)
		touch()

	func _tick(delta: float) -> bool:
		if _pop <= 0.0:
			return false
		_pop = maxf(0.0, _pop - delta * 4.0)
		return true

	func _draw() -> void:
		draw_style_box(Draw.panel(), Rect2(Vector2.ZERO, size))
		Draw.title(self, Vector2(16, 46), Keybinds.fill(_big), 36 + int(_pop * 8.0), PartyTheme.GOLD, size.x - 32, HORIZONTAL_ALIGNMENT_CENTER)
		if _small != "":
			Draw.text(self, Vector2(16, 80), Keybinds.fill(_small), 19, PartyTheme.SOFT, size.x - 32, HORIZONTAL_ALIGNMENT_CENTER)
		var wide := (size.x - 48.0) / maxi(1, _choices.size())
		for i in _choices.size():
			var rect := Rect2(16.0 + i * (wide + 16.0), size.y - 44.0, wide, 34.0)
			draw_style_box(Draw.flat(Color(0.24, 0.17, 0.34), 8, PartyTheme.GOLD if i == 0 else PartyTheme.SOFT, 2), rect)
			Draw.title(self, Vector2(rect.position.x + 8, rect.position.y + 24), Keybinds.fill(_choices[i]), 18, Color.WHITE,
					rect.size.x - 16, HORIZONTAL_ALIGNMENT_CENTER)


## Leiste unten: Lämpchen und Zustand des Mikrofons, darunter der Balken, darunter ein Hinweis.
class Meter extends HudKit.Widget:
	const LOW := -60.0
	const HIGH := -6.0
	var on := false ## Mikrofon an
	var status := ""
	var hint := ""
	var level := LOW ## Pegel in dB (Mikrofon)
	var threshold := LOW ## INF: wird noch gemessen
	var breath := 1.0 ## 0 bis 1 (Taste)
	var choked := false
	var _time := 0.0
	var _flash := 0.0

	func _init() -> void:
		super()
		size = Vector2(620, 96)

	func flash() -> void:
		_flash = 1.0

	func _tick(delta: float) -> bool:
		_time += delta
		_flash = maxf(0.0, _flash - delta * 5.0)
		return true

	static func share(db: float) -> float:
		return clampf(inverse_lerp(LOW, HIGH, db), 0.0, 1.0)

	func _draw() -> void:
		draw_style_box(Draw.panel(HudKit.RED if on else HudKit.PANEL_BORDER), Rect2(Vector2.ZERO, size))
		var lamp := HudKit.RED if on else Color(0.45, 0.42, 0.52)
		if on:
			draw_circle(Vector2(24, 21), 10.0 + 2.0 * sin(_time * 5.0), Color(lamp, 0.3))
		draw_circle(Vector2(24, 21), 7.0, lamp)
		Draw.title(self, Vector2(42, 28), Keybinds.fill(status), 18, Color.WHITE, size.x - 58)
		var bar := Rect2(16, 38, size.x - 32, 24)
		draw_style_box(Draw.flat(Color(PartyTheme.INK, 0.85), 8, Color(1, 1, 1, 0.22), 2), bar)
		var inner := bar.grow(-3)
		if on:
			var loud := level >= threshold
			_fill(inner, share(level), HudKit.GREEN if loud else Color(0.55, 0.5, 0.75))
			if is_finite(threshold):
				var x := inner.position.x + inner.size.x * share(threshold)
				draw_line(Vector2(x, bar.position.y - 3), Vector2(x, bar.end.y + 3), PartyTheme.GOLD, 3.0)
		else:
			_fill(inner, breath, HudKit.RED if choked else HudKit.GREEN if breath >= 1.0 else Color(0.55, 0.5, 0.75))
		if _flash > 0.0:
			draw_style_box(Draw.flat(Color(1, 0.8, 0.85, _flash * 0.6), 8), bar)
		Draw.text(self, Vector2(16, 84), Keybinds.fill(hint), 15, PartyTheme.SOFT, size.x - 32, HORIZONTAL_ALIGNMENT_CENTER)

	func _fill(rect: Rect2, part: float, color: Color) -> void:
		if part > 0.004:
			draw_rect(Rect2(rect.position, Vector2(rect.size.x * part, rect.size.y)), color)
