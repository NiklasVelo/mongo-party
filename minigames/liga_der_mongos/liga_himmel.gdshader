// Himmel der Liga der Mongos: links Abendrot mit Sonne, rechts Nacht mit Mond und Sternen. Zu sehen ist er nur, wenn die Kamera
// flach schaut (Siegerbild, Menübild). Ohne TIME, damit Godot die Spiegelung nicht in jedem Bild neu rechnet.
shader_type sky;

float hash(vec3 p) {
	p = fract(p * vec3(123.34, 345.45, 211.17));
	p += dot(p, p.yzx + 34.345);
	return fract((p.x + p.y) * p.z);
}

void sky() {
	vec3 d = normalize(EYEDIR);
	float moon = smoothstep(-0.55, 0.55, d.x);
	float up = clamp(d.y, 0.0, 1.0);
	vec3 low = mix(vec3(1.0, 0.68, 0.42), vec3(0.36, 0.4, 0.72), moon);
	vec3 high = mix(vec3(0.42, 0.3, 0.55), vec3(0.06, 0.07, 0.24), moon);
	vec3 col = mix(low, high, pow(up, 0.55));
	col = mix(col, mix(vec3(0.8, 0.5, 0.42), vec3(0.2, 0.23, 0.48), moon), smoothstep(0.0, -0.3, d.y)); // Dunst unter dem Horizont
	vec3 sun_at = normalize(vec3(-0.62, 0.2, -0.75));
	vec3 moon_at = normalize(vec3(0.62, 0.26, -0.75));
	float sun = distance(d, sun_at);
	col = mix(col, vec3(1.25, 1.05, 0.62), smoothstep(0.125, 0.12, sun));
	col += vec3(0.5, 0.28, 0.1) * smoothstep(0.6, 0.1, sun);
	float disc = smoothstep(0.105, 0.1, distance(d, moon_at));
	disc *= smoothstep(0.085, 0.09, distance(d, normalize(moon_at + vec3(0.055, 0.03, 0.0))));
	col = mix(col, vec3(0.95, 1.12, 1.25), disc);
	vec3 cell = floor(d * 60.0);
	float star = step(0.985, hash(cell)) * smoothstep(0.35, 0.05, length(fract(d * 60.0) - 0.5));
	col += vec3(0.9, 0.95, 1.0) * star * moon * smoothstep(0.05, 0.3, d.y);
	COLOR = pow(col, vec3(2.1));
}
