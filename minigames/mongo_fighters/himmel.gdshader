// Gemalter Himmel hinter einer Arena: Verlauf, Sonne oder Mond mit Hof, Sterne und ziehende Wolkenbänder.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform vec3 top : source_color = vec3(0.2, 0.2, 0.5);
uniform vec3 bottom : source_color = vec3(0.9, 0.6, 0.4);
uniform vec3 light : source_color = vec3(1.0, 0.9, 0.7);
uniform vec3 light_at = vec3(0.6, 0.6, 0.06); // UV-Lage und Radius
uniform float stars = 0.0;
uniform float clouds = 0.4;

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
	vec2 p = vec2(UV.x * 2.6, 1.0 - UV.y);
	vec3 color = mix(bottom, top, smoothstep(0.15, 0.95, p.y));
	float d = distance(p, vec2(light_at.x * 2.6, light_at.y));
	color += light * 0.35 * exp(-d * 5.0);
	vec2 cell = floor(p * 46.0);
	float star = step(0.965, hash(cell)) * (1.0 - smoothstep(0.05, 0.16, distance(fract(p * 46.0), vec2(0.5))));
	color += vec3(1.0, 0.95, 0.85) * star * stars * (0.6 + 0.4 * sin(TIME * 2.0 + hash(cell + 3.0) * 6.0));
	color = mix(color, light * 1.35, 1.0 - smoothstep(light_at.z, light_at.z + 0.006, d));
	float bank = noise(vec2(p.x * 2.2 + TIME * 0.02, p.y * 9.0)) * 0.65 + noise(vec2(p.x * 6.0 - TIME * 0.015, p.y * 20.0)) * 0.35;
	color = mix(color, mix(bottom, light, 0.5), smoothstep(0.52, 0.75, bank) * clouds);
	ALBEDO = color;
}
