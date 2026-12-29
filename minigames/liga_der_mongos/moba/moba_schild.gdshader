// Schutzhülle (Kuppel über dem Kern, Schild einer Figur, Schutzkuppel): am Rand hell, in der Mitte fast durchsichtig,
// mit wanderndem Wabenmuster. hit blitzt auf, open löst sie von oben nach unten auf.
shader_type spatial;
render_mode unshaded, blend_mix, cull_back, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.5, 0.85, 1.0);
uniform float strength = 1.0;
uniform float hit = 0.0;
uniform float open = 0.0;
uniform float cells = 9.0;

varying vec3 spot;

float honeycomb(vec2 p) {
	const vec2 s = vec2(1.0, 1.732);
	vec4 h = vec4(mod(p, s) - s * 0.5, mod(p - s * 0.5, s) - s * 0.5);
	vec2 g = abs(dot(h.xy, h.xy) < dot(h.zw, h.zw) ? h.xy : h.zw);
	return 0.5 - max(dot(g, vec2(0.5, 0.866)), g.x);
}

void vertex() {
	spot = normalize(VERTEX);
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.2);
	vec2 uv = vec2(atan(spot.z, spot.x) / PI, spot.y) * cells;
	float line = smoothstep(0.07, 0.02, honeycomb(uv + vec2(TIME * 0.12, 0.0)));
	float sweep = smoothstep(0.18, 0.0, abs(fract(TIME * 0.22) * 2.6 - 1.3 - spot.y));
	float alpha = 0.03 + rim * 0.5 + line * (0.05 + 0.28 * sweep) + hit * 0.4;
	float gone = smoothstep(1.0 - open * 2.2, 1.12 - open * 2.2, spot.y);
	ALBEDO = tint * (1.0 + rim * 0.7 + hit * 1.2) + vec3(line * sweep * 0.3);
	ALPHA = clamp(alpha * strength * (1.0 - gone), 0.0, 0.92);
}
