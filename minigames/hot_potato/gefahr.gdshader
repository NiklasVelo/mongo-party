// Glut am Bildrand, solange man die Kartoffel selbst trägt. Die Mitte bleibt frei.
shader_type canvas_item;

uniform float power = 0.0;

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
	vec2 edge = min(UV, 1.0 - UV) * vec2(1.6, 1.0);
	float flame = noise(vec2(UV.x * 9.0, UV.y * 6.0 + TIME * 1.4)) * 0.6 + noise(vec2(UV.x * 21.0, UV.y * 14.0 + TIME * 2.6)) * 0.4;
	float near = 1.0 - smoothstep(0.0, 0.1 + 0.1 * flame, min(edge.x, edge.y));
	COLOR = vec4(mix(vec3(0.95, 0.2, 0.03), vec3(1.0, 0.68, 0.2), near * flame), near * power * 0.8);
}
