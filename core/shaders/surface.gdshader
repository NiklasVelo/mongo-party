// Oberflächen-Shader für große Flächen (Gras, Erde, Stein, Holz, Putz, Laub).
// Arbeitet mit 3D-Rauschen in Weltkoordinaten: keine UVs und keine Texturen nötig.
// - Farbvariation: großflächige Flecken + feine Sprenkel
// - Struktur: Normalen werden über den Rausch-Gradienten leicht verbogen (selbst erzeugte
//   "Normal Map"), Holz bekommt Maserung, Stein ist körnig
// - Fake-AO: knapp über dem Boden (ground_y) wird es dunkler
// - Wind (optional): Pflanzen wiegen sich, oben stärker als unten
shader_type spatial;

uniform vec4 albedo : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform bool use_vertex_color = false;
// 0 Gras, 1 Erde, 2 Stein, 3 Holz, 4 Putz, 5 Laub
uniform int kind = 0;
uniform float variation = 0.12;
uniform float bump = 0.35;
uniform float scale = 1.0;
uniform float ground_y = -10000.0;
uniform float ao_height = 0.7;
uniform float ao_strength = 0.35;
uniform float roughness = 0.9;
// Wind: oben stärker als unten (lokale Höhe), Phase je nach Ort, damit nicht alles im Takt wiegt
uniform float wind = 0.0;
uniform float wind_speed = 1.6;

varying vec3 wpos;
varying vec3 wnormal;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

// Feine Struktur je nach Art (0..1)
float detail(vec3 p) {
	if (kind == 3) { // Holz: Maserung entlang der längsten Richtung (hier: waagerecht)
		return 0.5 + 0.5 * sin((p.y * 9.0 + noise(p * vec3(0.6, 3.0, 0.6)) * 5.0));
	}
	if (kind == 2) { // Stein: körnig
		return noise(p * 2.2) * 0.6 + noise(p * 6.0) * 0.4;
	}
	if (kind == 4) { // Putz: sehr fein
		return noise(p * 5.0);
	}
	return noise(p * 1.6) * 0.5 + noise(p * 4.5) * 0.5; // Gras, Erde, Laub
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (wind > 0.0) {
		vec3 origin = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
		float phase = origin.x * 0.37 + origin.z * 0.23;
		float top = smoothstep(-0.5, 0.5, VERTEX.y);
		float t = TIME * wind_speed + phase;
		VERTEX.x += (sin(t) + 0.4 * sin(t * 2.3 + 1.0)) * wind * top;
		VERTEX.z += cos(t * 0.8 + 0.5) * wind * 0.6 * top;
	}
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 p = wpos * scale;
	vec3 base = albedo.rgb;
	if (use_vertex_color) {
		base *= COLOR.rgb;
	}
	// Großflächige Flecken und feine Sprenkel
	float big = noise(p * 0.12) - 0.5;
	float d = detail(p);
	// Feines Korn und Struktur laufen in der Ferne aus, sonst flimmern sie
	float near = 1.0 - smoothstep(14.0, 45.0, length(VERTEX));
	float grain = (noise(p * 19.0) - 0.5) * near;
	vec3 col = base * (1.0 + big * variation * 2.0 + (d - 0.5) * variation * mix(0.5, 1.0, near) + grain * (0.05 + variation * 0.35));
	if (kind == 0) { // Gras: Flecken auch im Farbton (gelblicher/satter)
		col = mix(col, col * vec3(1.12, 1.08, 0.8), smoothstep(0.1, 0.4, big));
	}
	// Fake-AO knapp über dem Boden
	float h = wpos.y - ground_y;
	col *= mix(1.0 - ao_strength, 1.0, smoothstep(0.0, ao_height, h));
	ALBEDO = clamp(col, 0.0, 1.0);
	ROUGHNESS = clamp(roughness + (d - 0.5) * 0.16, 0.0, 1.0);

	// Selbst erzeugte Normal Map: Gradient der Detailstruktur, nur tangential zur Fläche
	float e = 0.04;
	vec3 grad = vec3(detail(p + vec3(e, 0, 0)) - d, detail(p + vec3(0, e, 0)) - d,
			detail(p + vec3(0, 0, e)) - d) / e;
	grad -= wnormal * dot(grad, wnormal);
	vec3 n = normalize(wnormal - grad * bump * mix(0.02, 0.075, near));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
}
