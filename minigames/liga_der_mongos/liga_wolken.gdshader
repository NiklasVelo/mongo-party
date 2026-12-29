// Wolkenmeer unter der schwebenden Arena: links von der Sonne golden, rechts vom Mond blau. Zieht langsam.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

varying vec2 at;

float hash(vec2 p) {
	p = fract(p * vec2(123.34, 345.45));
	p += dot(p, p + 34.345);
	return fract(p.x * p.y);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	vec2 p = at * 0.075 + vec2(TIME * 0.02, TIME * 0.007);
	float warp = noise(p * 0.8);
	float n = noise(p + warp) * 0.6 + noise(p * 2.3 - warp) * 0.28 + noise(p * 5.0) * 0.12;
	float moon = smoothstep(-32.0, 32.0, at.x);
	vec3 deep = mix(vec3(0.5, 0.3, 0.42), vec3(0.1, 0.12, 0.33), moon);
	vec3 body = mix(vec3(0.93, 0.62, 0.48), vec3(0.27, 0.33, 0.62), moon);
	vec3 crest = mix(vec3(1.0, 0.88, 0.68), vec3(0.58, 0.72, 0.93), moon);
	// Drei Stufen mit fester Kante, wie die übrigen Low-Poly-Flächen
	vec3 col = mix(deep, body, smoothstep(0.38, 0.44, n));
	col = mix(col, crest, smoothstep(0.58, 0.63, n));
	ALBEDO = pow(col, vec3(2.1));
}
