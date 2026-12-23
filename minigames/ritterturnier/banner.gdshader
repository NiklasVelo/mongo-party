// Fahnen und Banner: alle in einem Mesh, wehen am freien Ende (UV.x = 0 am Mast, 1 außen; UV.y = Phase).
shader_type spatial;
render_mode cull_disabled;

void vertex() {
	float wave = sin(TIME * 4.2 - UV.x * 5.0 + UV.y * 6.28) + 0.4 * sin(TIME * 7.1 - UV.x * 9.0 + UV.y * 11.0);
	VERTEX += NORMAL * wave * 0.16 * UV.x * COLOR.a;
	VERTEX.y -= UV.x * UV.x * 0.12 * COLOR.a;
}

void fragment() {
	float shade = 0.86 + 0.2 * sin(TIME * 4.2 - UV.x * 5.0 + UV.y * 6.28 + 1.2) * UV.x;
	ALBEDO = COLOR.rgb * shade;
	ROUGHNESS = 0.85;
	BACKLIGHT = COLOR.rgb * 0.25;
}
