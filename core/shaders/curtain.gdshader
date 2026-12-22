shader_type canvas_item;
// Theatervorhang der Spezialpreise (ui/awards_screen.gd) aus rotem Samt mit goldener Borte. open 0..1
// zieht beide Hälften zur Seite; dahinter die dunkle Bühne mit einem Scheinwerfer in der Farbe des
// Preisträgers und Staub, der im Licht tanzt.

uniform float time = 0.0;
uniform float aspect = 1.78;
uniform float open = 0.0;
uniform vec3 spot_color : source_color = vec3(1.0, 0.85, 0.5);
uniform float spot = 0.0; // Helligkeit des Scheinwerfers
uniform float spot_x = -0.75; // Mitte des Lichtkegels

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) * 2.0;
	// --- Bühne ---
	vec3 col = mix(vec3(0.10, 0.05, 0.19), vec3(0.035, 0.015, 0.07), smoothstep(-1.0, 0.7, p.y));
	float floor_line = smoothstep(0.60, 0.62, p.y);
	col = mix(col, vec3(0.13, 0.07, 0.17) * (1.0 - 0.35 * step(0.96, fract((p.x) / (p.y + 0.35) * 2.2))), floor_line);
	float top = p.y + 1.05;
	float beam = exp(-pow((p.x - spot_x) / (0.06 + top * 0.30), 2.0)) * smoothstep(0.0, 0.1, top);
	col += spot_color * beam * spot * mix(0.30, 0.12, smoothstep(-1.0, 0.6, p.y)) * (1.0 - floor_line);
	vec2 pool = (p - vec2(spot_x, 0.78)) * vec2(1.0, 3.6);
	col += spot_color * exp(-dot(pool, pool) * 2.4) * spot * 0.55;
	vec2 g = p * 9.0 + vec2(sin(time * 0.3) * 0.6, time * 0.22);
	float h = hash(floor(g));
	float mote = smoothstep(0.07, 0.0, length(fract(g) - vec2(0.3 + 0.4 * h, 0.5)));
	col += spot_color * mote * step(0.6, h) * beam * spot * (0.5 + 0.5 * sin(time * 2.0 + h * 30.0));

	// --- Vorhang ---
	float side = sign(p.x);
	// Beim Aufziehen bleibt der Saum unten etwas zurück; ein schmaler Rest hängt immer am Rand
	float lag = open * (1.0 - open) * 1.1 * (p.y * 0.5 + 0.5);
	float edge = mix(-0.02, aspect - 0.2, clamp(open - lag, 0.0, 1.0)) + 0.012 * sin(p.y * 5.0 + time * 1.3);
	float x = abs(p.x);
	float cloth = smoothstep(edge - 0.004, edge + 0.004, x);
	float u = (x - edge) / max(aspect - edge, 0.05); // gerafft: gleiche Falten auf weniger Platz
	float fold = u * 34.0 + sin(p.y * 2.2 + time * 0.8 + side) * 0.35;
	float shade = 0.5 + 0.5 * sin(fold);
	vec3 velvet = mix(vec3(0.20, 0.015, 0.045), vec3(0.72, 0.08, 0.14), pow(shade, 1.4));
	velvet += vec3(0.5, 0.18, 0.2) * pow(shade, 9.0) * 0.45;
	velvet *= mix(1.0, 0.55, smoothstep(-0.2, 1.0, p.y));
	float trim = smoothstep(0.86, 0.87, p.y) * (1.0 - smoothstep(0.93, 0.94, p.y));
	velvet = mix(velvet, vec3(0.95, 0.70, 0.18) * (0.45 + 0.65 * shade), trim);
	float hem = 1.0 - smoothstep(0.0, 0.018, x - edge);
	velvet = mix(velvet, vec3(1.0, 0.78, 0.25), hem * 0.8);
	col *= 1.0 - 0.5 * smoothstep(edge - 0.16, edge, x) * open; // Schatten auf der Bühne
	col = mix(col, velvet, cloth);

	// Querbehang oben mit Bögen
	float scallop = -0.86 + 0.07 * abs(sin(p.x * 4.2));
	float val = 1.0 - smoothstep(scallop - 0.004, scallop + 0.004, p.y);
	float vshade = 0.5 + 0.5 * sin(p.x * 32.0);
	vec3 pelmet = mix(vec3(0.26, 0.02, 0.06), vec3(0.62, 0.07, 0.12), vshade);
	pelmet = mix(pelmet, vec3(0.95, 0.70, 0.18), smoothstep(scallop - 0.035, scallop - 0.03, p.y));
	col = mix(col, pelmet, val);
	COLOR = vec4(col, 1.0);
}
