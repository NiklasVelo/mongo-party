// Pinguine am Rand (polarnacht.gd): watscheln leicht, bei cheer hüpfen sie und schlagen mit den Flügeln.
shader_type spatial;
render_mode fog_disabled;

uniform float cheer = 0.1;

varying vec3 paint;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * TAU;
	float beat = TIME * mix(1.6, 9.0, cheer) + phase;
	float wing = step(0.34, abs(VERTEX.x)) * step(0.3, VERTEX.y) * step(VERTEX.y, 0.85);
	VERTEX.x += wing * sign(VERTEX.x) * (0.05 + 0.16 * cheer) * (0.5 + 0.5 * sin(beat * 2.0)) * (0.85 - VERTEX.y) * 2.0;
	VERTEX.x += sin(beat * 0.5) * 0.06 * VERTEX.y;
	VERTEX.y += abs(sin(beat * 0.5)) * 0.42 * cheer * cheer;
	paint = COLOR.rgb;
	if (paint.r > 0.98 && paint.g < 0.02) { // Schal
		float pick = INSTANCE_CUSTOM.y * 4.0;
		paint = pick < 1.0 ? vec3(0.9, 0.2, 0.22) : pick < 2.0 ? vec3(0.95, 0.7, 0.15) : pick < 3.0 ? vec3(0.2, 0.65, 0.9) : vec3(0.35, 0.75, 0.4);
	}
}

void fragment() {
	ALBEDO = pow(paint, vec3(2.2));
	ROUGHNESS = 0.8;
}
