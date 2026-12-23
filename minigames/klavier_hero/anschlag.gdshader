// Lichtschein über einer angeschlagenen Taste (Klavier-Hero): unten hell, nach oben aus. Additiv, verdeckt also keine Note.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform float power = 0.0;

void fragment() {
	float side = 1.0 - pow(abs(UV.x - 0.5) * 2.0, 3.0);
	ALBEDO = tint * side * pow(UV.y, 2.2) * power * 1.5;
}
