extends Node3D
## Startampel im Kartrennen: hängt am Tor über der Startlinie und steht dazu groß oben in der Anzeige. Im Countdown des Frameworks
## (3-2-1) geht je Sekunde ein rotes Licht an, mit dem Start werden alle grün. Reine Anzeige: Grün hängt an derselben Stelle
## im Code, die das Gas freigibt (kartrennen.gd, start), kommt also auf keinem Rechner früher oder später als die Freigabe,
## und die Rennzeit beginnt wie ohne Ampel.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const LAMPS := 3
const GREEN := LAMPS + 1
## So lange nach dem Start leuchtet sie grün
const GREEN_TIME := 1.6
const RED_ON := Color(3.2, 0.25, 0.15)
const GREEN_ON := Color(0.3, 3.0, 0.6)
const RED_OFF := Color(0.17, 0.04, 0.05)
const HOUSING := Color(0.09, 0.09, 0.12)

## 0 = aus, 1 bis LAMPS = so viele rote Lichter, GREEN = freie Fahrt
var stage := 0
var panel: LightPanel
var _lamps: Array[StandardMaterial3D] = []
var _since := 0.0 # Sekunden seit dem Start


## Zustand der Ampel: running = das Rennen ist freigegeben, sonst zählt die Restzeit des Countdowns.
static func stage_of(running: bool, phase: int, left: float) -> int:
	if running:
		return GREEN
	return clampi(LAMPS + 1 - ceili(left), 1, LAMPS) if phase == GameManager.Phase.COUNTDOWN else 0


## Steht im Tor (Ursprung auf der Startlinie, -Z ist die Fahrtrichtung), Lichter zur Startaufstellung. hud: Anzeige des Rennens.
func build(hud: Control) -> void:
	_box(Vector3(5.0, 1.3, 0.3), Vector3(0, 4.3, 0.1), HOUSING)
	for x: float in [-2.1, 2.1]:
		_box(Vector3(0.12, 0.7, 0.12), Vector3(x, 5.0, 0.1), HOUSING)
	for i in LAMPS:
		var at := Vector3((i - (LAMPS - 1) / 2.0) * 1.55, 4.3, 0.28)
		_disc(0.6, at, HOUSING.lightened(0.25))
		_lamps.append(_disc(0.5, at + Vector3(0, 0, 0.04), RED_OFF))
	panel = LightPanel.new()
	hud.add_child(panel)


## Jedes Bild: Lichter und Töne nachziehen.
func follow(running: bool, delta: float) -> void:
	_since = _since + delta if running else 0.0
	var now := stage_of(running, GameManager.phase, GameManager.get_phase_time_left())
	if now == GREEN and _since > GREEN_TIME:
		now = 0
	panel.visible = now > 0
	panel.modulate.a = 1.0 if now < GREEN else clampf((GREEN_TIME - _since) / 0.35, 0.0, 1.0)
	if now == stage:
		return
	stage = now
	panel.stage = now
	panel.queue_redraw()
	for i in LAMPS:
		_lamps[i].albedo_color = GREEN_ON if now == GREEN else (RED_ON if i < now else RED_OFF)
	if now == GREEN:
		Sfx.play("pieps", -5.0, 0.0, self, 2.0)
	elif now > 0:
		Sfx.play("pieps", -9.0, 0.0, self)


func is_shown() -> bool:
	return panel.visible


func _box(size: Vector3, at: Vector3, color: Color) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.position = at
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	node.material_override = mat
	add_child(node)


func _disc(radius: float, at: Vector3, color: Color) -> StandardMaterial3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 0.08
	mesh.radial_segments = 20
	mesh.rings = 1
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.rotation.x = PI / 2.0
	node.position = at
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED # über 1 glüht es; später ändert sich nur die Farbe
	mat.albedo_color = color
	node.material_override = mat
	add_child(node)
	return mat


## Dieselbe Ampel in der Anzeige: Von hinten in der Startaufstellung ist das Tor weit weg.
class LightPanel extends Control:
	const SIZE := Vector2(232, 82)
	var stage := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		add_to_group(HudKit.TOP_GROUP)
		set_anchors_preset(Control.PRESET_CENTER_TOP)
		offset_left = -SIZE.x / 2.0
		offset_right = SIZE.x / 2.0
		offset_top = 62.0
		offset_bottom = 62.0 + SIZE.y

	func _draw() -> void:
		var go := stage == LAMPS + 1
		draw_style_box(HudKit.Draw.panel(HudKit.GREEN if go else HudKit.PANEL_BORDER, Color(0.07, 0.05, 0.11, 0.94), 3, 20), Rect2(Vector2.ZERO, SIZE))
		for i in LAMPS:
			var at := Vector2(SIZE.x / 2.0 + (i - (LAMPS - 1) / 2.0) * 70.0, SIZE.y / 2.0)
			var color := HudKit.GREEN if go else HudKit.RED
			if go or i < stage:
				draw_circle(at, 35.0, Color(color, 0.22))
				draw_circle(at, 28.0, color)
				draw_circle(at + Vector2(-8, -9), 8.0, Color(1, 1, 1, 0.5))
			else:
				draw_circle(at, 28.0, Color(0.2, 0.08, 0.12))
