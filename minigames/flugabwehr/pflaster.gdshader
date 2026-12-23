// Straßenbelag. kind 0: Kopfsteinpflaster (mit rails: zwei Gleise), kind 1: große Gehwegplatten.
// Rechnet mit Weltkoordinaten entlang along; Fugen blenden in der Ferne aus, damit nichts flimmert.
shader_type spatial;

uniform vec2 along = vec2(1.0, 0.0);
uniform vec2 origin = vec2(0.0);
uniform int kind = 0;
uniform bool rails = false;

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
	vec2 p = world.xz - origin;
	vec2 q = vec2(dot(p, along), dot(p, vec2(-along.y, along.x)));
	vec2 size = kind == 0 ? vec2(0.24, 0.34) : vec2(1.1, 1.1);
	vec2 g = q / size;
	float row = floor(g.x);
	g.y += 0.5 * mod(row, 2.0);
	vec2 cell = floor(g);
	vec2 f = fract(g) - 0.5;
	float seen = 1.0 - smoothstep(0.25, 0.9, max(fwidth(g.x), fwidth(g.y)));
	float stone = hash(cell);
	float gap = smoothstep(kind == 0 ? 0.36 : 0.465, 0.5, max(abs(f.x), abs(f.y)));
	float broad = noise(world.xz * 0.16);
	float fine = noise(world.xz * 1.7);
	float gone = step(0.965 - 0.12 * smoothstep(0.55, 0.8, broad), stone); // herausgerissene Steine
	vec3 col = kind == 0 ? vec3(0.2, 0.2, 0.22) : vec3(0.31, 0.295, 0.275);
	col *= 1.0 + (stone - 0.5) * 0.55 * seen;
	col = mix(col, vec3(0.075, 0.068, 0.06), max(gap * 0.85, gone) * seen);
	// Staub, Ruß und Brandflecken
	col = mix(col, vec3(0.34, 0.31, 0.27), smoothstep(0.52, 0.78, noise(world.xz * 0.31 + 9.0)) * 0.45);
	col = mix(col, vec3(0.05, 0.047, 0.045), smoothstep(0.62, 0.85, noise(world.xz * 0.12 + 31.0)) * 0.6);
	float crack = abs(noise(world.xz * 0.55 + 4.0) - 0.5);
	col *= 1.0 - 0.45 * (1.0 - smoothstep(0.0, 0.02, crack)) * step(0.45, broad);
	float rough = 0.85;
	float metal = 0.0;
	if (rails) {
		float d = abs(abs(abs(q.y) - 1.75) - 0.72);
		float aa = fwidth(q.y);
		float rail = 1.0 - smoothstep(0.045, 0.05 + aa, d);
		float groove = (1.0 - smoothstep(0.1, 0.11 + aa, d)) - rail;
		col = mix(col, vec3(0.05), groove * 0.7);
		col = mix(col, vec3(0.3, 0.27, 0.25), rail);
		rough = mix(rough, 0.35, rail);
		metal = 0.6 * rail;
	}
	// Pfützen, in denen sich der Feuerschein spiegelt
	float wet = smoothstep(0.75, 0.79, noise(world.xz * 0.34 + 50.0) * 0.85 + fine * 0.15);
	col = mix(col, vec3(0.07, 0.065, 0.07), wet * 0.75);
	rough = mix(rough, 0.07, wet);
	metal = mix(metal, 0.3, wet);
	vec2 tilt = f * vec2(1.0, 1.0) * smoothstep(0.2, 0.5, max(abs(f.x), abs(f.y))) * 0.8 * seen;
	tilt += (vec2(hash(cell + 3.0), hash(cell + 7.0)) - 0.5) * 0.22 * seen;
	tilt = mix(tilt, vec2(0.0), wet);
	vec2 flat_dir = along * tilt.x + vec2(-along.y, along.x) * tilt.y;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(flat_dir.x, 1.0, flat_dir.y)), 0.0)).xyz);
	ALBEDO = col;
	ROUGHNESS = rough;
	METALLIC = metal;
}
