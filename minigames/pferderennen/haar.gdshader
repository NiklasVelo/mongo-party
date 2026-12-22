// Haarsträhnen: UV.y läuft von der Wurzel (0) zur Spitze (1), COLOR.r = wie stark die Strähne weht,
// COLOR.g = Versatz je Strähne. Farbverlauf zur Spitze, harte Schatten und ein gezackter Glanzstreifen.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 hair : source_color = vec3(0.8, 0.2, 0.2);
uniform vec3 tip : source_color = vec3(1.0, 0.6, 0.3);
uniform float flow = 0.0; // 0 = steht, 1 = Sprint

varying float seed;

void vertex() {
	seed = COLOR.g;
	float bend = UV.y * UV.y * COLOR.r;
	float t = TIME * mix(1.8, 9.0, flow) - UV.y * 4.0 + COLOR.g * 2.5;
	VERTEX.x += sin(t) * bend * mix(0.025, 0.07, flow);
	VERTEX.z += cos(t * 0.8) * bend * mix(0.015, 0.05, flow);
}

void fragment() {
	vec3 col = mix(hair, tip, smoothstep(0.55, 1.0, UV.y));
	// Feine Linien längs der Strähne
	float line = smoothstep(0.82, 0.9, abs(fract(UV.x * 5.0 + seed) - 0.5) * 2.0);
	col *= 1.0 - 0.16 * line;
	// Glanz: heller Streifen mit Zacken an beiden Kanten
	float zig = abs(fract(UV.x * 4.0 + seed * 3.0) - 0.5) * 0.09;
	float at = 0.3 + seed * 0.05;
	float shine = smoothstep(at - 0.01, at, UV.y + zig) * (1.0 - smoothstep(at + 0.09, at + 0.1, UV.y - zig));
	ALBEDO = mix(col, mix(col, vec3(1.0), 0.62), shine);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	EMISSION = hair * shine * 0.18;
}

void light() {
	float lit = smoothstep(0.08, 0.12, dot(NORMAL, LIGHT) * min(ATTENUATION, 1.0));
	DIFFUSE_LIGHT += mix(vec3(0.2, 0.15, 0.28), vec3(1.0), lit) * LIGHT_COLOR / PI;
}
