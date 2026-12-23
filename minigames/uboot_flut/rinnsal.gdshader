// Wasser, das an einer Wand herunterläuft. flow 0..1 = wie viel (0 = nichts zu sehen).
shader_type spatial;
render_mode blend_mix, cull_disabled, depth_draw_never;

uniform float flow = 0.0;

float hash(float x) {
	return fract(sin(x * 127.1) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i.x + i.y * 57.0), hash(i.x + 1.0 + i.y * 57.0), f.x),
			mix(hash(i.x + i.y * 57.0 + 57.0), hash(i.x + i.y * 57.0 + 58.0), f.x), f.y);
}

void fragment() {
	float x = UV.x * 34.0 + (noise(vec2(UV.x * 16.0, UV.y * 4.0)) - 0.5) * 1.3;
	float lane = floor(x);
	float middle = abs(fract(x) - 0.5);
	float width = 0.12 + 0.2 * hash(lane + 3.0);
	float body = smoothstep(width, width * 0.4, middle) * step(1.0 - flow, hash(lane + 9.0) * 0.6 + 0.001);
	float run = noise(vec2(x * 3.0, UV.y * 7.0 - TIME * (3.0 + 2.0 * hash(lane))));
	ALBEDO = mix(vec3(0.35, 0.7, 0.85), vec3(0.9, 0.98, 1.0), run);
	EMISSION = vec3(0.12, 0.25, 0.3) * run;
	ROUGHNESS = 0.1;
	ALPHA = body * (0.2 + 0.6 * run) * smoothstep(1.0, 0.9, UV.y) * step(0.001, flow);
}
