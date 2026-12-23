// Deck der Startrampe: Metallplatten, Linien und Teamfarben. Innerhalb der Banden Spielfeld, außerhalb dunkles Deck.
shader_type spatial;

uniform vec2 field = vec2(30.0, 45.0); // halbe Breite, halbe Länge
uniform float chamfer = 10.0;
uniform float goal_half = 12.0;
uniform vec3 team_a : source_color = vec3(1.0, 0.5, 0.12); // bei +z
uniform vec3 team_b : source_color = vec3(0.22, 0.52, 1.0);

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float line(float d, float w) {
	float aa = fwidth(d) + 0.001;
	return 1.0 - smoothstep(w, w + aa, abs(d));
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec3 team = p.y > 0.0 ? team_a : team_b;
	vec2 cell = floor(p / 4.0);
	vec2 f = fract(p / 4.0) - 0.5;
	float seam = max(line(abs(f.x) - 0.5, 0.012), line(abs(f.y) - 0.5, 0.012));
	bool inside = abs(p.x) < field.x && abs(p.y) < field.y && abs(p.x) + abs(p.y) < field.x + field.y - chamfer;
	bool box = abs(p.x) < goal_half && abs(p.y) >= field.y && abs(p.y) < field.y + 6.5;
	vec3 col;
	vec3 glow = vec3(0.0);
	if (inside || box) {
		float depth = smoothstep(0.0, 1.0, abs(p.y) / field.y);
		col = mix(vec3(0.2, 0.23, 0.31), team * 0.42, 0.18 + 0.5 * depth);
		col *= 0.9 + 0.16 * hash(cell);
		col *= 1.0 - 0.3 * seam;
		// Pfeile in Spielrichtung, ganz zart
		float chevron = fract((abs(p.y) + abs(p.x) * 0.45) / 9.0);
		col += team * 0.05 * step(0.8, chevron) * step(abs(p.x), field.x * 0.5);
		float marks = max(line(p.y, 0.14), line(length(p) - 8.0, 0.16));
		marks = max(marks, step(length(p), 0.7));
		float area_x = goal_half + 4.0;
		marks = max(marks, line(abs(p.y) - (field.y - 9.0), 0.14) * step(abs(p.x), area_x));
		marks = max(marks, line(abs(p.x) - area_x, 0.14) * step(field.y - 9.0, abs(p.y)));
		col = mix(col, vec3(0.92, 0.95, 1.0), marks * 0.9);
		glow = vec3(0.5, 0.6, 0.8) * marks * 0.35;
		float goal_line = line(abs(p.y) - field.y, 0.22) * step(abs(p.x), goal_half);
		glow += team * goal_line * 1.6;
		if (box) {
			col = team * 0.25;
			glow += team * 0.35 * step(0.82, fract(abs(p.y) * 0.8 - TIME * 1.5));
		}
	} else {
		col = vec3(0.13, 0.14, 0.19) * (0.85 + 0.3 * hash(cell)) * (1.0 - 0.35 * seam);
		float warn = step(0.5, fract((p.x + p.y) * 0.35));
		float edge = step(field.x + field.y - chamfer, abs(p.x) + abs(p.y) - 0.0) * step(abs(p.x) + abs(p.y), field.x + field.y - chamfer + 1.6);
		col = mix(col, mix(vec3(0.1), vec3(0.95, 0.72, 0.15), warn), edge * 0.7);
	}
	ALBEDO = col;
	EMISSION = glow;
	ROUGHNESS = 0.55;
	METALLIC = 0.15;
}
