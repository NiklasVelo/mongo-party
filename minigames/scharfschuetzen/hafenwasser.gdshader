// Hafenbecken in der Dämmerung: dunkles Blau mit langen Wellen, zum Horizont hin spiegelt sich der helle Himmel in
// schmalen Streifen. Unbeleuchtet, damit das Wasser klar vom hellen Beton absticht.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform vec4 deep : source_color = vec4(0.04, 0.12, 0.27, 1.0);
uniform vec4 light : source_color = vec4(0.13, 0.27, 0.45, 1.0);
uniform vec4 glow : source_color = vec4(1.0, 0.62, 0.38, 1.0);

varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world.xz;
	float slow = sin(p.x * 0.11 + TIME * 0.5) + sin(p.y * 0.23 - TIME * 0.7) + sin((p.x + p.y * 1.7) * 0.17 + TIME * 0.4);
	float fine = sin(p.x * 0.55 + slow * 1.6 + TIME) * sin(p.y * 1.35 - TIME * 1.3 + slow);
	vec3 color = mix(deep.rgb, light.rgb, smoothstep(-2.0, 2.4, slow + fine));
	float far = smoothstep(20.0, 150.0, length(VERTEX));
	color = mix(color, glow.rgb, smoothstep(0.62, 0.95, fine) * mix(0.25, 0.6, far));
	ALBEDO = mix(color, glow.rgb * vec3(0.75, 0.6, 0.72), far * 0.28);
}
