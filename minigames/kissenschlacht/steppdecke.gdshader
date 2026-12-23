// Steppdecke auf dem Traumbett: Flicken mit verschiedenen Mustern, Nähte, weiche Polster. Der rot-weiß gestreifte
// Saum zeigt die Kante, hinter der man fällt.
shader_type spatial;

uniform float half_size = 10.0;

varying vec2 at;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	at = VERTEX.xz;
}

void fragment() {
	float inner = half_size - 0.5;
	float count = floor(inner * 2.0 / 2.0);
	vec2 p = (at + inner) / (inner * 2.0) * count;
	vec2 cell = floor(p);
	vec2 f = fract(p) - 0.5;
	float pick = hash(cell + 2.0);
	float tone = hash(cell + 11.0) * 5.0;
	vec3 col = tone < 1.0 ? vec3(0.66, 0.4, 0.5) : tone < 2.0 ? vec3(0.68, 0.56, 0.4) : tone < 3.0 ? vec3(0.38, 0.55, 0.55)
			: tone < 4.0 ? vec3(0.4, 0.46, 0.68) : vec3(0.54, 0.43, 0.66);
	vec3 light = mix(col, vec3(0.92, 0.88, 0.86), 0.26);
	if (pick < 0.22) { // Punkte
		vec2 d = fract(f * 5.0) - 0.5;
		col = mix(col, light, smoothstep(0.24, 0.2, length(d)));
	} else if (pick < 0.42) { // Streifen
		col = mix(col, light, smoothstep(0.45, 0.5, abs(fract((f.x + f.y) * 4.0) - 0.5) * 2.0));
	} else if (pick < 0.6) { // Karos
		vec2 k = step(0.5, fract(f * 4.0));
		col = mix(col, light, (k.x + k.y) * 0.36);
	} else if (pick < 0.76) { // Stern
		float a = atan(f.y, f.x);
		float r = length(f);
		col = mix(col, light, smoothstep(0.02, -0.02, r - 0.22 - 0.09 * cos(a * 5.0)));
	} else if (pick < 0.88) { // Herz
		vec2 h = vec2(abs(f.x), -f.y) * 3.2;
		float heart = pow(h.x * h.x + h.y * h.y - 0.5, 3.0) - h.x * h.x * h.y * h.y * h.y;
		col = mix(col, light, step(heart, 0.0));
	}
	// Polster: zur Mitte jedes halben Flickens hoch, an den Nähten eingezogen
	vec2 q = fract(p * 2.0) - 0.5;
	float seam = max(abs(f.x), abs(f.y));
	col *= 0.78 + 0.22 * smoothstep(0.5, 0.32, max(abs(q.x), abs(q.y)));
	float stitch = smoothstep(0.012, 0.0, abs(seam - 0.45)) * step(0.4, fract((abs(f.x) > abs(f.y) ? f.y : f.x) * 9.0));
	col = mix(col, vec3(0.95), stitch * 0.7);
	col = mix(col, col * 0.62, smoothstep(0.485, 0.5, seam));
	vec3 up = normalize(vec3(-q.x * abs(q.x) * 1.5, 1.0, -q.y * abs(q.y) * 1.5));
	// Saum
	float edge = half_size - max(abs(at.x), abs(at.y));
	float hem = step(edge, 0.5);
	float along = abs(at.x) > abs(at.y) ? at.y : at.x;
	vec3 stripes = mix(vec3(0.86, 0.2, 0.26), vec3(0.97, 0.95, 0.93), step(0.5, fract((along + edge) * 0.9)));
	col = mix(col, stripes, hem);
	col *= 1.0 - 0.45 * smoothstep(0.06, 0.0, abs(edge - 0.5));
	up = mix(up, normalize(vec3(0.0, 1.0, 0.0)), hem);
	ALBEDO = pow(mix(vec3(dot(col, vec3(0.33))), col, 0.82), vec3(1.95)); // etwas ruhiger als die Spielerfarben
	NORMAL = normalize((VIEW_MATRIX * vec4(up, 0.0)).xyz);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
}
