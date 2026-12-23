// Nordlicht: senkrechte Schleier, die langsam über das Band ziehen. UV.y = 0 unten, 1 oben.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 low : source_color = vec3(0.2, 0.9, 0.5);
uniform vec3 high : source_color = vec3(0.5, 0.3, 0.9);
uniform float shift = 0.0;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

float noise(float x) {
	float i = floor(x);
	float f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(hash(i), hash(i + 1.0), f);
}

void fragment() {
	float x = UV.x * 14.0 + shift;
	float wave = noise(x * 0.6 + TIME * 0.07) * 0.6 + noise(x * 1.7 - TIME * 0.11) * 0.4;
	float rays = noise(x * 9.0 + TIME * 0.35) * 0.5 + noise(x * 23.0 - TIME * 0.5) * 0.5;
	float foot = 0.08 + 0.2 * noise(x * 0.9 + TIME * 0.05);
	float rise = smoothstep(foot - 0.06, foot + 0.05, UV.y);
	float fade = pow(1.0 - UV.y, 1.6);
	float ends = smoothstep(0.0, 0.15, UV.x) * smoothstep(1.0, 0.85, UV.x);
	float power = rise * fade * ends * smoothstep(0.3, 0.75, wave) * (0.55 + 0.6 * rays);
	ALBEDO = mix(low, high, smoothstep(0.1, 0.65, UV.y)) * power * 0.95;
}
