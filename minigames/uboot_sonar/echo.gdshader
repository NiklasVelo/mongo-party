// Sonar-Echo (U-Boot im Dunkeln): Höhenlinien, Rand und ein schwacher Grundton in Sonarfarbe über Felsen und Booten.
// power 0..1 blendet das Echo aus. Zeigt nur die Form, die das Echo ohnehin hat.
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(0.35, 1.0, 0.75);
uniform float power = 0.0;
uniform float lines = 2.2; // Höhenlinien je Meter

varying float height;

void vertex() {
	height = (MODEL_MATRIX * vec4(VERTEX, 1.0)).y;
}

void fragment() {
	float rim = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.0);
	float at = height * lines - TIME * 0.35;
	float line = abs(fract(at) - 0.5) * 2.0;
	float soft = fwidth(at) * 2.0 + 0.06;
	float bright = 0.17 + 0.75 * (1.0 - smoothstep(0.1, 0.1 + soft, line)) + 0.7 * rim;
	ALBEDO = tint * bright * power;
}
