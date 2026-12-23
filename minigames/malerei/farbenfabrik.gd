extends Node3D
## Kulisse der Malerei-Arena: Farbenfabrik über einem See aus marmorierter Farbe. Glastanks mit blubbernder
## Farbe, Rohre, Farbfälle, dazu Bande und Hindernisse mit heruntergelaufener Farbe. Nur Optik, feste Saat, auf
## dem dedizierten Server ohne Wirkung. Die Kulisse meidet große Flächen in Spielerfarben neben dem Feld.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const LakeShader := preload("res://minigames/malerei/farbsee.gdshader")
const FluidShader := preload("res://minigames/malerei/farbtank.gdshader")

const STEEL := Color(0.72, 0.74, 0.82)
const DARK := Color(0.26, 0.23, 0.36)
const CREAM := Color(0.97, 0.95, 0.92)
const PAINT: Array[Color] = [Color(1.0, 0.42, 0.55), Color(1.0, 0.72, 0.3), Color(0.45, 0.85, 0.6), Color(0.4, 0.72, 1.0), Color(0.72, 0.52, 0.98)]
const LAKE_Y := -16.0


func build(half: float) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var lake := PlaneMesh.new()
	lake.size = Vector2(260, 260)
	var swirl := ShaderMaterial.new()
	swirl.shader = LakeShader
	_put(lake, Vector3(0, LAKE_Y, 0), swirl)
	_platform(half)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		_tank(Vector3(cos(a), 0, sin(a)) * (half * 1.12 + 8.5), i)
	_tools(half)


## Bande: weiße Polster mit heruntergelaufener Farbe, innen gerade wie die Kollision. Dazu Unterbau und Stützen.
func _platform(half: float) -> void:
	var poly := LowPoly.new(61)
	var rng := poly.rng
	var side := half * 2.0
	poly.block(Vector3(side + 1.4, 1.2, side + 1.4), Vector3(0, -0.75, 0), DARK)
	poly.block(Vector3(side + 1.8, 0.3, side + 1.8), Vector3(0, -0.5, 0), PartyTheme.GOLD.darkened(0.1))
	poly.block(Vector3(side * 0.8, 1.6, side * 0.8), Vector3(0, -2.0, 0), DARK.darkened(0.2))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			poly.cone(1.7, 1.2, -LAKE_Y, Vector3(x * half * 0.7, LAKE_Y - 0.5, z * half * 0.7), DARK.lightened(0.08), 8)
	for k in 4:
		var turn := Basis(Vector3.UP, PI / 2.0 * k)
		var parts := int(side / 2.5)
		for i in parts:
			var x := (i + 0.5) * side / parts - half
			var at := Transform3D(turn, turn * Vector3(x, 0.4, half + 0.25))
			poly.box(Vector3(side / parts - 0.08, 0.8, 0.5), at, CREAM.darkened(0.05 * (i % 2)))
			# Farbe läuft außen und ein Stück innen herunter
			var tone := PAINT[(i + k * 2) % PAINT.size()].lerp(CREAM, 0.15)
			poly.box(Vector3(side / parts - 0.1, 0.09, 0.56), at.translated_local(Vector3(0, 0.38, 0)), tone)
			for d in 3:
				var long := rng.randf_range(0.12, 0.5)
				poly.box(Vector3(0.2, long, 0.56), at.translated_local(Vector3((d - 1) * 0.75 + rng.randf_range(-0.12, 0.12), 0.4 - long / 2.0, 0.0)), tone)
		# Ecken
		poly.block(Vector3(0.9, 1.1, 0.9), turn * Vector3(half + 0.25, 0.5, half + 0.25), PartyTheme.GOLD)
		poly.rock(Vector3(0.42, 0.42, 0.42), turn * Vector3(half + 0.25, 1.3, half + 0.25), PAINT[k], 0.0, 8)
	poly.commit(self)


## Hindernis in den Maßen seiner Kollision: Kiste mit Metallkanten, oben steht nasse Farbe.
func crate(center: Vector3, size: Vector3, number: int) -> void:
	if NetworkManager.is_dedicated_server():
		return
	var poly := LowPoly.new(70 + number)
	var rng := poly.rng
	var h := size / 2.0
	var tone := PAINT[number % PAINT.size()].lerp(CREAM, 0.12)
	poly.block(size * 0.985, center, CREAM.darkened(0.12))
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			poly.block(Vector3(0.18, size.y, 0.18), center + Vector3(x * (h.x - 0.08), 0, z * (h.z - 0.08)), STEEL.darkened(0.25))
		poly.block(Vector3(0.18, 0.18, size.z), center + Vector3(x * (h.x - 0.08), -h.y + 0.1, 0), STEEL.darkened(0.25))
		poly.block(Vector3(size.x, 0.18, 0.18), center + Vector3(0, -h.y + 0.1, x * (h.z - 0.08)), STEEL.darkened(0.25))
	poly.block(Vector3(size.x + 0.05, 0.14, size.z + 0.05), center + Vector3(0, h.y - 0.05, 0), tone)
	for k in 4:
		var turn := Basis(Vector3.UP, PI / 2.0 * k)
		var wide := size.x if k % 2 == 0 else size.z
		var deep := h.z if k % 2 == 0 else h.x
		for i in int(wide / 0.42):
			var long := rng.randf_range(0.15, size.y * 0.62)
			var at := Transform3D(turn, center + turn * Vector3((i + 0.5) * 0.42 - wide / 2.0, h.y - long / 2.0 - 0.02, deep + 0.005))
			poly.box(Vector3(0.24, long, 0.05), at, tone)
			poly.rock(Vector3(0.12, 0.14, 0.04), at * Vector3(0, -long / 2.0, 0.0), tone, 0.0, 6)
	poly.commit(self)


