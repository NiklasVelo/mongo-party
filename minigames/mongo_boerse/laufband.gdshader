// Leuchtband am Tresen: Pfeile und Balken aus Leuchtpunkten ziehen vorbei. trend: -1 fällt (rot, Pfeile nach unten),
// 1 steigt (grün, Pfeile nach oben).
shader_type spatial;
render_mode unshaded;

uniform float trend = 0.0;

float hash(float n) {
	return fract(sin(n * 127.1) * 43758.5453);
}

void fragment() {
	vec2 dots = vec2(336.0, 10.0);
	vec2 cell = floor(UV * dots);
	vec2 f = fract(UV * dots) - 0.5;
	float x = cell.x + floor(TIME * 22.0);
	float y = 9.0 - cell.y;
	float block = floor(x / 28.0);
	float inside = mod(x, 28.0);
	float on = 0.0;
	if (inside < 9.0) { // Pfeil
		float way = trend < -0.15 ? 9.0 - y : y;
		float middle = abs(inside - 4.0);
		on = step(middle, 8.0 - way) * step(4.0, way) * step(way, 8.0);
		on = max(on, step(middle, 1.0) * step(1.0, way) * step(way, 4.0));
	} else if (inside > 11.0 && inside < 26.0) { // kleine Säulen
		float bar = floor((inside - 12.0) / 3.0);
		on = step(mod(inside - 12.0, 3.0), 1.0) * step(1.0, y) * step(y, 2.0 + floor(hash(block * 5.0 + bar) * 7.0));
	}
	vec3 up = vec3(0.25, 1.0, 0.45);
	vec3 down = vec3(1.0, 0.3, 0.25);
	vec3 calm = vec3(1.0, 0.76, 0.3);
	vec3 tint = trend > 0.0 ? mix(calm, up, min(1.0, trend)) : mix(calm, down, min(1.0, -trend));
	float dot_shape = smoothstep(0.46, 0.32, length(f));
	ALBEDO = vec3(0.02, 0.02, 0.05) + tint * dot_shape * (on * 1.6 + 0.05);
}
