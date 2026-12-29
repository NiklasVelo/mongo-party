// Glasdach und Fenster des Nachtbahnhofs. Hinter den Scheiben liegt kein Raum: Himmel, Mond, Wolken und Dächer der Stadt
// werden aus der Blickrichtung gerechnet. UV in Metern, daraus Sprossen und einzelne Scheiben; Regen läuft herunter.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform vec2 pane = vec2(1.5, 1.6);
uniform vec3 moon_dir = vec3(0.3, 0.27, -0.9);
// 0 = ruhige Nacht, 1 = der Mond ist rot (letzte Sekunden)
uniform float danger = 0.0;
// Wetterleuchten, klingt von 1 ab (jeder Trommelschlag)
uniform float flash = 0.0;

varying vec3 world;
varying float upright; // 1 = senkrechte Scheibe, nur dort sieht man über die Dächer

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	upright = step(abs(NORMAL.y), 0.1);
}

void fragment() {
	vec3 ray = normalize(world - CAMERA_POSITION_WORLD);
	vec2 at = UV / pane;
	vec2 cell = floor(at);
	vec2 f = fract(at);
	// Jede Scheibe sitzt etwas anders
	ray = normalize(ray + (vec3(hash(cell), hash(cell + 5.0), hash(cell + 11.0)) - 0.5) * 0.025);
	float up = clamp(ray.y, 0.0, 1.0);
	vec3 sky = mix(vec3(0.085, 0.15, 0.29), vec3(0.014, 0.026, 0.09), pow(up, 0.55));
	// Sterne
	vec2 dome = ray.xz / (0.35 + up);
	vec2 star_cell = floor(dome * 26.0);
	float star = step(0.93, hash(star_cell)) * (1.0 - smoothstep(0.04, 0.14, length(fract(dome * 26.0) - 0.5)));
	sky += vec3(0.75, 0.85, 1.0) * star * (0.45 + 0.35 * sin(TIME * 2.0 + hash(star_cell + 3.0) * TAU));
	// Mond mit Kratern und Hof
	vec3 m = normalize(moon_dir);
	float d = acos(clamp(dot(ray, m), -1.0, 1.0));
	vec3 pale = mix(vec3(1.0, 0.95, 0.78), vec3(1.25, 0.24, 0.12), danger);
	vec3 side = normalize(cross(m, vec3(0, 1, 0)));
	vec2 face = vec2(dot(ray, side), dot(ray, cross(side, m)));
	sky += pale * 0.3 * exp(-d * 5.5);
	if (d < 0.115) {
		float crater = smoothstep(0.45, 0.7, noise(face * 26.0 + 7.0));
		sky = mix(sky, pale * (1.25 - 0.3 * crater), 1.0 - smoothstep(0.108, 0.114, d));
	}
	// Wolken ziehen
	vec2 drift = dome * 2.1 + vec2(TIME * 0.035, TIME * 0.012);
	float cloud = smoothstep(0.48, 0.8, noise(drift) * 0.65 + noise(drift * 2.3 + 9.0) * 0.35);
	vec3 veil = mix(vec3(0.07, 0.1, 0.19), pale * 0.34, exp(-d * 3.5));
	sky = mix(sky, veil + vec3(0.25, 0.3, 0.45) * flash * 1.6, cloud * 0.82);
	sky += vec3(0.2, 0.25, 0.4) * flash;
	// Dächer der Stadt mit ein paar hellen Fenstern
	float turn = atan(ray.z, ray.x) * 14.0;
	float house = floor(turn);
	float roof = 0.12 + 0.12 * hash(vec2(house, 2.0));
	float gable = roof + 0.035 * (1.0 - abs(fract(turn) - 0.5) * 2.0) * step(0.4, hash(vec2(house, 7.0)));
	if (upright > 0.5 && ray.y < gable) {
		vec2 w = vec2(fract(turn) * 4.0, ray.y * 34.0);
		float on = step(0.8, hash(floor(w) + house * 3.0)) * step(0.28, fract(w.x)) * step(fract(w.x), 0.72) * step(0.3, fract(w.y)) * step(ray.y, roof - 0.02);
		sky = mix(vec3(0.02, 0.028, 0.055), vec3(0.95, 0.6, 0.24), on * 0.75);
	}
	// Regen auf dem Glas: Tropfen laufen in Bahnen
	vec2 lane = vec2(UV.x * 5.0, UV.y * 0.7 + TIME * (0.25 + 0.35 * hash(vec2(floor(UV.x * 5.0), 1.0))));
	float drop = step(0.8, hash(floor(lane))) * smoothstep(0.55, 1.0, fract(lane.y)) * (1.0 - smoothstep(0.03, 0.12, abs(fract(lane.x) - 0.5)));
	sky += vec3(0.06, 0.08, 0.12) * drop;
	// Scheiben unterschiedlich trüb, Sprossen dunkel
	sky *= 0.8 + 0.3 * hash(cell + 21.0);
	sky += vec3(0.012, 0.02, 0.03);
	vec2 gap = (0.5 - abs(f - 0.5)) * pane;
	float soft = clamp(length(fwidth(UV)), 0.004, 0.25);
	float bar = 1.0 - smoothstep(0.035, 0.045 + soft, min(gap.x, gap.y));
	ALBEDO = mix(sky, vec3(0.03, 0.05, 0.065), bar);
}
