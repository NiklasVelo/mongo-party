// Platten in Plattform-Fallen. layer: 0 Emaille mit Messingrand und Zahnrad, 1 Gartenstein mit Moos, 2 Kristall.
// heat 0..1 = ausgelöst: glühende Risse und heller Rand.
shader_type spatial;

uniform vec3 tint : source_color = vec3(0.4, 0.6, 0.85);
uniform int layer = 0;
uniform float heat = 0.0;
uniform float seed = 0.0;

varying vec3 local;
varying vec3 face;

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
	local = VERTEX;
	face = NORMAL;
}

void fragment() {
	vec2 p = local.xz;
	bool top = face.y > 0.5;
	float edge = max(abs(p.x), abs(p.y));
	vec3 col = tint;
	vec3 glow = vec3(0.0);
	float rough = 0.8;
	float metal = 0.0;
	if (layer == 0) {
		vec3 brass = vec3(0.86, 0.62, 0.24);
		if (top) {
			float r = length(p);
			float teeth = 0.55 + 0.06 * step(0.0, sin(atan(p.y, p.x) * 10.0));
			float gear = step(r, teeth) * step(0.36, r) + step(r, 0.13);
			float rivet = step(length(abs(p) - 0.8), 0.055);
			float trim = max(max(step(0.9, edge), rivet), gear * 0.75);
			col = mix(tint * (0.94 + 0.12 * noise(p * 3.0 + seed)), brass, trim);
			metal = 0.35 * trim;
			rough = mix(0.35, 0.45, trim);
		} else {
			col = mix(tint * 0.55, brass, step(0.12, local.y) + step(local.y, -0.18));
		}
	} else if (layer == 1) {
		float n = noise(p * 2.4 + seed * 9.0) * 0.65 + noise(p * 7.0 + seed) * 0.35;
		vec3 stone = mix(vec3(0.6, 0.62, 0.56), tint, 0.35);
		if (top) {
			float joint = min(abs(p.x + 0.25 * step(0.0, p.y)), abs(p.y));
			stone *= mix(0.6, 1.0, smoothstep(0.015, 0.04, joint));
			col = mix(stone, tint * (0.75 + 0.45 * n), smoothstep(0.42, 0.5, n + 0.22 * edge));
			vec2 g = p * 4.0 + seed * 3.0;
			float h = hash(floor(g));
			float bloom = step(0.93, h) * step(length(fract(g) - 0.5), 0.2);
			col = mix(col, mix(vec3(1.0, 0.95, 0.8), vec3(1.0, 0.6, 0.75), step(0.965, h)), bloom);
		} else {
			float hang = 0.05 + 0.16 * noise(vec2((p.x + p.y) * 5.0, seed));
			col = mix(stone * 0.7, tint * 0.8, step(0.25 - hang, local.y));
		}
	} else {
		// Kristall: Facetten mit eigener Helligkeit, innen ein ruhiges Pulsieren
		vec2 q = top ? p * 1.6 : vec2(p.x + p.y, local.y * 2.0) * 1.6;
		vec2 cell = floor(q);
		float diagonal = step(fract(q.x), fract(q.y));
		float facet = hash(cell + diagonal * 7.0 + seed);
		col = tint * (0.7 + 0.55 * facet);
		float seam = min(abs(fract(q.x) - fract(q.y)), min(fract(q.x), fract(q.y)));
		glow = tint * (0.18 + 0.14 * sin(TIME * 1.4 + seed * 20.0)) + tint * step(seam, 0.025) * 0.5;
		rough = 0.25;
	}
	if (heat > 0.001) {
		float crack = abs(noise(p * 2.6 + seed * 5.0) - 0.5) + abs(noise(p * 6.0 - seed) - 0.5) * 0.35;
		float line = smoothstep(0.1 * heat, 0.03 * heat, crack);
		vec3 ember = vec3(1.0, 0.27, 0.04);
		col = mix(col, ember * 0.75, min(1.0, heat * 1.5));
		metal = 0.0;
		glow = mix(glow, ember * 0.15, heat) + vec3(1.0, 0.7, 0.15) * line * 0.9;
	}
	ALBEDO = col;
	EMISSION = glow;
	ROUGHNESS = rough;
	METALLIC = metal;
}
