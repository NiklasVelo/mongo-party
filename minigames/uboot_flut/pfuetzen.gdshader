// Wasser auf dem Boden eines Raums: wet 0 = trocken, 0,3 = einzelne Pfützen, 1 = fast der ganze Boden steht unter
// Wasser. In den Pfützen laufen Ringe von den Tropfen.
shader_type spatial;
render_mode blend_mix, depth_draw_never;

uniform float wet = 0.0;

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// Ringe eines Tropfens je Feld, Feld um Feld zu anderen Zeiten
float rings(vec2 p, float seed) {
	vec2 cell = floor(p);
	float beat = TIME * 0.8 + hash(cell + seed) * 7.0;
	vec2 at = vec2(hash(cell + floor(beat) + seed), hash(cell - floor(beat) + seed + 3.0)) * 0.5 + 0.25;
	float age = fract(beat);
	float r = length(fract(p) - at);
	return smoothstep(0.035, 0.0, abs(r - age * 0.24)) * (1.0 - age);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float ground = noise(world.xz * 0.85 + 7.0) * 0.72 + noise(world.xz * 2.6) * 0.28;
	float limit = mix(0.86, 0.2, wet);
	float inside = smoothstep(limit, limit + 0.03, ground) * step(0.001, wet);
	float rim = inside * (1.0 - smoothstep(limit + 0.02, limit + 0.07, ground));
	float ripple = max(rings(world.xz * 1.1, 1.0), rings(world.xz * 0.9 + 0.5, 5.0));
	float shine = noise(world.xz * 3.0 + vec2(TIME * 0.35, -TIME * 0.25));
	vec3 col = mix(vec3(0.07, 0.24, 0.33), vec3(0.3, 0.62, 0.74), shine * 0.55);
	ALBEDO = mix(col, vec3(0.86, 0.97, 1.0), max(ripple, rim * 0.6));
	EMISSION = vec3(0.1, 0.17, 0.2) * max(ripple, rim * 0.5);
	ROUGHNESS = 0.06;
	SPECULAR = 0.7;
	ALPHA = inside * mix(0.72, 0.95, max(ripple, rim));
}
