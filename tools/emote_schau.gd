extends Node3D
## Prüfbilder und Messwerte zu Emotes: spielt sie auf der echten Figur mit festen Schritten und legt je Auftrag eine
## Reihe Bilder untereinander. Kein Test, nur zum Ansehen. Braucht Grafik (ohne Grafikkarte erst
## tools/software_grafik.sh ORDNER, dann ". ORDNER/gl.sh"):
##   JOBS="weinen||60||sit;kopfstand|miku_twintails,high_heels|30|2.5" OUT=bild.png \
##     godot --path . --audio-driver Dummy --fixed-fps 30 res://tools/emote_schau.tscn
## Ein Auftrag: EMOTE|KOSMETIK,…|WINKEL|ABBRUCH|HALTUNG, mit ";" getrennt, alles außer EMOTE darf leer bleiben.
##   WINKEL in Grad: 0 von vorn, 90 von der Seite. ABBRUCH: Sekunde, in der das Emote abgebrochen wird.
##   HALTUNG: idle (Standard), sit, run oder eine andere Animation aus character.gd.
## Umgebung: N Bilder je Reihe (12), SIZE eines Bildes (210x270), DIST Abstand in m (5.6; 16 = Lobby von weitem),
##   REIHE=1 stellt alle Aufträge nebeneinander in ein Bild wie in der Lobby (Winkel und Abbruch zählen dann nicht),
##   FROM und LEN Zeitraum in s (0 bis Ende + 0.4), VORSCHAU=1 statt dessen alle Vorschaubilder aus Spind und Shop.
## Messwerte je Auftrag (Zeile „MESS“): tiefster Punkt der Figur, wie tief ein Arm in Kopf und Rumpf steckt, größtes
## Tempo der Hand und das in den ersten 0,12 s (über 10 m/s sieht man einen Ruck).

const CharacterScene := preload("res://core/character/character.tscn")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const Thumbs := preload("res://ui/cosmetic_thumbs.gd")
const STEP := 1.0 / 30.0
const LOOK_AT := Vector3(0, 1.15, 0)
const FLOOR_SHADER := "shader_type spatial; varying vec3 w; void vertex(){w=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;}
void fragment(){vec2 c=floor(w.xz*2.0); ALBEDO=mix(vec3(.30,.46,.26),vec3(.36,.53,.31),mod(c.x+c.y,2.0));}"

var _size := Vector2i(210, 270)
var _camera: Camera3D


func _ready() -> void:
	var out := _env("OUT", "emote_schau.png")
	if DisplayServer.get_name() == "headless":
		printerr("emote_schau braucht Grafik (siehe Skriptkopf)")
		get_tree().quit(2)
		return
	var sheet: Image
	if _env("VORSCHAU", "") != "":
		sheet = await _thumbs()
	else:
		var size := _env("SIZE", "210x270").split("x")
		_size = Vector2i(int(size[0]), int(size[1]))
		get_window().size = _size
		_build_stage()
		var rows: Array[Image] = []
		var jobs: Array[PackedStringArray] = []
		for job in _env("JOBS", "winken").split(";", false):
			var fields := job.split("|")
			fields.resize(5)
			if EmoteRegistry.get_emote(fields[0]) == null:
				printerr("Emote '%s' gibt es nicht" % fields[0])
				get_tree().quit(2)
				return
			jobs.append(fields)
		if _env("REIHE", "") != "":
			rows.append(await _lobby(jobs))
		else:
			for job in jobs:
				rows.append(await _film(job, rows.size()))
		sheet = _stack(rows, 1)
	sheet.save_png(out)
	print("Bild: ", out)
	get_tree().quit()


func _env(key: String, fallback: String) -> String:
	return OS.get_environment(key) if OS.has_environment(key) else fallback


