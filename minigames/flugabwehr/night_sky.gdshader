// Nachthimmel: dunkles Blau, am Horizont etwas heller (Restlicht), funkelnde Sterne, der Mond
// mit Hof und dünne, vom Mond angeleuchtete Wolkenschleier. Davor stehen die Flugzeuge als
// schwache Schattenrisse.
shader_type sky;
render_mode use_debanding;

uniform vec3 top_color : source_color = vec3(0.006, 0.01, 0.028);
uniform vec3 horizon_color : source_color = vec3(0.04, 0.055, 0.1);
uniform vec3 ground_color : source_color = vec3(0.01, 0.012, 0.016);
uniform vec3 moon_dir = vec3(0.4, 0.45, -0.8);
uniform vec3 moon_color : source_color = vec3(0.95, 0.93, 0.85);
uniform float star_density = 0.0018;

float hash13(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float noise(vec2 x) {
	vec2 i = floor(x);
	vec2 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1, 0)), f.x), mix(hash12(i + vec2(0, 1)), hash12(i + vec2(1, 1)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

float stars(vec3 dir) {
	// Würfelraster auf der Himmelskugel: in wenigen Zellen sitzt ein Stern
	vec3 p = dir * 420.0;
	vec3 cell = floor(p);
	float h = hash13(cell);
	if (h > star_density * 420.0 * 0.06) {
		return 0.0;
	}
	vec3 center = cell + vec3(hash13(cell + 1.3), hash13(cell + 7.1), hash13(cell + 3.7));
	float d = length(p - center);
	float size = 0.12 + 0.3 * hash13(cell + 11.0);
	float twinkle = 0.7 + 0.3 * sin(TIME * (1.5 + 3.0 * hash13(cell + 5.0)) + h * 80.0);
	return smoothstep(size, 0.0, d) * twinkle * (0.4 + 1.6 * hash13(cell + 2.0));
}

void sky() {
	vec3 dir = EYEDIR;
	float up = dir.y;
	vec3 col = mix(horizon_color, top_color, pow(clamp(up, 0.0, 1.0), 0.45));
	if (up < 0.0) {
		col = mix(horizon_color, ground_color, clamp(-up * 6.0, 0.0, 1.0));
	}
	if (!AT_CUBEMAP_PASS && up > 0.0) {
		// Sterne, zum Horizont hin im Dunst verschluckt
		col += vec3(0.85, 0.9, 1.0) * stars(dir) * smoothstep(0.02, 0.25, up);
	}
	vec3 md = normalize(moon_dir);
	float m = dot(dir, md);
	// Mondhof
	col += moon_color * (pow(max(m, 0.0), 600.0) * 0.25 + pow(max(m, 0.0), 90.0) * 0.035);
	// Mondscheibe mit etwas Struktur
	float disc = smoothstep(0.99955, 0.9997, m);
	if (disc > 0.0) {
		vec3 side = normalize(cross(md, vec3(0.0, 1.0, 0.0)));
		vec3 upv = cross(side, md);
		vec2 uv = vec2(dot(dir, side), dot(dir, upv)) * 600.0;
		float maria = fbm(uv * 0.5);
		col = mix(col, moon_color * (2.2 - 0.9 * smoothstep(0.45, 0.7, maria)), disc);
	}
	// Dünne Wolkenschleier in der Höhe, vom Mond angestrahlt
	if (up > 0.01) {
		vec2 cp = dir.xz / (up + 0.08) * 1.6 + vec2(TIME * 0.004, TIME * 0.0015);
		float c = smoothstep(0.52, 0.82, fbm(cp));
		float lit = 0.25 + 0.75 * pow(max(m, 0.0), 6.0);
		vec3 cloud = mix(vec3(0.03, 0.035, 0.05), vec3(0.16, 0.17, 0.2), lit);
		col = mix(col, cloud, c * 0.75 * smoothstep(0.01, 0.12, up));
	}
	// Feuerschein der brennenden Stadt, flackernd und ungleich verteilt
	float around = atan(dir.x, -dir.z);
	float patchy = 0.45 + 0.55 * noise(vec2(around * 2.6 + 9.0, TIME * 0.12));
	float low = exp(-max(up, 0.0) * 6.5);
	col = mix(col, vec3(0.5, 0.15, 0.045), low * patchy * 0.8);
	float haze = smoothstep(0.35, 0.75, fbm(vec2(around * 2.0, up * 5.0 - TIME * 0.02)));
	col = mix(col, vec3(0.09, 0.05, 0.045), haze * exp(-max(up, 0.0) * 2.6) * 0.65);
	COLOR = col;
}
