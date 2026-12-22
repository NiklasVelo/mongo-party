// Feine Umrisslinie der Läuferinnen: runde Formen, deshalb entlang der Normalen nach außen geschoben.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 color : source_color = vec4(0.13, 0.07, 0.14, 1.0);
uniform float width = 0.009;

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	ALBEDO = color.rgb;
}
