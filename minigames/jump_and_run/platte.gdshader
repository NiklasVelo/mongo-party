// Plattformen im Jump and Run. style: 0 = Marmor mit Goldrand, 1 = Basalt mit Glutfugen, 2 = Tempelstein mit Moos.
// Oben immer eine helle Kante: Sie zeigt genau, wo die Standfläche endet. kind: 0 = fest, 1 = bewegt sich, 2 = bröckelt.
shader_type spatial;

uniform vec3 tint : source_color = vec3(0.8);
uniform vec3 half_size = vec3(1.0);
uniform int style = 0;
uniform int kind = 0;
uniform bool round_top = false;

varying vec3 at;
varying vec3 face;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

// Mauerwerk: x = Fuge (1 in der Fuge), y = Zufall je Stein
vec2 bricks(vec2 p, vec2 size) {
	p /= size;
	p.x += 0.5 * mod(floor(p.y), 2.0);
	vec2 cell = floor(p);
	vec2 f = abs(fract(p) - 0.5);
	vec2 gap = 0.5 - 0.035 / size;
	return vec2(clamp(smoothstep(gap.x - 0.02, gap.x, f.x) + smoothstep(gap.y - 0.02, gap.y, f.y), 0.0, 1.0), hash(cell));
}

void vertex() {
	at = VERTEX;
	face = NORMAL;
}

void fragment() {
	bool top = face.y > 0.5;
	vec2 p = top ? at.xz : vec2(abs(face.x) > abs(face.z) ? at.z : at.x, at.y);
	float depth = half_size.y - at.y; // Tiefe unter der Oberkante
	vec3 col = tint;
	vec3 glow = vec3(0.0);
	float rough = 0.85;
	float grain = noise(p * 5.0) * 0.6 + noise(p * 14.0) * 0.4;
	float edge = round_top ? half_size.x - length(at.xz) : min(half_size.x - abs(at.x), half_size.z - abs(at.z));

	if (style == 0) {
		float vein = 1.0 - smoothstep(0.0, 0.06, abs(noise(p * 1.7 + grain * 0.8) - 0.5));
		col = mix(col, vec3(1.0), 0.22) * (0.94 + 0.1 * grain);
		col = mix(col, col * 0.78, vein * 0.5);
		rough = 0.45;
		if (!top) {
			col = mix(col * 0.72, vec3(0.93, 0.95, 1.0), smoothstep(0.25, 1.6, depth) * 0.65); // nach unten in Dunst
			float gold = step(0.16, depth) * step(depth, 0.24);
			col = mix(col, vec3(0.95, 0.72, 0.3), gold);
		}
	} else if (style == 1) {
		vec2 b = bricks(p, top ? vec2(1.0, 1.0) : vec2(0.9, 0.45));
		col *= 0.78 + 0.35 * b.y + 0.2 * (grain - 0.5);
		col = mix(col, col * 0.35, b.x);
		if (!top) {
			col *= 0.7;
			glow = vec3(1.0, 0.3, 0.05) * b.x * smoothstep(0.2, 2.2, depth) * (1.1 + 0.4 * sin(TIME * 1.7 + p.x));
		}
	} else {
		vec2 b = bricks(p, top ? vec2(1.2, 1.2) : vec2(1.1, 0.55));
		col *= 0.84 + 0.26 * b.y + 0.25 * (grain - 0.5);
		col = mix(col, col * 0.45, b.x);
		float moss = top ? smoothstep(0.5, 0.72, noise(p * 1.3 + 4.0) * 0.7 + grain * 0.3)
				: smoothstep(0.35, 0.0, depth - 0.1 - 0.5 * noise(vec2(p.x * 3.0, 1.0)));
		col = mix(col, vec3(0.2, 0.42, 0.14) * (0.8 + 0.5 * grain), moss * (top ? 0.55 : 0.95));
		if (!top) {
			col *= 0.8;
		}
	}

	if (kind == 2) { // Risse
		float crack = 1.0 - smoothstep(0.0, 0.05, abs(noise(p * 2.6) - 0.5));
		crack = max(crack, 1.0 - smoothstep(0.0, 0.035, abs(noise(p * 4.1 + 9.0) - 0.5)));
		col = mix(col, col * 0.2, crack * 0.9);
	}
	if (top) {
		float rim = 1.0 - smoothstep(0.1, 0.13, edge);
		vec3 rim_color = style == 0 ? vec3(1.0, 0.86, 0.5) : style == 1 ? vec3(1.0, 0.56, 0.22) : vec3(0.93, 0.92, 0.7);
		if (kind == 1) { // laufendes Licht: Achtung, fährt
			rim_color = mix(rim_color, vec3(0.35, 0.95, 1.0), 0.8);
			glow += rim * vec3(0.1, 0.7, 0.9) * (0.45 + 0.55 * step(0.5, fract((at.x + at.z) * 0.6 - TIME * 0.8)));
		} else if (kind == 2) {
			rim_color = vec3(0.9, 0.3, 0.2);
		}
		col = mix(col, rim_color, rim);
		col = mix(col, col * 0.7, (1.0 - smoothstep(0.02, 0.06, abs(edge - 0.16))) * 0.6);
		if (style == 1) {
			glow += rim * vec3(0.5, 0.16, 0.03);
		}
	}
	ALBEDO = col;
	ROUGHNESS = rough;
	EMISSION = glow;
}
