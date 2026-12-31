extends RefCounted
## Namen auf der Tribüne (Ausgeschiedene im Turnier, Wartende im Staffelkampf): Dort sitzen bis zu zehn Leute dicht nebeneinander. Die Namen sind kleiner als
## in der Arena und stehen auf Zeilen: Jeder nimmt die erste, auf der er weder auf einem anderen Namen (auch dem eines Kämpfers) noch hinter einer Anzeige liegt.
## Gerechnet wird auf dem Bildschirm, denn die Kamera rückt mit den Kämpfern näher und weiter weg. Nur Optik.

const FighterView := preload("res://minigames/mongo_fighters/fighter_view.gd")

const FONT_SIZE := 30
## Zeilen in der Reihenfolge, in der sie versucht werden: über dem Kopf, darüber, notfalls (unter einer Anzeige) davor, dann auf dem Gesicht, zuletzt unten vor der Bank.
const LINES: Array[int] = [0, 1, 2, -3, -4, -2, -1, -5, -6, -7, -8, -9]
const LINE_GAP := 2.0
const GAP := 8.0
## So viel mehr Platz (Bildpunkte) muss auf einer besseren Zeile sein, damit ein Name zurückkehrt; sonst spränge er hin und her.
const RETURN_GAP := 10.0
## So lange (s) steht ein Name mindestens auf einer Zeile, bevor er auf eine bessere zurückkehrt.
const STAY := 0.8
## So lange (s) blendet ein Name auf seiner neuen Zeile ein. Er springt dorthin: Beim Gleiten liefe er über die anderen hinweg.
const FADE := 0.2

var _line: Dictionary = {} # Spieler -> gewählte Zeile
var _shown: Dictionary = {} # Spieler -> [gezeigte Zeile, wie lange schon (s)]
var rects: Dictionary = {} # Spieler -> Platz des Namens auf dem Bildschirm (für Tests)


## views: alle Figuren (Spieler -> FighterView), taken: Anzeigen auf dem Bildschirm. delta < 0: sofort an den Platz.
func update(views: Dictionary, camera: Camera3D, taken: Array[Rect2], delta: float) -> void:
	rects.clear()
	var screen := camera.get_viewport().get_visible_rect()
	var busy: Array[Rect2] = taken.duplicate()
	busy.append(Rect2(-screen.size.x, -screen.size.y, 3.0 * screen.size.x, screen.size.y)) # über dem Bildrand liest es niemand
	var sitting: Array = []
	for id: int in views:
		var view: FighterView = views[id]
		if view.seated and view.is_visible_in_tree() and not camera.is_position_behind(view.position):
			var x := camera.unproject_position(view.position).x
			if x > 0.0 and x < screen.size.x:
				sitting.append([x, id])
				continue
		_release(view, id)
		if not view.seated and view.is_visible_in_tree() and not camera.is_position_behind(view.position):
			busy.append(fighter_rect(view, camera))
	sitting.sort()
	var top := INF # alle auf gleicher Höhe, auch wenn die Helden verschieden groß sind
	for entry: Array in sitting:
		top = minf(top, camera.unproject_position(_tag(views[entry[1]]).global_position).y)
	top = maxf(top, 0.0) # Köpfe über dem Bildrand (Schlussbild): Die Namen stehen dann davor
	if delta < 0.0:
		_line.clear()
	var spots: Dictionary = {} # Spieler -> [Schild, Bildpunkte je Schriftpunkt, Größe, Mitte auf der ersten Zeile, Zeilenhöhe]
	for entry: Array in sitting:
		var tag := _tag(views[entry[1]])
		var scale := tag.global_basis.x.length() # große Helden haben größere Schilder, hier sollen alle gleich sein
		tag.font_size = roundi(FONT_SIZE / scale)
		var letter := _letter(tag, camera)
		var font := tag.font if tag.font else ThemeDB.fallback_font
		spots[entry[1]] = [tag, letter, font.get_string_size(tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tag.font_size) * letter,
				Vector2(camera.unproject_position(tag.global_position).x, top), roundf(font.get_height(FONT_SIZE) * letter / scale + LINE_GAP)]
	# Erst bleibt jeder, dessen Zeile noch frei ist, dann suchen die anderen. Sonst stieße einer den nächsten an, und in jedem Kampf
	# liefen ständig Namen übereinander weg.
	for id: int in spots:
		if _line.has(id):
			if _is_free(spots[id], _line[id], 0.0, busy, id):
				rects[id] = _rect(spots[id], _line[id])
			else:
				_line.erase(id)
	for id: int in spots:
		var kept := _line.has(id)
		for line in LINES:
			if kept and (line == _line[id] or _shown[id][1] < STAY):
				break
			if _is_free(spots[id], line, RETURN_GAP if kept else 0.0, busy, id):
				_line[id] = line
				break
		if not _line.has(id): # sehr voll: zur Not ohne Abstand zum Nachbarn
			var tight := LINES.filter(func(line: int) -> bool: return _is_free(spots[id], line, -GAP, busy, id))
			_line[id] = 0 if tight.is_empty() else tight[0]
		rects[id] = _rect(spots[id], _line[id])
		var tag: Label3D = spots[id][0]
		var shown: Array = _shown.get(id, [_line[id], STAY])
		_shown[id] = [_line[id], STAY if delta < 0.0 else (shown[1] + delta if shown[0] == _line[id] else 0.0)]
		_set_alpha(tag, minf(1.0, _shown[id][1] / FADE))
		tag.offset.y = (_line[id] * spots[id][4] + camera.unproject_position(tag.global_position).y - top) / spots[id][1]


