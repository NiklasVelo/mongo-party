// Fischschwarm (U-Boot im Dunkeln): Jeder Fisch zieht seinen Kreis um einen Felsen, gerechnet auf der Grafikkarte. Beleuchtet,
// also nur im Scheinwerfer zu sehen. INSTANCE_CUSTOM: Radius, Startwinkel, Tempo, Größe.
shader_type spatial;
render_mode shadows_disabled;

varying vec3 tone;

void vertex() {
	float a = INSTANCE_CUSTOM.y * TAU + TIME * INSTANCE_CUSTOM.z / INSTANCE_CUSTOM.x;
	float wag = sin(TIME * 9.0 + INSTANCE_CUSTOM.y * 40.0) * 0.35 * clamp(VERTEX.z + 0.1, 0.0, 1.0);
	vec3 p = VERTEX * INSTANCE_CUSTOM.w + vec3(wag * INSTANCE_CUSTOM.w, 0.0, 0.0);
	float c = cos(a);
	float s = sin(a);
	// Bug (-z) zeigt entlang des Kreises
	vec3 turned = vec3(p.x * c - p.z * s, p.y, p.x * s + p.z * c);
	VERTEX = turned + vec3(c, 0.0, s) * INSTANCE_CUSTOM.x + vec3(0.0, sin(TIME * 0.8 + INSTANCE_CUSTOM.y * 20.0) * 0.15, 0.0);
	NORMAL = vec3(NORMAL.x * c - NORMAL.z * s, NORMAL.y, NORMAL.x * s + NORMAL.z * c);
	tone = pow(COLOR.rgb, vec3(2.2));
}

void fragment() {
	ALBEDO = tone;
	ROUGHNESS = 0.4;
}
