// Flammen (kind 0), Rauchsäule (kind 1) und heller Schwelrauch (kind 2) auf einer Fläche, die sich um die Hochachse zur Kamera dreht.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform int kind = 0;
uniform float seed = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	return noise(p) * 0.5 + noise(p * 2.1 + 3.7) * 0.3 + noise(p * 4.3 - 1.9) * 0.2;
}

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to = INV_VIEW_MATRIX[3].xyz - at;
	vec3 fwd = normalize(vec3(to.x, 0.0, to.z) + vec3(0.0001));
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	mat4 turned = mat4(vec4(side * length(MODEL_MATRIX[0].xyz), 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0),
			vec4(fwd, 0.0), MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = VIEW_MATRIX * turned;
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = 1.0 - UV.y;
	if (kind == 0) {
		float n = fbm(vec2(x * 2.4 + seed, y * 2.6 - TIME * 1.7));
		float body = 1.0 - abs(x) * (1.0 + 1.5 * y) - y * 0.85 + (n - 0.5) * 1.3;
		float a = smoothstep(0.12, 0.4, body);
		ALBEDO = mix(vec3(0.9, 0.14, 0.02), vec3(1.0, 0.72, 0.25), smoothstep(0.35, 0.95, body)) * 2.2;
		ALPHA = a * smoothstep(0.0, 0.06, y) * smoothstep(1.0, 0.7, y);
	} else if (kind == 2) {
		float sway = y * y * 0.4 + sin(y * 4.0 + seed - TIME * 0.2) * 0.1 * y;
		float wide = mix(0.08, 0.5, y);
		float n = fbm(vec2(x * 2.6 + seed, y * 4.5 - TIME * 0.22));
		float body = 1.0 - abs(x + 0.2 - sway) / wide + (n - 0.5) * 1.6;
		ALBEDO = mix(vec3(0.1, 0.09, 0.09), vec3(0.24, 0.22, 0.22), n);
		ALPHA = smoothstep(0.0, 0.9, body) * 0.62 * smoothstep(0.0, 0.08, y) * smoothstep(1.0, 0.25, y);
	} else {
		float lean = y * y * 0.35 + sin(y * 5.0 + seed + TIME * 0.12) * 0.07 * y;
		float wide = mix(0.12, 0.6, pow(y, 0.7));
		float n = fbm(vec2(x * 3.0 + seed, y * 6.0 - TIME * 0.16));
		float body = 1.0 - abs(x + 0.18 - lean) / wide + (n - 0.5) * 1.5;
		vec3 col = mix(vec3(0.045, 0.04, 0.045), vec3(0.12, 0.1, 0.1), n);
		col += vec3(0.75, 0.24, 0.06) * exp(-y * 9.0) * (0.4 + n);
		ALBEDO = col;
		ALPHA = smoothstep(0.1, 0.75, body) * 0.82 * smoothstep(0.0, 0.03, y) * smoothstep(1.0, 0.45, y);
	}
}
