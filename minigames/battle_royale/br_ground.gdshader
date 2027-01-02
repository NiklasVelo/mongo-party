// Boden der Insel von Mongo Royale. Das Netz trägt je Ecke nur, welches Gebiet es ist (COLOR: r Wald, g Schnee, b Wüste, a Hof um
// ein Haus); Wege, Pflaster, Hafenplatten, Strand und Fels entstehen hier, mit ausgefransten Rändern. Dazu malt der Shader den
// Rand der Zone, den nächsten Kreis und alles, was draußen liegt, direkt auf den Boden: So sieht man ihn auch ohne Karte.
shader_type spatial;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
// Mitte (x, z) und Radius; w = 0: nicht zeigen
uniform vec4 zone = vec4(0.0, 0.0, 999.0, 0.0);
uniform vec4 next = vec4(0.0, 0.0, 0.0, 0.0);
// Große Insel (br_map_big.gd): Das Netz trägt zusätzlich je Ecke CUSTOM0 = Bodenfarbe eines neuen Gebiets mal Anteil (a), UV.x = Abstand
// zum nächsten Weg (m), UV.y = Beton (1) oder Asphalt (2), UV2.x = Acker, UV2.y = Glut
uniform bool big = false;

varying vec3 wpos;
varying float slope;
varying vec4 tint;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 4375.85);
}

float tex(vec2 p) {
	return texture(noise_tex, p).r;
}

// Runde Pflastersteine: x Helligkeit, y Stein (1) oder Fuge (0)
vec2 cobble(vec2 p) {
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	f += (vec2(hash(cell), hash(cell + 7.7)) - 0.5) * 0.18;
	float r = max(abs(f.x), abs(f.y)) * 0.6 + length(f) * 0.5;
	return vec2(0.72 + 0.5 * hash(cell + 3.1), 1.0 - smoothstep(0.4, 0.5, r));
}

