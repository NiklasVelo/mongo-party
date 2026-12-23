// Lichtring am Boden (fx.gd): breitet sich mit progress 0..1 aus und verblasst.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.82, 0.25);
uniform float progress = 1.0;

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	float front = 0.12 + 0.82 * (1.0 - pow(1.0 - progress, 2.5));
	float ring = smoothstep(front - 0.22, front, r) * smoothstep(front + 0.05, front, r);
	float inside = smoothstep(front, 0.0, r) * 0.25;
	ALBEDO = tint * (ring * 1.8 + inside) * (1.0 - progress) * step(r, 1.0);
}
