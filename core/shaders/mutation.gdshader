shader_type canvas_item;
// Hintergrund der Mutations-Ansage (ui/mutation_splash.gd): brodelnder grüner Schleim auf Violett, aufsteigende
// Blasen, Strahlen und eine Druckwelle beim Einschlag (impact = Sekunden danach, < 0 = noch nicht).

uniform float time = 0.0;
uniform float impact = -1.0;
uniform float aspect = 1.78;
uniform vec3 green : source_color = vec3(0.55, 1.0, 0.35);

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

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) * 2.0;
	float hit = step(0.0, impact);
	float r0 = length(p);
	float ring = hit * exp(-pow((r0 - impact * 2.6) * 6.0, 2.0)) * exp(-impact * 1.5);
	p -= normalize(p + 0.0001) * ring * 0.2;
	// Verzerrtes Rauschen: Schlieren
	vec2 w = vec2(noise(p * 1.7 + time * 0.25), noise(p * 1.7 - time * 0.2 + 7.0));
	float goo = noise(p * 2.2 + w * 2.6 + vec2(0.0, time * 0.25));
	float vein = smoothstep(0.09, 0.0, abs(goo - 0.5));
	vec3 col = mix(vec3(0.07, 0.02, 0.14), vec3(0.2, 0.07, 0.34), goo);
	col += green * vein * (0.16 + 0.2 * hit);
	// Schleim steigt vom unteren Rand auf und tropft oben
	float edge = 0.72 + 0.12 * sin(p.x * 3.0 + time * 1.3) + 0.1 * noise(vec2(p.x * 4.0, time * 0.6));
	float pool = smoothstep(edge - 0.03, edge + 0.02, abs(p.y) + 0.14 * step(p.y, 0.0) * noise(vec2(p.x * 7.0, 2.0)) - 0.05);
	col = mix(col, green * (0.3 + 0.35 * noise(p * 5.0 + time * 0.4)), pool * 0.75);
	// Strahlen
	float ang = atan(p.y, p.x);
	col += green * smoothstep(0.5, 1.0, sin(ang * 14.0 + time * 0.5)) * 0.1 * hit * smoothstep(0.2, 1.0, r0);
	// Blasen
	for (int i = 0; i < 3; i++) {
		float scale = 4.0 + float(i) * 3.0;
		vec2 g = p * scale + vec2(float(i) * 9.1, time * (0.9 + float(i) * 0.6));
		vec2 cell = floor(g);
		float h = hash(cell + float(i) * 5.0);
		vec2 c = fract(g) - vec2(0.5 + 0.25 * sin(time * 2.0 + h * 6.28), 0.5);
		float size = 0.1 + 0.18 * h;
		float d = length(c);
		float rim = smoothstep(0.05, 0.0, abs(d - size)) + smoothstep(0.06, 0.0, length(c + size * vec2(0.4, 0.4)));
		col += green * rim * 0.4 * step(0.6, h);
	}
	col += green * ring * 1.0 + vec3(0.9, 1.0, 0.85) * hit * exp(-impact * 7.0) * 0.8;
	col *= mix(0.5, 1.0, smoothstep(0.1, 1.2, length(p * vec2(0.5, 1.2))));
	col *= 1.0 - 0.4 * smoothstep(1.1, 2.3, r0);
	COLOR = vec4(col, 1.0);
}