func _tank(at: Vector3, number: int) -> void:
	var poly := LowPoly.new(80 + number)
	var tone := PAINT[number % PAINT.size()]
	var tall := 7.0 + (number * 3) % 4
	var foot := at + Vector3(0, -7.0, 0)
	poly.cone(3.9, 3.9, 0.9, foot, STEEL, 12)
	poly.cone(3.7, 3.7, 0.3, foot + Vector3(0, 0.9, 0), PartyTheme.GOLD, 12)
	for i in 3:
		var a := TAU * i / 3.0 + number
		poly.cone(0.5, 0.5, 8.6, foot + Vector3(cos(a) * 2.8, -8.8, sin(a) * 2.8), DARK, 6)
	var top := foot + Vector3(0, 1.2 + tall, 0)
	poly.cone(3.9, 3.9, 0.7, top, STEEL, 12)
	poly.cone(3.6, 1.2, 1.5, top + Vector3(0, 0.7, 0), STEEL.darkened(0.12), 12)
	poly.cone(0.7, 0.7, 1.2, top + Vector3(0, 2.2, 0), PartyTheme.GOLD, 8)
	for i in 6:
		var a := TAU * i / 6.0
		poly.cone(0.16, 0.16, tall, foot + Vector3(cos(a) * 3.55, 1.2, sin(a) * 3.55), STEEL.darkened(0.2), 5)
	# Rohr nach außen, aus dem Farbe in den See fällt
	var out := Vector3(at.x, 0, at.z).normalized()
	var turn := Basis.looking_at(-out)
	var mouth := foot + out * 5.4 + Vector3(0, 0.2, 0)
	poly.box(Vector3(1.3, 1.3, 3.4), Transform3D(turn, foot + out * 3.9 + Vector3(0, 0.3, 0)), STEEL)
	poly.box(Vector3(1.7, 1.7, 0.5), Transform3D(turn, mouth), PartyTheme.GOLD)
	poly.commit(self, false)
	var fluid := ShaderMaterial.new()
	fluid.shader = FluidShader
	fluid.set_shader_parameter(&"tint", tone)
	fluid.set_shader_parameter(&"tall", tall)
	var body := CylinderMesh.new()
	body.top_radius = 3.3
	body.bottom_radius = 3.3
	body.height = tall
	body.radial_segments = 20
	_put(body, foot + Vector3(0, 1.2 + tall / 2.0, 0), fluid)
	var fall := CylinderMesh.new()
	fall.top_radius = 0.5
	fall.bottom_radius = 0.85
	fall.height = 9.0
	fall.radial_segments = 10
	var pour := ShaderMaterial.new()
	pour.shader = FluidShader
	pour.set_shader_parameter(&"tint", tone)
	pour.set_shader_parameter(&"tall", 9.0)
	pour.set_shader_parameter(&"flow", 6.0)
	_put(fall, mouth + out * 0.5 + Vector3(0, -4.6, 0), pour)


## Riesige Pinsel, Farbrollen und Tuben ragen aus dem See.
func _tools(half: float) -> void:
	var poly := LowPoly.new(90)
	for i in 8:
		var a := TAU * i / 8.0
		var out := Vector3(cos(a), 0, sin(a))
		var at := out * (half * 1.12 + 17.0) + Vector3(0, LAKE_Y, 0)
		var tone := PAINT[(i * 2 + 1) % PAINT.size()]
		var lean := Vector3(sin(a) * 0.22, a, -cos(a) * 0.22)
		var tip := Basis.from_euler(lean)
		if i % 2 == 0: # Pinsel
			poly.cone(0.9, 1.3, 15.0, at, Color(0.8, 0.5, 0.28), 8, lean)
			poly.cone(1.5, 1.7, 3.0, at + tip * Vector3(0, 15.0, 0), STEEL, 10, lean)
			poly.cone(1.8, 1.9, 2.4, at + tip * Vector3(0, 18.0, 0), Color(0.93, 0.85, 0.7), 10, lean)
			poly.cone(1.95, 0.3, 3.6, at + tip * Vector3(0, 20.4, 0), tone, 10, lean)
		else: # Farbrolle
			poly.cone(0.5, 0.5, 16.0, at, STEEL.darkened(0.2), 6, lean)
			var hub := at + tip * Vector3(0, 17.0, 0)
			var roll := Basis(Vector3.UP, -a) * Basis(Vector3.RIGHT, PI / 2.0)
			var frame := roll.get_euler()
			poly.cone(1.9, 1.9, 8.0, hub - roll * Vector3(0, 4.0, 0), tone, 12, frame)
			poly.cone(0.7, 0.7, 9.0, hub - roll * Vector3(0, 4.5, 0), STEEL, 8, frame)
	poly.commit(self, false)


func _put(mesh: Mesh, at: Vector3, material: Material) -> void:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
