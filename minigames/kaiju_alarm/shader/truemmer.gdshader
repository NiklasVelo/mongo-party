shader_type spatial;
// Bruchstellen, Schutt und fliegende Brocken (MultiMesh). Alpha der Eckfarbe: 1 = in der Hausfarbe (INSTANCE_CUSTOM.rgb)
// einfärben, 0.5 = Farbe wie sie ist, 0 = Glut.
varying vec3 house;

void vertex() {
	house = INSTANCE_CUSTOM.rgb;
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}

void fragment() {
	vec3 tint = COLOR.rgb;
	if (COLOR.a > 0.75) {
		tint *= house;
	}
	ALBEDO = to_linear(tint);
	ROUGHNESS = 0.95;
	if (COLOR.a < 0.25) {
		EMISSION = ALBEDO * (1.9 + 0.5 * sin(TIME * 2.1 + house.r * 40.0));
	}
}
