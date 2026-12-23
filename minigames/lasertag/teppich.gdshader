// Spielhallen-Teppich unter Schwarzlicht: dunkler Grund mit leuchtenden Kringeln, Planeten und Konfetti; am Raster
// der Zellen laufen Lichtpunkte entlang.
shader_type spatial;

#include "schwarzlicht.gdshaderinc"

uniform float cell_size = 6.0;
uniform float half_size = 36.0;

varying vec2 spot;

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	vec3 zone = zone_color(spot);
	float soft = clamp(length(fwidth(spot)) * 1.5, 0.01, 0.35);
	float far_fade = 1.0 - smoothstep(0.08, 0.35, soft);
	vec3 color = mix(vec3(0.035, 0.03, 0.09), vec3(0.06, 0.04, 0.14), noise2(spot * 0.6));
	color *= 0.85 + 0.3 * noise2(spot * 26.0);
	vec3 light = vec3(0.0);
	for (int layer = 0; layer < 2; layer++) {
		float k = layer == 0 ? 0.62 : 1.45;
		vec2 q = spot * k + float(layer) * 13.7;
		vec2 cell = floor(q);
		vec2 at = (fract(q) - 0.5) * 1.5;
		float a = hash1(cell + 2.0) * TAU;
		float shape = glow_shape(turned(at, a), hash1(cell + 7.0), soft * k * 1.5) * step(layer == 0 ? 0.35 : 0.62, hash1(cell + 9.0));
		vec3 tint = mix(zone, mix(vec3(0.55, 0.2, 1.0), zone.gbr, step(0.5, hash1(cell + 4.0))), step(0.45, hash1(cell + 5.0)));
		light += tint * shape * (layer == 0 ? 0.3 : 0.2) * far_fade;
	}
	light += zone * 0.02;
	// Rasterlinien mit wandernden Punkten
	vec2 g = (spot + half_size) / cell_size;
	vec2 d = abs(fract(g + 0.5) - 0.5) * cell_size;
	float line = max(line_at(d.x, 0.03, soft), line_at(d.y, 0.03, soft));
	float run_x = pow(0.5 + 0.5 * cos((spot.x * 0.5 - TIME * 1.2 + floor(g.y + 0.5) * 1.7)), 24.0) * line_at(d.y, 0.05, soft);
	float run_z = pow(0.5 + 0.5 * cos((spot.y * 0.5 - TIME * 1.2 + floor(g.x + 0.5) * 2.3)), 24.0) * line_at(d.x, 0.05, soft);
	light += vec3(0.3, 0.2, 0.8) * line * 0.5 + zone * (run_x + run_z) * 1.3;
	ALBEDO = color;
	EMISSION = light;
	ROUGHNESS = 0.9;
}
