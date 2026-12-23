// Samtvorhang der gemeinsamen Bühne (show_stage.gd), nach minigames/lampenfieber/samt.gdshader: Falten, die sich
// leicht bewegen, goldener Saum unten, dazu ein Schein in der Farbe der Stimmung.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 velvet : source_color = vec3(0.6, 0.05, 0.12);
uniform vec3 gold : source_color = vec3(0.95, 0.68, 0.2);
uniform vec3 glow : source_color = vec3(1.0, 0.82, 0.5);
uniform float folds = 26.0;

void vertex() {
	float a = UV.x * folds + sin(UV.y * 3.0 + TIME * 0.5) * 0.25;
	VERTEX.z += (0.5 + 0.5 * sin(a)) * 0.35;
}

void fragment() {
	float a = UV.x * folds + sin(UV.y * 3.0 + TIME * 0.5) * 0.25;
	float shade = 0.5 + 0.5 * sin(a);
	vec3 col = velvet * mix(0.22, 1.0, pow(shade, 1.3));
	col += velvet * 0.5 * pow(shade, 8.0);
	float hem = smoothstep(0.945, 0.95, UV.y);
	col = mix(col, gold * mix(0.35, 1.0, shade), hem);
	ALBEDO = col;
	ROUGHNESS = 0.9;
	EMISSION = col * (0.1 + glow * 0.22 * smoothstep(0.0, 0.9, UV.y));
}
