// Fangnetz zwischen den Bojen am Beckenrand (U-Boot im Dunkeln): nur aus der Nähe zu erkennen.
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.3, 0.22);
uniform vec3 viewer = vec3(0.0);
uniform float around = 200.0; // Umfang in Metern

varying vec3 place;

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 rope = vec2(UV.x * around, place.y) * 1.3;
	vec2 cross_way = vec2(rope.x + rope.y, rope.x - rope.y);
	vec2 near = abs(fract(cross_way) - 0.5);
	vec2 soft = fwidth(cross_way) * 1.2 + 0.03;
	float line = max(1.0 - smoothstep(0.03, 0.03 + soft.x, near.x), 1.0 - smoothstep(0.03, 0.03 + soft.y, near.y));
	ALBEDO = tint * line * 0.34 * (1.0 - smoothstep(4.0, 15.0, distance(place, viewer)));
}
