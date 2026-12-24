extends Node
## Prüfbilder aller Kosmetiks durch die echten Anzeigen des Spiels, beschriftet auf einem Kontaktbogen, dazu
## Messwerte. Kein Test, nur zum Ansehen. Braucht Grafik (ohne Grafikkarte erst tools/software_grafik.sh ORDNER,
## dann ". ORDNER/gl.sh"):
##   godot --path . --audio-driver Dummy res://tools/kosmetik_schau.tscn -- --bilder ORDNER [--ansicht A,B]
##       [--platz hair,face] [--nur ID,ID+ID] [--spalten 10] [--einzeln]
## --ansicht: gesicht (Standard) = Kopfbild neben dem Namen, ui/face_thumbs.gd (Ranglisten, Abstimmung, Auslosung, Kopfreihe)
##            karte = Bild in Spind, Shop und Battle Pass, ui/cosmetic_thumbs.gd
##            figur = ganze Figur von vorn, von der Seite und von hinten (ohne Autos und Flugzeuge)
## --platz: nur diese Plätze (hair, face, beard, body, feet, kart, plane). --nur: nur diese Kennungen, mit „+“ zusammen
## getragen. --einzeln: dazu jedes Bild für sich als <ansicht>_<kennung>.png.
## Ergebnis: ORDNER/<ansicht>.png, bei „gesicht“ auch gesicht.tsv. Auffälliges ist rot umrandet: etwas ist am Bildrand
## abgeschnitten (o, u, l, r = oben, unten, links, rechts), der Kopf ist nicht ganz im Bild (erste Zahl, sichtbar
## < 100 %) oder viel kleiner als ohne Kosmetik (zweite Zahl, Größe < 40 %).

const CmdLine := preload("res://core/cmdline.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const FaceThumbs := preload("res://ui/face_thumbs.gd")
const CosmeticThumbs := preload("res://ui/cosmetic_thumbs.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const BACK := Color(0.16, 0.1, 0.27)
const PLAYER_COLOR := 3
const FIGURE_SIZE := Vector2i(200, 280)
## Kopf ohne Augen (character.tscn), in Figur-Koordinaten
const HEAD := AABB(Vector3(-0.26, 1.37, -0.24), Vector3(0.52, 0.5, 0.48))

var _dir := ""
var _single := false
var _table := PackedStringArray(["kennung\tplatz\tkopf_sichtbar\tkopf_groesse\tangeschnitten\tauffaellig"])
var _plain_size := 0.0


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("kosmetik_schau braucht Grafik (siehe Skriptkopf)")
		get_tree().quit(2)
		return
	_dir = CmdLine.get_value("bilder", "user://kosmetik_schau")
	_single = CmdLine.has_flag("einzeln")
	DirAccess.make_dir_recursive_absolute(_dir)
	NetworkManager.players[1] = { "name": "Schau", "color": PLAYER_COLOR, "ready": true, "order": 1, "cosmetics": {} }
	for view in CmdLine.get_value("ansicht", "gesicht").split(","):
		var cells: Array[Dictionary] = []
		match view:
			"gesicht": cells = await _faces()
			"karte": cells = await _cards()
			"figur": cells = await _figures()
			_:
				printerr("Ansicht '%s' gibt es nicht" % view)
				get_tree().quit(2)
				return
		if _single:
			for cell in cells:
				cell["texture"].get_image().save_png("%s/%s_%s.png" % [_dir, view, cell["id"]])
		await _save_sheet(cells, "%s/%s.png" % [_dir, view])
	get_tree().quit()


## Alle gewünschten Stücke als { Platz: Kennung }, in der Reihenfolge der Plätze.
func _wanted(slots: Array[String]) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if CmdLine.has_flag("nur"):
		for entry in CmdLine.get_value("nur").split(","):
			var worn := {}
			for id in entry.split("+"):
				var cosmetic := CosmeticRegistry.get_cosmetic(id)
				if cosmetic == null:
					printerr("Kosmetik '%s' gibt es nicht" % id)
				else:
					worn[cosmetic.slot] = id
			result.append(worn)
		return result
	var only := CmdLine.get_value("platz", ",".join(slots)).split(",")
	for slot in slots:
		for cosmetic in CosmeticRegistry.all():
			if cosmetic.slot == slot and slot in only:
				result.append({ slot: cosmetic.id })
	return result


# --- Gesicht -------------------------------------------------------------------------------------------

func _faces() -> Array[Dictionary]:
	var faces := FaceThumbs.new()
	add_child(faces)
	var list := _wanted(["hair", "face", "beard"])
	list.push_front({})
	var cells: Array[Dictionary] = []
	for worn in list:
		NetworkManager.players[1]["cosmetics"] = worn
		var target := TextureRect.new()
		faces.fill(target, 1)
		while target.texture == null:
			await get_tree().process_frame
		cells.append(_measure(worn, target.texture, faces._camera))
		target.free()
	faces.queue_free()
	var file := FileAccess.open(_dir + "/gesicht.tsv", FileAccess.WRITE)
	file.store_string("\n".join(_table) + "\n")
	return cells


func _measure(worn: Dictionary, texture: Texture2D, camera: Camera3D) -> Dictionary:
	var view := camera.global_transform.affine_inverse() * HEAD
	var half := camera.size / 2.0
	var head := Rect2(view.position.x, view.position.y, view.size.x, view.size.y)
	var seen := head.intersection(Rect2(-half, -half, camera.size, camera.size)).get_area() / head.get_area()
	if worn.is_empty():
		_plain_size = camera.size
	var share := _plain_size / camera.size
	var cut := _cut_edges(texture.get_image())
	var odd := seen < 0.999 or share < 0.4 or cut != ""
	var id := "+".join(worn.values()) if not worn.is_empty() else "ohne"
	_table.append("%s\t%s\t%d %%\t%d %%\t%s\t%s" % [id, "+".join(worn.keys()), roundi(seen * 100), roundi(share * 100), cut, "ja" if odd else ""])
	return { "id": id, "texture": texture, "odd": odd, "note": "%d %% / %d %% %s" % [roundi(seen * 100), roundi(share * 100), cut] }


## Ränder, an denen das Bild etwas abschneidet: o(ben), u(nten), l(inks), r(echts).
func _cut_edges(image: Image) -> String:
	var last := image.get_size() - Vector2i.ONE
	var found := {}
	for x in image.get_width():
		for edge: Array in [["o", 0], ["u", last.y]]:
			if image.get_pixel(x, edge[1]).a > 0.5:
				found[edge[0]] = true
	for y in image.get_height():
		for edge: Array in [["l", 0], ["r", last.x]]:
			if image.get_pixel(edge[1], y).a > 0.5:
				found[edge[0]] = true
	return "".join(found.keys())


# --- Karte und Figur -----------------------------------------------------------------------------------

func _cards() -> Array[Dictionary]:
	var thumbs := CosmeticThumbs.new()
	add_child(thumbs)
	var cells: Array[Dictionary] = []
	for worn in _wanted(Cosmetic.SLOTS):
		for id: String in worn.values():
			var target := TextureRect.new()
			thumbs.fill(target, CosmeticRegistry.get_cosmetic(id), false)
			while target.texture == null:
				await get_tree().process_frame
			var cut := _cut_edges(target.texture.get_image())
			cells.append({ "id": id, "texture": target.texture, "odd": cut != "", "note": cut })
			target.free()
	thumbs.queue_free()
	return cells


func _figures() -> Array[Dictionary]:
	var viewport := _make_viewport(FIGURE_SIZE * Vector2i(3, 1))
	viewport.own_world_3d = true
	viewport.msaa_3d = Viewport.MSAA_4X
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, PI - 0.5, 0)
	viewport.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.58, 0.66)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.environment = env
	camera.size = 2.8
	viewport.add_child(camera)
	camera.look_at_from_position(Vector3(0, 1.75, -6), Vector3(0, 1.2, 0))
	camera.current = true
	var cells: Array[Dictionary] = []
	var slots := Cosmetic.SLOTS.filter(func(slot: String) -> bool: return not slot in Cosmetic.VEHICLE_SLOTS)
	for worn in _wanted(Array(slots, TYPE_STRING, "", null)):
		var row := Node3D.new()
		viewport.add_child(row)
		for i in 3:
			var figure: Character = CharacterScene.instantiate()
			row.add_child(figure)
			figure.set_name_visible(false)
			figure.set_color(NetworkManager.get_player_color(1))
			figure.set_cosmetics(worn)
			figure.process_mode = Node.PROCESS_MODE_DISABLED
			# Die Kamera schaut nach +Z, links im Bild ist +X
			figure.position.x = (1 - i) * 2.0
			figure.rotation.y = [0.35, PI / 2.0, PI + 0.35][i]
		var image := await _snap(viewport)
		row.free()
		cells.append({ "id": "+".join(worn.values()), "texture": ImageTexture.create_from_image(image) })
	viewport.queue_free()
	return cells


