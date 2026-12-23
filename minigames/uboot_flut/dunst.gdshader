// Dunst in einer Luke: Von außen sieht man nicht, wie es in dem Raum dahinter steht. amount 0 = klar.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;

uniform float amount = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * vec2(3.0, 4.0);
	float fog = noise(p + vec2(TIME * 0.25, TIME * 0.4)) * 0.6 + noise(p * 2.3 - vec2(TIME * 0.3, -TIME * 0.2)) * 0.4;
	ALBEDO = mix(vec3(0.24, 0.31, 0.37), vec3(0.5, 0.58, 0.64), fog);
	ALPHA = amount * mix(0.45, 0.8, fog);
}
