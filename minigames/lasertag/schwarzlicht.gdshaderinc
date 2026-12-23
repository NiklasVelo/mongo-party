// Gemeinsames für die Schwarzlicht-Shader von Lasertag: Zufall, Formen und die Neonfarbe je Viertel der Arena
// (dieselbe Einteilung und dieselben Farben wie NEON in laser_map.gd).
float hash1(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise2(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash1(i), hash1(i + vec2(1, 0)), f.x), mix(hash1(i + vec2(0, 1)), hash1(i + vec2(1, 1)), f.x), f.y);
}

vec3 zone_color(vec2 p) {
	if (p.x < 0.0) {
		return p.y < 0.0 ? vec3(0.05, 0.75, 0.95) : vec3(0.3, 0.95, 0.18);
	}
	return p.y < 0.0 ? vec3(1.0, 0.14, 0.62) : vec3(1.0, 0.42, 0.05);
}

float line_at(float d, float half_width, float soft) {
	return 1.0 - smoothstep(half_width, half_width + soft, abs(d));
}

vec2 turned(vec2 p, float a) {
	return vec2(cos(a) * p.x - sin(a) * p.y, sin(a) * p.x + cos(a) * p.y);
}

// Zufällige Leuchtform um den Ursprung, etwa 1 groß
float glow_shape(vec2 p, float pick, float soft) {
	float r = length(p);
	if (pick < 0.17) { // Ringplanet
		float ring = line_at(length(turned(p, 0.5) * vec2(0.62, 2.1)) - 0.52, 0.04, soft);
		return max(line_at(r - 0.34, 0.035, soft), ring);
	}
	if (pick < 0.34) { // Zickzack
		return line_at(p.y - (abs(fract(p.x * 1.6) - 0.5) - 0.25) * 0.8, 0.055, soft) * step(abs(p.x), 0.8);
	}
	if (pick < 0.5) { // Dreieck
		float a = max(abs(p.x) * 0.866 + p.y * 0.5, -p.y);
		return max(line_at(a - 0.42, 0.04, soft), line_at(a - 0.22, 0.03, soft));
	}
	if (pick < 0.66) { // Stern
		float a = atan(p.x, p.y);
		float s = r * (1.0 + 0.42 * cos(a * 5.0));
		return line_at(s - 0.46, 0.045, soft);
	}
	if (pick < 0.83) { // Spirale
		float a = atan(p.y, p.x) / TAU;
		return line_at(fract(r * 3.2 - a) - 0.5, 0.13, soft * 2.0) * (1.0 - smoothstep(0.58, 0.64, r));
	}
	// Blitz
	vec2 q = turned(p, -0.25);
	float bolt = max(line_at(q.x - 0.14 + q.y * 0.3, 0.07, soft) * step(0.0, q.y) * step(q.y, 0.7), line_at(q.x + 0.14 + q.y * 0.3, 0.07, soft) * step(-0.7, q.y) * step(q.y, 0.0));
	return max(bolt, line_at(q.y, 0.05, soft) * step(abs(q.x), 0.2));
}
