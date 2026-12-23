// Meer bei Nacht fürs Schlussbild (U-Boot im Dunkeln): sanfte Low-Poly-Wellen mit einer Straße aus Mondlicht.
shader_type spatial;
render_mode shadows_disabled;

uniform vec3 deep : source_color = vec3(0.03, 0.1, 0.22);
uniform vec3 crest : source_color = vec3(0.1, 0.36, 0.5);
uniform vec3 moon : source_color = vec3(1.0, 0.93, 0.74);
uniform float moon_x = 13.0;

varying vec3 place;

float waves(vec2 p) {
	return sin(p.x * 0.55 + TIME * 0.9) * 0.1 + sin(p.y * 0.8 - TIME * 1.1 + p.x * 0.2) * 0.09 + sin((p.x + p.y) * 1.7 + TIME * 1.7) * 0.035;
}

void vertex() {
	place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += waves(place.xz);
	place.y = waves(place.xz);
}

void fragment() {
	vec3 flat_normal = normalize(cross(dFdy(VERTEX), dFdx(VERTEX)));
	NORMAL = flat_normal;
	float high = smoothstep(-0.14, 0.2, place.y);
	ALBEDO = mix(deep, crest, high * 0.7);
	ROUGHNESS = 0.3;
	// Mondstraße: Glitzern auf der Linie zum Mond, nach hinten dichter
	float lane = place.x - moon_x * clamp(-place.z / 90.0, 0.0, 1.0);
	float wide = 1.6 + 5.0 * clamp(-place.z / 90.0, 0.0, 1.0);
	float spark = step(0.7, fract(sin(dot(floor(vec2(place.x * 3.4, place.z * 6.5 + sin(TIME + place.x) * 0.5)), vec2(12.9, 78.2))) * 437.5 + TIME * 0.45));
	EMISSION = moon * spark * exp(-lane * lane / (wide * wide)) * 0.7 + crest * high * 0.12;
}
