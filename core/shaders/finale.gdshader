shader_type canvas_item;
// Hintergrund der Finale-Ansage (ui/finale_splash.gd): glühender Wirbel aus Gold und Rot auf dunklem
// Violett, Strahlen, aufsteigende Funken und eine Druckwelle, wenn das Wort einschlägt.

uniform float time = 0.0;
uniform float impact = -1.0; // Sekunden seit dem Einschlag, < 0 = noch nicht
uniform float aspect = 1.78;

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

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) * 2.0;
	float hit = step(0.0, impact);
	// Druckwelle: Ring, der nach außen läuft und das Bild verzerrt
	float ring_r = impact * 2.6;
	float r0 = length(p);
	float ring = hit * exp(-pow((r0 - ring_r) * 7.0, 2.0)) * exp(-impact * 1.6);
	p -= normalize(p + 0.0001) * ring * 0.18;
	float r = length(p);
	float ang = atan(p.y, p.x);

	// Wirbel: dreht sich innen schneller, zieht vor dem Einschlag zusammen
	float pull = mix(1.6, 0.7, hit);
	float a = ang + pull / (r + 0.35) + time * 0.35;
	vec2 q = vec2(cos(a), sin(a)) * r * 1.7;
	float flame = fbm(q * 1.6 - vec2(time * 0.3, time * 0.5));
	flame = smoothstep(0.35, 0.85, flame + 0.28 / (r + 0.45) - 0.12);

	// Strahlen aus der Mitte
	float rays = 0.5 + 0.5 * sin(ang * 14.0 + time * 0.6);
	rays = smoothstep(0.55, 1.0, rays) * smoothstep(0.1, 0.7, r) * (0.12 + 0.25 * hit);

	vec3 night = vec3(0.07, 0.02, 0.13);
	vec3 ember = vec3(0.62, 0.07, 0.12);
	vec3 gold = vec3(1.0, 0.66, 0.14);
	float heat = flame * mix(0.55, 0.95, hit);
	vec3 col = mix(night, ember, smoothstep(0.0, 0.6, heat));
	col = mix(col, gold, smoothstep(0.55, 1.15, heat) * 0.75);
	col += gold * rays * 0.6;

	// Funken: je Zelle einer, steigen unterschiedlich schnell
	for (int i = 0; i < 3; i++) {
		float scale = 7.0 + float(i) * 5.0;
		vec2 g = p * scale + vec2(float(i) * 13.7, time * (1.6 + float(i) * 0.7));
		vec2 cell = floor(g);
		float h = hash(cell + float(i) * 7.0);
		vec2 spot = vec2(0.5 + 0.3 * sin(time * 1.5 + h * 6.28), 0.3 + 0.4 * h);
		float d = length(fract(g) - spot);
		col += gold * smoothstep(0.11, 0.0, d) * step(0.72, h) * (0.5 + 0.5 * sin(time * 6.0 + h * 40.0));
	}

	col += vec3(1.0, 0.85, 0.5) * ring * 1.1;
	col += vec3(1.0, 0.95, 0.85) * hit * exp(-impact * 7.0) * 0.9; // Blitz
	// Mitte dunkler, damit die Schrift lesbar bleibt, dazu eine Vignette
	col *= mix(0.55, 1.0, smoothstep(0.1, 1.1, length(p * vec2(0.55, 1.25))));
	col *= 1.0 - 0.45 * smoothstep(1.0, 2.2, r0);
	COLOR = vec4(col, 1.0);
}
