// Lichtkegel eines Scheinwerfers (show_stage.gd), nach minigames/lampenfieber/lichtkegel.gdshader: weich zum Rand
// und nach unten auslaufend.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.85, 0.55);
uniform float power = 0.3;

void fragment() {
	float facing = pow(abs(dot(normalize(NORMAL), normalize(VIEW))), 2.2);
	float fade = smoothstep(1.0, 0.15, UV.y * 2.0) + 0.12;
	ALBEDO = tint * facing * fade * power;
}
