// Zugfenster bei Nacht: warmes Abteil mit Gardinen und Reisenden als Schattenriss. Ein Viereck je Fenster, UV 0 bis 1 (oben 0),
// COLOR.r = Zufallszahl des Fensters. Schreckt etwas auf (scare), stehen alle am Fenster.
shader_type spatial;
render_mode unshaded;

// Strom: 1 = an, darunter flackert es
uniform float power = 1.0;
// 0 = dösen, 1 = alle hellwach am Fenster
uniform float scare = 0.0;
uniform vec4 warm : source_color = vec4(1.0, 0.72, 0.36, 1.0);

varying float seed;

float hash(float n) {
	return fract(sin(n * 91.7) * 43758.5453);
}

void vertex() {
	seed = COLOR.r * 97.0;
}

void fragment() {
	vec2 p = vec2(UV.x, 1.0 - UV.y);
	float lit = step(0.16, hash(seed + 1.0));
	vec3 room = warm.rgb * mix(0.75, 1.45, p.y) * (0.85 + 0.3 * hash(seed + 2.0));
	// Rückwand mit Lampe und Gepäcknetz
	room *= 1.0 - 0.35 * step(abs(p.y - 0.78), 0.025);
	room += warm.rgb * 0.8 * smoothstep(0.2, 0.0, length((p - vec2(0.5, 0.97)) * vec2(1.4, 1.0)));
	vec3 shade = vec3(0.13, 0.06, 0.08);
	float body = 0.0;
	for (int i = 0; i < 2; i++) {
		float who = seed + float(i) * 7.3;
		float here = max(step(0.45, hash(who + 4.0)), step(0.3, scare) * step(0.15, hash(who + 4.0)));
		float nod = sin(TIME * (0.7 + hash(who)) + who) * 0.5 + 0.5;
		float x = 0.28 + 0.44 * float(i) + (hash(who + 5.0) - 0.5) * 0.12;
		float y = mix(0.3 - nod * 0.05, 0.47 + 0.05 * abs(sin(TIME * 9.0 + who)), scare);
		vec2 q = (p - vec2(x, y)) * vec2(1.5, 1.0);
		float head = step(max(abs(q.x), abs(q.y)), 0.12);
		float cap = step(0.1, q.y) * step(q.y, 0.3 - abs(q.x + 0.02) * 1.4) * step(0.5, hash(who + 6.0));
		float torso = step(abs(q.x), 0.19) * step(q.y, -0.12);
		body = max(body, max(max(head, cap), torso) * here);
	}
	room = mix(room, shade, body);
	// Gardinen
	float fold = 0.8 + 0.2 * sin(p.x * 90.0);
	float curtain = step(min(p.x, 1.0 - p.x), 0.1 + 0.04 * sin(p.y * 3.0));
	room = mix(room, vec3(0.62, 0.14, 0.12) * fold, curtain);
	vec3 off = vec3(0.05, 0.07, 0.12) + vec3(0.05, 0.07, 0.1) * step(abs(p.x - p.y * 0.4 - 0.25), 0.07);
	ALBEDO = mix(off, room * power + off * (1.0 - power), lit);
}