func _build_stage() -> void:
	var world := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.72, 0.86)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.72, 0.8)
	env.ambient_light_energy = 0.7
	world.environment = env
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-1.0, PI - 0.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(40, 40)
	ground.mesh = plane
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = FLOOR_SHADER
	ground.material_override = mat
	add_child(ground)
	_camera = Camera3D.new()
	_camera.fov = 40
	add_child(_camera)
	_camera.current = true


## Eine Reihe Bilder zu einem Auftrag [Emote, Kosmetik, Winkel, Abbruch, Haltung].
func _film(job: PackedStringArray, row_index: int) -> Image:
	var emote := EmoteRegistry.get_emote(job[0])
	var stop := float(job[3]) if job[3] != "" else INF
	var from := float(_env("FROM", "0"))
	var to := float(_env("LEN", str(minf(stop, emote.duration) + 0.4)))
	var count := maxi(2, int(_env("N", "12")))
	var figure := _add_figure(job, 0.6 if row_index % 2 == 0 else 0.03)
	var angle := deg_to_rad(float(job[2]))
	_camera.look_at_from_position(LOOK_AT + Vector3(sin(angle), 0.28, -cos(angle)).normalized() * float(_env("DIST", "5.6")), LOOK_AT)
	for i in 20: # erst zur Ruhe kommen
		await get_tree().process_frame
	figure.play_emote(emote)
	var row := Image.create(_size.x * count, _size.y, false, Image.FORMAT_RGB8)
	var lowest := [INF, 0.0]
	var in_head := [0.0, 0.0]
	var in_torso := [0.0, 0.0]
	var fastest := [0.0, 0.0]
	var start_speed := 0.0
	var hands := {}
	var t := 0.0
	var shot := 0
	while shot < count:
		await get_tree().process_frame
		t += STEP
		if t >= stop:
			figure.stop_emote()
			stop = INF
		var low := figure._lowest_point()
		if low < lowest[0]:
			lowest = [low, t]
		for side: String in ["ArmL", "ArmR"]:
			var arm: Node3D = figure.get_node("Model/" + side)
			_keep_max(in_head, arm_depth(arm, figure.get_node("Model/Head")), t)
			_keep_max(in_torso, arm_depth(arm, figure.get_node("Model/Torso")), t)
			var hand := figure.to_local(arm.global_transform * Vector3(0, -0.57, 0))
			if hands.has(side):
				var speed := hand.distance_to(hands[side]) / STEP
				_keep_max(fastest, speed, t)
				if t < 0.12:
					start_speed = maxf(start_speed, speed)
			hands[side] = hand
		if t >= from + (to - from) * shot / (count - 1.0) - 0.001:
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			row.blit_rect(image, Rect2i(Vector2i.ZERO, _size), Vector2i(_size.x * shot, 0))
			shot += 1
	print("MESS %-12s %-5s tiefster %.3f @%.2f  Arm im Kopf %.3f @%.2f  Arm im Rumpf %.3f @%.2f  Hand %.1f m/s @%.2f  Anfang %.1f m/s" % [
		job[0], figure.anim, lowest[0], lowest[1], in_head[0], in_head[1], in_torso[0], in_torso[1], fastest[0], fastest[1], start_speed])
	figure.free()
	return row


func _add_figure(job: PackedStringArray, hue: float) -> Character:
	var worn := {}
	for id in job[1].split(",", false):
		var cosmetic := CosmeticRegistry.get_cosmetic(id)
		if cosmetic:
			worn[cosmetic.slot] = id
	var figure: Character = CharacterScene.instantiate()
	add_child(figure)
	figure.set_display_name("Name")
	figure.set_color(Color.from_hsv(hue, 0.75, 0.92))
	figure.set_cosmetics(worn)
	figure.anim = job[4] if job[4] != "" else "idle"
	return figure


