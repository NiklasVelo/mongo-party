// Studioboden aus Leuchtkacheln. time_left (0..1) = Restzeit als Lichtring, wave = Radius einer Lichtwelle (Auflösung).
shader_type spatial;

uniform float radius = 9.0;
uniform vec3 mood : source_color = vec3(0.4, 0.3, 1.0);
uniform float time_left = 0.0;
uniform float wave = 99.0;

varying vec3 at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	at = VERTEX;
}

void fragment() {
	float r = length(at.xz);
	float a = atan(at.x, -at.z) / TAU + 0.5;
	// Kacheln im Kreis: Ringe von 0,75 m, je Ring eine passende Zahl von Feldern
	float ring = floor(r / 0.75);
	float count = floor(6.0 + ring * 6.0);
	vec2 cell = vec2(floor(a * count), ring);
	vec2 f = vec2(fract(a * count), fract(r / 0.75));
	vec2 gap = vec2(0.03 / max(0.2, TAU * r / count), 0.04);
	float tile = step(gap.x, f.x) * step(f.x, 1.0 - gap.x) * step(gap.y, f.y) * step(f.y, 1.0 - gap.y);
	float flicker = 0.5 + 0.5 * sin(TIME * (0.5 + hash(cell)) + hash(cell + 3.0) * TAU);
	float checker = mod(cell.x + cell.y, 2.0);
	vec3 base = mix(vec3(0.075, 0.05, 0.16), vec3(0.12, 0.08, 0.25), checker);
	vec3 col = base + mood * flicker * flicker * 0.13;
	// Teppich unter den Sesseln
	float carpet = smoothstep(2.15, 2.25, r) * smoothstep(5.35, 5.25, r);
	col = mix(col, mix(vec3(0.3, 0.13, 0.42), vec3(0.36, 0.16, 0.5), checker) + mood * 0.05, carpet * 0.85);
	float trim = 1.0 - smoothstep(0.04, 0.07, min(abs(r - 2.2), abs(r - 5.3)));
	col *= mix(0.35, 1.0, tile);
	vec3 light = vec3(1.0, 0.72, 0.25) * trim * 0.9;
	// Restzeit: heller Ring, der abläuft, zum Schluss rot
	float clock = step(5.55, r) * step(r, 5.95);
	vec3 clock_color = mix(vec3(1.0, 0.2, 0.15), mix(vec3(1.0, 0.8, 0.25), vec3(0.45, 0.85, 1.0), smoothstep(0.3, 0.6, time_left)), smoothstep(0.12, 0.3, time_left));
	float full = step(a, time_left);
	light += clock_color * clock * full * (0.75 + 0.25 * step(0.12, fract(a * 60.0)));
	col = mix(col, vec3(0.03), clock * (1.0 - full) * 0.7);
	// Welle bei der Auflösung
	float front = 1.0 - smoothstep(0.0, 1.6, abs(r - wave));
	light += mood * front * 0.9 * tile;
	light += mood * 0.1 * smoothstep(radius, radius * 0.6, r) * tile;
	ALBEDO = col;
	ROUGHNESS = 0.35;
	SPECULAR = 0.4;
	EMISSION = light;
}
