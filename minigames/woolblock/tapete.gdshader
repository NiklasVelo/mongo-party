// Wand des Nähzimmers: Streifentapete mit kleinen Kreuzstichen, unten Holzvertäfelung.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 paper : source_color = vec3(0.96, 0.84, 0.72);
uniform vec3 stripe : source_color = vec3(0.93, 0.73, 0.66);
uniform vec3 wood : source_color = vec3(0.55, 0.35, 0.24);
uniform vec2 size = vec2(200.0, 90.0);

void fragment() {
	vec2 p = UV * size;
	vec3 col = mix(paper, stripe, step(0.5, fract(p.x / 12.0)));
	vec2 g = vec2(fract(p.x / 6.0) - 0.5, fract(p.y / 6.0) - 0.5);
	float cross_stitch = step(abs(abs(g.x) - abs(g.y)), 0.035) * step(max(abs(g.x), abs(g.y)), 0.16);
	col = mix(col, vec3(0.78, 0.4, 0.42), cross_stitch * 0.75);
	float up = (1.0 - UV.y) * size.y;
	vec3 panel = wood * mix(0.8, 1.0, step(0.04, fract(p.x / 9.0)));
	col = mix(col, panel, step(up, 24.0));
	col = mix(col, wood * 1.35, step(abs(up - 24.0), 1.0));
	ALBEDO = col;
	ROUGHNESS = 0.95;
	EMISSION = col * 0.22;
}
