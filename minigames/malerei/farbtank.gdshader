// Farbe im Glastank mit Blasen, Glanzstreifen und schwappender Oberkante. flow > 0: Farbfall, der nach unten rinnt.
shader_type spatial;

uniform vec3 tint : source_color = vec3(1.0, 0.4, 0.5);
uniform float tall = 8.0;
uniform float flow = 0.0;

varying vec3 at;
varying vec3 face;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	at = VERTEX;
	face = NORMAL;
}

void fragment() {
	float a = atan(at.x, at.z) / TAU + 0.5;
	float level = tall * 0.5 - 1.1 + sin(a * TAU * 2.0 + TIME * 1.1) * 0.14 + sin(a * TAU * 3.0 - TIME * 0.7) * 0.08;
	vec3 col = tint;
	float light = 0.0;
	if (flow > 0.0) {
		float stream = sin(a * 40.0 + sin(at.y * 0.8 + TIME * flow) * 1.5) * 0.5 + 0.5;
		col = mix(tint * 0.8, min(tint * 1.25, vec3(1.0)), stream);
		light = 0.12;
	} else {
		// Blasen steigen in Spalten auf
		vec2 grid = vec2(a * 14.0, at.y * 0.55 - TIME * 0.5);
		vec2 cell = floor(grid);
		vec2 f = fract(grid) - 0.5;
		float size = hash(cell) * 0.24;
		float bubble = smoothstep(size, size - 0.05, length(f + (vec2(hash(cell + 3.0), hash(cell + 5.0)) - 0.5) * 0.4)) * step(0.45, hash(cell + 9.0));
		col = mix(tint * (0.7 + 0.3 * smoothstep(-tall * 0.5, tall * 0.5, at.y)), min(tint * 1.3 + 0.1, vec3(1.0)), bubble * 0.7);
		float glass = step(level, at.y);
		col = mix(col, vec3(0.62, 0.68, 0.8), glass * 0.85);
		col = mix(col, vec3(1.0), smoothstep(0.1, 0.03, abs(at.y - level)) * 0.7);
		light = 0.18 * (1.0 - glass);
	}
	// Glanzstreifen im Glas
	float shine = smoothstep(0.035, 0.0, abs(fract(a * 2.0 + 0.1) - 0.5) - 0.02) * step(abs(face.y), 0.5);
	col = mix(col, vec3(1.0), shine * 0.35);
	ALBEDO = pow(col, vec3(2.2));
	EMISSION = pow(tint, vec3(2.2)) * light;
	ROUGHNESS = 0.15;
}
