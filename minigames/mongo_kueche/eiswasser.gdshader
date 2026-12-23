// Eismeer rund um die Schollen: tiefes Blau, helle Lichtnetze und langsam treibender Schneematsch.
shader_type spatial;
render_mode specular_schlick_ggx;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

varying vec2 at;

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec2 drift = vec2(TIME * 0.25, TIME * 0.12);
	float a = noise(at * 0.7 + drift);
	float b = noise(at * 0.9 - drift * 1.3 + 7.0);
	float web = 1.0 - smoothstep(0.0, 0.09, abs(a - b));
	float slush = smoothstep(0.66, 0.74, noise(at * 0.35 + drift * 0.4) * 0.7 + noise(at * 2.1) * 0.3);
	vec3 color = mix(vec3(0.03, 0.2, 0.36), vec3(0.06, 0.36, 0.5), noise(at * 0.12));
	color = mix(color, vec3(0.45, 0.8, 0.88), web * 0.45);
	ALBEDO = mix(color, vec3(0.8, 0.9, 0.95), slush * 0.7);
	ROUGHNESS = mix(0.15, 0.7, slush);
}
