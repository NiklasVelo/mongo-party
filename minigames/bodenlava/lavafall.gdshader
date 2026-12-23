// Lavafall an der Kraterwand: zähe Glut fließt nach unten, Ränder dunkel. dim = 0..1 dunkler (Blackout).
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;

uniform float dim = 1.0;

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
	vec2 p = vec2(UV.x * 4.0, UV.y * 12.0 - TIME * 0.7);
	float flow = noise(p) * 0.6 + noise(p * vec2(2.3, 1.7) - vec2(0.0, TIME * 0.5)) * 0.4;
	// Oben schmal, nach unten breiter, mit unruhigem Rand
	float wide = mix(0.62, 1.0, smoothstep(0.0, 0.7, UV.y));
	float edge = abs(UV.x - 0.5) * 2.0 / wide + (noise(vec2(UV.y * 11.0, UV.x > 0.5 ? 3.0 : 8.0)) - 0.5) * 0.4;
	if (edge > 1.0) {
		discard;
	}
	vec3 color = mix(vec3(0.75, 0.12, 0.02), vec3(1.7, 0.75, 0.15), smoothstep(0.35, 0.7, flow));
	color = mix(color, vec3(2.2, 1.7, 0.8), smoothstep(0.72, 0.9, flow));
	color = mix(color, vec3(0.16, 0.05, 0.04), smoothstep(0.72, 0.95, edge));
	ALBEDO = color * dim;
}
