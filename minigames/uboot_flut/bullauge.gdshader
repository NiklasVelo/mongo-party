// Blick durchs Bullauge: Licht von oben, Blasen und ab und zu ein Fisch. pick = andere Zeiten je Fenster.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform float pick = 0.0;

float hash(float p) {
	return fract(sin(p * 91.7) * 43758.5);
}

void fragment() {
	vec2 p = (UV * 2.0 - 1.0) * vec2(1.0, -1.0);
	if (length(p) > 1.0) {
		discard;
	}
	float t = TIME + pick * 13.0;
	vec3 color = mix(vec3(0.0, 0.12, 0.3), vec3(0.1, 0.6, 0.85), smoothstep(-1.0, 1.0, p.y));
	float ray = sin(p.x * 5.0 - p.y * 2.0 + sin(t * 0.4) * 2.0) * sin(p.x * 9.0 - p.y * 3.4 + t * 0.5);
	color += vec3(0.25, 0.45, 0.4) * smoothstep(0.2, 1.0, ray) * smoothstep(-0.9, 0.9, p.y) * 0.5;
	for (int i = 0; i < 6; i++) {
		float k = float(i);
		vec2 at = vec2(hash(k + pick) * 1.6 - 0.8 + sin(t * 2.0 + k) * 0.05, fract(hash(k * 3.0 + pick) + t * (0.12 + 0.05 * k)) * 2.6 - 1.3);
		float d = length(p - at);
		float size = 0.05 + 0.05 * hash(k + 7.0);
		color += vec3(0.6, 0.85, 0.9) * (smoothstep(size, size * 0.85, d) - 0.75 * smoothstep(size * 0.8, size * 0.6, d));
	}
	// Fisch schwimmt vorbei
	float lap = floor(t / 9.0);
	float way = hash(lap + pick) > 0.5 ? 1.0 : -1.0;
	vec2 fish = p - vec2(way * (fract(t / 9.0) * 5.0 - 2.5), (hash(lap + 2.0) - 0.5) * 0.7 + sin(t * 1.5) * 0.06);
	fish.x *= way;
	float body = length(fish * vec2(1.0, 1.9)) - 0.34;
	vec2 tail = fish + vec2(0.42, sin(t * 9.0) * 0.05);
	float fin = max(abs(tail.y) - 0.24 * clamp(-tail.x * 3.0 + 0.45, 0.0, 1.0), abs(tail.x) - 0.14);
	vec3 scales = mix(vec3(1.0, 0.55, 0.15), vec3(1.0, 0.85, 0.35), hash(lap + 5.0)) * (0.75 + 0.35 * smoothstep(-0.2, 0.2, fish.y));
	color = mix(color, scales, 1.0 - smoothstep(-0.02, 0.02, min(body, fin)));
	color = mix(color, vec3(0.02, 0.05, 0.1), 1.0 - smoothstep(0.04, 0.06, length(fish - vec2(0.2, 0.05))));
	ALBEDO = color * 1.25;
}
