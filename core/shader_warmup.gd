extends Node3D
## Shader-Vorwärmung: Legt beim Start winzige Meshes mit allen Material-Varianten an, die
## Minispiele erst während des Spiels erzeugen (Effekte, Leuchten, Transparenz).
##
## Warum: StandardMaterial3D erzeugt für jede Kombination von Features (unshaded,
## Vertex-Farbe, Transparenz, Emission, Billboard …) eine eigene Shader-Variante. Wird eine
## Variante zum ersten Mal mitten im Spiel gebraucht, kompiliert Godot sie sofort. Unter
## Windows (Direct3D 12) friert das Bild dabei spürbar ein. Hier passiert das beim Laden.
## Die Materialien bleiben bestehen, sonst würde Godot die Shader wieder freigeben.
##
## Regel für neuen Code: Material-Features (emission_enabled, transparency, shading_mode …)
## nie erst zur Laufzeit einschalten. Entweder beim Laden setzen und später nur Werte
## (Farben, Stärken) ändern, oder die Variante hier ergänzen.

const LowPoly := preload("res://minigames/shared/low_poly.gd")
const Crowd := preload("res://minigames/shared/crowd.gd")


func _ready() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var variants: Array[StandardMaterial3D] = []
	for unshaded in [false, true]:
		for vertex_color in [false, true]:
			for alpha in [false, true]:
				for emission in [false, true]:
					var mat := StandardMaterial3D.new()
					if unshaded:
						mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
					mat.vertex_color_use_as_albedo = vertex_color
					if alpha:
						mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					mat.emission_enabled = emission and not unshaded
					variants.append(mat)
	# Partikel-Billboards (Rauch, Explosionen), mit und ohne Textur
	for textured in [false, true]:
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		mat.vertex_color_use_as_albedo = true
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if textured:
			mat.albedo_texture = GradientTexture2D.new()
		variants.append(mat)
	# Symbole als Billboard mit Textur (Einheiten in Mongo-Taktik)
	var icon := StandardMaterial3D.new()
	icon.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	icon.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	icon.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	icon.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.albedo_texture = GradientTexture2D.new()
	variants.append(icon)
	# Durchsichtige Wände ohne Rückseiten-Culling (Zone im Scharfschützen-Spiel)
	var wall := StandardMaterial3D.new()
	wall.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wall.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wall.cull_mode = BaseMaterial3D.CULL_DISABLED
	variants.append(wall)
	# Leuchtspuren (Battle Royale): dasselbe mit Vertex-Farben
	var tracer := wall.duplicate()
	tracer.vertex_color_use_as_albedo = true
	variants.append(tracer)
	# Leuchtende, glänzende Teile (Linsen, Figuren mit Randlicht und Emission)
	var rim := StandardMaterial3D.new()
	rim.rim_enabled = true
	rim.emission_enabled = true
	variants.append(rim)
	# Flächen mit feiner Struktur (SurfaceDetail)
	for vertex_color in [false, true]:
		for cull in [BaseMaterial3D.CULL_BACK, BaseMaterial3D.CULL_DISABLED]:
			var rough := StandardMaterial3D.new()
			rough.vertex_color_use_as_albedo = vertex_color
			rough.cull_mode = cull
			SurfaceDetail.roughen(rough, 1.0)
			variants.append(rough)
	# Baukasten für Landschaften: glatt, mit feiner Struktur und leuchtend (Fenster, Laternen)
	var poly_rough: StandardMaterial3D = LowPoly.material().duplicate()
	SurfaceDetail.roughen(poly_rough, 1.0)
	variants.append_array([LowPoly.material().duplicate(), poly_rough, LowPoly.glow_material().duplicate()])
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE * 0.001
	for mat in variants:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3(0, -5000, 0)
		add_child(mi)
	var burst := MeshInstance3D.new()
	burst.mesh = mesh
	burst.material_override = ShaderMaterial.new()
	burst.material_override.shader = preload("res://core/shaders/sunburst.gdshader")
	burst.position = Vector3(0, -5000, 0)
	add_child(burst)
	# Shader der gemeinsamen Bausteine (minigames/shared/): Bühne und Lichtring
	for path: String in ["velvet", "light_cone", "fx_ring"]:
		var part := MeshInstance3D.new()
		part.mesh = mesh
		part.material_override = ShaderMaterial.new()
		part.material_override.shader = load("res://minigames/shared/%s.gdshader" % path)
		part.position = Vector3(0, -5000, 0)
		add_child(part)
	# Publikum: als echtes MultiMesh, denn Farbe und Zusatzdaten je Person gehören zur Variante
	var crowd := Crowd.new()
	crowd.position = Vector3(0, -5000, 0)
	crowd.add_person(Transform3D(Basis.from_scale(Vector3.ONE * 0.001), Vector3.ZERO), Color.WHITE)
	add_child(crowd)
	crowd.process_mode = Node.PROCESS_MODE_DISABLED
	# Shader der Ansagen (Finale, Abstimmung, Preise): je ein Pixel hinter der Oberfläche
	var layer := CanvasLayer.new()
	layer.layer = -100
	add_child(layer)
	for path: String in ["finale", "vote_backdrop", "vote_card", "curtain", "coin_gold", "glass", "shine_bar", "team_draw",
			"mutation", "shockwave"]:
		var pixel := ColorRect.new()
		pixel.size = Vector2.ONE
		pixel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pixel.material = ShaderMaterial.new()
		pixel.material.shader = load("res://core/shaders/%s.gdshader" % path)
		layer.add_child(pixel)
