// Leuchtender Strudel tief unter den Platten: Spiralarme, die sich zur Mitte drehen, außen weich ausgeblendet.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, shadows_disabled, cull_disabled;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float turn = -TIME * 0.35 + 1.6 / (r + 0.18);
	mat2 spin = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
	vec2 q = spin * p;
	float cloud = noise(q * 5.0) * 0.6 + noise(q * 11.0) * 0.4;
	float arm = 0.5 + 0.5 * sin(atan(q.y, q.x) * 4.0 + cloud * 3.0);
	vec3 col = mix(vec3(0.07, 0.05, 0.22), vec3(0.32, 0.2, 0.68), arm * (0.4 + 0.6 * cloud));
	col = mix(col, vec3(0.3, 0.8, 0.95), smoothstep(0.62, 0.9, arm * cloud * 1.5) * 0.8);
	col += vec3(1.0, 0.85, 0.6) * exp(-r * r * 40.0) * 0.6;
	vec2 g = q * 26.0;
	col += vec3(1.0) * step(0.965, hash(floor(g))) * step(length(fract(g) - 0.5), 0.17) * 0.8;
	ALBEDO = col;
	ALPHA = smoothstep(1.0, 0.55, r);
}
