// Meer rund um die Insel: am Ufer türkis mit Schaumlinien, die auf den Strand laufen, draußen tiefblau. Die Tiefe kommt aus der
// Höhenkarte der Insel; die Wellen sind nur Licht, das Wasser selbst liegt flach.
shader_type spatial;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D heights : repeat_disable, filter_linear;
// Lage der Höhenkarte: halbe Kantenlänge, Mitte der Insel und Felder je Seite
uniform float half_size = 128.0;
uniform vec2 middle = vec2(0.0);
uniform float cells = 128.0;
uniform float level = -0.7;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(60.0, 260.0, dist);
	float a = texture(noise_tex, p * 0.021 + TIME * vec2(0.006, 0.004)).r;
	float b = texture(noise_tex, p * 0.034 - TIME * vec2(0.007, -0.003)).r;
	float c = texture(noise_tex, p * 0.13 + TIME * vec2(0.012, 0.01)).r;
	vec2 at = (p - middle + half_size) / (half_size * 2.0);
	vec2 off = max(abs(p - middle) - half_size, 0.0);
	float beyond = length(off);
	float depth = level - texture(heights, (clamp(at, 0.0, 1.0) * cells + 0.5) / (cells + 1.0)).r + beyond * 0.03;
	if (depth < -0.9) {
		discard; // unter dem Land: sonst stünde Wasser in den Treppen der U-Bahn
	}
	vec3 col = mix(vec3(0.1, 0.52, 0.5), vec3(0.02, 0.2, 0.36), smoothstep(0.1, 0.95, depth));
	col = mix(col, vec3(0.012, 0.085, 0.21), smoothstep(0.9, 3.0, depth));
	float wave = smoothstep(0.5, 0.62, (a + b) * 0.5 + (c - 0.5) * 0.12);
	col = mix(col, col * 1.45 + vec3(0.0, 0.02, 0.03), wave * 0.55);
	// Schaum: eine Linie direkt am Ufer und zwei, die heranlaufen
	float run = fract(depth * 2.4 + TIME * 0.12 + (a - 0.5) * 0.7);
	float line = smoothstep(0.8, 0.93, run) * smoothstep(1.0, 0.95, run) * smoothstep(0.85, 0.2, depth);
	float hem = 1.0 - smoothstep(0.03, 0.13, depth + (c - 0.5) * 0.12);
	float foam = clamp(max(line * step(0.42, c), hem), 0.0, 1.0);
	col = mix(col, vec3(0.86, 0.93, 0.95), foam * 0.85);
	float glitter = smoothstep(0.7, 0.78, c + a * 0.25) * near * 0.5;
	vec3 n = normalize(vec3((a - 0.5) * 0.5 + (c - 0.5) * 0.35, 1.0, (b - 0.5) * 0.5 - (c - 0.5) * 0.3));
	NORMAL = normalize((VIEW_MATRIX * vec4(mix(vec3(0.0, 1.0, 0.0), n, near), 0.0)).xyz);
	float flat_look = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	ALBEDO = mix(col, vec3(0.5, 0.66, 0.82), flat_look * 0.55) + glitter * 0.25;
	ROUGHNESS = 0.25;
	SPECULAR = 0.5;
}
