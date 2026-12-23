// Sand im Sandkasten: Rechenspuren, feine Körnung, dunkle feuchte Stellen und ein paar helle Kiesel.
shader_type spatial;

varying vec2 spot;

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
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

void fragment() {
	float big = noise(spot * 0.22);
	float bend = noise(spot * 0.16 + 9.0) * 5.0;
	float rake = sin((spot.y + bend + sin(spot.x * 0.35) * 0.8) * 9.0);
	vec3 color = mix(vec3(0.8, 0.61, 0.36), vec3(0.89, 0.72, 0.46), big);
	color *= 1.0 + 0.05 * rake;
	color = mix(color, vec3(0.66, 0.48, 0.28), smoothstep(0.66, 0.85, noise(spot * 0.3 + 40.0)) * 0.55);
	color *= 0.95 + 0.1 * noise(spot * 14.0);
	vec2 cell = floor(spot * 1.3);
	vec2 at = vec2(hash(cell), hash(cell + 7.0)) * 0.6 + 0.2;
	float stone = 1.0 - smoothstep(0.035, 0.05, length(fract(spot * 1.3) - at));
	color = mix(color, vec3(0.98, 0.94, 0.86), stone * step(0.72, hash(cell + 3.0)));
	ALBEDO = color;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