void vertex() {
	wpos = VERTEX;
	slope = 1.0 - NORMAL.y;
	tint = CUSTOM0;
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(18.0, 70.0, dist);
	float n1 = tex(p * 0.013);
	float n2 = tex(p * 0.057 + 0.31);
	float n3 = tex(p * 0.23);
	float n4 = tex(p * 0.9);
	float edge = (n2 - 0.5) * 0.7 + (n3 - 0.5) * 0.35 * near;
	float forest = smoothstep(0.4, 0.6, COLOR.r + edge);
	float snow = smoothstep(0.42, 0.58, COLOR.g + edge);
	float desert = smoothstep(0.42, 0.58, COLOR.b + edge);
	float yard = smoothstep(0.35, 0.65, COLOR.a + edge * 0.7);

	// Wiese: zwei Töne in Flecken, dazu feine Halme
	vec3 col = mix(vec3(0.1, 0.27, 0.045), vec3(0.23, 0.37, 0.065), smoothstep(0.38, 0.62, n1 + (n3 - 0.5) * 0.25));
	col *= 0.86 + 0.3 * mix(0.5, n4, near) + 0.12 * (n2 - 0.5);
	// Waldboden: dunkel, Laub und Nadeln, Moosinseln
	vec3 wood = mix(vec3(0.075, 0.1, 0.035), vec3(0.15, 0.1, 0.045), smoothstep(0.42, 0.6, n3 * 0.6 + n1 * 0.4));
	wood = mix(wood, vec3(0.1, 0.2, 0.04), smoothstep(0.55, 0.66, n2));
	col = mix(col, wood * (0.8 + 0.5 * mix(0.5, n4, near)), forest);
	// Schnee: bläuliche Mulden, an Steilem schaut Fels heraus
	vec3 white = mix(vec3(0.6, 0.7, 0.86), vec3(0.82, 0.87, 0.93), smoothstep(0.35, 0.6, n1 * 0.6 + n2 * 0.4));
	white += step(0.93, hash(floor(p * 14.0))) * near * 0.12;
	float rock = smoothstep(0.1, 0.17, slope + (n2 - 0.5) * 0.09);
	vec3 stone = vec3(0.21, 0.2, 0.205) * (0.65 + 0.8 * tex(vec2(wpos.y * 0.21 + n2 * 0.3, 0.2)));
	col = mix(col, mix(white, stone * vec3(0.95, 1.0, 1.12), rock), snow);
	// Wüste: Windrippeln
	float ripple = sin(p.x * 1.5 + p.y * 2.3 + n2 * 16.0) * 0.5 + 0.5;
	vec3 sand = mix(vec3(0.76, 0.47, 0.19), vec3(0.88, 0.62, 0.3), smoothstep(0.35, 0.65, n1));
	col = mix(col, sand * (0.88 + 0.13 * ripple * mix(0.4, 1.0, near) + 0.12 * (n4 - 0.5) * near), desert);
	if (big) {
		float own = smoothstep(0.35, 0.65, tint.a + edge);
		vec3 soil = tint.rgb / max(tint.a, 0.02);
		soil *= 0.72 + 0.4 * n3 + 0.3 * (mix(0.5, n4, near) - 0.5) + 0.3 * (n1 - 0.5);
		float furrow = 0.5 + 0.5 * sin(p.x * 6.98 + (n3 - 0.5) * 0.8);
		soil *= mix(1.0, 0.62 + 0.5 * furrow, smoothstep(0.4, 0.6, UV2.x) * mix(0.35, 1.0, near));
		col = mix(col, soil, own);
	}
	// Steile Hänge sonst: Erde und Fels
	float bare = smoothstep(0.075, 0.13, slope + (n2 - 0.5) * 0.07) * (1.0 - snow);
	col = mix(col, mix(vec3(0.2, 0.135, 0.075), vec3(0.4, 0.2, 0.095), desert) * (0.7 + 0.6 * n3), bare * 0.85);
	// Hof um ein Haus: festgetretene Erde
	col = mix(col, mix(mix(vec3(0.29, 0.21, 0.11), vec3(0.62, 0.41, 0.2), desert), vec3(0.6, 0.6, 0.62), snow) * (0.8 + 0.4 * n3), yard * 0.6);
	float rough = 0.95;

	// Hauptwege nach Norden, Süden, Westen, Osten; in der Stadt gepflastert, sonst Erde mit Fahrspuren
	vec2 bend = vec2(p.x + sin(p.y * 0.06) * 2.0, p.y + sin(p.x * 0.06) * 2.0);
	float road = min(abs(bend.x), abs(bend.y));
	float from_middle = length(p);
	float more_road = 0.0;
	if (big) {
		more_road = 1.0 - smoothstep(2.0, 2.7, UV.x + edge * 1.2);
		road = mix(road, UV.x, step(108.0, from_middle));
	}
	float on_road = (1.0 - smoothstep(2.0, 2.7, road + edge * 1.2)) * (1.0 - smoothstep(108.0, 114.0, from_middle));
	on_road = max(on_road, more_road);
	vec3 dirt = mix(vec3(0.27, 0.185, 0.105), vec3(0.46, 0.33, 0.19), desert);
	dirt = mix(dirt, vec3(0.5, 0.52, 0.57), snow);
	float rut = smoothstep(0.35, 0.1, abs(road - 0.95) + (n3 - 0.5) * 0.3);
	dirt *= (0.85 + 0.35 * n3) * (1.0 - rut * 0.25);
	col = mix(col, dirt, on_road);
	float town = 1.0 - smoothstep(38.0, 43.0, from_middle + edge * 5.0);
	float square = 1.0 - smoothstep(12.5, 13.2, from_middle + (n3 - 0.5));
	float paved = max(square, on_road * town);
	if (paved > 0.01) {
		vec2 st = p * 2.3;
		if (square > 0.5) { // Ringe um den Brunnen
			float ring = floor(from_middle * 2.0);
			st = vec2(atan(p.y, p.x) / TAU * floor(ring * 3.1 + 6.0), from_middle * 2.0);
		}
		vec2 c = cobble(st);
		vec3 pave = mix(vec3(0.3, 0.27, 0.235), vec3(0.24, 0.245, 0.27), smoothstep(0.4, 0.6, n1 + 0.3 * step(0.5, fract(from_middle * 0.25)) - 0.15));
		pave *= mix(1.0, c.x * mix(0.45, 1.0, c.y), max(near, 0.3));
		col = mix(col, pave, paved);
		rough = mix(rough, 0.75, paved);
	}
	// Hafen: Betonplatten mit Fugen, Rissen, Ölflecken und gelber Markierung
	vec2 inside = min(p - vec2(42.0, 48.0), vec2(112.0, 108.0) - p);
	float quay = smoothstep(-0.3, 0.3, min(inside.x, inside.y) + (n3 - 0.5));
	if (quay > 0.01 && wpos.y > 0.5) {
		vec2 slab = p / 4.0;
		vec2 f = abs(fract(slab) - 0.5);
		float joint = smoothstep(0.5, 0.486, max(f.x, f.y));
		vec3 grey = vec3(0.3, 0.295, 0.28) * (0.85 + 0.25 * hash(floor(slab))) * (0.85 + 0.3 * n3);
		grey *= mix(0.5, 1.0, joint) * mix(1.0, 0.62, smoothstep(0.0, 0.012, 0.012 - abs(n2 - 0.52)));
		grey = mix(grey, vec3(0.05, 0.05, 0.055), smoothstep(0.66, 0.74, n2) * 0.6);
		float line = min(abs(inside.x - 1.4), abs(inside.y - 1.4));
		float dash = step(0.3, fract((p.x + p.y) * 0.25));
		grey = mix(grey, vec3(0.72, 0.42, 0.03) * (0.7 + 0.5 * n3), (1.0 - smoothstep(0.12, 0.2, line)) * dash * step(1.2, min(inside.x, inside.y)) * 0.85);
		col = mix(col, grey, quay);
		rough = mix(rough, 0.7, quay);
	}
	if (big && UV.y > 0.3) { // Beton und Asphalt: Platten bzw. Flicken und Risse
		float hard = smoothstep(0.42, 0.58, UV.y + (n3 - 0.5) * 0.25);
		float dark = smoothstep(1.2, 1.7, UV.y);
		vec2 f = abs(fract(p / 4.0) - 0.5);
		vec3 grey = vec3(0.3, 0.295, 0.28) * (0.85 + 0.25 * hash(floor(p / 4.0))) * mix(0.55, 1.0, smoothstep(0.5, 0.486, max(f.x, f.y)));
		vec3 tar = vec3(0.095, 0.097, 0.105) * (0.8 + 0.5 * n3) * (1.0 + 0.5 * step(0.6, n2));
		grey = mix(grey * (0.85 + 0.3 * n3), tar, dark) * mix(0.6, 1.0, smoothstep(0.0, 0.012, abs(n2 - 0.52)));
		col = mix(col, grey, hard);
		rough = mix(rough, 0.75, hard);
	}
	// Strand, zum Wasser hin nass
	float shore = 1.0 - smoothstep(0.35, 0.75, wpos.y + edge * 0.5);
	vec3 beach = vec3(0.66, 0.5, 0.29) * (0.88 + 0.2 * n3);
	beach *= mix(0.55, 1.0, smoothstep(-0.55, -0.15, wpos.y + (n3 - 0.5) * 0.25));
	col = mix(col, beach, shore);
	// Wolkenschatten ziehen über die Insel
	col *= 1.0 - 0.2 * smoothstep(0.52, 0.66, tex(p * 0.0042 + TIME * vec2(0.0011, 0.0005)));

	vec3 shine = vec3(0.0);
	if (big && UV2.y > 0.01) { // Glut in den Ritzen der Asche
		shine = vec3(1.0, 0.24, 0.03) * smoothstep(0.045, 0.0, abs(tex(p * 0.034) - 0.5) + abs(n3 - 0.5) * 0.12) * UV2.y * 1.3;
	}
	if (zone.w > 0.0) {
		float out_by = distance(p, zone.xy) - zone.z;
		float outside = smoothstep(-0.05, 0.05, out_by);
		float light = dot(col, vec3(0.35, 0.5, 0.15));
		col = mix(col, vec3(light) * vec3(1.35, 0.55, 0.42), outside * 0.6);
		float rim = 1.0 - smoothstep(0.16, 0.34, abs(out_by));
		float ember = smoothstep(2.6, 0.0, out_by) * outside * (0.35 + 0.65 * tex(p * 0.12 - TIME * 0.05));
		shine += vec3(1.0, 0.2, 0.05) * (rim * 1.7 + ember * 0.5) * zone.w;
		col = mix(col, vec3(0.0), rim * 0.7);
	}
	if (next.w > 0.0) {
		float angle = atan(p.y - next.y, p.x - next.x) * next.z;
		float rim = 1.0 - smoothstep(0.1, 0.24, abs(distance(p, next.xy) - next.z));
		shine += vec3(0.75) * rim * step(0.4, fract(angle / 3.0)) * next.w;
	}
	ALBEDO = clamp(col, 0.0, 1.0);
	EMISSION = shine;
	ROUGHNESS = rough;
	SPECULAR = 0.25;
}
