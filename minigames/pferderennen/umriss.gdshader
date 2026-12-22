// Feine Umrisslinie der Läuferinnen: runde Formen, deshalb entlang der Normalen nach außen geschoben.
// sway = 1 für Haarsträhnen: wehen genauso wie in haar.gdshader.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform vec4 color : source_color = vec4(0.13, 0.07, 0.14, 1.0);
uniform float width = 0.006;
uniform float sway = 0.0;
uniform float flow = 0.0;

void vertex() {
	if (sway > 0.5) {
		float bend = UV.y * UV.y * COLOR.r;
		float t = TIME * mix(1.8, 9.0, flow) - UV.y * 4.0 + COLOR.g * 2.5;
		VERTEX.x += sin(t) * bend * mix(0.025, 0.07, flow);
		VERTEX.z += cos(t * 0.8) * bend * mix(0.015, 0.05, flow);
	}
	VERTEX += NORMAL * width;
}

void fragment() {
	ALBEDO = color.rgb;
}