static func _set_alpha(tag: Label3D, alpha: float) -> void:
	tag.modulate.a = alpha
	tag.outline_modulate.a = alpha


static func _rect(spot: Array, line: int) -> Rect2:
	return Rect2(spot[3] - spot[2] / 2.0 - Vector2(0, line * spot[4]), spot[2])


## Berührt der Name auf dieser Zeile weder eine Anzeige oder einen Kämpfer (busy) noch einen anderen Namen der Tribüne?
func _is_free(spot: Array, line: int, more: float, busy: Array[Rect2], id: int) -> bool:
	var rect := _rect(spot, line).grow_individual(GAP + more, 0, GAP + more, 0)
	return not busy.any(func(other: Rect2) -> bool: return other.intersects(rect)) \
			and not rects.keys().any(func(other: int) -> bool: return other != id and rects[other].intersects(rect))


## Name eines Kämpfers auf dem Bildschirm, als stünde er am Boden: Bei jedem Sprung sollen die Namen dahinter nicht ausweichen.
static func fighter_rect(view: FighterView, camera: Camera3D) -> Rect2:
	var tag := _tag(view)
	var font := tag.font if tag.font else ThemeDB.fallback_font
	var size := font.get_string_size(tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tag.font_size) * _letter(tag, camera)
	return Rect2(camera.unproject_position(tag.global_position - Vector3(0, view.position.y, 0)) - size / 2.0, size)


## Bildpunkte je Schriftpunkt: Das Schild ist immer gleich groß, nur die Größe des Helden zählt.
static func _letter(tag: Label3D, camera: Camera3D) -> float:
	return tag.pixel_size * tag.global_basis.x.length() * camera.get_viewport().get_visible_rect().size.y / (2.0 * tan(deg_to_rad(camera.fov / 2.0)))


## Wer kämpft (oder nicht zu sehen ist), trägt den Namen wieder wie überall.
func _release(view: FighterView, id: int) -> void:
	if not _line.erase(id):
		return
	_shown.erase(id)
	var tag := _tag(view)
	tag.font_size = 48
	tag.offset.y = 0.0
	_set_alpha(tag, 1.0)


static func _tag(view: FighterView) -> Label3D:
	return view.character.get_node("Model/NameTag")
