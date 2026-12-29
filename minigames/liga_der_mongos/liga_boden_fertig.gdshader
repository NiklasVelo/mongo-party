// Boden der Liga der Mongos aus dem fertigen Bild (liga_boden_backen.gdshader). Hier bewegt sich nur das Leuchten: Die
// Heilplätze atmen, und im Mosaik leuchtet die Hälfte des führenden Teams.
shader_type spatial;
render_mode specular_disabled;

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
/** Wer führt: -1 = Sonne, 1 = Mond. */
uniform float lead = 0.0;

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	vec4 c = texture(picture, UV);
	vec3 col = c.rgb;
	float hub = step(length(at), 4.3);
	float mine = hub * max(0.0, at.x < 0.0 ? -lead : lead);
	float glow = c.a * (0.7 + 0.3 * sin(TIME * 1.6)) * (1.0 + 4.0 * mine);
	ALBEDO = col;
	EMISSION = col * glow * glow;
	ROUGHNESS = 0.95;
}
