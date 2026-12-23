// Wolkenmeer unter der Startrampe: zwei ziehende Lagen, Kanten im Abendlicht, zum Rand in den Dunst.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform vec3 light : source_color = vec3(1.0, 0.82, 0.7);
uniform vec3 shade : source_color = vec3(0.45, 0.42, 0.68);
uniform vec3 haze : source_color = vec3(1.0, 0.76, 0.62);
uniform float reach = 420.0;

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float cloud(vec2 p) {
	return noise(p) * 0.55 + noise(p * 2.3 + 7.0) * 0.3 + noise(p * 5.1 - 3.0) * 0.15;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz * 0.022 + TIME * vec2(0.012, 0.005);
	float a = cloud(p);
	float b = cloud(p + vec2(0.09, 0.07)); // versetzt = Licht von der Seite
	float lit = smoothstep(-0.06, 0.09, a - b);
	vec3 col = mix(shade, light, smoothstep(0.3, 0.68, a) * 0.65 + lit * 0.35);
	ALBEDO = mix(col, haze, smoothstep(0.45, 1.0, length(world.xz) / reach));
}
