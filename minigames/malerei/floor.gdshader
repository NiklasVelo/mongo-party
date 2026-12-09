// Boden der Malerei-Arena: Schachbrett-Grund, darüber die Farbe aus der Mal-Textur
// (ein Pixel pro Feld, Alpha = bemalt). Feine Fugen zwischen den Feldern.
shader_type spatial;

uniform sampler2D paint : filter_nearest, source_color;
uniform float tiles = 30.0;
uniform vec4 base_a : source_color = vec4(0.22, 0.21, 0.27, 1.0);
uniform vec4 base_b : source_color = vec4(0.18, 0.17, 0.23, 1.0);

void fragment() {
	vec2 cell = floor(UV * tiles);
	vec4 p = texture(paint, (cell + 0.5) / tiles);
	vec3 base = mod(cell.x + cell.y, 2.0) < 0.5 ? base_a.rgb : base_b.rgb;
	vec2 f = fract(UV * tiles);
	float edge = smoothstep(0.02, 0.07, min(min(f.x, f.y), min(1.0 - f.x, 1.0 - f.y)));
	// Farbe leicht glänzend, als wäre sie noch nass
	ALBEDO = mix(base, p.rgb, p.a) * mix(0.7, 1.0, edge);
	ROUGHNESS = mix(0.9, 0.55, p.a);
	SPECULAR = mix(0.2, 0.35, p.a);
}
