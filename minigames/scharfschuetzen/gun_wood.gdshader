// Holzmaserung für das Gewehr. Arbeitet im Objektraum, damit die Maserung beim
// Bewegen der Waffe nicht "schwimmt" (der Oberflächen-Shader nutzt Weltkoordinaten).
shader_type spatial;

uniform vec4 albedo : source_color = vec4(0.42, 0.26, 0.14, 1.0);
uniform float grain_scale = 60.0;

varying vec3 lpos;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	lpos = VERTEX;
}

void fragment() {
	// Jahresringe quer zur Längsachse (Z), leicht verwirbelt
	float n = noise(lpos * vec3(8.0, 8.0, 2.0));
	float rings = fract((lpos.y * 0.8 + lpos.x * 0.3) * grain_scale + n * 3.0);
	float line = smoothstep(0.0, 0.15, rings) * smoothstep(1.0, 0.6, rings);
	vec3 col = albedo.rgb * mix(0.72, 1.08, line) * mix(0.9, 1.1, noise(lpos * 40.0));
	ALBEDO = col;
	ROUGHNESS = 0.45;
	SPECULAR = 0.6;
}
