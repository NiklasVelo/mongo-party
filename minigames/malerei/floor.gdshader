// Boden der Malerei-Arena: Fliesen-Grund, darüber die Farbe aus der Mal-Textur (ein Pixel pro Feld, Alpha =
// bemalt). Die Ränder der Farbe laufen weich aus (höchstens ein Viertel Feld), gezählt werden weiter ganze Felder.
// Bemaltes glänzt nass und hat einen kleinen Wulst am Rand.
shader_type spatial;

uniform sampler2D paint : filter_nearest, source_color;
uniform float tiles = 30.0;
uniform vec4 base_a : source_color = vec4(0.27, 0.25, 0.35, 1.0);
uniform vec4 base_b : source_color = vec4(0.22, 0.2, 0.3, 1.0);

const float WIDE = 0.17; // Breite des Wulsts in Feldern

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	vec2 p = UV * tiles;
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float edge = smoothstep(0.02, 0.06, min(min(f.x, f.y), min(1.0 - f.x, 1.0 - f.y)));
	vec3 base = (mod(cell.x + cell.y, 2.0) < 0.5 ? base_a.rgb : base_b.rgb) * mix(0.62, 1.0, edge);
	base *= 0.94 + 0.1 * noise(p * 3.0);

	vec2 q = p + (vec2(noise(p * 1.9), noise(p * 1.9 + 17.0)) - 0.5) * 0.5;
	vec2 spot = clamp(floor(q), vec2(0.0), vec2(tiles - 1.0)) + 0.5;
	vec4 here = texture(paint, spot / tiles);
	// Grenzt ein Nachbarfeld mit anderer Farbe an, entsteht dort ein Wulst mit Schräge fürs Licht
	vec2 g = fract(q);
	float left = smoothstep(WIDE, 0.0, g.x) * step(0.02, distance(texture(paint, (spot - vec2(1.0, 0.0)) / tiles), here));
	float right = smoothstep(WIDE, 0.0, 1.0 - g.x) * step(0.02, distance(texture(paint, (spot + vec2(1.0, 0.0)) / tiles), here));
	float back = smoothstep(WIDE, 0.0, g.y) * step(0.02, distance(texture(paint, (spot - vec2(0.0, 1.0)) / tiles), here));
	float front = smoothstep(WIDE, 0.0, 1.0 - g.y) * step(0.02, distance(texture(paint, (spot + vec2(0.0, 1.0)) / tiles), here));
	float rim = max(max(left, right), max(back, front));

	float streak = noise(q * vec2(5.0, 1.4)) * 0.5 + noise(q * vec2(1.4, 5.0) + 9.0) * 0.5;
	vec3 wet = here.rgb * (0.88 + 0.2 * streak);
	wet = mix(wet, wet * 0.6, rim * 0.6);
	ALBEDO = mix(base, wet, here.a);
	vec3 up = normalize(vec3((right - left) * 0.45 + (streak - 0.5) * 0.14, 1.0, (front - back) * 0.45 + (noise(q * 2.3) - 0.5) * 0.14));
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(up, 0.0)).xyz, here.a));
	ROUGHNESS = mix(0.8, 0.3, here.a);
	SPECULAR = mix(0.25, 0.5, here.a);
}
