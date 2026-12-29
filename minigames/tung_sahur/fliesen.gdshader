// Fliesen des Nachtbahnhofs: oben Schachbrett des Bahnsteigs mit Randplatten und eingelegtem Stern in der Mitte, an
// senkrechten Flächen glasierte Kacheln mit dunklem Sockel und Zierband. Feuchte Stellen spiegeln die Lampen.
shader_type spatial;

uniform vec4 light_tile : source_color = vec4(0.5, 0.55, 0.56, 1.0);
uniform vec4 dark_tile : source_color = vec4(0.27, 0.35, 0.39, 1.0);
uniform vec4 edge_tile : source_color = vec4(0.4, 0.43, 0.46, 1.0);
uniform vec4 wall_tile : source_color = vec4(0.6, 0.62, 0.56, 1.0);
uniform vec4 band_tile : source_color = vec4(0.1, 0.3, 0.31, 1.0);
uniform vec4 brass : source_color = vec4(0.8, 0.58, 0.24, 1.0);
uniform float half_z = 6.0;
uniform float base_y = -1.1;

varying vec3 world;
varying vec3 facing;

float hash(vec2 p) {
	p = fract(p * vec2(0.1031, 0.1137));
	p += dot(p, p.yx + 33.33);
	return fract((p.x + p.y) * p.x * 7.13);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = abs(normalize(facing));
	bool top = n.y > 0.6;
	vec2 p = top ? world.xz : (n.x > n.z ? world.zy : world.xy);
	float soft = clamp(length(fwidth(p)), 0.003, 0.3);
	float near = 1.0 - smoothstep(0.03, 0.12, soft);
	vec2 size;
	vec3 paint;
	vec2 cell;
	float wet = 0.0;
	if (top) {
		float rim = step(half_z - 1.6, abs(p.y));
		size = mix(vec2(1.0), vec2(2.0, 0.8), rim);
		cell = floor(p / size);
		paint = mix(mod(cell.x + cell.y, 2.0) < 0.5 ? light_tile.rgb : dark_tile.rgb, edge_tile.rgb, rim);
		paint *= 0.86 + 0.24 * hash(cell + 3.0);
		// Stern aus Messing und Kreide in der Mitte der Halle
		float r = length(p);
		if (r < 3.3) {
			float a = atan(p.y, p.x);
			float k = abs(fract(a / TAU * 8.0) - 0.5) * 2.0;
			float star = step(r, mix(1.15, 2.75, pow(k, 2.2)));
			paint = mix(band_tile.rgb * 0.8, light_tile.rgb * 1.35, star * step(0.5, fract(a / TAU * 8.0)) + star * 0.25);
			paint = mix(paint, brass.rgb, step(abs(r - 3.12), 0.1) + step(r, 0.42));
			size = vec2(40.0);
		}
		wet = smoothstep(0.52, 0.7, noise(p * 0.33 + 4.0) * 0.75 + noise(p * 1.3) * 0.25);
	} else {
		size = vec2(0.62, 0.31);
		vec2 q = p;
		q.x += mod(floor(q.y / size.y), 2.0) * size.x * 0.5;
		cell = floor(q / size);
		p = q;
		float h = world.y - base_y;
		paint = wall_tile.rgb * (0.84 + 0.26 * hash(cell));
		float sockel = 1.0 - step(1.55, h);
		float band = step(3.72, h) * (1.0 - step(4.34, h));
		paint = mix(paint, band_tile.rgb * (0.8 + 0.45 * hash(cell + 9.0)), max(sockel, band));
		float line = step(abs(h - 1.62), 0.05) + step(abs(h - 3.66), 0.05) + step(abs(h - 4.4), 0.05);
		paint = mix(paint, brass.rgb, min(line, 1.0));
		// Ruß und Wasserläufer von oben und unten
		paint *= 0.72 + 0.28 * smoothstep(0.0, 1.2, h);
		paint *= 0.86 + 0.14 * noise(vec2(world.x + world.z, 0.0) * 1.9 + vec2(0.0, h * 0.25));
	}
	vec2 f = abs(fract(p / size) - 0.5) * size;
	vec2 gap = size * 0.5 - f;
	float seam = min(gap.x, gap.y);
	paint *= mix(1.0, 0.5, (1.0 - smoothstep(0.008, 0.018 + soft, seam)) * near);
	paint *= 1.0 + 0.16 * near * (smoothstep(0.02, 0.03, seam) - smoothstep(0.045, 0.06, seam));
	paint *= 0.9 + 0.2 * noise(p * 3.1) * near + 0.1 * (1.0 - near);
	ALBEDO = mix(paint, paint * 0.62, wet);
	ROUGHNESS = mix(top ? 0.66 : 0.45, 0.3, wet);
	SPECULAR = mix(0.35, 0.5, wet);
}
