// Energiewand der Arena: fast durchsichtig, unten und an den Waben heller, leuchtet auf, wo der Ball nahe ist.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.4, 0.7, 1.0);
uniform vec3 ball = vec3(0.0, -100.0, 0.0);
uniform float height = 12.5;

varying vec3 world;

float hex_edge(vec2 p) {
	const vec2 s = vec2(1.0, 1.7320508);
	vec4 c = floor(vec4(p, p - vec2(0.5, 0.8660254)) / s.xyxy) + 0.5;
	vec4 h = vec4(p - c.xy * s, p - (c.zw + 0.5) * s);
	vec2 q = abs(dot(h.xy, h.xy) < dot(h.zw, h.zw) ? h.xy : h.zw);
	return 0.5 - max(dot(q, s * 0.5), q.x);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = vec2(world.x + world.z, world.y) * 0.5;
	float edge = smoothstep(0.05, 0.0, hex_edge(p));
	float low = 1.0 - clamp(world.y / height, 0.0, 1.0);
	float top = smoothstep(height - 0.35, height - 0.1, world.y);
	float near = smoothstep(9.0, 1.5, distance(world, ball));
	ALBEDO = tint * (0.03 + 0.07 * low * low + edge * (0.05 + 0.1 * low + 0.9 * near) + near * 0.16 + top * 0.8);
}
