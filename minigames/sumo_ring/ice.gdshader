// Minimales Eis: Grundfarbe aus den Vertex-Farben, feine helle Risslinien (Voronoi)
// auf der Oberseite, leichte Tönung pro Zelle, glatter Glanz und ein heller Rand bei
// flachem Blickwinkel. `tint` färbt das Stück ein (z. B. rotes Blinken vor dem Abbrechen).
shader_type spatial;

uniform vec4 tint : source_color = vec4(1.0);
uniform float crack_scale = 0.75;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 hash2(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

// x = Abstand zur nächsten Zellgrenze, y = Zufallswert der Zelle
vec2 cells(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	float id = 0.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash2(i + g);
			float d = length(g + o - f);
			if (d < d1) {
				d2 = d1;
				d1 = d;
				id = o.x;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return vec2(d2 - d1, id);
}

void fragment() {
	vec3 world_normal = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float top = smoothstep(0.6, 0.9, world_normal.y);
	vec2 c = cells(world_pos.xz * crack_scale);
	vec3 col = COLOR.rgb;
	// Zellen leicht unterschiedlich tief getönt
	col *= mix(1.0, 0.9 + 0.1 * c.y, top);
	// Feine, helle Risslinien
	float crack = 1.0 - smoothstep(0.0, 0.05, c.x);
	col = mix(col, vec3(0.97, 0.99, 1.0), crack * 0.45 * top);
	// Heller Rand bei flachem Blickwinkel
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	col = mix(col, vec3(0.85, 0.95, 1.0), rim * 0.35);
	ALBEDO = col * tint.rgb;
	ROUGHNESS = mix(0.5, 0.12, top);
	SPECULAR = 0.6;
}
