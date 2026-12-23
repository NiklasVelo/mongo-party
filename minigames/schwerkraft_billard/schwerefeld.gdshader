// Spielfläche als Schwerkraft-Netz: Die Linien biegen sich zu Sonne und Planeten hin. Im Sog der Sonne wird es
// orange und strömt nach innen; der gestrichelte Kreis ist seine Grenze (dieselbe wie in billard_space.gd).
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, blend_mix, depth_draw_never;

uniform float arena = 18.0;
uniform float pull = 8.9;
uniform vec4 masses[4]; // x, z, Zug, Bahnradius (0 = Sonne)

varying vec2 spot;

void vertex() {
	spot = VERTEX.xz;
}

void fragment() {
	float r = length(spot);
	float a = atan(spot.y, spot.x);
	vec2 q = spot;
	float well = 0.0;
	float orbit = 0.0;
	for (int i = 0; i < 4; i++) {
		vec2 d = spot - masses[i].xy;
		float l = length(d) + 0.001;
		q += d / l * masses[i].z / (l + 0.9);
		well += masses[i].z / (1.0 + l * l);
		if (masses[i].w > 0.0) {
			float dash = smoothstep(0.35, 0.5, abs(fract(a * masses[i].w * 0.55) - 0.5) + 0.2);
			orbit = max(orbit, (1.0 - smoothstep(0.03, 0.09, abs(r - masses[i].w))) * dash);
		}
	}
	vec2 cell = q / 1.5;
	vec2 wide = max(fwidth(cell), vec2(0.0001));
	vec2 near = abs(fract(cell - 0.5) - 0.5) / wide;
	float line = 1.0 - min(min(near.x, near.y) / 1.3, 1.0);
	line *= 1.0 - smoothstep(0.35, 0.9, max(wide.x, wide.y)); // dicht am Zentrum nicht flimmern
	float heat = 1.0 - smoothstep(pull * 0.35, pull + 0.4, r);
	vec3 cold = vec3(0.28, 0.42, 1.0);
	vec3 hot = vec3(1.0, 0.42, 0.1);
	vec3 color = mix(vec3(0.025, 0.03, 0.11), vec3(0.2, 0.045, 0.03), heat);
	color += mix(cold, hot, heat) * line * mix(0.42, 0.6, heat);
	color += mix(cold, hot, heat) * min(well, 1.2) * 0.09;
	color += vec3(0.6, 0.7, 1.0) * orbit * 0.4;
	// Strömung im Sog
	float inside = 1.0 - smoothstep(pull - 0.1, pull, r);
	float flow = pow(0.5 + 0.5 * sin(TAU * (r * 0.4 + TIME * 0.5) + 0.8 * sin(a * 3.0 + r * 0.4)), 4.0);
	color += hot * flow * inside * 0.2;
	float edge = 1.0 - smoothstep(0.05, 0.13, abs(r - pull));
	float dash = smoothstep(0.12, 0.2, abs(fract(a / TAU * 36.0 + TIME * 0.35) - 0.5));
	color += vec3(1.6, 0.7, 0.15) * edge * dash * (0.85 + 0.3 * sin(TIME * 3.0));
	color += cold * smoothstep(arena - 3.0, arena, r) * 0.16;
	ALBEDO = color;
	ALPHA = mix(0.7, 0.86, max(heat, line));
}
