shader_type spatial;
// Flammenzungen (MultiMesh, Netz 1 m hoch), wiegen sich auf der Grafikkarte. INSTANCE_CUSTOM.x: Versatz.
render_mode unshaded, shadows_disabled;
varying float tip;

void vertex() {
	float phase = INSTANCE_CUSTOM.x * 6.28;
	float speed = 6.0 + 4.0 * fract(INSTANCE_CUSTOM.x * 7.3);
	tip = VERTEX.y;
	VERTEX.y *= 0.8 + 0.3 * sin(TIME * speed + phase);
	VERTEX.x += 0.22 * tip * tip * sin(TIME * speed * 0.8 + phase * 2.0 - tip * 2.0);
	VERTEX.z += 0.22 * tip * tip * cos(TIME * speed * 0.7 + phase - tip * 2.0);
}

void fragment() {
	ALBEDO = mix(vec3(2.6, 1.5, 0.3), vec3(1.9, 0.32, 0.04), smoothstep(0.1, 0.8, tip));
}
