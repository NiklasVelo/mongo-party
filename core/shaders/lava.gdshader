// Lava: dunkle Krustenschollen (Voronoi-Zellen) treiben langsam, dazwischen glühende Risse.
// Die Glut pulsiert und ist so hell (> 1), dass das Glow der Umgebung sie leuchten lässt.
// Ganz ohne Texturen. Leichte Wellen im Vertex-Shader (PlaneMesh mit Unterteilung nötig).
shader_type spatial;

uniform vec4 crust_color : source_color = vec4(0.16, 0.05, 0.03, 1.0);
uniform vec4 hot_color : source_color = vec4(1.0, 0.38, 0.05, 1.0);
uniform vec4 core_color : source_color = vec4(1.0, 0.85, 0.35, 1.0);
uniform float cell_scale = 0.22;
uniform float flow_speed = 0.15;
uniform float glow_energy = 2.2;
uniform float wave_height = 0.15;

varying vec3 world_pos;

vec2 hash2(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

// Abstand zur nächsten Zellkante (klein = Riss)
float voronoi_edge(vec2 p, float t) {
	vec2 cell = floor(p);
	vec2 f = fract(p);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 g = vec2(float(x), float(y));
			vec2 o = hash2(cell + g);
			o = 0.5 + 0.4 * sin(t + 6.2831 * o);
			float d = length(g + o - f);
			if (d < d1) { d2 = d1; d1 = d; } else if (d < d2) { d2 = d; }
		}
	}
	return d2 - d1;
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash2(i).x;
	float b = hash2(i + vec2(1.0, 0.0)).x;
	float c = hash2(i + vec2(0.0, 1.0)).x;
	float d = hash2(i + vec2(1.0, 1.0)).x;
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += (sin(world_pos.x * 0.5 + TIME * 0.8) + sin(world_pos.z * 0.37 - TIME * 0.6)) * wave_height;
}

void fragment() {
	vec2 p = world_pos.xz * cell_scale + vec2(TIME * flow_speed, TIME * flow_speed * 0.4);
	float edge = voronoi_edge(p, TIME * 0.3);
	float n = noise(world_pos.xz * 0.8 + TIME * 0.2);
	float crack = 1.0 - smoothstep(0.01, 0.07 + n * 0.06, edge);
	// Großflächig flüssige Stellen, die langsam wandern
	float molten = smoothstep(0.62, 0.82, noise(world_pos.xz * 0.06 + vec2(TIME * 0.03, 0.0)));
	crack = max(crack, molten * (0.6 + 0.4 * n));
	float pulse = 0.75 + 0.25 * sin(TIME * 2.0 + n * 6.0);
	vec3 hot = mix(hot_color.rgb, core_color.rgb, crack * crack);
	ALBEDO = mix(crust_color.rgb * (0.7 + 0.6 * n), hot, crack);
	EMISSION = hot * crack * glow_energy * pulse + crust_color.rgb * 0.4;
	ROUGHNESS = mix(0.9, 0.4, crack);
}
