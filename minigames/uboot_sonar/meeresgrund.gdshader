// Meeresgrund (U-Boot im Dunkeln): dunkler Sand mit Rippeln, nur im Scheinwerfer zu sehen. Die eigene Sonar-Welle tastet
// ihn ab: Wo sie eben war, leuchten Tiefenlinien kurz auf (scan_age = Sekunden seit dem Ping, aus bei < 0).
shader_type spatial;

uniform vec3 sand : source_color = vec3(0.4, 0.38, 0.32);
uniform vec3 tint : source_color = vec3(0.35, 1.0, 0.75);
uniform vec2 scan_at = vec2(0.0);
uniform float scan_age = -1.0;
uniform float scan_speed = 30.0;
uniform float scan_range = 46.0;
uniform float arena = 40.0;

varying vec2 at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float big = noise(at * 0.13) * 0.65 + noise(at * 0.31 + 7.0) * 0.35;
	// Rippel: verbogene Streifen, dazu grobe Körner
	float wave = at.x * 2.6 + at.y * 1.1 + noise(at * 0.35) * 7.0;
	float ripple = sin(wave);
	vec3 bend = normalize(vec3(-cos(wave) * 0.3, 1.0, -cos(wave) * 0.13));
	NORMAL = normalize((VIEW_MATRIX * vec4(bend, 0.0)).xyz);
	float grain = noise(at * 9.0);
	ALBEDO = sand * (0.62 + 0.3 * big + 0.1 * ripple + 0.14 * grain);
	ROUGHNESS = 0.95;
	SPECULAR = 0.2;
	float far = distance(at, scan_at);
	float since = scan_age - far / scan_speed;
	if (scan_age >= 0.0 && since > 0.0 && far < scan_range && length(at) < arena) {
		float depth = big * 9.0;
		float soft = fwidth(depth) * 1.2 + 0.03;
		float line = 1.0 - smoothstep(0.03, 0.03 + soft, abs(fract(depth) - 0.5));
		float ring = 1.0 - smoothstep(0.05, 0.12, abs(fract(far / 10.0 + 0.5) - 0.5) * 10.0);
		float glow = exp(-since * 1.5) * (0.05 + 0.5 * line + 0.25 * ring) + exp(-since * 16.0) * 0.5;
		EMISSION = tint * glow * (1.0 - 0.6 * far / scan_range);
	}
}
