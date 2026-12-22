shader_type canvas_item;
// Leuchtender Balken (Ladebalken, Punktebalken im Zwischenstand): Farbverlauf, wandernde Schrägstreifen,
// Lichtreflex oben und ein heller Kopf am rechten Ende.

uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.25, 1.0);
uniform vec2 rect_size = vec2(300.0, 14.0);
uniform float radius = 7.0;
uniform float strength = 1.0;
uniform float speed = 40.0;

void fragment() {
	vec2 px = UV * rect_size;
	vec2 q = abs(px - rect_size * 0.5) - rect_size * 0.5 + radius;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - radius;
	float inside = 1.0 - smoothstep(-1.0, 0.5, d);
	vec3 col = mix(tint.rgb * 0.55, tint.rgb, UV.x);
	float stripe = smoothstep(0.35, 0.5, abs(fract((px.x + px.y - TIME * speed) / 34.0) - 0.5));
	col += tint.rgb * stripe * 0.22 * strength;
	col += vec3(1.0) * smoothstep(0.55, 0.1, UV.y) * 0.16 * strength;
	float head = exp(-(rect_size.x - px.x) / 10.0);
	col += vec3(1.0) * head * (0.45 + 0.2 * sin(TIME * 6.0)) * strength;
	COLOR = vec4(col, inside * tint.a);
}
