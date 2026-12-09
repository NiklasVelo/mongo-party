class_name SurfaceMaterial
extends RefCounted
## Fertige Materialien mit dem Oberflächen-Shader (core/shaders/surface.gdshader).
## Gleiche Farbe + Art + Bodenhöhe = dasselbe Material (Cache).

enum Kind { GRASS, DIRT, STONE, WOOD, PLASTER, FOLIAGE }

const _PRESETS := {
	Kind.GRASS: { "variation": 0.2, "bump": 0.8, "scale": 1.0, "roughness": 0.95 },
	Kind.DIRT: { "variation": 0.18, "bump": 0.9, "scale": 1.2, "roughness": 0.95 },
	Kind.STONE: { "variation": 0.12, "bump": 0.8, "scale": 1.0, "roughness": 0.85 },
	Kind.WOOD: { "variation": 0.14, "bump": 0.5, "scale": 1.0, "roughness": 0.8 },
	Kind.PLASTER: { "variation": 0.07, "bump": 0.25, "scale": 1.0, "roughness": 0.9 },
	Kind.FOLIAGE: { "variation": 0.18, "bump": 0.7, "scale": 1.5, "roughness": 0.9, "wind": 0.07 },
}

static var _cache: Dictionary = {}


static func make(color: Color, kind: Kind, ground_y := -10000.0, vertex_color := false) -> ShaderMaterial:
	var key := "%s|%d|%.2f|%s" % [color.to_html(), kind, ground_y, vertex_color]
	if _cache.has(key):
		return _cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://core/shaders/surface.gdshader")
	mat.set_shader_parameter("albedo", color)
	mat.set_shader_parameter("kind", int(kind))
	mat.set_shader_parameter("ground_y", ground_y)
	mat.set_shader_parameter("use_vertex_color", vertex_color)
	var preset: Dictionary = _PRESETS[kind]
	for key2: String in preset:
		mat.set_shader_parameter(key2, preset[key2])
	_cache[key] = mat
	return mat
