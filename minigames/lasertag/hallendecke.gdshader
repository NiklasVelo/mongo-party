// Hallendecke, nur von unten zu sehen (die Übersichtskamera schaut hindurch): Träger und Schwarzlichtröhren.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

#include "schwarzlicht.gdshaderinc"

varying vec2 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float soft = clamp(length(fwidth(spot)), 0.01, 0.6);
	vec3 color = vec3(0.012, 0.01, 0.035);
	vec2 beam = abs(fract(spot / 6.0) - 0.5) * 6.0;
	color += vec3(0.035, 0.03, 0.08) * max(line_at(beam.x, 0.22, soft), line_at(beam.y, 0.12, soft));
	// Röhren in zwei Reihen, einzelne flackern
	vec2 cell = floor(vec2(spot.x / 6.0, spot.y / 4.0));
	vec2 at = (fract(vec2(spot.x / 6.0, spot.y / 4.0)) - 0.5) * vec2(6.0, 4.0);
	float pick = hash1(cell);
	float on = pick > 0.93 ? step(0.3, fract(sin(floor(TIME * 9.0) * 12.9 + pick * 50.0) * 437.5)) : 1.0;
	float tube = (1.0 - smoothstep(0.05, 0.05 + soft, abs(at.x))) * (1.0 - smoothstep(1.3, 1.3 + soft, abs(at.y)));
	float halo = exp(-length(vec2(at.x, max(0.0, abs(at.y) - 1.2))) * 1.7);
	color += (vec3(0.95, 0.6, 1.9) * tube + vec3(0.2, 0.06, 0.5) * halo) * on;
	ALBEDO = color;
}
