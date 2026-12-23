// Karibisches Meer: Low-Poly-Wellen, türkise Untiefen und Brandung rund um die Inseln, Glitzern in der Sonne.
shader_type spatial;

const int MAX_ISLANDS = 10;
uniform vec3 islands[MAX_ISLANDS]; // x, z, Radius
uniform int island_count = 0;
uniform float wave_height = 0.3;
uniform float wave_speed = 0.7;
uniform float wave_scale = 2.6;

varying float wave_value;
varying vec2 at;

float waves(vec2 p, float t) {
	return sin(p.x * 0.045 + t) * 0.5
		+ sin(p.y * 0.06 - t * 1.3) * 0.35
		+ sin((p.x + p.y) * 0.11 + t * 1.9) * 0.2
		+ sin((p.x - p.y) * 0.17 - t * 2.3) * 0.1;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	at = world.xz;
	float h = waves(at * wave_scale, TIME * wave_speed);
	VERTEX.y += h * wave_height;
	wave_value = h;
}

void fragment() {
	NORMAL = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 world_normal = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float shore = 1000.0;
	for (int i = 0; i < island_count; i++) {
		shore = min(shore, distance(at, islands[i].xy) - islands[i].z);
	}
	shore += (noise(at * 0.12) - 0.5) * 3.5;
	float shallow = 1.0 - smoothstep(2.0, 26.0, shore);
	float k = smoothstep(-0.9, 0.9, wave_value);
	vec3 color = mix(vec3(0.02, 0.19, 0.36), vec3(0.05, 0.36, 0.5), k * 0.6 + noise(at * 0.02) * 0.4);
	color = mix(color, vec3(0.0, 0.62, 0.6), shallow * 0.95);
	color = mix(color, vec3(0.38, 0.9, 0.72), (1.0 - smoothstep(0.0, 9.0, shore)) * 0.75);
	color *= 0.95 + dot(world_normal.xz, vec2(0.7, 0.7)) * 2.6;
	// Lichtnetze auf den Untiefen und Schaumstreifen weiter draußen; in der Ferne ruhig, sonst flimmert es
	float near = 1.0 - smoothstep(40.0, 150.0, -VERTEX.z);
	float a = noise(at * 0.45 + TIME * 0.3);
	float b = noise(at * 0.55 - TIME * 0.24 + 5.0);
	float web = 1.0 - smoothstep(0.0, 0.07, abs(a - b));
	color = mix(color, vec3(0.75, 0.96, 0.95), web * near * (0.12 + shallow * 0.3));
	color = mix(color, vec3(0.86, 0.96, 0.98), smoothstep(0.78, 1.05, wave_value) * 0.45);
	// Brandung läuft auf den Strand zu
	float ring = sin(shore * 1.5 + TIME * 1.4 + noise(at * 0.5) * 3.0);
	float surf = smoothstep(0.55, 0.9, ring) * (1.0 - smoothstep(1.5, 6.5, shore)) + (1.0 - smoothstep(-0.8, 0.9, shore));
	color = mix(color, vec3(0.96, 0.99, 1.0), clamp(surf, 0.0, 1.0) * 0.85);
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	color = mix(color, vec3(0.6, 0.82, 0.93), fresnel * 0.5);
	ALBEDO = color;
	ROUGHNESS = 0.22;
	SPECULAR = 0.7;
}
