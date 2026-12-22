shader_type canvas_item;
// Hintergrund der Abstimmung (ui/vote_screen.gd): drei Lichtkegel in den Farben der drei Karten auf
// dunklem Violett, langsam fließende Schwaden und ein Punktraster, durch das Wellen laufen.
// focus zieht am Ende alles Licht zur gewählten Karte.

uniform float time = 0.0;
uniform float aspect = 1.78;
uniform vec3 color_a : source_color = vec3(1.0, 0.45, 0.35);
uniform vec3 color_b : source_color = vec3(1.0, 0.8, 0.25);
uniform vec3 color_c : source_color = vec3(0.3, 0.75, 1.0);
uniform vec3 weights = vec3(1.0); // Helligkeit je Kegel
uniform float urgency = 0.0; // 0..1, letzte Sekunden

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

float cone(vec2 p, float x, float sway) {
	// Kegel von oben, unten breiter
	float top = p.y + 1.15;
	float mid = x + sway * top * 0.12;
	float width = 0.12 + top * 0.24;
	return exp(-pow((p.x - mid) / width, 2.0)) * smoothstep(2.6, 0.2, top);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) * 2.0;
	float mist = noise(p * 1.6 + vec2(time * 0.12, -time * 0.07)) * 0.6
			+ noise(p * 3.7 - vec2(time * 0.17, time * 0.05)) * 0.4;
	vec3 col = mix(vec3(0.06, 0.03, 0.12), vec3(0.15, 0.07, 0.26), mist);
	float beam = 0.55 + 0.45 * mist;
	col += color_a * cone(p, -1.05, sin(time * 0.6)) * 0.34 * weights.x * beam;
	col += color_b * cone(p, 0.0, sin(time * 0.5 + 2.0)) * 0.34 * weights.y * beam;
	col += color_c * cone(p, 1.05, sin(time * 0.55 + 4.0)) * 0.34 * weights.z * beam;

	// Punktraster mit Wellen
	vec2 g = p * 15.0;
	vec2 cell = floor(g) + 0.5;
	float wave = 0.5 + 0.5 * sin(length(cell / 15.0) * 7.0 - time * (2.0 + urgency * 4.0));
	float dot_size = 0.06 + 0.17 * wave * smoothstep(-0.4, 1.0, p.y);
	float dots = smoothstep(dot_size, dot_size - 0.08, length(g - cell));
	col += dots * vec3(0.5, 0.35, 0.85) * 0.22;

	// Letzte Sekunden: roter Puls vom Rand her
	float edge = smoothstep(0.7, 1.9, length(p * vec2(0.8, 1.1)));
	col = mix(col, vec3(0.7, 0.08, 0.14), edge * urgency * (0.35 + 0.25 * sin(time * 9.0)));
	COLOR = vec4(col, 1.0);
}
