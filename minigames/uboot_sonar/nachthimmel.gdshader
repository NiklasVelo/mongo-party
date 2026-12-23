// Himmel überm Nachtmeer (U-Boot im Dunkeln, Schlussbild): Verlauf, funkelnde Sterne, großer Mond und Wolkenbänder.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform vec2 moon_at = vec2(13.0, 15.0); // Meter, von der Mitte und über dem Horizont
uniform vec2 extent = vec2(420.0, 170.0);
uniform float below = 10.0;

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
	vec2 p = vec2((UV.x - 0.5) * extent.x, (1.0 - UV.y) * extent.y - below);
	float up = clamp(p.y / 45.0, 0.0, 1.0);
	vec3 color = mix(vec3(0.03, 0.05, 0.15), vec3(0.002, 0.004, 0.022), smoothstep(0.0, 0.8, up));
	color += vec3(0.1, 0.03, 0.08) * exp(-up * 9.0);
	vec2 cell = p / 3.0;
	vec2 id = floor(cell);
	float pick = hash(id);
	vec2 off = vec2(hash(id + 3.0), hash(id + 9.0)) * 0.6 + 0.2;
	float star = smoothstep(0.12, 0.0, length(fract(cell) - off)) * step(0.6, pick);
	color += vec3(0.9, 0.95, 1.0) * star * (0.6 + 0.4 * sin(TIME * (1.0 + pick * 3.0) + pick * 50.0)) * smoothstep(0.05, 0.25, up);
	float d = length(p - moon_at);
	float disc = 1.0 - smoothstep(6.0, 6.2, d);
	float spots = smoothstep(0.45, 0.75, noise((p - moon_at) * 0.42 + 4.0));
	color = mix(color, vec3(1.25, 1.1, 0.72) * (1.0 - 0.22 * spots), disc);
	color += vec3(0.16, 0.15, 0.12) * exp(-max(d - 6.0, 0.0) * 0.16) * (1.0 - disc);
	float cloud = noise(vec2(p.x * 0.05 + TIME * 0.03, p.y * 0.3)) * noise(vec2(p.x * 0.12 - TIME * 0.04, p.y * 0.55));
	color = mix(color, vec3(0.04, 0.05, 0.13) + 0.14 * exp(-d * 0.08), smoothstep(0.3, 0.6, cloud) * 0.75 * smoothstep(0.7, 0.2, up));
	ALBEDO = color;
}
