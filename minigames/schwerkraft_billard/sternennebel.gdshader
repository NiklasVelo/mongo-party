// Hintergrund weit unter der Spielfläche: farbiger Nebel und funkelnde Sterne. Unter der Arena dunkler.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

#include "raum.gdshaderinc"

varying vec2 spot;

float stars(vec2 p, float scale, float share) {
	vec2 cell = floor(p * scale);
	vec2 f = fract(p * scale) - 0.5;
	float pick = hash3(vec3(cell, 4.0));
	vec2 at = (vec2(hash3(vec3(cell, 1.0)), hash3(vec3(cell, 2.0))) - 0.5) * 0.7;
	float size = 0.05 + 0.1 * hash3(vec3(cell, 3.0));
	float twinkle = 0.65 + 0.35 * sin(TIME * (1.0 + pick * 60.0) + pick * 90.0);
	vec2 d = abs(f - at);
	float cross_light = max(0.0, 1.0 - (d.x * 14.0 + d.y * 3.0)) + max(0.0, 1.0 - (d.y * 14.0 + d.x * 3.0));
	return step(1.0 - share, pick) * (1.0 - smoothstep(size * 0.4, size, length(f - at)) + cross_light * 0.35 * step(0.12, size)) * twinkle;
}

void vertex() {
	spot = VERTEX.xz;
}

void fragment() {
	vec3 p = vec3(spot * 0.02, TIME * 0.006);
	float warp = fbm3(p * 1.3 + 5.0);
	float a = fbm3(p + vec3(warp * 1.6, warp, 0.0));
	float b = fbm3(p * 1.5 + vec3(9.0 - warp, warp * 1.4, 2.0));
	vec3 color = vec3(0.012, 0.012, 0.05);
	color += vec3(0.42, 0.1, 0.55) * smoothstep(0.42, 0.75, a) * 0.75;
	color += vec3(0.05, 0.36, 0.55) * smoothstep(0.45, 0.78, b) * 0.8;
	color += vec3(0.95, 0.4, 0.42) * smoothstep(0.58, 0.85, a * 0.6 + b * 0.5) * 0.6;
	color *= mix(0.55, 1.0, smoothstep(20.0, 55.0, length(spot)));
	color += vec3(0.9, 0.93, 1.0) * stars(spot, 0.33, 0.35);
	color += vec3(1.0, 0.85, 0.7) * stars(spot + 40.0, 0.14, 0.3) * 1.3;
	ALBEDO = color;
}
