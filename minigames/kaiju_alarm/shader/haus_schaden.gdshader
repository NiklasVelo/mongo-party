shader_type spatial;
// Beschädigtes Haus (Wand, Dach, dunkle Fenster) mit Eckfarben wie LowPoly.material(). Heile Häuser benutzen ihn nicht.
render_mode cull_disabled;
#include "res://minigames/kaiju_alarm/shader/haus_bruch.gdshaderinc"

varying flat vec3 side;

void vertex() {
	spot = VERTEX;
	side = abs(NORMAL);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash3(vec3(i, 7.0)).x;
	float b = hash3(vec3(i + vec2(1.0, 0.0), 7.0)).x;
	float c = hash3(vec3(i + vec2(0.0, 1.0), 7.0)).x;
	float d = hash3(vec3(i + vec2(1.0, 1.0), 7.0)).x;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Abstand zur nächsten Zellgrenze: ergibt ein Netz aus geraden, eckigen Rissen
float crack_distance(vec2 p) {
	vec2 cell = floor(p);
	float first = 9.0;
	float second = 9.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 c = cell + vec2(float(x), float(y));
			float d = length(c + hash3(vec3(c, 3.0)).xy - p);
			if (d < first) {
				second = first;
				first = d;
			} else if (d < second) {
				second = d;
			}
		}
	}
	return second - first;
}

void fragment() {
	if (gone(spot)) {
		discard;
	}
	ROUGHNESS = 0.95;
	vec3 tint = COLOR.rgb;
	if (!FRONT_FACING) {
		tint = vec3(0.3, 0.26, 0.24);
	} else {
		vec2 face = side.x > 0.7 ? spot.zy : (side.y > 0.7 ? spot.xz : spot.xy);
		face += vec2(harm.w + side.x * 17.0, side.z * 9.0 + 40.0);
		float where = noise(face * 0.28);
		float soft = length(fwidth(face)) * 0.4 + 0.004;
		// Glas: dunkel und gesprungen
		if (dot(tint, vec3(0.33)) < 0.5 && tint.b > tint.r * 1.4) {
			tint = mix(vec3(0.13, 0.15, 0.19), vec3(0.3, 0.34, 0.4), step(0.62, noise(face * 2.6)));
		} else {
			// Abgeplatzter Putz: darunter Ziegel
			float bare = step(0.86 - 0.2 * harm.x, noise(face * 0.6 + 31.0)) * step(side.y, 0.5);
			float row = floor(face.y / 0.3);
			float joint = step(0.14, fract(face.y / 0.3)) * step(0.07, fract(face.x / 0.75 + 0.5 * mod(row, 2.0)));
			tint = mix(tint, mix(vec3(0.4, 0.33, 0.3), vec3(0.62, 0.33, 0.25), joint), bare);
		}
		if (where > 0.68 - 0.36 * harm.x) { // nur wo Risse sind, wird das Netz gerechnet
			float width = 0.018 + 0.03 * harm.x;
			float crack = 1.0 - smoothstep(width, width + soft, crack_distance(face * vec2(0.42, 0.34)));
			tint = mix(tint, vec3(0.1, 0.08, 0.08), crack * 0.92);
		}
		// Ruß: oben am dichtesten, in Fahnen
		if (harm.y > 0.0) {
			float soot = harm.y * smoothstep(0.1, 0.75, spot.y / harm.z + noise(face * vec2(0.7, 0.16)) * 0.7 - 0.35);
			tint = mix(tint, tint * vec3(0.34, 0.3, 0.29), soot);
		}
	}
	ALBEDO = to_linear(tint);
}
