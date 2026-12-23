// Genietete Stahlplatten im U-Boot: Schweißnähte, Nieten, abgeplatzter Lack, unten Rost und eine alte Wasserlinie.
shader_type spatial;

uniform vec4 color : source_color = vec4(0.42, 0.46, 0.5, 1.0);

varying vec3 world;
varying vec3 facing;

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
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = abs(normalize(facing));
	vec2 p = n.y > 0.6 ? world.xz : (n.x > n.z ? world.zy : world.xy);
	float soft = clamp(length(fwidth(p)), 0.004, 0.2);
	vec2 size = vec2(1.6, 1.125);
	vec2 cell = floor(p / size);
	vec2 f = (fract(p / size) - 0.5) * size;
	vec2 edge = size * 0.5 - abs(f);
	float seam = min(edge.x, edge.y);
	vec3 paint = color.rgb * (0.9 + 0.2 * hash(cell));
	paint *= 0.92 + 0.16 * noise(p * 5.0);
	paint *= mix(0.45, 1.0, smoothstep(0.0, 0.02 + soft, seam));
	paint *= 1.0 + 0.25 * (smoothstep(0.02, 0.03 + soft, seam) - smoothstep(0.05, 0.07 + soft, seam));
	// Nieten entlang der Nähte
	vec2 along = fract(p / 0.2) - 0.5;
	float rivet_x = length(vec2(edge.x - 0.11, along.y * 0.2));
	float rivet_y = length(vec2(along.x * 0.2, edge.y - 0.11));
	float rivet = min(rivet_x, rivet_y);
	float head = 1.0 - smoothstep(0.026, 0.03 + soft, rivet);
	paint = mix(paint, color.rgb * 1.35, head * (1.0 - smoothstep(0.03, 0.09, soft)));
	paint *= 1.0 - 0.3 * (1.0 - smoothstep(0.03, 0.05, rivet)) * (1.0 - head);
	// Rost unten und an den Nähten
	float wall = 1.0 - step(0.6, n.y);
	float rust = smoothstep(0.7, 0.88, noise(p * 1.7) * 0.6 + noise(p * 6.0) * 0.35 + wall * 0.26 * (1.0 - smoothstep(0.0, 1.3, world.y)));
	paint = mix(paint, mix(vec3(0.42, 0.19, 0.09), vec3(0.62, 0.32, 0.14), noise(p * 11.0)), rust * 0.6);
	paint = mix(paint, vec3(0.75, 0.8, 0.74), wall * 0.22 * (1.0 - smoothstep(0.02, 0.05, abs(world.y - 1.55 - noise(vec2(p.x * 1.2, 0.0)) * 0.12))));
	ALBEDO = paint;
	METALLIC = 0.25 * (1.0 - rust);
	ROUGHNESS = mix(0.5, 0.9, rust);
	SPECULAR = 0.5;
}
