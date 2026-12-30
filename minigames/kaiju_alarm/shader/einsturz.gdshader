shader_type spatial;
// Staubwolken und fliegende Brocken beim Einsturz (MultiMesh). ages: Sekunden seit Beginn je Einsturz-Platz, negativ = ruht.
// Die Instanz steht an der Startstelle, ihr +x zeigt nach außen.
// Staub:   INSTANCE_CUSTOM = Weg nach außen, Steighöhe, Größe, Platz + Verzögerung (0..0.9)
// Brocken: INSTANCE_CUSTOM = Tempo nach außen, Tempo nach oben, Größe, Platz + Verzögerung; COLOR = Farbe
uniform vec4 ages = vec4(-1.0);
uniform bool chunks = false;
varying vec3 tint;

void vertex() {
	int slot = int(INSTANCE_CUSTOM.w);
	float delay = fract(INSTANCE_CUSTOM.w);
	float age = ages[slot] - delay * (chunks ? 0.7 : 1.1);
	float size = 0.0;
	vec3 way = vec3(0.0);
	tint = COLOR.rgb;
	if (age > 0.0) {
		if (chunks) {
			const float G = 13.0;
			float up = INSTANCE_CUSTOM.y;
			float land = (up + sqrt(up * up + 2.0 * G * max(MODEL_MATRIX[3].y, 0.0))) / G;
			float t = min(age, land);
			way = vec3(INSTANCE_CUSTOM.x * t, up * t - 0.5 * G * t * t, 0.0);
			float turn = t * (3.0 + 5.0 * delay);
			mat2 roll = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn)));
			VERTEX.xy = roll * VERTEX.xy;
			NORMAL.xy = roll * NORMAL.xy;
			size = INSTANCE_CUSTOM.z * (1.0 - smoothstep(2.4, 3.0, age));
		} else {
			float t = age / 1.7;
			way = vec3(INSTANCE_CUSTOM.x * (1.0 - exp(-3.5 * t)), INSTANCE_CUSTOM.y * (1.0 - exp(-2.0 * t)), 0.0);
			size = INSTANCE_CUSTOM.z * (0.45 + 0.55 * smoothstep(0.0, 0.25, t)) * (1.0 - smoothstep(0.35, 1.0, t));
		}
	}
	VERTEX = VERTEX * size + way;
}

void fragment() {
	ALBEDO = pow(tint, vec3(2.2)); // Farben kommen wie im Editor (sRGB)
	if (!chunks) { // weiche Wolken statt Felsbrocken
		EMISSION = ALBEDO * vec3(0.5, 0.46, 0.44);
		ALBEDO *= 0.55;
	}
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
