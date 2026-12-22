// Turm im Tasten-Duell: gestapelte Tastenkappen in Spielerfarbe mit leuchtenden Fugen. Rechnet mit der
// Welthöhe, damit beim Wachsen (scale.y) nichts verzerrt. pulse = kurzes Aufleuchten nach einem Druck.
shader_type spatial;

uniform vec3 tint : source_color = vec3(1.0, 0.5, 0.2);
uniform float pulse = 0.0;
uniform float top = 1.0;

varying vec3 world;
varying vec3 local;

void vertex() {
	local = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float level = world.y / 0.6;
	float f = fract(level);
	float seam = smoothstep(0.1, 0.03, min(f, 1.0 - f));
	float side = max(abs(local.x), abs(local.z)) - min(abs(local.x), abs(local.z));
	float edge = smoothstep(0.09, 0.0, side);
	vec3 base = tint * mix(0.42, 0.72, f) * (0.88 + 0.12 * mod(floor(level), 2.0));
	ALBEDO = mix(base, tint * 0.2, seam);
	ROUGHNESS = 0.45;
	// Licht läuft nach oben, beim Drücken schießt ein heller Streifen zur Spitze
	float run = pow(0.5 + 0.5 * sin(world.y * 2.2 - TIME * 5.0), 6.0);
	float flash = pulse * smoothstep(3.0, 0.0, top - world.y);
	EMISSION = tint * (seam * (0.5 + 1.4 * run) + edge * 0.18 + flash * 0.9);
}
