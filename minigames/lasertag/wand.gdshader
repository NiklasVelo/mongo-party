// Wände unter Schwarzlicht: dunkle Platten, darauf leuchtende Kritzeleien, Farbkleckse und ein Streifen in der
// Neonfarbe des Viertels. Die Bilder bleiben deutlich dunkler als Figuren und Strahlen.
shader_type spatial;

#include "schwarzlicht.gdshaderinc"

uniform vec4 base : source_color = vec4(0.12, 0.1, 0.24, 1.0);
uniform float paint = 1.0; // Stärke der Bilder
uniform float scale = 1.0; // > 1 = kleinere Bilder (Kisten, Säulen)

varying vec3 world;
varying vec3 facing;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
}

void fragment() {
	vec3 n = abs(normalize(facing));
	vec2 p = n.x > n.z ? vec2(world.z * sign(facing.x) + 31.0, world.y) : vec2(world.x * sign(facing.z) - 17.0, world.y);
	if (n.y > 0.7) {
		p = world.xz;
	}
	vec3 zone = zone_color(world.xz);
	vec3 other = zone.gbr;
	float soft = clamp(length(fwidth(p)) * 1.5, 0.012, 0.3);
	// Platten mit Fugen
	vec2 plate = vec2(p.x / 1.5, p.y / 1.6);
	vec2 f = fract(plate);
	float seam = min(min(f.x, 1.0 - f.x) * 1.5, min(f.y, 1.0 - f.y) * 1.6);
	vec3 color = base.rgb * (0.85 + 0.3 * hash1(floor(plate)));
	color *= mix(0.45, 1.0, smoothstep(0.0, 0.03, seam));
	color *= 0.9 + 0.2 * noise2(p * 7.0);
	vec3 light = vec3(0.0);
	if (n.y < 0.7) {
		// Bilder: große Zellen, nicht jede besetzt
		vec2 q = p * scale / 1.9 + vec2(0.0, 0.12);
		vec2 cell = floor(q);
		float pick = hash1(cell + 3.0);
		vec2 at = (fract(q) - 0.5) * 1.35 + (vec2(hash1(cell + 5.0), hash1(cell + 8.0)) - 0.5) * 0.25;
		at = turned(at, (hash1(cell + 11.0) - 0.5) * 1.2);
		float shape = glow_shape(at, pick, soft * scale) * step(0.3, hash1(cell + 21.0));
		vec3 tint = mix(zone, other, step(0.6, hash1(cell + 14.0)));
		float breathe = 0.8 + 0.2 * sin(TIME * 1.3 + pick * 30.0);
		light += tint * shape * 0.5 * breathe;
		light += tint * exp(-length(at) * 3.2) * 0.07 * step(0.3, hash1(cell + 21.0));
		// Farbspritzer
		vec2 drop = p * 3.1;
		vec2 dc = floor(drop);
		float dot_size = 0.04 + 0.16 * hash1(dc + 2.0);
		light += mix(zone, other, hash1(dc + 6.0)) * (1.0 - smoothstep(dot_size, dot_size + soft * 3.0, length(fract(drop) - 0.5))) * step(0.86, hash1(dc)) * 0.4;
		// Schräge Streifen am Sockel
		float stripe = smoothstep(0.42, 0.42 + soft * 2.0, abs(fract((p.x + p.y) * 1.6) - 0.5) + 0.2);
		light += zone * stripe * (1.0 - smoothstep(0.2, 0.2 + soft, p.y)) * 0.32;
	}
	ALBEDO = color;
	EMISSION = light * paint;
	ROUGHNESS = 0.7;
}
