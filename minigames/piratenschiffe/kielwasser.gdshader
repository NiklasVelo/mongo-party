// Kielwasser hinter dem Schiff und Bugwelle an den Seiten. UV.y = 0 am Bug, 1 am Ende; speed 0..1.
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, shadows_disabled, depth_draw_never;

uniform float speed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void fragment() {
	float side = abs(UV.x - 0.5) * 2.0;
	float arm = mix(0.1, 0.92, pow(UV.y, 0.75)); // die beiden Arme laufen auseinander
	float n = noise(vec2(UV.x * 16.0, UV.y * 26.0 - TIME * 2.4));
	float arms = 1.0 - smoothstep(0.0, 0.13, abs(side - arm + (n - 0.5) * 0.12));
	float middle = (1.0 - smoothstep(0.1, 0.34, side)) * smoothstep(0.34, 0.42, UV.y) * smoothstep(0.35, 0.7, n);
	float fade = (1.0 - smoothstep(0.45, 1.0, UV.y)) * smoothstep(0.0, 0.05, UV.y);
	ALBEDO = vec3(0.93, 0.98, 1.0);
	ALPHA = clamp((arms * 0.75 + middle * 0.65) * fade, 0.0, 0.85) * smoothstep(0.05, 0.6, speed);
}
