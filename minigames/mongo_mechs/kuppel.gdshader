shader_type spatial;
// Energiekuppel der Mongo-Mechs: Wabenmuster, heller Rand, Wellen von unten nach oben.
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled;

uniform vec3 tint : source_color = vec3(0.3, 0.8, 1.0);

float hex_edge(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 0.8660254)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
	vec2 q = abs(dot(h.xy, h.xy) < dot(h.zw, h.zw) ? h.xy : h.zw);
	return 0.5 - max(dot(q, s * 0.5), q.x);
}

void fragment() {
	float rim = pow(1.0 - abs(dot(NORMAL, VIEW)), 2.5);
	float edge = smoothstep(0.07, 0.0, hex_edge(UV * vec2(22.0, 13.0)));
	float wave = pow(0.5 + 0.5 * sin(UV.y * 16.0 + TIME * 6.0), 4.0);
	ALBEDO = tint * (rim * 1.1 + edge * (0.16 + 0.35 * wave) + 0.05);
}
