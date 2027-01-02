// Alles unter der Erde in Mongo Royale (br_metro_view.gd). Tageslicht gibt es dort nicht, deshalb rechnet der Shader das Licht selbst:
// COLOR.a ist die Helligkeit der Lampen an dieser Stelle, dazu kommen die Scheinwerfer der Züge. So sieht man den Schein im Tunnel,
// bevor der Zug kommt, ohne eine einzige echte Lampe. UV2.x = Art der Fläche, UV in Metern.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
// Je Zug: Lage der Scheinwerfer und Richtung
uniform vec3 lamp_at[2];
uniform vec3 lamp_way[2];

const int TILE = 1;
const int CONCRETE = 2;
const int SLABS = 3;
const int BALLAST = 4;
const int GLOW = 5;
const int METAL = 6;
const int STRIPE = 7;
const int BEAM = 8;
const int GRILLE = 9;
const int HAZARD = 10;
const int FABRIC = 11;

varying vec3 wpos;
varying vec3 wnormal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 4375.85);
}

float gap(float f, float width) {
	return smoothstep(0.0, width, f) * smoothstep(0.0, width, 1.0 - f);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int kind = int(UV2.x + 0.5);
	vec3 col = COLOR.rgb;
	float near = 1.0 - smoothstep(8.0, 34.0, length(VERTEX));
	vec2 spot = wpos.xz + wpos.yy * vec2(0.73, 0.41);
	float big = texture(noise_tex, spot * 0.05).r - 0.5;
	float fine = texture(noise_tex, spot * 0.6).r - 0.5;
	if (kind == TILE) {
		vec2 t = UV / vec2(0.3, 0.15);
		t.x += 0.5 * mod(floor(t.y), 2.0);
		float line = gap(fract(t.x), 0.06) * gap(fract(t.y), 0.12);
		float tone = hash(floor(t)); // jede Fliese ein wenig anders, einzelne deutlich dunkler
		col *= mix(1.0, mix(0.66, 1.0, line) * (0.93 + 0.1 * tone - 0.12 * step(0.965, tone)), near) * (1.0 + big * 0.14);
	} else if (kind == CONCRETE) {
		col *= 1.0 + big * 0.5 + fine * 0.25;
		col *= 1.0 - 0.3 * smoothstep(0.55, 0.75, texture(noise_tex, vec2((wpos.x + wpos.z) * 0.35, wpos.y * 0.03)).r) * (1.0 - abs(wnormal.y)); // Wasserfahnen
	} else if (kind == SLABS) {
		vec2 t = UV / 0.6;
		float line = gap(fract(t.x), 0.03) * gap(fract(t.y), 0.03);
		col *= mix(1.0, mix(0.7, 1.0, line) * (0.94 + 0.1 * hash(floor(t))), near) * (1.0 + big * 0.18 + fine * 0.12);
	} else if (kind == BALLAST) {
		col *= 0.75 + texture(noise_tex, wpos.xz * 1.3).r * 0.9 * near + 0.25 * (1.0 - near) + big * 0.4;
	} else if (kind == METAL) {
		col *= 1.0 + big * 0.15;
	} else if (kind == STRIPE) { // Blindenleitstreifen: Noppen
		vec2 t = fract(UV / 0.1) - 0.5;
		col *= mix(1.0, 0.8 + 0.35 * smoothstep(0.42, 0.25, length(t)), near);
	} else if (kind == GRILLE) { // Lüftungsgitter: Lamellen
		col *= mix(0.72, 0.35 + 0.75 * smoothstep(0.25, 0.5, abs(fract(UV.y / 0.055) - 0.5) * 2.0), near);
	} else if (kind == HAZARD) { // Warnstreifen: schräg, Farbe und Schwarz
		col = mix(col, vec3(0.02), step(0.5, fract((UV.x + UV.y) / 0.34)));
	} else if (kind == FABRIC) { // Sitzbezug: Karos in drei Farben
		vec2 t = UV / 0.07;
		float pick = hash(floor(t));
		vec3 spotted = pick > 0.9 ? vec3(0.75, 0.5, 0.06) : (pick > 0.78 ? vec3(0.55, 0.05, 0.04) : (pick > 0.5 ? col * 1.7 : col));
		col = mix(col, spotted, near * gap(fract(t.x), 0.12) * gap(fract(t.y), 0.12));
	}
	// Decke und Seiten dunkler als der Boden
	float shade = mix(0.72, 1.0, clamp(wnormal.y * 0.5 + 0.62, 0.0, 1.0)) * (0.94 + 0.06 * wnormal.x);
	// In den Haltestellen (feste Höhen) sind Wände unten und unter der Decke etwas dunkler
	if (kind == TILE || kind == CONCRETE) {
		shade *= mix(0.78, 1.0, smoothstep(-7.3, -5.4, wpos.y)) * mix(1.0, 0.86, smoothstep(-2.7, -1.6, wpos.y) * step(wpos.y, -1.3));
	}
	vec3 light = vec3(1.0, 0.965, 0.9) * COLOR.a * shade;
	// In der hellen Halle fallen die Scheinwerfer weniger auf als im Tunnel, sonst überstrahlen sie Portal und Plakate
	float dim = mix(1.0, 0.22, smoothstep(0.35, 0.8, COLOR.a));
	for (int i = 0; i < 2; i++) {
		vec3 way = wpos - lamp_at[i];
		float dist = max(length(way), 0.5);
		vec3 dir = way / dist;
		float cone = smoothstep(0.55, 0.97, dot(dir, lamp_way[i]));
		float facing = dot(wnormal, -dir);
		// Was dem Zug den Rücken zeigt (die Stirnwand der Halle, während er noch im Tunnel ist), bekommt nichts ab
		float shut = mix(0.12, 1.0, smoothstep(-0.55, -0.1, facing));
		float hit = (0.45 + 0.55 * max(facing, 0.0)) * shut;
		// Der Kegel selbst, dazu der Schein, der von den Wänden um die Biegung kommt
		float beam = cone * hit * 3.2 / (1.0 + dist * dist * 0.0016) * smoothstep(90.0, 50.0, dist);
		float spill = smoothstep(-0.1, 0.7, dot(dir, lamp_way[i])) * exp(-dist * 0.045) * 0.9 * shut;
		light += vec3(1.0, 0.9, 0.66) * (beam + spill) * dim;
	}
	ALBEDO = kind == BEAM ? col * 5.0 : (kind == GLOW ? col * 1.7 : col * light);
}
