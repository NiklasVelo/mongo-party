// Sonnenoberfläche: brodelnde Glut, zum Rand heller. flash 0..1 = gerade ist ein Mond hineingefallen.
shader_type spatial;
render_mode unshaded, fog_disabled;

#include "raum.gdshaderinc"

uniform float flash = 0.0;

varying vec3 body;

void vertex() {
	body = NORMAL;
	float swell = fbm3(NORMAL * 2.5 + TIME * 0.25);
	VERTEX += NORMAL * (swell - 0.5) * 0.18;
}

void fragment() {
	vec3 n = normalize(body);
	float warp = fbm3(n * 2.0 + TIME * 0.08);
	float heat = fbm3(n * 4.5 + warp * 2.4 - TIME * 0.12);
	float cells = 1.0 - abs(noise3(n * 7.0 + warp * 3.0 + TIME * 0.2) * 2.0 - 1.0);
	float k = clamp(heat * 0.95 + cells * 0.42 - 0.12, 0.0, 1.0);
	vec3 color = mix(vec3(0.85, 0.16, 0.02), vec3(1.25, 0.6, 0.08), smoothstep(0.25, 0.55, k));
	color = mix(color, vec3(1.9, 1.4, 0.6), smoothstep(0.55, 0.85, k));
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 2.0);
	color += vec3(1.4, 0.7, 0.15) * rim;
	ALBEDO = mix(color, vec3(2.4, 2.1, 1.5), flash * 0.75);
}
