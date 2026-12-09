shader_type spatial;
// Drehender Propeller als Scheibe: zwei verwischte Blätter, die sich mit "phase" drehen,
// dazu ein schwacher Schleier über die ganze Kreisfläche.
render_mode unshaded, cull_disabled, depth_draw_never;

uniform float phase = 0.0;
// 0 = steht fast, 1 = Vollgas (mehr Verwischen)
uniform float blur = 1.0;
uniform vec4 blade_color : source_color = vec4(0.18, 0.12, 0.08, 1.0);

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r > 1.0) {
		discard;
	}
	float a = atan(p.y, p.x) - phase;
	// Zwei Blätter; je mehr Verwischen, desto breiter und blasser
	float sharpness = mix(24.0, 3.0, blur);
	float blades = pow(0.5 + 0.5 * cos(2.0 * a), sharpness);
	float veil = mix(0.0, 0.06, blur);
	float alpha = max(blades * mix(0.9, 0.28, blur), veil);
	alpha *= smoothstep(1.0, 0.9, r);
	// Spitzen etwas heller (Lack)
	vec3 color = mix(blade_color.rgb, vec3(0.85, 0.8, 0.6), smoothstep(0.85, 0.95, r) * 0.7);
	ALBEDO = color;
	ALPHA = alpha;
}
