// See aus marmorierter Farbe tief unter der Arena: langsam verzogene Schlieren in Pastell, damit er sich von den
// kräftigen Spielerfarben auf dem Feld absetzt.
shader_type spatial;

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
	at = VERTEX.xz;
}

void fragment() {
	vec2 p = at * 0.045;
	vec2 warp = vec2(noise(p * 1.6 + TIME * 0.05), noise(p * 1.6 + 7.3 - TIME * 0.04));
	warp += 0.5 * vec2(noise(p * 3.7 + warp * 2.0), noise(p * 3.7 - warp * 2.0 + 3.1));
	float band = noise(p * 1.2 + warp * 2.6) * 5.0 + noise(p * 5.0 + warp * 4.0) * 0.35;
	float step_at = fract(band);
	int pick = int(floor(band));
	vec3 a = vec3(0.85, 0.5, 0.66);
	vec3 b = vec3(0.92, 0.72, 0.5);
	vec3 c = vec3(0.5, 0.74, 0.72);
	vec3 d = vec3(0.5, 0.62, 0.88);
	vec3 e = vec3(0.68, 0.55, 0.86);
	vec3 col = pick == 0 ? a : pick == 1 ? b : pick == 2 ? c : pick == 3 ? d : e;
	col *= 0.78 + 0.22 * smoothstep(0.0, 0.1, step_at) * smoothstep(1.0, 0.9, step_at);
	col = mix(col, vec3(0.96), smoothstep(0.93, 0.99, step_at) * 0.6);
	col = mix(col, vec3(0.62, 0.5, 0.72), smoothstep(60.0, 128.0, length(at)));
	ALBEDO = pow(col, vec3(2.2)) * 0.8;
	ROUGHNESS = 0.35;
	SPECULAR = 0.4;
}
