// Orgelpfeifen am Bühnenende (Klavier-Hero): goldenes Metall. level je Taste (von außen nach innen, gespiegelt) lässt die
// Pfeifen von unten her aufleuchten, wenn das Stück eine Note auf dieser Taste hat.
shader_type spatial;
render_mode shadows_disabled;

uniform vec3 lane_colors[4] : source_color;
uniform vec4 level = vec4(0.0);
uniform float foot = 1.3;
uniform float half_width = 8.6;

varying vec3 place;

void vertex() {
	place = VERTEX;
}

void fragment() {
	int band = clamp(int(abs(place.x) / half_width * 4.0), 0, 3);
	band = 3 - band;
	float height = place.y - foot;
	vec3 normal = normalize(NORMAL);
	float shine = pow(max(0.0, dot(normal, normalize(vec3(-0.45, 0.15, 0.9)))), 5.0);
	vec3 metal = pow(COLOR.rgb, vec3(2.2));
	ALBEDO = metal * 0.8;
	ROUGHNESS = 0.4;
	float lit = level[band];
	float glow = (1.0 - smoothstep(lit * 5.5 - 1.2, lit * 5.5, height)) * lit;
	EMISSION = metal * (0.16 + 0.5 * shine) + lane_colors[band] * glow * (0.35 + 0.75 * shine);
}
