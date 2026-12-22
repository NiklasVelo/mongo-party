// Hintergrund des Tasten-Duells: Je höher man kommt, desto weiter wechselt er von der Abendstadt über
// Wolken und Polarlicht ins All. Die Fläche fährt mit der Kamera, gerechnet wird mit der Welthöhe.
shader_type spatial;
render_mode unshaded, shadows_disabled;

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float h = world.y;
	vec3 col = mix(vec3(1.0, 0.48, 0.3), vec3(0.72, 0.24, 0.52), smoothstep(-6.0, 9.0, h));
	col = mix(col, vec3(0.25, 0.14, 0.5), smoothstep(7.0, 22.0, h));
	col = mix(col, vec3(0.035, 0.02, 0.12), smoothstep(20.0, 46.0, h));
	// Sterne
	vec2 g = world.xy * 0.75;
	float star = hash(floor(g));
	float dot_size = smoothstep(0.16, 0.0, length(fract(g) - 0.5));
	col += vec3(1.0, 0.95, 0.85) * dot_size * step(0.93, star) * (0.55 + 0.45 * sin(TIME * 2.0 + star * 90.0)) * smoothstep(12.0, 30.0, h);
	// Polarlicht
	float wave = sin(world.x * 0.13 + TIME * 0.25) * 3.0 + sin(world.x * 0.31 - TIME * 0.4) * 1.3;
	float band = exp(-pow((h - 33.0 - wave) / 4.0, 2.0)) * (0.6 + 0.4 * sin(world.x * 1.8 + TIME));
	col += mix(vec3(0.1, 0.9, 0.6), vec3(0.6, 0.3, 1.0), smoothstep(30.0, 38.0, h)) * band * 0.45;
	// Wolken in zwei Lagen
	float cloud = noise(vec2(world.x * 0.13 + TIME * 0.05, h * 0.36)) * 0.65 + noise(vec2(world.x * 0.33 - TIME * 0.04, h * 0.8)) * 0.35;
	float layer = exp(-pow((h - 12.0) / 4.5, 2.0));
	col = mix(col, vec3(1.0, 0.72, 0.74), smoothstep(0.5, 0.58, cloud) * layer * 0.85);
	// Zwei Häuserzeilen mit Fenstern
	for (int i = 0; i < 2; i++) {
		float far = float(1 - i);
		float x = world.x * (0.13 + far * 0.07) + far * 7.3;
		float roof = -3.0 + 9.0 * hash(vec2(floor(x), 3.0 + far)) + far * 3.5;
		vec3 wall = mix(vec3(0.13, 0.06, 0.22), vec3(0.42, 0.17, 0.4), far);
		vec2 w = vec2(fract(x) * 6.0, h * 0.62);
		float lit = step(0.7, hash(floor(w) + floor(x) * 17.0)) * step(0.25, fract(w.x)) * step(0.35, fract(w.y));
		wall += vec3(1.0, 0.72, 0.3) * lit * mix(0.7, 0.3, far) * smoothstep(-34.0, 0.0, h);
		col = mix(wall, col, step(roof, h));
	}
	ALBEDO = col;
}
