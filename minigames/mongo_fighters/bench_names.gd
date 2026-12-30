extends RefCounted
## Namen auf der Tribüne (Ausgeschiedene im Turnier, Wartende im Staffelkampf): Dort sitzen bis zu zehn Leute dicht nebeneinander. Die Namen sind kleiner als
## in der Arena und stehen auf Zeilen: Jeder nimmt die erste, auf der er weder auf einem anderen Namen (auch dem eines Kämpfers) noch hinter einer Anzeige liegt.
## Gerechnet wird auf dem Bildschirm, denn die Kamera rückt mit den Kämpfern näher und weiter weg. Nur Optik.

const FighterView := preload("res://minigames/mongo_fighters/fighter_view.gd")

const FONT_SIZE := 30
## Zeilen in der Reihenfolge, in der sie versucht werden: über dem Kopf, darüber, notfalls (unter einer Anzeige) davor, dann auf dem Gesicht, zuletzt unten vor der Bank.
const LINES: Array[int] = [0, 1, 2, -3, -4, -2, -1, -5, -6, -7, -8]
const LINE_GAP := 2.0
const GAP := 8.0
## So viel mehr Platz (Bildpunkte) muss auf einer besseren Zeile sein, damit ein Name zurückkehrt; sonst spränge er hin und her.
const RETURN_GAP := 10.0
## So schnell gleitet ein Name auf seine neue Zeile (1/s).
const SLIDE := 14.0

var _line: Dictionary = {} # Spieler -> gewählte Zeile
var _shown: Dictionary = {} # Spieler -> gezeigte Höhe über der ersten Zeile (Bildpunkte)
var rects: Dictionary = {} # Spieler -> Platz des Namens auf dem Bildschirm (für Tests)


## views: alle Figuren (Spieler -> FighterView), taken: Anzeigen auf dem Bildschirm. delta < 0: sofort an den Platz.
func update(views: Dictionary, camera: Camera3D, taken: Array[Rect2], delta: float) -> void:
	rects.clear()
	var screen := camera.get_viewport().get_visible_rect()
	var busy: Array[Rect2] = taken.duplicate()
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
	for entry: Array in sitting:
		var id: int = entry[1]
		var tag := _tag(views[id])
		var scale := tag.global_basis.x.length() # große Helden haben größere Schilder, hier sollen alle gleich sein
		tag.font_size = roundi(FONT_SIZE / scale)
		var letter := _letter(tag, camera)
		var font := tag.font if tag.font else ThemeDB.fallback_font
		var size := font.get_string_size(tag.text, HORIZONTAL_ALIGNMENT_LEFT, -1, tag.font_size) * letter
		var own := camera.unproject_position(tag.global_position)
		var at := Vector2(own.x, top)
		var step := roundf(font.get_height(FONT_SIZE) * letter / scale + LINE_GAP)
		var free := func(line: int, more: float) -> bool:
			var rect := Rect2(at - size / 2.0 - Vector2(0, line * step), size).grow_individual(GAP + more, 0, GAP + more, 0)
			return not busy.any(func(other: Rect2) -> bool: return other.intersects(rect))
		var old: int = _line.get(id, 99)
		_line[id] = 0
		for line in LINES:
			if free.call(line, 0.0 if line == old or old == 99 or not free.call(old, 0.0) else RETURN_GAP):
				_line[id] = line
				break
		var goal: float = _line[id] * step
		_shown[id] = goal if delta < 0.0 or not _shown.has(id) else lerpf(_shown[id], goal, 1.0 - exp(-SLIDE * delta))
		tag.offset.y = (_shown[id] + own.y - top) / letter
		rects[id] = Rect2(at - size / 2.0 - Vector2(0, goal), size)
		busy.append(rects[id])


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


static func _tag(view: FighterView) -> Label3D:
	return view.character.get_node("Model/NameTag")
