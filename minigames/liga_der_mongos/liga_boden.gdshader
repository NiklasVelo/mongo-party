// Boden der Liga der Mongos, in jedem Bild frisch gerechnet. Nur bis das fertige Bild da ist (liga_kulisse.gd backt es beim
// Laden, danach gilt liga_boden_fertig.gdshader): Dieses Muster füllt fast den ganzen Bildschirm und ist dafür zu teuer.
shader_type spatial;
render_mode specular_disabled;

#include "liga_boden.gdshaderinc"

varying vec2 at;

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	vec3 glow;
	ALBEDO = pow(ground_color(at, glow), vec3(2.1));
	EMISSION = glow * glow;
	ROUGHNESS = 0.95;
}
