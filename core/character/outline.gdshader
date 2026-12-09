// Dünne dunkle Umrisslinie für die Klotzfiguren (Inverted Hull).
// Die Würfel werden pro Achse um "width" nach außen geschoben (sign statt Normalen),
// so entstehen an den Ecken keine Lücken. Nur für BoxMeshes um den Ursprung gedacht.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 color : source_color = vec4(0.07, 0.05, 0.1, 1.0);
uniform float width = 0.022;

void vertex() {
	VERTEX += sign(VERTEX) * width;
}

void fragment() {
	ALBEDO = color.rgb;
}
