// Grasbüschel: unten dunkel, Spitzen trocken, weht leicht. COLOR.r = Höhe im Halm (0..1).
shader_type spatial;
render_mode cull_disabled;

varying float tall;
varying vec3 tint;

void vertex() {
	tall = COLOR.r;
	vec3 at = MODEL_MATRIX[3].xyz;
	float n = fract(sin(dot(at.xz, vec2(12.9898, 78.233))) * 43758.5453);
	tint = mix(vec3(0.17, 0.23, 0.08), vec3(0.4, 0.34, 0.16), n);
	VERTEX.x += sin(TIME * 1.6 + at.x * 0.4 + at.z * 0.3) * 0.09 * tall * tall;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	ALBEDO = tint * mix(0.45, 1.25, tall);
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
