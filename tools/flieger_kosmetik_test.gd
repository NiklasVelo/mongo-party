extends Node
## Test der Flugzeuge (Kosmetik am Platz "plane") ohne Fenster, als Szene wegen der Autoloads:
##   godot --headless --path . res://tools/flieger_kosmetik_test.tscn
## Jedes Modell ist nur Optik: Trefferzonen, MGs, Pilot und Propellerrahmen bleiben gleich,
## Unbekanntes wird zum Standard-Doppeldecker, das Kosmetik-Fenster zeigt und probiert Flugzeuge.
## Endet mit 0 (alles gut) oder 1.

const Biplane := preload("res://minigames/flieger/biplane.gd")
const Wardrobe := preload("res://ui/wardrobe.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")

var _failed := 0
var _checks := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	_test_registry()
	_test_models()
	_test_player()
	await _test_wardrobe()
	_test_thumbs()
	NetworkManager.mode = NetworkManager.Mode.OFFLINE
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _planes() -> Array:
	return CosmeticRegistry.all().filter(func(c: Cosmetic) -> bool: return c.slot == Cosmetic.PLANE_SLOT)


## Kennungen stehen in Speicherständen: nie umbenennen.
func _test_registry() -> void:
	var ids := _planes().map(func(c: Cosmetic) -> String: return c.id)
	for id: String in ["flieger_rennflieger", "flieger_dreidecker", "flieger_wasserflugzeug", "flieger_duesenflieger",
			"flieger_papierflieger", "flieger_bruchpilot"]:
		_check(ids.has(id), "Flugzeug %s fehlt" % id)
	_check(_planes().any(func(c: Cosmetic) -> bool: return c.unlock_type == "start"), "kein Flugzeug von Anfang an")
	_check(Cosmetic.SLOT_NAMES.has(Cosmetic.PLANE_SLOT) and Cosmetic.SLOTS.has(Cosmetic.PLANE_SLOT), "Platz der Flugzeuge fehlt")
	var both := { "hair": "partyhut", "kart": "auto_badewanne", "plane": "flieger_dreidecker" }
	_check(CosmeticRegistry.sanitize(both) == both, "Hut, Auto und Flugzeug zusammen abgelehnt")
	_check(CosmeticRegistry.sanitize({ "plane": "auto_badewanne", "kart": "flieger_dreidecker" }).is_empty(),
			"Auto als Flugzeug oder Flugzeug als Auto angenommen")
	_check(CosmeticRegistry.sanitize({ "plane": "flieger_gibtsnicht", "hair": "partyhut" }) == { "hair": "partyhut" },
			"unbekanntes Flugzeug angenommen")
	# Alter Spielstand ohne Flugzeug: fliegt den Standard-Doppeldecker
	var data := CosmeticStats.normalize({ "equipped": { "hair": "partyhut" } })
	_check(not data["equipped"].has(Cosmetic.PLANE_SLOT), "alter Spielstand fliegt nicht den Doppeldecker")


## Trefferzonen als Liste [Teil, Lage, Größe], unabhängig vom Modell.
func _hitboxes(plane: Biplane) -> Array:
	var result := []
	for body in plane.find_children("*", "StaticBody3D", true, false):
		var shape: BoxShape3D = (body.get_child(0) as CollisionShape3D).shape
		result.append([body.get_meta("part"), body.get_meta("plane_id"), body.transform, shape.size, body.get_parent() == plane])
	return result


func _test_models() -> void:
	_check(_planes().size() >= 4, "zu wenige Flugzeuge")
	var plane := Biplane.new()
	add_child(plane)
	plane.build(0, Color.RED)
	var hitboxes := _hitboxes(plane)
	var seat := plane.character.transform
	var standard_meshes := plane._frame.get_child_count()
	_check(hitboxes.size() == 6, "Standard-Doppeldecker hat nicht 6 Trefferzonen")
	_check(plane.model == "" and plane._prop.position == Biplane.PROP_POS, "Standard-Propeller falsch")
	for cosmetic: Cosmetic in _planes():
		plane.set_cosmetics({ "hair": "partyhut", "plane": cosmetic.id })
		plane.spin_propeller(1.0 / 60.0, 0.5)
		_check(plane.model == cosmetic.id, cosmetic.id + " wird nicht gezeigt")
		_check(plane._frame.find_children("*", "MeshInstance3D", true, false).size() >= 2, cosmetic.id + " hat kein Modell")
		_check(_hitboxes(plane) == hitboxes, cosmetic.id + " ändert die Trefferzonen")
		_check(plane._frame.find_children("*", "CollisionObject3D", true, false).is_empty(), cosmetic.id + " kollidiert")
		_check(plane.character.transform == seat, cosmetic.id + " verschiebt den Piloten")
		_check(Biplane.PROP_BOX.grow(0.001).has_point(plane._prop.position), cosmetic.id + ": Propeller außerhalb des Rahmens")
		var size: Vector2 = (plane._prop.mesh as QuadMesh).size
		_check(size.x >= Biplane.PROP_SIZE_RANGE.x and size.x <= Biplane.PROP_SIZE_RANGE.y, cosmetic.id + ": Propeller zu groß oder zu klein")
		# Die Lackfarbe gilt: Teile mit "spieler" sind rot
		_check(_has_color(plane._frame, Color.RED), cosmetic.id + " hat nichts in der Spielerfarbe")
	# Unbekanntes, Unsinn und gar nichts: immer der Standard-Doppeldecker
	for ids: Dictionary in [{ "plane": "flieger_gibtsnicht" }, { "plane": "partyhut" }, { "plane": "auto_rakete" }, { "plane": 5 }, {}]:
		plane.set_cosmetics({ "plane": "flieger_dreidecker" })
		plane.set_cosmetics(ids)
		_check(plane.model == "" and plane._frame.get_child_count() == standard_meshes, "kein Doppeldecker bei %s" % ids)
		_check(plane._prop.position == Biplane.PROP_POS and is_equal_approx((plane._prop.mesh as QuadMesh).size.x, Biplane.PROP_SIZE),
				"Propeller nicht zurückgesetzt bei %s" % ids)
	_check(_hitboxes(plane) == hitboxes, "Trefferzonen nach dem Wechsel anders")
	# Abgeschossen: Trefferzonen aus, auch mit Kosmetik
	plane.set_cosmetics({ "plane": "flieger_wasserflugzeug" })
	plane.set_hitboxes(false)
	_check(plane.find_children("*", "StaticBody3D", true, false).all(func(b: StaticBody3D) -> bool: return b.collision_layer == 0),
			"Trefferzonen bleiben nach dem Abschuss an")
	plane.free()


