// Wabenwand: Sechsecke mit Wachsrand, manche voll Honig (glüht mit glow), manche verdeckelt. UV in Zellen.
shader_type spatial;
render_mode cull_disabled;

uniform float glow = 0.35;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

// xy = Lage in der Zelle, zw = Nummer der Zelle
vec4 hexagon(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 center = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
	vec4 offset = vec4(p - center.xy * s, p - (center.zw + 0.5) * s);
	return dot(offset.xy, offset.xy) < dot(offset.zw, offset.zw) ? vec4(offset.xy, center.xy) : vec4(offset.zw, center.zw + 0.5);
}

void fragment() {
	vec4 cell = hexagon(UV * 1.15);
	vec2 q = abs(cell.xy);
	float edge = 0.5 - max(dot(q, vec2(0.5, 0.8660254)), q.x); // 0 = Rand, 0,5 = Mitte
	float pick = hash(cell.zw);
	vec3 wax = vec3(0.95, 0.68, 0.28);
	float wall = 1.0 - smoothstep(0.06, 0.1, edge);
	// Tiefe: oben liegt die Zelle im Schatten, unten fängt sie Licht
	float shade = smoothstep(-0.45, 0.45, -cell.y);
	vec3 hollow = mix(vec3(0.24, 0.11, 0.04), vec3(0.5, 0.25, 0.08), shade);
	vec3 honey = mix(vec3(0.62, 0.3, 0.06), vec3(0.86, 0.55, 0.14), shade);
	float shine = smoothstep(0.12, 0.05, length(cell.xy - vec2(-0.16, 0.2)));
	vec3 lid = wax * (0.72 + 0.12 * smoothstep(0.1, 0.4, edge));
	float full = step(0.45, pick) * step(pick, 0.82);
	float closed = step(0.82, pick);
	vec3 inside = mix(mix(hollow, honey, full), lid, closed);
	inside = mix(inside, vec3(1.0, 0.95, 0.8), shine * full * 0.8);
	vec3 col = mix(inside, wax * (0.75 + 0.35 * shade), wall);
	col = mix(vec3(dot(col, vec3(0.4, 0.4, 0.2))), col, 0.8) * (0.4 + 0.32 * smoothstep(1.0, 8.0, UV.y)); // nach unten dunkler, damit die Figuren sich abheben
	float pulse = 0.6 + 0.4 * sin(TIME * (0.6 + pick) + pick * 40.0);
	ALBEDO = pow(col, vec3(2.2));
	EMISSION = pow(honey, vec3(2.2)) * full * (1.0 - wall) * pulse * glow;
	ROUGHNESS = 0.6;
}
