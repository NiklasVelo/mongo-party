// Treibsand tief unter der letzten Ebene: ein Trichter, dessen Sandbahnen sich langsam zur Mitte drehen.
shader_type spatial;
render_mode cull_disabled;

uniform vec3 light_sand : source_color = vec3(0.86, 0.62, 0.36);
uniform vec3 dark_sand : source_color = vec3(0.42, 0.24, 0.2);
uniform float radius = 40.0;

varying vec2 spot;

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
	spot = VERTEX.xz;
	float r = length(VERTEX.xz) / radius;
	VERTEX.y -= 4.0 * exp(-r * r * 14.0);
}

void fragment() {
	float r = length(spot);
	float turn = TIME * 0.12 + 14.0 / (r + 5.0);
	vec2 q = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * spot;
	float flow = noise(q * 0.22) * 4.0;
	float arm = 0.5 + 0.5 * sin(atan(q.y, q.x) * 5.0 + r * 0.55 + TIME * 0.5 + flow);
	float grain = hash(floor(q * 9.0));
	vec3 col = mix(dark_sand, light_sand, 0.25 + 0.6 * arm + 0.1 * (grain - 0.5));
	col *= mix(0.35, 1.0, smoothstep(0.0, radius * 0.35, r));
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
