// Ring unter dem eigenen Mond: füllt sich beim Nachladen, leuchtet, sobald der Schuss bereit ist.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, blend_mix, depth_draw_never;

uniform float ready = 1.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float turn = fract(atan(p.x, -p.y) / TAU + 1.0);
	float ring = smoothstep(0.7, 0.74, r) * (1.0 - smoothstep(0.88, 0.92, r));
	float filled = step(turn, ready);
	float full = step(0.999, ready);
	vec3 color = mix(vec3(0.45, 0.5, 0.7), vec3(1.0, 0.8, 0.25), filled);
	ALBEDO = color * (1.0 + full * (0.5 + 0.35 * sin(TIME * 5.0)));
	ALPHA = ring * mix(0.3, 0.95, filled);
}
