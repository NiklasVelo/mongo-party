// Boden der Liga der Mongos, ein einziges Rechteck: links Sonnenwiese, rechts Mondwiese, dazwischen läuft die gepflasterte
// Bahn. Runde Plätze um die Kerne (so weit heilt die Basis), in der Mitte ein Mosaik aus Sonne und Mond.
// Alles aus der Lage in der Welt gerechnet (Meter); die Maße stehen in liga_map.gd.
shader_type spatial;
render_mode specular_disabled;

uniform float core_x = 25.0;
uniform float heal_radius = 6.5;
uniform float lane_half = 3.3;
/** Wer führt: -1 = Sonne, 1 = Mond (färbt nur die Fugen und das Mosaik). */
uniform float lead = 0.0;
/** Lage der Feuerschalen (Betrag von x und z). */
uniform vec2 bowls = vec2(21.0, 9.5);

varying vec2 at;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// Pflastersteine: x = Abstand zur Fuge, y = Zufall je Stein, zw = Richtung zur Steinmitte. Es reichen die vier nächsten
// Zellen, weil die Steinmitten nah an der Mitte ihrer Zelle bleiben (der Boden füllt fast das ganze Bild).
vec4 cobble(vec2 p) {
	vec2 base = floor(p - 0.5);
	float best = 9.0;
	float second = 9.0;
	vec2 to = vec2(0.0);
	float pick = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 cell = base + vec2(float(i & 1), float(i >> 1));
		float h = hash(cell);
		vec2 d = cell + 0.5 + (vec2(h, fract(h * 57.3)) - 0.5) * 0.45 - p;
		float l = dot(d, d);
		if (l < best) {
			second = best;
			best = l;
			to = d;
			pick = h;
		} else if (l < second) {
			second = l;
		}
	}
	return vec4(sqrt(second) - sqrt(best), pick, to);
}

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	vec2 p = at;
	float big = noise(p * 0.21);
	float mid = noise(p * 0.9 + 7.0);
	float fine = noise(p * 4.5);
	float moon = smoothstep(-2.2, 2.2, p.x + (mid - 0.5) * 5.0);

	// Bahn und Plätze: Pflaster mit Randsteinen
	float edge_wave = (mid - 0.5) * 0.5;
	float lane = lane_half - abs(p.y);
	lane = min(lane, core_x - abs(p.x));
	float from_core = length(vec2(abs(p.x) - core_x, p.y));
	float plaza = heal_radius - from_core;
	float hub = 4.3 - length(p);
	float paved = max(max(lane, plaza), hub);
	float ground = paved + edge_wave * (1.0 - smoothstep(0.0, 0.6, plaza)) * step(hub, 0.0);
	vec3 col = vec3(0.0);
	vec3 glow = vec3(0.0);
	if (ground < 0.06) {
		// Wiese in zwei Tönen je Seite, mit weichen Flecken und kurzen Halmen
		float patch_ = smoothstep(0.35, 0.65, big * 0.65 + mid * 0.35);
		vec3 sun_grass = mix(vec3(0.42, 0.56, 0.2), vec3(0.62, 0.65, 0.25), patch_);
		vec3 moon_grass = mix(vec3(0.13, 0.33, 0.42), vec3(0.2, 0.45, 0.5), patch_);
		col = mix(sun_grass, moon_grass, moon);
		float blade = noise(p * vec2(13.0, 5.0));
		col *= 0.88 + 0.16 * fine + 0.12 * smoothstep(0.62, 0.8, blade);

		// Blumen (links gelb und weiß) und Leuchtpunkte (rechts)
		vec2 bed = floor(p * 1.6);
		float bloom = hash(bed + 3.0);
		vec2 spot = fract(p * 1.6) - 0.5 - (vec2(hash(bed + 9.0), hash(bed + 5.0)) - 0.5) * 0.6;
		float petal = length(spot) - 0.085 - 0.03 * cos(atan(spot.y, spot.x) * 5.0);
		float there = step(0.8, bloom) * smoothstep(0.02, 0.0, petal);
		vec3 flower = mix(mix(vec3(1.0, 0.86, 0.3), vec3(0.98, 0.96, 0.9), step(0.9, bloom)), vec3(0.45, 0.9, 0.95), moon);
		col = mix(col, flower, there);
		glow += flower * there * moon * 0.35;
	}
	if (ground > -0.6) {
		vec4 stone = cobble(p * 1.25);
		vec3 sun_stone = mix(vec3(0.74, 0.62, 0.45), vec3(0.86, 0.75, 0.56), stone.y);
		vec3 moon_stone = mix(vec3(0.4, 0.45, 0.58), vec3(0.52, 0.58, 0.72), stone.y);
		vec3 rock = mix(sun_stone, moon_stone, moon);
		// Kante zum Licht heller, gegenüber dunkler: gewölbte Steine ohne eigene Geometrie
		rock *= 1.0 + 0.32 * dot(stone.zw, vec2(0.6, 0.8));
		rock *= 0.92 + 0.14 * fine;
		// Karrenspuren
		float track = smoothstep(0.28, 0.0, abs(abs(p.y) - 1.15)) * step(plaza, 0.0) * step(hub, 0.0);
		rock *= 1.0 - 0.16 * track;
		vec3 gap = mix(vec3(0.42, 0.38, 0.22), vec3(0.16, 0.25, 0.34), moon);
		rock = mix(gap, rock, smoothstep(0.03, 0.13, stone.x));
		float rim = smoothstep(0.36, 0.3, ground) * smoothstep(0.0, 0.06, ground);
		rock = mix(rock, mix(vec3(0.93, 0.84, 0.66), vec3(0.62, 0.68, 0.83), moon) * (0.86 + 0.2 * fine), rim * 0.85);
		col = mix(col, rock, smoothstep(-0.02, 0.05, ground));
		col *= 1.0 - 0.28 * smoothstep(0.35, 0.0, abs(ground + 0.12)) * step(ground, 0.02);
	}

	// Plätze um die Kerne: Ringe und Strahlen in Teamfarbe, der äußere Ring leuchtet (hier heilt man)
	if (plaza > -0.2) {
		vec3 team = mix(vec3(1.0, 0.72, 0.16), vec3(0.2, 0.85, 0.95), step(0.0, p.x));
		float ring = smoothstep(0.1, 0.05, abs(plaza - 0.75)) + smoothstep(0.07, 0.03, abs(plaza - 1.05)) * 0.7;
		float turn = atan(p.y, abs(p.x) - core_x);
		float rays = smoothstep(0.62, 0.7, cos(turn * 12.0)) * smoothstep(1.2, 1.5, plaza) * smoothstep(4.0, 3.4, plaza);
		float breathe = 0.7 + 0.3 * sin(TIME * 1.6 - from_core * 0.8);
		col = mix(col, team, clamp(ring * 0.85 + rays * 0.36, 0.0, 1.0));
		glow += team * (ring * 0.5 + rays * 0.1) * breathe;
	}

	// Mosaik in der Mitte: halbe Sonne, halber Mond
	if (hub > 0.0) {
		float r = length(p);
		float turn = atan(p.y, p.x);
		vec3 gold = vec3(1.0, 0.76, 0.22);
		vec3 ice = vec3(0.42, 0.86, 0.96);
		vec3 half_color = p.x < 0.0 ? gold : ice;
		float disc = smoothstep(1.75, 1.7, r);
		float crescent = disc * smoothstep(1.32, 1.37, length(p - vec2(-0.62, -0.25)));
		float sun_rays = smoothstep(0.0, 0.06, cos(turn * 14.0) * 0.55 + 2.65 - r) * smoothstep(1.95, 2.0, r);
		float shape = p.x < 0.0 ? max(disc, sun_rays) : crescent;
		float rings = smoothstep(0.09, 0.05, abs(r - 3.55)) + smoothstep(0.06, 0.03, abs(r - 3.2));
		col = mix(col, half_color * 0.92, clamp(shape * 0.72 + rings * 0.75, 0.0, 1.0));
		float mine = p.x < 0.0 ? max(0.0, -lead) : max(0.0, lead);
		glow += half_color * (shape + rings) * (0.05 + 0.4 * mine * (0.75 + 0.25 * sin(TIME * 2.4)));
	}

	// Schein der vier Schalen in den Ecken der Basen: hier gerechnet statt mit echten Lichtquellen
	float bowl = 1.0 - smoothstep(1.2, 7.0, length(abs(p) - bowls));
	vec3 shine = p.x < 0.0 ? vec3(1.0, 0.62, 0.25) : vec3(0.3, 0.75, 1.0);
	col += col * shine * bowl * bowl * (0.75 + 0.1 * sin(TIME * 11.0 + p.x));

	ALBEDO = pow(clamp(col, 0.0, 1.0), vec3(2.1));
	EMISSION = glow * glow;
	ROUGHNESS = 0.95;
}
