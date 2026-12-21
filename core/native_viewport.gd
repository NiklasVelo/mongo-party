class_name NativeViewport
extends Control
## Zeigt eine 3D-Szene aus einer SubViewport in voller Bildschirmauflösung.
##
## Hintergrund: Das Projekt skaliert die Oberfläche im Modus "canvas_items" von
## 1280x720 hoch. Ein SubViewportContainer mit stretch würde die 3D-Szene nur in dieser
## logischen Auflösung rendern und dann hochskalieren (unscharf, dicke Kanten, z. B. auf
## 3440x1440). Hier wird die SubViewport stattdessen so groß wie die echten Pixel gemacht.
##
## Benutzung: var view := NativeViewport.new(); add_child(view); view.viewport.add_child(scene)
##
## Bewusst ein einfaches Control (kein TextureRect): Ein TextureRect übernimmt die Bildgröße
## als Mindestgröße, dann wächst die Fläche mit jedem Anpassen weiter (Rückkopplung bis der
## RAM voll ist). Hier hängt die Größe nur am Layout, gezeichnet wird in _draw.

const MAX_SIZE := Vector2i(7680, 4320)

var viewport := SubViewport.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	viewport.msaa_3d = Viewport.MSAA_4X


func _ready() -> void:
	# Erst hier einhängen: Unterklassen mit eigenem _init (PartyBackground) verloren das
	# add_child aus _init, die Bühne hing dann nicht im Baum und blieb schwarz.
	if viewport.get_parent() == null:
		add_child(viewport)
	resized.connect(_update_size)
	get_viewport().size_changed.connect(_update_size)
	_update_size()


func _update_size() -> void:
	# Logische Größe -> echte Pixel (Stretch-Faktor des Fensters und der Canvas-Ebene)
	var to_screen := get_viewport().get_final_transform() * get_global_transform_with_canvas()
	var pixels := size * to_screen.get_scale()
	# Obergrenze (8K): eine falsche Skalierung darf nie riesige Bildpuffer anlegen
	var target := Vector2i(clampi(roundi(pixels.x), 1, MAX_SIZE.x), clampi(roundi(pixels.y), 1, MAX_SIZE.y))
	if viewport.size != target:
		viewport.size = target
	queue_redraw()


func _draw() -> void:
	draw_texture_rect(viewport.get_texture(), Rect2(Vector2.ZERO, size), false)
