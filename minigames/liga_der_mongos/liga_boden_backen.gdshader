// Zeichnet den Boden einmal in ein Bild: Farbe in RGB, Leuchtstärke in A.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

#include "liga_boden.gdshaderinc"

uniform vec2 meters = vec2(58.4, 28.4);

void fragment() {
	vec3 glow;
	vec3 col = ground_color((UV - 0.5) * meters, glow);
	COLOR = vec4(col, clamp(max(glow.r, max(glow.g, glow.b)), 0.0, 1.0));
}
