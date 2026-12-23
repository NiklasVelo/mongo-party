// Kunstrasen der Minigolfbahn: Mähstreifen quer zur Bahn, feine Halme, am Abschlag dunkler.
shader_type spatial;

uniform vec4 color : source_color = vec4(0.22, 0.62, 0.3, 1.0);
uniform float tee_end = 4.5;

varying vec3 world;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float soft = clamp(length(fwidth(world.xz)), 0.01, 0.5);
	float stripe = smoothstep(-soft, soft, sin(world.z * TAU / 3.0) * 0.4);
	vec3 paint = color.rgb * mix(0.9, 1.1, stripe);
	paint *= mix(1.0, 0.84 + 0.32 * hash(floor(world.xz * 38.0)), 1.0 - smoothstep(0.01, 0.08, soft));
	float tee = 1.0 - smoothstep(tee_end - 0.04, tee_end + 0.04, world.z);
	paint = mix(paint, paint * vec3(0.72, 0.8, 0.78), tee);
	float line = 1.0 - smoothstep(0.04, 0.05 + soft, abs(world.z - tee_end));
	paint = mix(paint, vec3(0.97), line);
	ALBEDO = paint;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
