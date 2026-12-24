// Rieselnder Sandfall: schmale Strähnen, die nach unten laufen und sich dabei auflösen.
shader_type spatial;
render_mode cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.95, 0.78, 0.48);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float strand = noise(vec2(UV.x * 14.0, UV.y * 5.0 - TIME * 2.6));
	float fine = noise(vec2(UV.x * 40.0, UV.y * 16.0 - TIME * 5.0));
	float side = smoothstep(0.0, 0.25, UV.x) * smoothstep(1.0, 0.75, UV.x);
	ALBEDO = tint * (0.8 + 0.35 * fine);
	ROUGHNESS = 1.0;
	ALPHA = side * clamp(strand * 0.9 + fine * 0.35 - UV.y * 0.55, 0.0, 0.9);
}
