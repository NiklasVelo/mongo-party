// Heiße Kartoffel: knubblige Schale, die mit heat (0..1) in glühenden Rissen aufplatzt. blink = Takt der Lunte.
shader_type spatial;

uniform float heat = 0.0;
uniform float blink = 0.0;

varying vec3 at;

float hash(vec3 p) {
	return fract(sin(dot(p, vec3(127.1, 311.7, 74.7))) * 43758.5453);
}

float noise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float low = mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y);
	float high = mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y);
	return mix(low, high, f.z);
}

void vertex() {
	at = VERTEX;
	VERTEX += NORMAL * (noise(VERTEX * 6.0) - 0.5) * 0.09;
}

void fragment() {
	float spots = noise(at * 22.0);
	vec3 skin = mix(vec3(0.62, 0.4, 0.2), vec3(0.86, 0.64, 0.36), noise(at * 7.0));
	skin = mix(skin, vec3(0.34, 0.2, 0.1), smoothstep(0.72, 0.8, spots)); // Augen der Kartoffel
	skin = mix(skin, vec3(0.2, 0.08, 0.05), heat * 0.65); // verkohlt
	float crack = 1.0 - smoothstep(0.0, 0.05 + heat * 0.1, abs(noise(at * 8.0 + 3.0) - 0.5));
	float glow = crack * smoothstep(0.02, 0.35, heat + 0.08) + heat * 0.25;
	ALBEDO = skin;
	ROUGHNESS = 0.85;
	EMISSION = mix(vec3(1.0, 0.28, 0.04), vec3(1.0, 0.75, 0.25), crack * heat) * glow * mix(1.0, 3.2, heat) * mix(0.5, 1.0, blink);
}