## Alle Aufträge nebeneinander, gleichzeitig gestartet: eine Reihe Bilder.
func _lobby(jobs: Array[PackedStringArray]) -> Image:
	var figures: Array[Character] = []
	var longest := 0.0
	for i in jobs.size():
		var figure := _add_figure(jobs[i], float(i) / jobs.size())
		figure.position.x = ((jobs.size() - 1) / 2.0 - i) * 1.5 # erster Auftrag links im Bild
		figures.append(figure)
		longest = maxf(longest, EmoteRegistry.get_emote(jobs[i][0]).duration)
	_camera.look_at_from_position(LOOK_AT + Vector3(0, 0.28, -1).normalized() * float(_env("DIST", "5.6")), LOOK_AT)
	for i in 20:
		await get_tree().process_frame
	for i in jobs.size():
		figures[i].play_emote(EmoteRegistry.get_emote(jobs[i][0]))
	var from := float(_env("FROM", "0"))
	var to := float(_env("LEN", str(longest + 0.4)))
	var count := maxi(2, int(_env("N", "12")))
	var row := Image.create(_size.x * count, _size.y, false, Image.FORMAT_RGB8)
	var t := 0.0
	var shot := 0
	while shot < count:
		await get_tree().process_frame
		t += STEP
		if t >= from + (to - from) * shot / (count - 1.0) - 0.001:
			await RenderingServer.frame_post_draw
			var image := get_viewport().get_texture().get_image()
			image.convert(Image.FORMAT_RGB8)
			row.blit_rect(image, Rect2i(Vector2i.ZERO, _size), Vector2i(_size.x * shot, 0))
			shot += 1
	for figure in figures:
		figure.free()
	return row


func _keep_max(best: Array, value: float, t: float) -> void:
	if value > best[0]:
		best[0] = value
		best[1] = t


## Wie tief (m) der Arm ab dem Ellenbogenbereich im Quader part steckt (auch für tools/emote_boden_test.gd).
static func arm_depth(arm: Node3D, part: MeshInstance3D) -> float:
	var half := part.mesh.get_aabb().size / 2.0
	var into := part.transform.affine_inverse() * arm.transform
	# aus dem Rumpf heraus oder hinein geschoben (reach_arms)
	var reach := (arm.get_node("Mesh") as Node3D).position.y - Character.ARM_MESH_Y
	var deep := 0.0
	for i in 7:
		for x: float in [-0.09, 0.09]:
			for z: float in [-0.09, 0.09]:
				var q := (into * Vector3(x, reach - 0.12 - 0.075 * i, z)).abs()
				deep = maxf(deep, minf(half.x - q.x, minf(half.y - q.y, half.z - q.z)))
	return deep


## Alle Vorschaubilder wie in Spind und Shop, sechs je Reihe (Reihenfolge steht im Log).
func _thumbs() -> Image:
	var thumbs := Thumbs.new()
	add_child(thumbs)
	var images: Array[Image] = []
	var ids: Array[String] = []
	var emotes: Array[Emote] = []
	emotes.append_array(EmoteRegistry.all())
	emotes.append_array(EmoteRegistry.all_worn())
	for emote in emotes:
		var target := TextureRect.new()
		add_child(target)
		thumbs.fill(target, emote, false)
		while target.texture == null:
			await get_tree().process_frame
		var picture := target.texture.get_image()
		picture.convert(Image.FORMAT_RGBA8)
		var image := Image.create(picture.get_width(), picture.get_height(), false, Image.FORMAT_RGBA8)
		image.fill(Color(0.16, 0.15, 0.22))
		image.blend_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), Vector2i.ZERO)
		images.append(image)
		ids.append(emote.id)
	print("Vorschaubilder: ", ", ".join(ids))
	return _stack(images, 6)


func _stack(images: Array[Image], columns: int) -> Image:
	var size := images[0].get_size() + Vector2i(0, 2)
	var sheet := Image.create(size.x * mini(columns, images.size()), size.y * ceili(float(images.size()) / columns), false,
			images[0].get_format())
	for i in images.size():
		@warning_ignore("integer_division")
		sheet.blit_rect(images[i], Rect2i(Vector2i.ZERO, images[i].get_size()), Vector2i(i % columns, i / columns) * size)
	return sheet
