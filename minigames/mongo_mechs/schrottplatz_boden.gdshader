// Boden der Mech-Arena: festgefahrener Schrottplatz mit Stahlplatten in der Mitte, Reifen- und Kettenspuren, Ölflecken und
// abgewetzter Farbe (Warnband an der Mauer, Kampfkreis, Zahnrad). Draußen nur Erde. Alles aus Weltkoordinaten.
shader_type spatial;

uniform float half_size = 21.0; // halbe Kantenlänge der Arena
uniform vec3 dirt : source_color = vec3(0.66, 0.53, 0.4);
uniform vec3 asphalt : source_color = vec3(0.47, 0.44, 0.45);
uniform vec3 plate : source_color = vec3(0.5, 0.5, 0.55);
uniform vec3 paint : source_color = vec3(0.93, 0.7, 0.26);
uniform vec3 emblem : source_color = vec3(0.86, 0.46, 0.27);
uniform float heat = 0.0; // 0 bis 1: der Kampfkreis glimmt nach einem Abschuss auf

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// 1 innerhalb der Breite w um d = 0, mit weicher Kante in Pixelbreite
float line(float d, float w) {
	float aa = fwidth(d) + 0.002;
	return 1.0 - smoothstep(w - aa * 0.5, w + aa, abs(d));
}

// Reifen- oder Kettenspur auf einem Kreis
float track(vec2 p, vec2 middle, float r, float tread) {
	vec2 q = p - middle;
	float d = length(q) - r;
	float along = atan(q.y, q.x) * r;
	float bars = smoothstep(0.35, 0.5, abs(fract(along * tread) - 0.5) + 0.2);
	return (line(d - 0.75, 0.24) + line(d + 0.75, 0.24)) * bars;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float edge = max(abs(p.x), abs(p.y));
	float near = 1.0 - smoothstep(20.0, 70.0, length(world - CAMERA_POSITION_WORLD)); // feine Zeichnung nur in der Nähe
	float big = noise(p * 0.16);
	float mid = noise(p * 0.9);
	float fine = noise(p * 5.0);
	vec3 col = dirt * (0.8 + 0.3 * big + 0.16 * mid) * (1.0 + (fine - 0.5) * 0.16 * near);
	vec3 glow = vec3(0.0);
	float rough = 0.95;
	float metal = 0.0;
	if (edge < half_size + 0.6) {
		// Asphalt, an den Rändern und in Flecken von Erde überweht
		float dust = smoothstep(0.6, 0.95, big * 0.6 + mid * 0.3 + 0.2 * smoothstep(half_size * 0.55, half_size, edge));
		vec3 ground = asphalt * (0.88 + 0.2 * mid) * (1.0 + (fine - 0.5) * 0.12 * near);
		// Stahlplatten bis zum Kampfkreis in der Mitte
		float r = length(p);
		float ring = half_size * 0.3;
		vec2 cell = floor(p / 2.4);
		vec2 f = (fract(p / 2.4) - 0.5) * 2.4;
		vec2 to_edge = 1.2 - abs(f);
		float seam = 1.0 - smoothstep(0.02, 0.06 + fwidth(p.x), min(to_edge.x, to_edge.y));
		float inside = 1.0 - smoothstep(ring - 0.05, ring + 0.05, r);
		vec3 steel = plate * (0.84 + 0.26 * hash(cell)) * (1.0 - 0.45 * seam);
		vec2 rivet = abs(to_edge - 0.16);
		steel *= 1.0 + 0.4 * (1.0 - smoothstep(0.05, 0.08, length(rivet))) * near;
		float rust = smoothstep(0.55, 0.8, noise(p * 0.7 + 9.0) * 0.7 + fine * 0.3);
		steel = mix(steel, vec3(0.5, 0.3, 0.2), rust * 0.55);
		ground = mix(ground, steel, inside);
		dust *= 1.0 - inside * 0.7;
		// Farbe: Kampfkreis, gestrichelter Ring vor den Startplätzen, Zahnrad in der Mitte
		float worn = 0.5 + 0.5 * smoothstep(0.28, 0.5, noise(p * 1.7 + 30.0) * 0.65 + fine * 0.35);
		float circle = line(r - ring, 0.2);
		float angle = atan(p.y, p.x);
		float dashes = line(r - half_size * 0.62, 0.12) * step(0.5, fract(angle * 24.0 / TAU));
		float teeth = half_size * (0.19 + 0.025 * smoothstep(-0.25, 0.25, cos(angle * 12.0)));
		float gear = step(r, teeth) * step(half_size * 0.125, r);
		ground = mix(ground, emblem, gear * worn * 0.75);
		ground = mix(ground, paint, max(circle, dashes) * worn * 0.9);
		// Warnband am Fuß der Mauer
		float wall = half_size - edge;
		float band = step(0.0, wall) * (1.0 - step(1.1, wall));
		float stripes = step(0.5, fract((p.x + p.y) * 0.42));
		ground = mix(ground, mix(vec3(0.17, 0.15, 0.18), paint, stripes), band * worn * 0.8);
		// Spuren und Öl
		float marks = track(p, vec2(half_size * 0.9, half_size * 0.2), half_size * 1.05, 2.2);
		marks = max(marks, track(p, vec2(-half_size * 0.5, -half_size * 0.9), half_size * 0.95, 2.2));
		marks = max(marks, track(p, vec2(-half_size * 0.2, half_size * 0.55), half_size * 0.42, 3.0));
		ground *= 1.0 - 0.3 * marks * worn * (0.3 + 0.7 * near);
		float oil = smoothstep(0.76, 0.82, noise(p * 0.33 + 4.0) * 0.86 + mid * 0.14);
		ground = mix(ground, ground * 0.4, oil * 0.8);
		col = mix(ground, col, dust * 0.75);
		rough = mix(mix(0.86, 0.6, inside), 0.35, oil * (1.0 - dust));
		metal = inside * 0.25;
		glow = vec3(1.9, 0.75, 0.25) * heat * (circle + gear * 0.25) * worn;
	}
	ALBEDO = col;
	EMISSION = glow;
	ROUGHNESS = rough;
	METALLIC = metal;
}
