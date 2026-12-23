extends Control
## Das gesuchte Wort als Reihe von Kacheln: leer = noch verdeckt, aufgedeckte Buchstaben klappen auf.
## Lange Wörter machen die Kacheln schmaler, sodass die Reihe immer in max_width passt.

const MAX_TILE := 46.0
const GAP := 5.0

var max_width := 640.0

var _word := ""
var _gold := false
var _caption := ""
var _flip: Array[float] = [] # 0 = gerade umgedreht, 1 = ruhig


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## mask: Buchstaben, „_“ für verdeckt. gold = das ganze Wort ist bekannt. caption steht links davor.
func show_word(mask: String, gold := false, caption := "") -> void:
	if mask == _word and gold == _gold and caption == _caption:
		return
	var old := _word
	_word = mask
	_gold = gold
	_caption = caption
	_flip.resize(mask.length())
	for i in mask.length():
		_flip[i] = 1.0 if old.length() == mask.length() and old[i] == mask[i] else -0.04 * i
	set_process(true)
	queue_redraw()


func _process(delta: float) -> void:
	var busy := false
	for i in _flip.size():
		if _flip[i] < 1.0:
			_flip[i] = minf(1.0, _flip[i] + delta * 3.0)
			busy = true
	if busy:
		queue_redraw()
	else:
		set_process(false)


## Wo wirklich etwas steht: Die Reihe ist schmaler als das Control (tools/rundenanzeige_test.gd).
func hud_rects() -> Array[Rect2]:
	if _word == "":
		return []
	var total := _caption_width() + _word.length() * (_tile_width() + GAP) - GAP
	return [Rect2((size.x - total) / 2.0, 0.0, total, size.y)]


func _caption_width() -> float:
	return PartyTheme.TitleFont.get_string_size(_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x + 14.0 if _caption != "" else 0.0


func _tile_width() -> float:
	return minf(MAX_TILE, (max_width - _caption_width()) / _word.length() - GAP)


func _draw() -> void:
	if _word == "":
		return
	var font := PartyTheme.TitleFont
	var before := _caption_width()
	var wide := _tile_width()
	var x := hud_rects()[0].position.x
	var tall := size.y
	if _caption != "":
		draw_string_outline(font, Vector2(x, tall * 0.7), _caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, 8, PartyTheme.INK)
		draw_string(font, Vector2(x, tall * 0.7), _caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color.WHITE)
		x += before
	for i in _word.length():
		var letter := _word[i]
		var turn := clampf(_flip[i], 0.0, 1.0)
		var squash := absf(cos(turn * PI)) if turn < 1.0 else 1.0
		var hidden := letter == "_" or turn < 0.5
		if letter != " ":
			var rect := Rect2(x, tall * (1.0 - squash) / 2.0, wide, tall * squash)
			var fill := Color(0.24, 0.16, 0.38, 0.95) if hidden else (PartyTheme.GOLD if _gold else Color(0.98, 0.95, 0.86))
			var edge := PartyTheme.VIOLET if hidden else fill.darkened(0.35)
			draw_style_box(PartyTheme.box(fill, edge, 2, 8), rect)
			if hidden:
				draw_rect(Rect2(x + wide * 0.22, tall * 0.78, wide * 0.56, 3), Color(1, 1, 1, 0.55 * squash))
			elif squash > 0.4:
				var font_size := int(minf(30.0, wide * 0.78))
				draw_string(font, Vector2(x, tall * 0.5 + font_size * 0.35), letter, HORIZONTAL_ALIGNMENT_CENTER, wide, font_size, PartyTheme.INK)
		x += wide + GAP
