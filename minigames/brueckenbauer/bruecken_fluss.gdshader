shader_type spatial;
// Fluss, Wasserfall und Lava von „Brückenbauer“: eckige Wellen (Low Poly), Schaumstreifen in Fließrichtung und
// Schaum an den Ufern. fall 1 = Wasserfall (Streifen stürzen in UV.y nach unten). glow > 0 = glühende Lava.
render_mode specular_schlick_ggx;

uniform vec3 deep : source_color = vec3(0.15, 0.45, 0.65);
uniform vec3 foam : source_color = vec3(0.85, 0.95, 1.0);
uniform float glow = 0.0;
uniform float fall = 0.0;

varying vec3 world_pos;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (fall < 0.5) {
		VERTEX.y += (sin(w.x * 1.3 + TIME * 1.4) + sin(w.z * 0.9 - TIME * 1.8 + w.x)) * 0.09;
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float speed = mix(0.7, 0.12, step(0.01, glow));
	vec2 flow = fall > 0.5 ? vec2(UV.x * 9.0, UV.y * 5.0 - TIME * 1.9) : vec2(world_pos.x * 0.7, world_pos.z * 0.22 - TIME * speed);
	float n = noise(flow * vec2(1.0, 1.0)) * 0.6 + noise(flow * vec2(2.7, 1.9) + 5.0) * 0.4;
	float streak = smoothstep(0.56, 0.62, n);
	float light = smoothstep(0.4, 0.44, n);
	float bank = fall > 0.5 ? smoothstep(0.82, 1.0, UV.y) + smoothstep(0.12, 0.0, UV.y) * 0.6
			: smoothstep(0.43, 0.49, abs(UV.x - 0.5) + (noise(world_pos.xz * 1.5 + TIME * 0.3) - 0.5) * 0.06);
	vec3 col = mix(deep * 0.8, deep * 1.15, light);
	col = mix(col, foam, clamp(streak * mix(0.55, 0.85, fall) + bank * 0.8, 0.0, 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.35;
	if (glow > 0.0) {
		EMISSION = col * glow * (0.75 + 0.25 * sin(TIME * 1.5 + world_pos.x));
	}
}
