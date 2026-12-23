// Druckleitung am Ventil: dunkles Rohr mit Pfeilen in der Farbe des Raums, in den es drückt. UV.x = Meter ab dem
// Anfang, UV.y = einmal rundherum. Zwischen back und front steht Wasser (front = 0: leer).
shader_type spatial;

uniform vec4 tint : source_color = vec4(0.3, 0.66, 0.95, 1.0);
uniform float lit = 0.4; // wie hell die Pfeile leuchten
uniform float phase = 0.0; // so weit sind die Pfeile gewandert (Meter)
uniform float front = 0.0;
uniform float back = 0.0;

void fragment() {
	float u = UV.x;
	float v = abs(fract(UV.y * 2.0 + 0.5) - 0.5) * 2.0; // 0 auf der Seite zum Raum: Dort ist die Pfeilspitze
	float a = fract((u + v * 0.2 - phase) / 0.5);
	float arrow = smoothstep(0.0, 0.05, a) * smoothstep(0.52, 0.47, a);
	vec3 col = mix(vec3(0.13, 0.14, 0.18), tint.rgb, arrow * mix(0.3, 1.0, lit));
	vec3 glow = tint.rgb * arrow * lit * 0.55;
	float edge = u + 0.07 * sin(v * 5.0 + TIME * 11.0);
	float water = step(0.001, front) * smoothstep(front + 0.04, front - 0.04, edge) * smoothstep(back - 0.04, back + 0.04, edge);
	float run = 0.5 + 0.5 * sin(u * 16.0 - TIME * 22.0 + sin(v * 7.0) * 1.5);
	vec3 wet = mix(vec3(0.1, 0.55, 0.9), vec3(0.85, 0.98, 1.0), max(run * 0.7, arrow));
	ALBEDO = mix(col, wet, water);
	EMISSION = mix(glow, wet * 0.8, water);
	ROUGHNESS = 0.35;
	METALLIC = 0.0;
}
