// Ziegelwand im Comedy-Keller: versetzte Steine mit Fugen, von zwei Neonschildern und Bodenstrahlern angeleuchtet.
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform vec4 left_color : source_color = vec4(1.0, 0.25, 0.6, 1.0);
uniform vec4 right_color : source_color = vec4(0.2, 0.8, 1.0, 1.0);
uniform vec2 left_at = vec2(-7.5, 1.7);
uniform vec2 right_at = vec2(7.5, 1.7);
uniform float boost = 0.0;

varying vec2 spot;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void vertex() {
	spot = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xy;
}

void fragment() {
	vec2 brick = vec2(spot.x / 0.62, spot.y / 0.24);
	brick.x += 0.5 * mod(floor(brick.y), 2.0);
	vec2 cell = floor(brick);
	vec2 f = fract(brick);
	float gap = min(min(f.x, 1.0 - f.x) * 0.62, min(f.y, 1.0 - f.y) * 0.24);
	float stone = smoothstep(0.012, 0.03, gap);
	float tone = hash(cell);
	vec3 color = mix(vec3(0.42, 0.15, 0.13), vec3(0.62, 0.27, 0.19), tone);
	color = mix(color, vec3(0.3, 0.13, 0.2), step(0.86, hash(cell + 9.0)));
	color *= 0.85 + 0.3 * smoothstep(0.0, 0.5, f.y); // Oberkante heller
	color = mix(vec3(0.16, 0.08, 0.1), color, stone);
	vec3 light = vec3(0.3, 0.22, 0.34);
	float up = 0.5 + 0.5 * cos(spot.x * TAU / 3.7); // Strahler am Boden
	light += vec3(1.0, 0.6, 0.28) * pow(up, 3.0) * exp(-max(spot.y, 0.0) * 0.75) * (1.1 + boost);
	float flicker = 0.93 + 0.07 * sin(TIME * 23.0) * step(0.8, sin(TIME * 1.7));
	light += left_color.rgb * exp(-length(spot - left_at) * 0.75) * 1.9 * flicker;
	light += right_color.rgb * exp(-length(spot - right_at) * 0.75) * 1.9;
	ALBEDO = color * light;
}
