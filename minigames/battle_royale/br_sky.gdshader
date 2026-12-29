// Himmel über Mongo Royale: später Nachmittag, warme Sonne, große Wolkentürme am Horizont. Nicht im Spiegelungs-Durchgang:
// die Wolken. Ohne TIME, sonst rechnet Godot die Spiegelung in jedem Bild neu.
shader_type sky;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

float puff(vec2 p) {
	return texture(noise_tex, p).r * 0.62 + texture(noise_tex, p * 2.7).r * 0.27 + texture(noise_tex, p * 7.0).r * 0.11;
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float up = max(d.y, 0.0);
	vec3 low = vec3(0.93, 0.7, 0.47);
	vec3 mid = vec3(0.34, 0.6, 0.83);
	vec3 high = vec3(0.075, 0.24, 0.58);
	vec3 col = mix(low, mid, smoothstep(0.0, 0.17, up));
	col = mix(col, high, smoothstep(0.12, 0.75, up));
	col = mix(col, vec3(0.42, 0.55, 0.66), smoothstep(0.0, -0.12, d.y));
	if (LIGHT0_ENABLED) {
		float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
		col += vec3(1.0, 0.72, 0.4) * (pow(s, 40.0) * 0.3 + pow(s, 6.0) * 0.12);
		col = mix(col, vec3(4.0, 3.3, 2.2), smoothstep(0.9989, 0.9993, s));
		if (d.y > 0.0 && !AT_CUBEMAP_PASS) {
			// Türme am Horizont
			float angle = atan(d.z, d.x) / TAU;
			vec2 at = vec2(angle * 3.0, up * 1.5);
			float body = puff(at);
			float height = 0.16 + 0.2 * texture(noise_tex, vec2(angle * 2.0, 0.17)).r;
			float tower = smoothstep(0.47, 0.5, body + (height - up) * 0.9 - 0.06) * smoothstep(0.0, 0.03, up);
			float lit = smoothstep(-0.02, 0.09, body - puff(at + vec2(0.012, 0.035)));
			vec3 cloud = mix(vec3(0.56, 0.58, 0.72), vec3(1.0, 0.9, 0.76), lit);
			col = mix(col, mix(cloud, low, smoothstep(0.1, 0.0, up) * 0.6), tower * 0.92);
			// Schleier weiter oben
			vec2 uv = d.xz / (d.y + 0.3) * vec2(0.055, 0.1);
			float veil = smoothstep(0.52, 0.78, texture(noise_tex, uv).r * 0.75 + texture(noise_tex, uv * 3.1).r * 0.25) * smoothstep(0.2, 0.5, up);
			col = mix(col, vec3(0.96, 0.95, 0.95), veil * 0.45);
		}
	}
	COLOR = col;
}
