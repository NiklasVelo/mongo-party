// Strahlenkranz um die Sonne, immer zur Kamera gedreht.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, blend_add, depth_draw_never;

uniform float core = 0.36; // Sonnenradius im Verhältnis zur halben Fläche
uniform float flash = 0.0;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float a = atan(p.y, p.x);
	float rays = 0.5 + 0.25 * sin(a * 9.0 + TIME * 0.4) + 0.25 * sin(a * 14.0 - TIME * 0.7);
	float out_side = max(0.0, r - core);
	float glow = exp(-out_side * mix(9.0, 4.5, rays * (0.6 + 0.4 * flash))) * (1.0 - smoothstep(0.75, 1.0, r));
	float wave = (1.0 - smoothstep(0.0, 0.07, abs(r - core - (1.0 - flash) * 0.6))) * flash;
	ALBEDO = mix(vec3(1.0, 0.42, 0.08), vec3(1.0, 0.8, 0.4), glow) * (glow * (0.75 + flash) + wave * 0.8);
}
