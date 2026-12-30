shader_type spatial;
// Rauchsäule (MultiMesh): Jede Wolke steigt von ihrer Stelle auf, wächst und löst sich auf, alles auf der Grafikkarte.
// INSTANCE_CUSTOM: Anfang im Kreislauf 0..1, Steighöhe, Größe, Helligkeit.
varying float tone;

void vertex() {
	float phase = INSTANCE_CUSTOM.x;
	float age = fract(TIME * 0.17 + phase);
	float size = INSTANCE_CUSTOM.z * (0.35 + 0.85 * age) * smoothstep(0.0, 0.1, age) * (1.0 - smoothstep(0.7, 1.0, age));
	float turn = phase * 40.0 + age * 1.5;
	VERTEX.xz = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * VERTEX.xz;
	NORMAL.xz = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * NORMAL.xz;
	VERTEX = VERTEX * size + vec3(sin(phase * 31.0) * 0.5 + 3.2 * age * age, INSTANCE_CUSTOM.y * age, cos(phase * 23.0) * 0.5 + 1.4 * age * age);
	tone = INSTANCE_CUSTOM.w + 0.16 * age;
}

void fragment() {
	// Ein Teil der Helligkeit ohne Licht: weiche Wolken statt Felsbrocken
	ALBEDO = vec3(tone) * vec3(0.6, 0.56, 0.55);
	EMISSION = vec3(tone) * vec3(0.42, 0.38, 0.38);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
