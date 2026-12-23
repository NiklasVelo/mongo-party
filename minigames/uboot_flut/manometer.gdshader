// Zifferblatt eines Druckmessers auf einem Quadrat (rund ausgeschnitten). value 0..3 = Zeiger, unter 0 = beschlagen
// (von hier aus nicht abzulesen). Leuchtet von selbst, damit man es auch im Alarmlicht liest.
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float value = -1.0;

float sector(float a, float from, float to) {
	return smoothstep(from - 0.01, from + 0.01, a) * smoothstep(to + 0.01, to - 0.01, a);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	p.y = -p.y;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	// a: 0 links unten bis 1 rechts unten, im Uhrzeigersinn über oben
	float a = (atan(p.x, p.y) + 2.3) / 4.6;
	vec3 col = vec3(0.93, 0.9, 0.8);
	float band = step(0.62, r) * step(r, 0.82);
	col = mix(col, vec3(0.25, 0.7, 0.35), band * sector(a, 0.0, 0.25));
	col = mix(col, vec3(0.95, 0.8, 0.15), band * sector(a, 0.25, 0.5));
	col = mix(col, vec3(0.98, 0.5, 0.08), band * sector(a, 0.5, 0.75));
	col = mix(col, vec3(0.9, 0.12, 0.1), band * sector(a, 0.75, 1.0));
	float tick = step(abs(fract(a * 4.0 + 0.5) - 0.5), 0.03) * step(0.5, r) * step(r, 0.82) * step(-0.01, a) * step(a, 1.01);
	col = mix(col, vec3(0.1), tick);
	float shown = step(-0.5, value);
	float angle = ((clamp(value, 0.0, 3.0) + 0.5) / 4.0) * 4.6 - 2.3;
	vec2 dir = vec2(sin(angle), cos(angle));
	float along = dot(p, dir);
	float across = abs(dot(p, vec2(dir.y, -dir.x)));
	float needle = step(across, 0.07 * (1.0 - along * 0.9)) * step(-0.2, along) * step(along, 0.78);
	col = mix(col, vec3(0.08, 0.06, 0.08), max(needle, step(r, 0.13)) * shown);
	col = mix(col * vec3(0.4, 0.45, 0.5), col, mix(0.3, 1.0, shown));
	col = mix(col, vec3(0.62, 0.44, 0.16), step(0.88, r));
	ALBEDO = col * 0.95;
}