# --- Kontaktbogen --------------------------------------------------------------------------------------

func _save_sheet(cells: Array[Dictionary], path: String) -> void:
	if cells.is_empty():
		return
	var picture: Vector2 = cells[0]["texture"].get_size()
	var cell_size := picture + Vector2(8, 40)
	var columns := mini(cells.size(), CmdLine.get_value("spalten", str(maxi(1, int(1700.0 / cell_size.x)))).to_int())
	# Höher als 16384 Pixel kann keine Textur sein: lieber mehr Spalten
	columns = maxi(columns, ceili(cells.size() / floorf(16000.0 / cell_size.y)))
	var viewport := _make_viewport(Vector2i(cell_size) * Vector2i(columns, ceili(float(cells.size()) / columns)))
	var back := ColorRect.new()
	back.color = BACK
	back.size = viewport.size
	viewport.add_child(back)
	for i in cells.size():
		var cell := cells[i]
		var at := Vector2(i % columns, i / columns) * cell_size
		var frame := ReferenceRect.new()
		frame.editor_only = false
		frame.border_color = Color(1, 0.25, 0.25) if cell.get("odd", false) else Color(1, 1, 1, 0.15)
		frame.border_width = 3.0 if cell.get("odd", false) else 1.0
		frame.position = at + Vector2(3, 3)
		frame.size = picture + Vector2(2, 2)
		var rect := TextureRect.new()
		rect.texture = cell["texture"]
		rect.position = at + Vector2(4, 4)
		var label := Label.new()
		label.text = "%s\n%s" % [cell["id"], cell.get("note", "")]
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_constant_override("line_spacing", -3)
		label.clip_text = true
		label.position = at + Vector2(4, picture.y + 6)
		label.size = Vector2(picture.x, 32)
		for node: Control in [rect, frame, label]:
			viewport.add_child(node)
	(await _snap(viewport)).save_png(path)
	viewport.queue_free()
	print("Kontaktbogen: ", path)


func _make_viewport(size: Vector2i) -> SubViewport:
	var viewport := SubViewport.new()
	viewport.size = size
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(viewport)
	return viewport


func _snap(viewport: SubViewport) -> Image:
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()
