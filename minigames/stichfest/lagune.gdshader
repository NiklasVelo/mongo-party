// Flache Tropenlagune: Türkis über Sandbänken, tiefes Blau dazwischen, Lichtnetz am Grund, Schaum an Inseln und
// Bordwand. Rechnet in Koordinaten des Schiffs (Bug bei -z); hull_half() muss zu piratendeck.gd passen.
shader_type spatial;

uniform vec3 islands[5]; // x, z, Radius am Wasser
uniform vec4 deep : source_color = vec4(0.02, 0.3, 0.52, 1.0);
uniform vec4 mid : source_color = vec4(0.04, 0.58, 0.68, 1.0);
uniform vec4 shallow : source_color = vec4(0.42, 0.88, 0.78, 1.0);

varying vec2 spot;

vec2 hash(vec2 p) {
	return fract(sin(vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i).x, hash(i + vec2(1, 0)).x, f.x), mix(hash(i + vec2(0, 1)).x, hash(i + vec2(1, 1)).x, f.x), f.y);
}

// Abstand zwischen den zwei nächsten Zellen: helle Linien wie Licht am Grund
float net(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float a = 8.0;
	float b = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = 0.5 + 0.42 * sin(t + TAU * hash(cell + g));
			float d = length(g + o - f);
			if (d < a) {
				b = a;
				a = d;
			} else if (d < b) {
				b = d;
			}
		}
	}
	return 1.0 - smoothstep(0.0, 0.16, b - a);
}

float hull_half(float z) {
	float t = clamp((-2.0 - z) / 11.0, 0.0, 1.0);
	return 5.9 * sqrt(max(0.0, 1.0 - pow(t, 1.7)));
}

void vertex() {
	spot = VERTEX.xz;
}

void fragment() {
	float wobble = noise(spot * 0.55 + TIME * 0.12) - 0.5;
	float shore = 50.0;
	for (int i = 0; i < 5; i++) {
		shore = min(shore, length(spot - islands[i].xy) - islands[i].z);
	}
	shore += wobble * 1.4;
	float bank = noise(spot * 0.13 + 7.0); // Sandbänke
	float depth = clamp(shore / 8.0, 0.0, 1.0) * mix(0.55, 1.0, smoothstep(0.3, 0.7, bank));
	vec3 color = depth < 0.5 ? mix(shallow.rgb, mid.rgb, depth * 2.0) : mix(mid.rgb, deep.rgb, depth * 2.0 - 1.0);
	color *= 1.0 - 0.35 * smoothstep(0.62, 0.72, noise(spot * 0.45 + 31.0)) * smoothstep(0.5, 2.5, shore); // Riff
	float light = net(spot * 0.62 + wobble * 0.5, TIME * 0.7);
	color += light * mix(0.24, 0.07, depth) * vec3(0.8, 1.0, 0.9);
	// Schaum
	float side = abs(spot.x) - hull_half(spot.y);
	if (spot.y < -12.9) {
		side = length(spot - vec2(0.0, -12.9));
	}
	float pulse = 0.5 + 0.5 * sin(TIME * 0.9 + spot.x * 0.3);
	float foam = 1.0 - smoothstep(0.25, 0.45, side + wobble * 0.7);
	foam = max(foam, 1.0 - smoothstep(0.1, 0.3, abs(shore - 0.35 - pulse * 0.5)));
	foam = max(foam, 0.5 * (1.0 - smoothstep(0.03, 0.1, abs(side - 1.1 - pulse * 0.3 + wobble))));
	color = mix(color, vec3(0.93, 1.0, 0.98), clamp(foam, 0.0, 1.0) * 0.85);
	ALBEDO = color * 0.8;
	EMISSION = color * 0.16;
	ROUGHNESS = 0.35;
	SPECULAR = 0.4;
}
