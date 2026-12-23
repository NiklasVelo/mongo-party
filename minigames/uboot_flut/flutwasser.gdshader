// Wasser im gefluteten Raum: Oberfläche mit Wellen und Schaum an den Wänden, seitlich trüb mit Blasen. Die Box wird in
// der Höhe skaliert, deshalb rechnet alles in Weltkoordinaten.
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, shadows_disabled;

uniform vec2 half_size = vec2(4.5, 4.0);
uniform vec2 center = vec2(0.0, 0.0);

varying vec3 world;
varying float top;

float wave(vec2 p, float t) {
	return sin(p.x * 1.6 + t * 2.1) * 0.5 + sin(p.y * 2.1 - t * 2.6) * 0.35 + sin((p.x + p.y) * 3.3 + t * 3.4) * 0.2;
}

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	top = step(0.0, VERTEX.y);
	float k = length(MODEL_MATRIX[1].xyz);
	VERTEX.y += top * wave(world.xz, TIME) * 0.06 / max(k, 0.3);
}

void fragment() {
	float w = wave(world.xz, TIME);
	vec2 inside = half_size - abs(world.xz - center);
	float rim = min(inside.x, inside.y);
	vec3 deep = vec3(0.02, 0.24, 0.36);
	vec3 light = vec3(0.12, 0.62, 0.7);
	float up = step(0.7, abs((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).y));
	vec3 color = mix(deep, light, smoothstep(-0.8, 1.0, w) * up);
	float foam = up * (1.0 - smoothstep(0.1, 0.3, rim + w * 0.1));
	foam = max(foam, up * smoothstep(0.78, 0.95, w) * 0.8);
	vec2 q = vec2((abs(half_size.x - abs(world.x - center.x)) < 0.05 ? world.z : world.x) * 3.0, world.y * 3.0 - TIME * 2.2);
	vec2 cell = floor(q);
	float pick = fract(sin(dot(cell, vec2(12.9, 78.2))) * 43758.5);
	float bubble = (1.0 - up) * step(0.7, pick) * (1.0 - smoothstep(0.1, 0.16, length(fract(q) - 0.5)));
	color = mix(color, vec3(0.88, 0.98, 1.0), max(foam, bubble * 0.6));
	ALBEDO = color;
	ALPHA = mix(0.74, 0.95, max(foam, bubble));
	ROUGHNESS = 0.12;
	SPECULAR = 0.7;
	EMISSION = color * 0.12;
}
