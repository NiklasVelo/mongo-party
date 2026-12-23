// Bildschirm in der Kommandozentrale: Sonar mit umlaufendem Strahl (mode 0) oder Wellenlinien (mode 1).
shader_type spatial;
render_mode unshaded, fog_disabled;

uniform int mode = 0;
uniform vec4 tint : source_color = vec4(0.25, 1.0, 0.5, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float light = 0.05;
	if (mode == 0) {
		float r = length(p);
		float a = atan(p.y, p.x) / TAU;
		float sweep = fract(a - TIME * 0.3);
		light += (1.0 - smoothstep(0.92, 0.96, r)) * (0.06 + 0.7 * pow(1.0 - sweep, 6.0));
		light += (1.0 - smoothstep(0.015, 0.04, abs(fract(r * 3.0) - 0.5) / 3.0)) * 0.25 * step(r, 0.96);
		for (int i = 0; i < 4; i++) {
			vec2 at = vec2(sin(float(i) * 2.4 + TIME * 0.05), cos(float(i) * 3.7)) * 0.62;
			float back = fract(atan(at.y, at.x) / TAU - TIME * 0.3);
			light += (1.0 - smoothstep(0.05, 0.09, length(p - at))) * pow(1.0 - back, 3.0) * 1.6;
		}
	} else {
		for (int i = 0; i < 3; i++) {
			float y = float(i) * 0.6 - 0.6 + sin(p.x * (5.0 + float(i) * 3.0) + TIME * (2.0 + float(i))) * 0.18;
			light += (1.0 - smoothstep(0.02, 0.07, abs(p.y - y))) * 0.9;
		}
	}
	light *= 0.85 + 0.15 * sin(UV.y * 160.0);
	ALBEDO = tint.rgb * light * 1.5;
}
