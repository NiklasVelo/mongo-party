// Samtvorhang hinter der Lampenwand: Falten, die sich leicht bewegen, goldener Saum unten.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 velvet : source_color = vec3(0.6, 0.05, 0.12);
uniform vec3 gold : source_color = vec3(0.95, 0.68, 0.2);
uniform float folds = 26.0;

varying float fold;

void vertex() {
	float a = UV.x * folds + sin(UV.y * 3.0 + TIME * 0.5) * 0.25;
	fold = 0.5 + 0.5 * sin(a);
	VERTEX.z += fold * 0.35;
}

void fragment() {
	float a = UV.x * folds + sin(UV.y * 3.0 + TIME * 0.5) * 0.25;
	float shade = 0.5 + 0.5 * sin(a);
	vec3 col = velvet * mix(0.22, 1.0, pow(shade, 1.3));
	col += vec3(0.35, 0.1, 0.12) * pow(shade, 8.0);
	float hem = smoothstep(0.945, 0.95, UV.y);
	col = mix(col, gold * mix(0.35, 1.0, shade), hem);
	ALBEDO = col;
	ROUGHNESS = 0.9;
	EMISSION = col * 0.12;
}
