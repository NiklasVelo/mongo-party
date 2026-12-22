// Gesicht der Läuferinnen: Augen, Brauen, Mund und Wangen direkt auf die Haut gemalt (Kopfraum, vorn = -Z).
// open = Lid (0 zu, 1 offen), joy = lachende Bogenaugen, effort = entschlossene Brauen im Sprint.
shader_type spatial;

uniform vec3 skin : source_color = vec3(1.0, 0.85, 0.72);
uniform vec3 iris : source_color = vec3(0.2, 0.6, 0.35);
uniform vec3 brow : source_color = vec3(0.4, 0.1, 0.1);
uniform float open = 1.0;
uniform float joy = 0.0;
uniform float effort = 0.0;

varying vec3 at;

void vertex() {
	at = VERTEX;
}

float oval(vec2 p, vec2 r) { // 1 innen, 0 außen, harte Kante
	return 1.0 - smoothstep(0.96, 1.04, length(p / r));
}

void fragment() {
	vec3 col = skin;
	vec3 ink = vec3(0.12, 0.05, 0.1);
	if (at.z < 0.0) {
		float s = at.x < 0.0 ? -1.0 : 1.0;
		float across = atan(abs(at.x), -at.z) * 0.26;
		vec2 p = vec2(across - 0.112, at.y - 0.085); // p.x > 0 = Außenseite
		// Wangen mit zwei kleinen Strichen
		vec2 c = p - vec2(0.045, -0.105);
		col = mix(col, mix(skin, vec3(1.0, 0.32, 0.36), 0.42), oval(c, vec2(0.042, 0.02)));
		float strokes = step(abs(fract((c.x + c.y * 0.5) * 50.0) - 0.5), 0.1) * oval(c, vec2(0.026, 0.012));
		col = mix(col, vec3(0.85, 0.25, 0.3), strokes * 0.7);

		if (joy > 0.5) {
			float arc = abs(p.y - 0.03 + p.x * p.x * 12.0);
			col = mix(col, ink, (1.0 - smoothstep(0.008, 0.011, arc)) * step(abs(p.x), 0.064));
		} else {
			float lid = mix(-0.07, 0.1, open);
			vec2 white_r = vec2(0.064, 0.082);
			float shape = oval(p, white_r) * step(p.y, lid);
			vec3 eye = mix(vec3(0.78, 0.8, 0.92), vec3(1.0), step(p.y, 0.035)); // Schatten des Lids
			// Iris: oben dunkel, unten hell, mit Ring und Strahlen
			vec2 q = p + vec2(0.006, 0.004);
			float ring = oval(q, vec2(0.05, 0.071));
			vec3 ic = mix(iris * 0.32, iris, smoothstep(0.045, -0.015, q.y));
			ic = mix(ic, mix(iris, vec3(1.0), 0.55), smoothstep(-0.012, -0.052, q.y));
			float ray = step(0.55, fract(atan(q.x, q.y) * 4.0)) * step(0.6, length(q / vec2(0.05, 0.071)));
			ic *= 1.0 - 0.14 * ray;
			ic = mix(iris * 0.25, ic, oval(q, vec2(0.043, 0.063)));
			eye = mix(eye, ic, ring);
			eye = mix(eye, ink, oval(q - vec2(0.0, 0.004), vec2(0.018, 0.031)));
			// Glanzlichter, in beiden Augen auf derselben Bildseite
			vec2 g = vec2(q.x * s, q.y);
			eye = mix(eye, vec3(1.0), oval(g - vec2(0.017, 0.033), vec2(0.016, 0.02)));
			eye = mix(eye, vec3(1.0), oval(g + vec2(0.02, 0.034), vec2(0.008, 0.01)));
			col = mix(col, eye, shape);
			// Kräftiger oberer Lidstrich mit Wimpern außen, feiner Strich unten
			float upper = oval(p - vec2(0.003, 0.007), vec2(0.075, 0.088)) * (1.0 - oval(p + vec2(0.0, 0.007), vec2(0.066, 0.083)));
			col = mix(col, ink, upper * step(0.012, p.y) * step(p.y, lid + 0.01));
			float lash = step(0.045, p.x) * step(p.x, 0.094) * step(abs(p.y - 0.026 - (p.x - 0.045) * 0.7), 0.013 * (1.0 - (p.x - 0.045) / 0.052));
			col = mix(col, ink, lash * step(0.4, open));
			float lower = oval(p, vec2(0.066, 0.085)) * (1.0 - oval(p, vec2(0.062, 0.079)));
			col = mix(col, mix(ink, skin, 0.25), lower * step(p.y, -0.055));
			col = mix(col, ink, (1.0 - step(0.5, open)) * step(abs(p.y + 0.045 - p.x * p.x * 6.0), 0.007) * step(abs(p.x), 0.062));
		}
		// Brauen
		float by = p.y - 0.118 + p.x * p.x * 5.0 - p.x * 0.55 * effort + 0.012 * effort;
		float thick = 0.0075 * (1.0 - smoothstep(0.02, 0.062, p.x) * 0.75);
		col = mix(col, brow, step(abs(by), thick) * step(abs(p.x), 0.056));
		// Nase und Mund
		col = mix(col, skin * vec3(0.8, 0.62, 0.6), oval(vec2(at.x - 0.004, at.y - 0.012), vec2(0.007, 0.005)));
		float my = at.y + 0.042;
		float curve = my - at.x * at.x * 9.0;
		float wide = mix(0.036, 0.046, joy);
		float gape = mix(0.006, 0.034, max(joy, effort * 0.45));
		float m = step(abs(at.x), wide) * step(curve, 0.004);
		float lower_lip = gape * (1.0 - (at.x * at.x) / (wide * wide));
		col = mix(col, vec3(0.5, 0.09, 0.14), m * step(-lower_lip, curve));
		col = mix(col, vec3(0.95, 0.45, 0.45), m * step(-lower_lip, curve) * step(curve, -0.018));
		col = mix(col, vec3(1.0), m * step(-0.007, curve) * step(-lower_lip, curve) * step(0.02, gape));
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float lit = smoothstep(0.05, 0.09, dot(NORMAL, LIGHT) * min(ATTENUATION, 1.0));
	DIFFUSE_LIGHT += mix(vec3(0.32, 0.2, 0.22), vec3(1.0), lit) * LIGHT_COLOR / PI;
}
