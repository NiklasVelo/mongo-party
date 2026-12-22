shader_type canvas_item;
// Milchglas über dem laufenden Bild (Ergebnis, Zwischenstand, Warten, Ladescreen, Pause): Was dahinter liegt, wird
// unscharf und violett getönt, darüber ziehen Lichtkegel und ein Punktraster mit Wellen wie in der
// Abstimmung. shown blendet ein; cover_from/cover_to lassen rechts (in UV.x) das Bild frei.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform float aspect = 1.78;
uniform vec3 color_a : source_color = vec3(1.0, 0.8, 0.25);
uniform vec3 color_b : source_color = vec3(0.62, 0.4, 1.0);
uniform float shown = 1.0;
uniform float darkness = 0.72;
uniform float cover_from = 2.0;
uniform float cover_to = 3.0;
uniform float pulse = 0.0; // 0..1, kurzer Lichtstoß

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

float beam(vec2 p, float x, float lean) {
	float top = p.y + 1.3;
	float mid = x + lean * top;
	return exp(-pow((p.x - mid) / (0.1 + top * 0.2), 2.0)) * smoothstep(2.9, 0.3, top);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) * 2.0;
	float cover = shown * (1.0 - smoothstep(cover_from, cover_to, UV.x));
	vec3 back = vec3(0.0);
	// Acht Abtastpunkte auf einer groben Stufe ergeben eine weiche Unschärfe ohne Klötzchen
	for (int i = 0; i < 8; i++) {
		float a = float(i) * 0.7854;
		float r = 0.006 + 0.006 * float(i % 2);
		back += textureLod(screen, SCREEN_UV + vec2(cos(a) / aspect, sin(a)) * r * cover, 2.6 * cover).rgb;
	}
	back /= 8.0;
	float grey = dot(back, vec3(0.3, 0.59, 0.11));
	vec3 night = mix(vec3(0.07, 0.035, 0.14), vec3(0.16, 0.08, 0.29), noise(p * 1.5 + vec2(TIME * 0.1, -TIME * 0.06)));
	vec3 col = mix(mix(back, vec3(grey), 0.35), night, darkness);

	float sway = sin(TIME * 0.45) * 0.08;
	col += color_a * beam(p, -1.35, 0.28 + sway) * (0.2 + 0.35 * pulse);
	col += color_b * beam(p, 1.35, -0.28 + sway) * (0.26 + 0.35 * pulse);
	col += mix(color_a, color_b, 0.5) * beam(p, 0.0, sway * 0.7) * (0.08 + 0.5 * pulse);

	vec2 g = p * 15.0;
	vec2 cell = floor(g) + 0.5;
	float wave = 0.5 + 0.5 * sin(length(cell / 15.0 - vec2(0.0, 1.0)) * 6.0 - TIME * 1.8);
	float dot_size = 0.05 + 0.17 * wave * smoothstep(-0.5, 1.0, p.y);
	col += smoothstep(dot_size, dot_size - 0.08, length(g - cell)) * color_b * 0.16;
	col *= 1.0 - 0.35 * smoothstep(1.1, 2.3, length(p));
	COLOR = vec4(mix(back, col, cover), smoothstep(0.0, 0.05, cover));
}
