// Alles, was die MOBA-Steuerung auf den Boden malt: ein Rechteck, style wählt das Muster (Namen in moba_fx.gd, Ground).
// Eine einzige Shader-Variante für alle Zauber, damit mitten im Kampf nichts neu kompiliert wird.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform int style = 0;
uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 second : source_color = vec3(1.0);
/** 0 bis 1: Fortschritt (Warnung füllt sich, Welle läuft nach außen, Glut verlischt). */
uniform float progress = 0.0;
uniform float alpha = 1.0;
/** Halbe Kantenlänge in Metern, damit Linien überall gleich dick sind. */
uniform float meters = 1.0;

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

float band(float d, float width) {
	return smoothstep(width, width * 0.55, abs(d));
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * meters;
	float r = length(p);
	float turn = atan(p.y, p.x);
	float out_ = meters - 0.12; // Außenkante der Form
	float a = 0.0;
	vec3 col = tint;
	if (style == 0) { // Gefahr: dicker Rand, Warnstreifen, füllt sich von innen
		float ring = band(r - out_ + 0.1, 0.17);
		float inside = step(r, out_);
		float filled = step(r, out_ * progress);
		float stripes = smoothstep(0.42, 0.5, abs(fract((p.x + p.y) * 0.75 - TIME * 0.35) - 0.5) * 2.0);
		a = max(ring, inside * (0.24 + 0.22 * filled + 0.2 * stripes));
		a = max(a, band(r - out_ * progress, 0.09) * inside);
		col = mix(tint, second, band(r - out_ + 0.1, 0.05) * 0.8);
	} else if (style == 1) { // Eigene Fläche: ruhiger Rand ohne Streifen
		float ring = band(r - out_ + 0.07, 0.1);
		a = max(ring * 0.95, step(r, out_) * (0.14 + 0.16 * step(r, out_ * progress)));
		col = mix(tint, second, ring * 0.2);
	} else if (style == 2) { // Glut: Schollen mit glühenden Fugen, verlischt
		float n = noise(p * 1.7 + 3.0) + 0.45 * noise(p * 4.3);
		float crack = smoothstep(0.16, 0.0, abs(fract(n * 2.4 + TIME * 0.05) - 0.5) - 0.02 - 0.12 * (1.0 - progress));
		float edge = out_ - r + (noise(p * 2.1) - 0.5) * 0.9;
		col = mix(second, tint * (1.3 + 0.5 * sin(TIME * 9.0 + n * 12.0)), crack);
		a = smoothstep(0.0, 0.35, edge) * mix(0.55, 1.0, crack) * (1.0 - smoothstep(0.55, 1.0, progress));
	} else if (style == 3) { // Risse und Krater
		float spokes = abs(fract(turn / TAU * 9.0 + (noise(p * 0.9 + 5.0) - 0.5) * 0.9) - 0.5) * 2.0;
		float reach = out_ * (0.55 + 0.45 * hash(vec2(floor(turn / TAU * 9.0), 4.0)));
		float line = smoothstep(0.2 * (1.0 - r / out_) + 0.03, 0.0, spokes * r * 0.35) * step(r, reach);
		float pit = smoothstep(out_ * 0.42, out_ * 0.18, r + noise(p * 3.0) * 0.5);
		a = max(line, pit * 0.75) * (1.0 - smoothstep(0.6, 1.0, progress));
		col = mix(second, tint, (1.0 - smoothstep(0.0, 0.45, progress)) * max(line * 0.8, pit));
	} else if (style == 4) { // Welle nach außen
		float front = out_ * (1.0 - pow(1.0 - progress, 2.4));
		float tail = smoothstep(front - 0.35 * meters, front, r) * step(r, front);
		a = max(tail * 0.36, band(r - front + 0.08, 0.16)) * (1.0 - smoothstep(0.55, 1.0, progress)) * step(r, out_ + 0.1);
		col = mix(tint, second, smoothstep(front - 0.3, front, r));
	} else if (style == 5) { // Kreis aus laufenden Winkeln (Verstärkung)
		float k = fract(turn / TAU * 8.0 - TIME * 0.9 + abs(r - out_ * 0.82) * 0.9);
		a = band(r - out_ * 0.82, 0.2) * step(0.45, k);
	} else if (style == 6) { // Teamring unter einer Figur, vorn eine Spitze (Blickrichtung -y)
		float ring = band(r - out_ + 0.05, 0.085);
		float tip = step(abs(p.x), (p.y + out_ + 0.11) * 0.8) * step(p.y, -out_ + 0.16);
		a = max(ring, tip) * 0.95 + smoothstep(out_, 0.0, r) * 0.22 + step(r, out_) * 0.1;
		col = mix(tint, second, progress * ring);
	} else if (style == 7) { // Reichweite eines Turms: gestrichelt, dreht sich
		float dash = step(0.35, fract(turn / TAU * 46.0 + TIME * 0.25));
		a = band(r - out_ + 0.06, 0.1) * dash + step(r, out_) * smoothstep(out_ - 1.6, out_, r) * 0.2;
	} else { // Ranken: drei gewellte Ringe
		float w = 0.12 * sin(turn * 7.0 + TIME * 2.0);
		a = max(band(r - out_ * 0.85 + w, 0.09), band(r - out_ * 0.6 - w, 0.08));
	}
	ALBEDO = col;
	ALPHA = clamp(a, 0.0, 1.0) * alpha;
}
