shader_type canvas_item;
// Große Mongo-Münze, komplett im Shader (auf einem ColorRect, UV 0..1):
// geriffelter Rand mit einem Lichtreflex, der langsam um die Münze wandert, Fläche aus
// fließendem, flüssigem Gold mit feinen Drehrillen, ein Glanzstreifen, der schräg darüber
// zieht, und einzelne funkelnde Sterne. Das geprägte „M“ zeichnet coin_icon.gd darüber.

uniform float time = 0.0; // von coin_icon.gd gesetzt (gleiche Zeit wie das M)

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

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += a * noise(p);
		p = p * 2.03 + vec2(1.7, 9.2);
		a *= 0.5;
	}
	return v;
}

// 0 = dunkler Bernstein, 1 = helles Weißgold
vec3 gold(float t) {
	t = clamp(t, 0.0, 1.0);
	vec3 dark = vec3(0.42, 0.22, 0.02);
	vec3 rim = vec3(0.86, 0.56, 0.09);
	vec3 face = vec3(1.0, 0.79, 0.2);
	vec3 light = vec3(1.0, 0.96, 0.7);
	if (t < 0.4) return mix(dark, rim, t / 0.4);
	if (t < 0.75) return mix(rim, face, (t - 0.4) / 0.35);
	return mix(face, light, (t - 0.75) / 0.25);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float aa = length(fwidth(p)) * 1.2;
	float t = time;
	const float R = 0.95;
	float r = length(p);
	float ang = atan(p.y, p.x);
	vec2 n = r > 0.0001 ? p / r : vec2(0.0);
	// Wanderndes Licht (eine Runde in gut 10 s) und festes Licht oben links
	vec2 orbit = vec2(cos(t * 0.6), sin(t * 0.6));
	vec2 key = normalize(vec2(-1.0, -1.2));

	// Schatten unter der Münze
	float shadow = (1.0 - smoothstep(R - aa, R + aa, length(p - vec2(0.0, 0.07)))) * 0.35;
	float coin = 1.0 - smoothstep(R - aa, R + aa, r);

	vec3 col;
	if (r > R * 0.8) {
		// Rand: Riffeln, gewölbt (Normale nach außen), Reflex wandert rundherum
		float ridge = 0.5 + 0.5 * cos(ang * 56.0);
		float bevel = (r - R * 0.8) / (R * 0.2);
		float lit = 0.5 + 0.28 * dot(n, key) * (1.0 - bevel) - 0.12 * bevel;
		lit += 0.14 * ridge - 0.07;
		lit += pow(max(0.0, dot(n, orbit)), 10.0) * (0.45 + 0.25 * ridge);
		col = gold(lit);
	} else if (r > R * 0.75) {
		// Kerbe zwischen Rand und Fläche
		float groove = smoothstep(R * 0.75, R * 0.775, r) * (1.0 - smoothstep(R * 0.775, R * 0.8, r));
		col = gold(0.18 + 0.2 * groove + 0.12 * max(0.0, dot(n, -key)));
	} else {
		// Fläche: flüssiges Gold (verwirbeltes Rauschen, fließt langsam)
		vec2 q = p * 2.4;
		vec2 w = vec2(fbm(q + vec2(t * 0.16, 0.0)), fbm(q + vec2(5.2, -t * 0.13)));
		float flow = fbm(q + 1.9 * w + vec2(0.0, t * 0.09));
		// leicht gewölbt: oben links heller
		float dome = dot(p, key) * 0.22;
		float lit = 0.66 + (flow - 0.5) * 0.55 + dome;
		// feine Drehrillen, die langsam nach außen laufen
		lit += 0.035 * sin(r * 95.0 - t * 1.6);
		// gebürsteter Glanz: heller Fächer in Richtung des wandernden Lichts
		lit += pow(max(0.0, dot(n, orbit)), 6.0) * 0.22 * smoothstep(0.1, 0.7, r);
		// Glanzstreifen, der schräg über die Fläche zieht (alle 4 s)
		float s = dot(p, normalize(vec2(1.0, -0.8)));
		float pos = mod(t * 0.75, 3.0) * 2.0 - 2.5;
		lit += exp(-pow((s - pos) * 5.0, 2.0)) * 0.35;
		col = gold(lit);
		// Funkeln: je Zelle ein Stern, der kurz aufleuchtet und wieder vergeht
		vec2 cell_p = p * 3.0;
		vec2 cell = floor(cell_p);
		float h = hash(cell);
		vec2 spot = cell + 0.25 + 0.5 * vec2(h, hash(cell + 3.1));
		vec2 d = cell_p - spot;
		float tw = pow(max(0.0, sin(t * 1.3 + h * 6.283)), 24.0);
		float star = max(0.0, 1.0 - abs(d.x) * 14.0 - abs(d.y) * 1.6) + max(0.0, 1.0 - abs(d.y) * 14.0 - abs(d.x) * 1.6);
		star += max(0.0, 1.0 - length(d) * 9.0);
		col += vec3(1.0, 0.97, 0.85) * clamp(star, 0.0, 1.0) * tw * step(0.45, h);
	}
	vec4 base = vec4(0.0, 0.0, 0.0, shadow);
	COLOR = mix(base, vec4(col, 1.0), coin);
}
