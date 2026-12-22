// Stoff, Haut und Leder der Läuferinnen: zwei Helligkeitsstufen mit harter Schattenkante.
// gloss > 0 = harter Glanzpunkt (Lackstiefel, Metall).
shader_type spatial;
render_mode cull_disabled;

uniform vec3 tint : source_color = vec3(1.0);
uniform vec3 shade : source_color = vec3(0.6, 0.5, 0.7);
uniform float gloss = 0.0;

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	float rim = smoothstep(0.7, 0.74, 1.0 - abs(dot(NORMAL, VIEW)));
	EMISSION = tint * rim * 0.12;
}

void light() {
	float lit = smoothstep(0.12, 0.16, dot(NORMAL, LIGHT) * min(ATTENUATION, 1.0));
	DIFFUSE_LIGHT += mix(shade * 0.35, vec3(1.0), lit) * LIGHT_COLOR / PI;
	float spot = smoothstep(0.93, 0.95, dot(NORMAL, normalize(LIGHT + VIEW)));
	SPECULAR_LIGHT += spot * gloss * lit * LIGHT_COLOR / PI;
}
