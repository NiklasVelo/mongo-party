// Planeten und Monde: Oberfläche nach kind (0 Fels, 1 Ozean, 2 Gasriese, 3 Mond in Spielerfarbe), beleuchtet von der
// Sonne in der Mitte der Spielfläche, also mit Tag- und Nachtseite.
shader_type spatial;
render_mode unshaded, fog_disabled;

#include "raum.gdshaderinc"

uniform vec4 color : source_color = vec4(1.0);
uniform int kind = 0;
uniform float night = 0.35; // Helligkeit der Nachtseite

varying vec3 body;
varying vec3 world_pos;
varying vec3 world_normal;

// Krater: dunkler Boden, heller Rand
float craters(vec3 p) {
	vec3 cell = floor(p);
	float result = 0.0;
	for (int i = 0; i < 27; i++) {
		vec3 g = vec3(float(i % 3), float((i / 3) % 3), float(i / 9)) - 1.0;
		vec3 c = cell + g;
		vec3 at = c + 0.2 + 0.6 * vec3(hash3(c), hash3(c + 17.0), hash3(c + 41.0));
		float size = 0.2 + 0.3 * hash3(c + 9.0);
		float d = length(p - at) / size;
		result += smoothstep(1.25, 1.0, d) * smoothstep(0.75, 0.95, d) * 0.5 - (1.0 - smoothstep(0.7, 0.92, d)) * 0.45;
	}
	return clamp(result, -0.6, 0.5);
}

void vertex() {
	body = NORMAL;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(body);
	vec3 surface = color.rgb;
	vec3 air = color.rgb;
	float extra = 0.0;
	if (kind == 0) {
		surface *= 0.75 + 0.6 * fbm3(n * 3.0);
		surface *= 1.0 + craters(n * 2.6) * 0.7;
	} else if (kind == 1) {
		float land = fbm3(n * 2.2 + 3.0);
		vec3 sea = mix(vec3(0.03, 0.2, 0.55), vec3(0.1, 0.55, 0.85), smoothstep(0.36, 0.5, land));
		vec3 ground = mix(vec3(0.85, 0.78, 0.5), vec3(0.25, 0.62, 0.25), smoothstep(0.52, 0.57, land));
		surface = mix(sea, ground, smoothstep(0.505, 0.52, land));
		surface = mix(surface, vec3(1.0), smoothstep(0.82, 0.9, abs(n.y)));
		float clouds = fbm3(n * vec3(2.6, 5.0, 2.6) + vec3(TIME * 0.05, 0.0, 9.0));
		surface = mix(surface, vec3(1.0), smoothstep(0.52, 0.66, clouds) * 0.85);
		air = vec3(0.4, 0.75, 1.0);
		extra = 0.5;
	} else if (kind == 2) {
		float wave = n.y * 9.0 + (fbm3(n * 3.0 + vec3(TIME * 0.04, 0.0, 0.0)) - 0.5) * 2.6;
		float band = 0.5 + 0.5 * sin(wave * 1.7);
		surface = mix(vec3(0.72, 0.3, 0.2), vec3(1.0, 0.8, 0.55), band);
		surface = mix(surface, vec3(0.95, 0.5, 0.3), 0.5 + 0.5 * sin(wave * 4.1 + 1.0) * 0.5);
		float storm = length((n - normalize(vec3(0.6, 0.45, 0.65))) * vec3(1.0, 1.9, 1.0));
		surface = mix(surface, vec3(0.8, 0.16, 0.14), 1.0 - smoothstep(0.2, 0.27, storm));
		surface = mix(surface, vec3(1.0, 0.86, 0.7), 1.0 - smoothstep(0.0, 0.05, abs(storm - 0.27)));
		air = vec3(1.0, 0.7, 0.45);
		extra = 0.35;
	} else {
		surface = mix(surface, vec3(1.0), 0.1);
		surface *= 0.85 + 0.35 * noise3(n * 4.0);
		surface *= 1.0 + craters(n * 1.9) * 0.9;
	}
	vec3 out_normal = normalize(world_normal);
	float day = smoothstep(-0.35, 0.55, dot(out_normal, normalize(vec3(0.0, 1.5, 0.0) - world_pos)));
	surface *= mix(vec3(night) * vec3(0.85, 0.9, 1.15), vec3(1.2, 1.12, 1.0), day);
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.6);
	ALBEDO = surface + mix(air, vec3(1.0), 0.25) * rim * (0.35 + extra) * (0.4 + 0.6 * day);
}
