// Glutring am Boden unter dem Träger: Man sieht ihn auch hinter Hindernissen und im Gedränge sofort.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, cull_disabled;

uniform float heat = 0.0;
uniform float blink = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ring = smoothstep(0.62, 0.8, r) * smoothstep(1.0, 0.86, r);
	float teeth = 0.55 + 0.45 * step(0.0, sin(atan(p.y, p.x) * 8.0 + TIME * 2.5));
	ALBEDO = mix(vec3(1.0, 0.62, 0.12), vec3(1.0, 0.16, 0.04), heat);
	ALPHA = (ring * teeth + (1.0 - smoothstep(0.0, 1.0, r)) * 0.35) * mix(0.5, 1.0, blink);
}
