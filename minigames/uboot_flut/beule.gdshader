// Stahlplatte an der Stirnwand. bulge 0 = flach, 1 = weit in den Raum gewölbt, mit Rissen, aus denen Wasser drückt.
// Auf einem fein geteilten Quadrat mit 1,5 m Kante.
shader_type spatial;

uniform float bulge = 0.0;

varying vec2 spot;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	vec2 p = VERTEX.xy / 0.75;
	float height = 0.42 * bulge;
	vec2 q = 1.0 - p * p;
	VERTEX.z += height * q.x * q.y;
	NORMAL = normalize(vec3(2.0 * p.x * q.y * height / 0.75, 2.0 * p.y * q.x * height / 0.75, 1.0));
	spot = p;
}

void fragment() {
	vec3 paint = vec3(0.46, 0.51, 0.57) * (0.88 + 0.2 * noise(spot * 4.0));
	// Rand mit Nieten
	float edge = 1.0 - max(abs(spot.x), abs(spot.y));
	paint *= mix(0.4, 1.0, smoothstep(0.0, 0.05, edge));
	vec2 along = (fract(spot * 4.0) - 0.5) / 4.0;
	float rivet = abs(spot.x) > abs(spot.y) ? length(vec2(edge - 0.12, along.y)) : length(vec2(edge - 0.12, along.x));
	paint = mix(paint, vec3(0.8, 0.62, 0.32), 1.0 - smoothstep(0.035, 0.05, rivet));
	// Risse: Höhenlinien eines Rauschens, von der Mitte nach außen
	float crack = abs(noise(spot * 2.3 + 4.0) * 0.7 + noise(spot * 7.0) * 0.3 - 0.5);
	float grown = smoothstep(0.15, 0.4, bulge) * smoothstep(0.25 + bulge * 1.1, 0.0, length(spot));
	float line = (1.0 - smoothstep(0.0, 0.012 + 0.03 * bulge, crack)) * grown;
	float wet = smoothstep(0.55, 1.0, bulge);
	float run = 0.5 + 0.5 * sin(TIME * 7.0 + spot.y * 14.0);
	vec3 gap = mix(vec3(0.05, 0.05, 0.07), vec3(0.55, 0.85, 1.0), wet * (0.6 + 0.4 * run));
	ALBEDO = mix(paint, gap, line);
	EMISSION = vec3(0.3, 0.6, 0.75) * line * wet * run;
	METALLIC = 0.35;
	ROUGHNESS = 0.38;
}
