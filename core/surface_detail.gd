class_name SurfaceDetail
extends RefCounted
## Feine Struktur für einfarbige Flächen: Jedes glatte StandardMaterial3D bekommt automatisch eine
## Normal Map (leicht rau) und kaum sichtbare helle und dunkle Flecken. VisualStyle ruft on_mesh für
## jedes neue Mesh auf, in den Minispielen ist nichts zu tun.
##
## Beide Texturen entstehen einmal beim Start aus Rauschen und liegen dreiseitig (triplanar) auf den
## Körpern, es braucht also keine UVs. Gerechnet wird in den Koordinaten des Meshes: Auf bewegten
## Teilen wandert das Muster nicht.
##
## Glatt bleiben: Figuren (Randlicht), Leuchtendes, Durchsichtiges, Poliertes, alles mit eigener Textur, kleine
## Teile und Materialien mit der Meta "glatt" = true. In Grafikqualität „Niedrig“ ist alles glatt.
## Große Flächen mit eigener Art (Gras, Holz …) nehmen weiter SurfaceMaterial.

const PIXELS := 256
## Meshes, deren längste Seite kürzer ist (m), bleiben glatt: Dort sähe man nur Flimmern.
const MIN_SIZE := 0.4
## Ab dieser Länge (m) wird das Muster größer, damit es sich nicht sichtbar wiederholt.
const BIG_SIZE := 16.0
## Poliertes (Lack, Glas, Metall) bleibt glatt.
const MIN_ROUGHNESS := 0.45
const SCALE := 0.45
const SCALE_BIG := 0.17
const BUMP := 0.5
const BUMP_METAL := 0.2
const META := &"struktur"

static var _normal: ImageTexture
static var _spots: ImageTexture


static func on_mesh(node: GeometryInstance3D) -> void:
	if Settings.quality == 0 or not node.is_inside_tree():
		return
	var mesh: Mesh = null
	if node is MeshInstance3D:
		mesh = node.mesh
	elif node is MultiMeshInstance3D and node.multimesh:
		mesh = node.multimesh.mesh
	if mesh == null:
		return
	var length := 0.0
	if node.material_override:
		if _is_plain(node.material_override):
			length = mesh.get_aabb().get_longest_axis_size()
			if length >= MIN_SIZE:
				roughen(node.material_override, length)
		return
	for i in mesh.get_surface_count():
		var mat: Material = node.get_surface_override_material(i) if node is MeshInstance3D else null
		if mat == null:
			mat = mesh.surface_get_material(i)
		if not _is_plain(mat):
			continue
		if length == 0.0:
			length = mesh.get_aabb().get_longest_axis_size()
		if length >= MIN_SIZE:
			roughen(mat, length)


static func _is_plain(material: Material) -> bool:
	var mat := material as StandardMaterial3D
	if mat == null or mat.has_meta(META) or mat.has_meta(&"glatt"):
		return false
	return mat.shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL \
			and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED \
			and mat.billboard_mode == BaseMaterial3D.BILLBOARD_DISABLED \
			and mat.albedo_texture == null and not mat.normal_enabled and not mat.rim_enabled \
			and not mat.uv1_triplanar and not mat.emission_enabled and mat.roughness >= MIN_ROUGHNESS


static func roughen(mat: StandardMaterial3D, length: float) -> void:
	_make_textures()
	mat.set_meta(META, true)
	mat.albedo_texture = _spots
	mat.normal_enabled = true
	mat.normal_texture = _normal
	mat.normal_scale = BUMP_METAL if mat.metallic > 0.3 else BUMP
	mat.uv1_triplanar = true
	mat.uv1_triplanar_sharpness = 4.0
	mat.uv1_scale = Vector3.ONE * (SCALE_BIG if length > BIG_SIZE else SCALE)


static func _make_textures() -> void:
	if _normal:
		return
	var fine := _noise(0.055, 3)
	var coarse := _noise(0.014, 2)
	var height := Image.create(PIXELS, PIXELS, false, Image.FORMAT_RGBA8)
	var spots := Image.create(PIXELS, PIXELS, false, Image.FORMAT_RGB8)
	for y in PIXELS:
		for x in PIXELS:
			var f := fine.get_pixel(x, y).r
			var c := coarse.get_pixel(x, y).r
			var h := f * 0.7 + c * 0.3
			height.set_pixel(x, y, Color(h, h, h))
			# Nur abdunkeln geht (die Textur wird mit der Farbe malgenommen), also nahe an Weiß bleiben
			var s := 0.9 + 0.1 * clampf(c * 0.65 + f * 0.35, 0.0, 1.0)
			spots.set_pixel(x, y, Color(s, s, s))
	height.bump_map_to_normal_map(6.0)
	height.generate_mipmaps(true)
	spots.generate_mipmaps()
	_normal = ImageTexture.create_from_image(height)
	_spots = ImageTexture.create_from_image(spots)


static func _noise(frequency: float, octaves: int) -> Image:
	var noise := FastNoiseLite.new()
	noise.seed = 4711
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = frequency
	noise.fractal_octaves = octaves
	return noise.get_seamless_image(PIXELS, PIXELS)
