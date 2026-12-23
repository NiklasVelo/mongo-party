// Sonar-Welle auf einer Fläche, die das Spiel jedes Bild größer zieht: scharfe Front, bei der eigenen Welle (trail) dazu ein
// Schleier dahinter mit feinen Strahlen. Fremde Wellen sind nur die Front, sonst sähe man an ihnen mehr als nur die Welle.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.35, 1.0, 0.75);
uniform float power = 1.0;
uniform float trail = 0.0;

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float front = smoothstep(0.982, 0.987, r) * (1.0 - smoothstep(0.996, 1.0, r));
	float veil = pow(r, 16.0) * step(r, 0.99);
	float ray = 0.65 + 0.35 * step(0.5, fract(atan(p.y, p.x) * 90.0 / 6.2832));
	ALBEDO = tint * (front * 1.5 + veil * ray * 0.32 * trail) * power;
}
