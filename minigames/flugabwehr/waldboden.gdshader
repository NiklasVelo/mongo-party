// Waldboden im Tiergarten: Laub, Erde, Moos, Asche und ein sandiger Fußweg (Verlauf wie path_z in tiergarten.gd).
shader_type spatial;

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

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float broad = noise(p * 0.07);
	float mid = noise(p * 0.6);
	vec3 col = mix(vec3(0.15, 0.125, 0.095), vec3(0.23, 0.19, 0.135), mid);
	col = mix(col, vec3(0.13, 0.17, 0.075), smoothstep(0.48, 0.72, broad) * 0.85);
	col = mix(col, vec3(0.075, 0.07, 0.068), smoothstep(0.6, 0.8, noise(p * 0.09 + 20.0)) * 0.8);
	// Einzelne Blätter, zwei gedrehte Lagen
	float seen = 1.0 - smoothstep(0.03, 0.14, fwidth(p.x) + fwidth(p.y));
	for (int i = 0; i < 2; i++) {
		float a = 0.6 + float(i) * 1.1;
		vec2 g = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * p * (4.5 + float(i) * 1.7);
		vec2 cell = floor(g);
		float h = hash(cell + float(i) * 17.0);
		vec2 f = fract(g) - 0.5 + (vec2(h, hash(cell + 5.0)) - 0.5) * 0.4;
		float leaf = 1.0 - smoothstep(0.8, 1.0, length(f / vec2(0.36, 0.17)));
		vec3 tone = mix(vec3(0.3, 0.2, 0.1), vec3(0.2, 0.13, 0.075), hash(cell + 9.0));
		col = mix(col, tone * (0.8 + 0.5 * h), leaf * step(0.42, h) * seen);
	}
	float path = abs(p.y - (190.0 + 22.0 * sin(p.x * 0.02))) + (mid - 0.5) * 1.2;
	col = mix(col, vec3(0.36, 0.31, 0.24) * (0.8 + 0.35 * noise(p * 3.0)), 1.0 - smoothstep(1.7, 2.6, path));
	ALBEDO = col * 1.25;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
