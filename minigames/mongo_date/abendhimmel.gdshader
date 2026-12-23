// Abendhimmel über der Dachterrasse: Verlauf von Violett zu Gold, Sterne, Mond und eine Wolke in Herzform.
// Eine breite Wand weit hinter den Tischen; center = Mitte des Bildausschnitts (wandert mit der Kamera mit).
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform float center = 0.0;

varying vec2 spot;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

float heart(vec2 p) { // < 0 innen
	p.y -= sqrt(abs(p.x)) * 0.62;
	return length(p * vec2(1.0, 1.12)) - 1.0;
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy;
}

void fragment() {
	float h = spot.y;
	vec3 color = mix(vec3(1.0, 0.72, 0.4), vec3(0.98, 0.36, 0.48), smoothstep(0.0, 8.0, h));
	color = mix(color, vec3(0.55, 0.2, 0.55), smoothstep(6.0, 15.0, h));
	color = mix(color, vec3(0.16, 0.1, 0.38), smoothstep(11.0, 27.0, h));
	vec2 cell = floor(spot * 0.9);
	vec2 f = fract(spot * 0.9) - 0.5;
	float pick = hash(cell);
	color += step(0.9, pick) * (1.0 - smoothstep(0.03, 0.1, length(f))) * (0.6 + 0.4 * sin(TIME * 2.0 + pick * 200.0)) * smoothstep(7.0, 16.0, h);
	vec2 p = spot - vec2(center, 0.0);
	// Mond
	float moon = length(p - vec2(8.0, 10.0));
	color = mix(color, vec3(1.0, 0.95, 0.8) * (1.0 - 0.12 * step(0.55, noise(p * 1.3))), 1.0 - smoothstep(2.2, 2.3, moon));
	color += vec3(1.0, 0.75, 0.6) * exp(-max(0.0, moon - 2.2) * 0.3) * 0.28;
	// Schleierwolken und die Herzwolke
	float drift = TIME * 0.12;
	float streak = noise(vec2(spot.x * 0.09 + drift * 0.3, spot.y * 0.55)) * 0.65 + noise(vec2(spot.x * 0.22 + drift * 0.4, spot.y * 1.1)) * 0.35;
	color = mix(color, vec3(1.0, 0.78, 0.72), smoothstep(0.55, 0.8, streak) * 0.6 * (1.0 - smoothstep(10.0, 19.0, h)));
	vec2 q = (p - vec2(-36.0 + sin(TIME * 0.05) * 0.8, 8.5)) / vec2(5.6, 3.6);
	float puff = heart(q) + (noise(q * 4.5 + drift * 0.4) - 0.5) * 0.42;
	color = mix(color, mix(vec3(1.0, 0.62, 0.68), vec3(1.0, 0.92, 0.88), smoothstep(-0.8, 0.9, q.y)), 1.0 - smoothstep(-0.12, 0.1, puff));
	ALBEDO = color;
}
