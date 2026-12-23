// Tischplatte: dunkelblauer Filz mit goldener Windrose und Holzrand. Vor dem Spieler, der dran ist, leuchtet ein
// Bogen im Rand (turn = Richtung im Tisch, turn_on 0/1).
shader_type spatial;

uniform vec2 turn = vec2(0.0, 1.0);
uniform float turn_on = 0.0;
uniform float width = 0.5; // halber Winkel des Bogens

varying vec2 spot;

float star(vec2 p, float points, float inner, float outer) {
	float a = atan(p.y, p.x);
	float k = abs(fract(a / TAU * points + 0.5) - 0.5) * 2.0;
	return length(p) - mix(outer, inner, smoothstep(0.0, 1.0, sqrt(k)));
}

void vertex() {
	spot = VERTEX.xz;
}

void fragment() {
	float r = length(spot);
	float a = atan(spot.y, spot.x);
	float px = 0.012;
	vec3 felt = mix(vec3(0.05, 0.2, 0.36), vec3(0.02, 0.09, 0.2), smoothstep(0.2, 1.8, r));
	felt *= 0.94 + 0.1 * fract(sin(dot(floor(spot * 70.0), vec2(12.9, 78.2))) * 43758.5);
	vec3 gold = vec3(0.95, 0.7, 0.28);
	float ink = 0.0;
	ink = max(ink, (1.0 - smoothstep(0.0, px, star(spot * mat2(vec2(0.924, 0.383), vec2(-0.383, 0.924)), 8.0, 0.14, 0.4))) * 0.35);
	ink = max(ink, (1.0 - smoothstep(0.0, px, star(spot, 4.0, 0.12, 0.66))) * 0.7);
	ink = max(ink, 1.0 - smoothstep(0.008, 0.008 + px, abs(r - 0.48)));
	ink = max(ink, 1.0 - smoothstep(0.012, 0.012 + px, abs(r - 1.7)));
	float tick = abs(fract(a / TAU * 48.0) - 0.5);
	ink = max(ink, step(0.44, tick) * step(1.7, r) * step(r, 1.76) * 0.8);
	vec3 color = mix(felt, gold, ink * 0.75);
	float rim = smoothstep(1.83, 1.84, r);
	vec3 wood = vec3(0.45, 0.22, 0.1) * (0.85 + 0.25 * sin(a * 90.0 + sin(r * 60.0) * 2.0) * 0.5);
	color = mix(color, wood, rim);
	float away = acos(clamp(dot(spot / max(r, 0.001), turn), -1.0, 1.0));
	float arc = (1.0 - smoothstep(width, width + 0.03, away)) * smoothstep(1.86, 1.875, r) * (1.0 - smoothstep(1.96, 1.975, r)) * turn_on;
	float pool = (1.0 - smoothstep(0.0, width * 1.6, away)) * smoothstep(0.9, 1.83, r) * (1.0 - rim) * turn_on;
	ALBEDO = color;
	EMISSION = gold * (arc * (1.5 + 0.4 * sin(TIME * 5.0)) + pool * 0.2);
	ROUGHNESS = mix(0.95, 0.45, rim);
}
