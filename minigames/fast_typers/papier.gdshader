// Laufbahn als liniertes Blatt: jede Zeile eine Bahn, roter Rand = Start, kariertes Klebeband = Ziel, links Lochung.
shader_type spatial;

uniform float front = 5.0;
uniform float lane = 1.3;
uniform float start = -8.0;
uniform float finish = 5.0;
uniform float left = -10.0;

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	vec3 col = vec3(0.95, 0.91, 0.8) * (0.97 + 0.05 * hash(floor(p * 40.0)));
	float row = (front - p.y) / lane;
	col *= mix(1.0, 0.955, mod(floor(row), 2.0)); // jede zweite Zeile leicht getönt
	float line = abs(fract(row + 0.5) - 0.5) * lane;
	col = mix(col, vec3(0.3, 0.5, 0.85), 1.0 - smoothstep(0.03, 0.05, line));
	float half_line = abs(fract(row) - 0.5) * lane;
	col = mix(col, vec3(0.6, 0.72, 0.9), (1.0 - smoothstep(0.012, 0.03, half_line)) * 0.35);
	// Meterstriche alle 10 % der Strecke
	float part = (p.x - start) / (finish - start) * 10.0;
	float mark = abs(fract(part + 0.5) - 0.5) * (finish - start) / 10.0;
	float inside = step(start + 0.6, p.x) * step(p.x, finish - 0.4);
	col = mix(col, vec3(0.62, 0.6, 0.62), (1.0 - smoothstep(0.015, 0.035, mark)) * inside * 0.45);
	float margin = abs(p.x - start - 0.4);
	col = mix(col, vec3(0.88, 0.24, 0.26), 1.0 - smoothstep(0.05, 0.07, margin));
	// Ziel
	vec2 square = floor(vec2((p.x - finish - 0.2) / 0.35, (front - p.y) / 0.35));
	float tape = step(finish + 0.2, p.x) * step(p.x, finish + 0.9);
	col = mix(col, mix(vec3(0.97), vec3(0.08, 0.07, 0.11), mod(square.x + square.y, 2.0)), tape);
	// Lochung
	vec2 hole = vec2(p.x - left - 0.55, (fract((front - p.y) / 2.6) - 0.5) * 2.6);
	col = mix(col, vec3(0.12, 0.27, 0.27), 1.0 - smoothstep(0.23, 0.26, length(hole)));
	ALBEDO = pow(col, vec3(2.2));
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