func _has_color(root: Node, color: Color) -> bool:
	var wanted := color.srgb_to_linear()
	for mesh: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var arrays := mesh.mesh.surface_get_arrays(0)
		var colors: Variant = arrays[Mesh.ARRAY_COLOR]
		if colors is PackedColorArray and (colors as PackedColorArray).has(wanted):
			return true
	return false


## Das Flugzeug eines Spielers, auch wenn es sich ändert.
func _test_player() -> void:
	NetworkManager.players[7] = { "name": "S7", "color": 1, "ready": true, "order": 7,
			"cosmetics": { "plane": "flieger_duesenflieger", "kart": "auto_haifisch", "hair": "partyhut" } }
	var plane := Biplane.new()
	add_child(plane)
	plane.build(7, Color.RED)
	_check(plane.model == "flieger_duesenflieger", "Flugzeug des Spielers fehlt")
	_check(plane.plane_id == 7 and _hitboxes(plane).all(func(h: Array) -> bool: return h[1] == 7), "Trefferzonen gehören nicht dem Spieler")
	NetworkManager.players[7]["cosmetics"] = { "plane": "flieger_dreidecker" }
	NetworkManager.players_changed.emit()
	_check(plane.model == "flieger_dreidecker", "Wechsel des Flugzeugs kommt nicht an")
	NetworkManager.players[7]["cosmetics"] = { "plane": "flieger_gibtsnicht" }
	NetworkManager.players_changed.emit()
	_check(plane.model == "", "unbekanntes Flugzeug eines Spielers")
	NetworkManager.players.erase(7)
	NetworkManager.players_changed.emit()
	plane.free()


## Kosmetik-Fenster: Flugzeuge haben einen eigenen Platz und lassen sich anprobieren.
func _test_wardrobe() -> void:
	var wardrobe := Wardrobe.new()
	add_child(wardrobe)
	await get_tree().process_frame
	wardrobe._show_slot(Cosmetic.PLANE_SLOT)
	_check(wardrobe._list.find_children("*", "Button", true, false).size() == _planes().size() + 1, "Karten der Flugzeuge fehlen")
	_check(wardrobe._plane.visible and not wardrobe._character.visible and not wardrobe._kart.visible, "Figur sitzt nicht im Flieger")
	var labels := wardrobe._list.find_children("*", "Label", true, false).map(func(l: Label) -> String: return l.text)
	_check(labels.has("Doppeldecker"), "Karte des Standard-Doppeldeckers fehlt")
	var locked := _planes().filter(func(c: Cosmetic) -> bool: return not CosmeticProgress.is_unlocked(c))
	if not locked.is_empty():
		wardrobe._on_pressed(locked[0].id)
		await get_tree().process_frame
		_check(wardrobe._plane.model == locked[0].id, "Anprobe zeigt das Flugzeug nicht")
	_check(wardrobe._plane.find_children("*", "StaticBody3D", true, false).all(func(b: StaticBody3D) -> bool: return b.collision_layer == 0),
			"Vorschau hat Trefferzonen")
	wardrobe._process(0.1)
	wardrobe._show_slot("kart")
	_check(wardrobe._kart.visible and not wardrobe._plane.visible, "Kart fehlt")
	wardrobe._show_slot("hair")
	_check(wardrobe._character.visible and not wardrobe._plane.visible, "Figur fehlt")
	wardrobe.free()


## Vorschaubilder: Standard-Kart und Standard-Doppeldecker haben verschiedene Schlüssel.
func _test_thumbs() -> void:
	var thumbs := CosmeticThumbs.new()
	_check(thumbs._key(null, Cosmetic.PLANE_SLOT) != thumbs._key(null, Cosmetic.KART_SLOT), "gleiches Bild für Kart und Doppeldecker")
	_check(thumbs._key(CosmeticRegistry.get_cosmetic("flieger_dreidecker"), Cosmetic.PLANE_SLOT) == "flieger_dreidecker",
			"Schlüssel eines Flugzeugs")
	thumbs.free()
