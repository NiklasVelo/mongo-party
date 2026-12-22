shader_type canvas_item;
// Hintergrund der Auslosung Solo/Team (ui/team_draw.gd): zwei Farbhälften, die gegeneinander drücken, dazwischen
// ein zuckender Lichtbogen. side schiebt die Grenze (-1 = links gewinnt, 1 = rechts), landed lässt die
// Gewinnerfarbe das ganze Bild füllen, flash ist der Blitz dabei.

uniform float aspect = 1.78;
uniform float side = 0.0;
uniform float landed = 0.0;
uniform float flash = 0.0;
uniform vec3 color_solo : source_color = vec3(1.0, 0.45, 0.25);
uniform vec3 color_team : source_color = vec3(0.25, 0.6, 1.0);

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
	float jag = (noise(vec2(p.y * 3.0, TIME * 3.0)) - 0.5) * 0.35 + (noise(vec2(p.y * 11.0, TIME * 9.0)) - 0.5) * 0.12;
	// side > 0: Teams gewinnen, die Grenze läuft nach links hinaus
	float border = -side * (0.28 + landed * 3.4) + p.y * 0.22 + jag * (1.0 - landed * 0.6);
	float d = p.x - border;
	float right = smoothstep(-0.02, 0.02, d);
	vec3 tint = mix(color_solo, color_team, right);
	float mist = noise(p * 1.8 + vec2((right - 0.5) * -TIME * 0.8, TIME * 0.1)) * 0.6 + noise(p * 4.3 - vec2(TIME * 0.3)) * 0.4;
	vec3 col = mix(vec3(0.06, 0.03, 0.12), tint * 0.42, 0.25 + 0.55 * mist);

	// Rennstreifen, die von beiden Seiten zur Mitte drücken
	float lane = floor(p.y * 9.0);
	float h = hash(vec2(lane, 3.0));
	float x = abs(d) * 0.55 + TIME * (0.35 + h * 0.8);
	float streak = smoothstep(0.75, 1.0, fract(x + h * 7.0)) * smoothstep(0.5, 0.1, abs(fract(p.y * 9.0) - 0.5));
	col += tint * streak * 0.28 * step(0.35, h);

	float arc = exp(-abs(d) * 26.0) + exp(-abs(d) * 6.0) * 0.35;
	col += mix(tint, vec3(1.0), 0.6) * arc * (0.8 + 0.4 * noise(vec2(TIME * 14.0, p.y * 5.0))) * (1.0 - landed);
	// Strahlen aus der Mitte, sobald es feststeht
	float ang = atan(p.y + 0.25, p.x);
	col += tint * landed * smoothstep(0.4, 1.0, sin(ang * 16.0 + TIME * 0.7)) * 0.16 * smoothstep(0.1, 1.0, length(p));
	col += vec3(1.0, 0.95, 0.85) * flash * 0.7;
	col *= mix(0.62, 1.0, smoothstep(0.1, 1.2, length(p * vec2(0.6, 1.2)))); // Mitte dunkler für die Schrift
	col *= 1.0 - 0.4 * smoothstep(1.1, 2.2, length(p));
	COLOR = vec4(col, 1.0);
}
