extends CanvasLayer
## Rückmeldung für alle Schießspiele: Trefferkreuz in der Bildmitte (mit kurzem Ton) und ein roter Bogen, der
## zeigt, woher der eigene Schaden kam.
##
##   const HitMarker := preload("res://minigames/shared/hit_marker.gd")
##   _marks = HitMarker.make(self)          # in setup()
##   _marks.hit()                            # ich habe getroffen; hit(true) = ausgeschaltet
##   _marks.hurt(schuetze.global_position)   # ich wurde getroffen, von dort; hurt() = von überall
##
## Nur auf dem Rechner des Betroffenen aufrufen, sobald der Server den Treffer gemeldet hat. Auf dem dedizierten
## Server ist alles folgenlos.

const HIT_TIME := 0.28
const KILL_TIME := 0.55
const HURT_TIME := 1.3
## Mehr Bögen gibt es nie zugleich; ein neuer aus derselben Richtung frischt den alten auf.
const MAX_ARCS := 5
const HIT_COLOR := Color(1, 1, 1)
const KILL_COLOR := Color(1.0, 0.3, 0.25)

## Ton des Treffers und des Ausschaltens (Namen aus core/sfx.gd), "" = stumm.
var hit_sound := "lampe_klick"
var kill_sound := "lampe_stufe"
## Verschiebt das Kreuz, wenn das Fadenkreuz nicht in der Bildmitte sitzt.
var center_offset := Vector2.ZERO
var arc_radius := 150.0

var _canvas: Control
var _hit := 0.0
var _hit_total := HIT_TIME
var _kill := false
var _kick := 0.0
var _arcs: Array = [] # { "from": Vector3 (INF = überall), "left", "strength" }
var _last_sound := -1000


static func make(game: Node) -> CanvasLayer:
	var marks: CanvasLayer = new()
	marks.name = "HitMarker"
	game.add_child(marks)
	return marks


func _ready() -> void:
	layer = 3
	set_process(false)
	if NetworkManager.is_dedicated_server():
		return
	_canvas = Control.new()
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.draw.connect(_draw_marks)
	add_child(_canvas)


## Eigener Treffer. strength > 1 macht das Kreuz größer (z. B. Kopftreffer).
func hit(kill := false, strength := 1.0) -> void:
	if _canvas == null:
		return
	if _hit <= 0.0 or kill or not _kill: # ein Treffer löscht kein gerade gezeigtes Ausschalten
		_kill = kill
		_hit_total = KILL_TIME if kill else HIT_TIME
		_hit = _hit_total
	_kick = clampf(strength, 0.6, 2.0)
	set_process(true)
	# Bei Dauerfeuer nicht öfter als 20-mal je Sekunde
	var now := Time.get_ticks_msec()
	var sound := kill_sound if kill else hit_sound
	if sound != "" and (kill or now - _last_sound >= 50):
		_last_sound = now
		Sfx.play(sound, -7.0, 0.04, self, 1.25 if kill else 1.7)


## Eigener Schaden von der Stelle from. strength 0.5 (Kratzer) bis 2 (schwer).
func hurt(from := Vector3.INF, strength := 1.0) -> void:
	if _canvas == null:
		return
	var fresh := { "from": from, "left": HURT_TIME, "strength": clampf(strength, 0.5, 2.0) }
	for i in _arcs.size():
		var old: Vector3 = _arcs[i]["from"]
		if old == from or old.is_finite() and from.is_finite() and absf(angle_difference(_angle_to(old), _angle_to(from))) < 0.3:
			_arcs[i] = fresh
			set_process(true)
			return
	_arcs.append(fresh)
	if _arcs.size() > MAX_ARCS:
		_arcs.pop_front()
	set_process(true)


func arc_count() -> int:
	return _arcs.size()


func is_hit_visible() -> bool:
	return _hit > 0.0


func clear() -> void:
	_hit = 0.0
	_arcs.clear()
	if _canvas:
		_canvas.queue_redraw()


func _process(delta: float) -> void:
	_hit = maxf(0.0, _hit - delta)
	for i in range(_arcs.size() - 1, -1, -1):
		_arcs[i]["left"] -= delta
		if _arcs[i]["left"] <= 0.0:
			_arcs.remove_at(i)
	_canvas.queue_redraw()
	set_process(_hit > 0.0 or not _arcs.is_empty())


## Winkel auf dem Bildschirm zu einer Stelle: 0 = vor mir (oben), im Uhrzeigersinn.
func _angle_to(from: Vector3) -> float:
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return 0.0
	var way := from - camera.global_position
	var forward := -camera.global_basis.z
	if Vector2(forward.x, forward.z).length() < 0.2: # Kamera schaut fast senkrecht nach unten
		forward = camera.global_basis.y
	return Vector2(forward.x, forward.z).angle_to(Vector2(way.x, way.z))


func _draw_marks() -> void:
	var middle := _canvas.size / 2.0 + center_offset
	for arc: Dictionary in _arcs:
		var fade := clampf(arc["left"] / HURT_TIME * 1.6, 0.0, 1.0)
		var strength: float = arc["strength"]
		var color := Color(1.0, 0.16, 0.12, 0.85 * fade)
		if not (arc["from"] as Vector3).is_finite():
			_canvas.draw_arc(middle, arc_radius, 0.0, TAU, 64, Color(color, color.a * 0.6), 5.0 + 3.0 * strength, true)
			continue
		var angle := _angle_to(arc["from"]) - PI / 2.0
		var half := 0.24 + 0.1 * strength
		var width := 7.0 + 5.0 * strength
		# Sichel: außen breit, zu den Enden spitz
		var shape := PackedVector2Array()
		for i in 17:
			var t := i / 16.0
			shape.append(middle + Vector2.from_angle(angle - half + t * half * 2.0) * (arc_radius + sin(t * PI) * width))
		for i in 17:
			var t := 1.0 - i / 16.0
			shape.append(middle + Vector2.from_angle(angle - half + t * half * 2.0) * (arc_radius - 1.0))
		_canvas.draw_colored_polygon(shape, color)
		var tip := middle + Vector2.from_angle(angle) * (arc_radius + width + 13.0)
		var out := Vector2.from_angle(angle)
		_canvas.draw_colored_polygon(PackedVector2Array([tip, tip - out * 11.0 + out.orthogonal() * 9.0,
				tip - out * 11.0 - out.orthogonal() * 9.0]), color)
	if _hit > 0.0:
		var t := _hit / _hit_total
		var pop := 1.0 + 0.7 * pow(t, 3.0)
		var inner := 7.0 * pop * _kick
		var outer := (17.0 if not _kill else 23.0) * pop * _kick
		var color := Color(KILL_COLOR if _kill else HIT_COLOR, minf(1.0, t * 2.5))
		for i in 4:
			var dir := Vector2.from_angle(PI / 4.0 + i * PI / 2.0)
			_canvas.draw_line(middle + dir * (inner - 1.5), middle + dir * (outer + 1.5), Color(PartyTheme.INK, color.a * 0.8), 6.5, true)
			_canvas.draw_line(middle + dir * inner, middle + dir * outer, color, 3.5, true)
