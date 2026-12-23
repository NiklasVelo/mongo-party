// Bande um die Spielfläche: Metallplatten mit Lauflichtern. hits = Winkel und Alter der letzten Aufpraller, dort
// leuchtet sie auf.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform float inner = 18.3;
uniform float outer = 19.7;
uniform vec4 hits[4]; // Winkel, Alter, Farbe egal

varying vec2 spot;

void vertex() {
	spot = VERTEX.xz;
}

void fragment() {
	float r = (length(spot) - inner) / (outer - inner);
	float a = atan(spot.y, spot.x);
	float plate = a / TAU * 72.0;
	float seam = smoothstep(0.42, 0.47, abs(fract(plate) - 0.5));
	float index = floor(plate);
	vec3 metal = mix(vec3(0.2, 0.17, 0.4), vec3(0.3, 0.25, 0.56), mod(index, 2.0));
	metal *= mix(1.25, 0.7, r);
	metal = mix(metal, vec3(0.05, 0.03, 0.12), max(seam, step(0.93, r) * 0.7));
	vec2 lamp = vec2((fract(plate) - 0.5) * 1.5, (r - 0.55) * 1.4);
	float on = 0.3 + 0.7 * step(0.75, fract(index / 8.0 - TIME * 0.5));
	float shine = 1.0 - smoothstep(0.14, 0.2, length(lamp));
	vec3 light = mix(vec3(1.0, 0.76, 0.25), vec3(0.35, 0.85, 1.0), mod(index, 2.0));
	vec3 color = mix(metal, light * on * 1.6, shine);
	color += light * on * 0.18 * (1.0 - smoothstep(0.1, 0.5, length(lamp)));
	for (int i = 0; i < 4; i++) {
		float away = abs(atan(sin(a - hits[i].x), cos(a - hits[i].x)));
		float strength = max(0.0, 1.0 - hits[i].y * 1.6);
		color += vec3(0.7, 1.4, 2.0) * strength * (1.0 - smoothstep(0.0, 0.1 + hits[i].y * 0.5, away));
	}
	ALBEDO = color;
}
