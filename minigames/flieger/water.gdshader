// Leichtes Low-Poly-Wasser: ein paar Sinuswellen heben die Fläche,
// harte Flächennormalen geben die typischen Facetten, Wellenkämme werden heller.
shader_type spatial;

uniform vec4 deep_color : source_color = vec4(0.16, 0.45, 0.72, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.3, 0.66, 0.86, 1.0);
uniform vec4 crest_color : source_color = vec4(0.85, 0.94, 1.0, 1.0);
uniform vec4 sky_color : source_color = vec4(0.62, 0.78, 0.95, 1.0);
uniform float wave_height = 1.6;
uniform float wave_speed = 0.7;
// > 1 = kürzere Wellen (für kleine Szenen)
uniform float wave_scale = 1.0;

varying float wave_value;

float waves(vec2 p, float t) {
	return sin(p.x * 0.045 + t) * 0.5
		+ sin(p.y * 0.06 - t * 1.3) * 0.35
		+ sin((p.x + p.y) * 0.11 + t * 1.9) * 0.2
		+ sin((p.x - p.y) * 0.17 - t * 2.3) * 0.1;
}

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = waves(world.xz * wave_scale, TIME * wave_speed);
	VERTEX.y += h * wave_height;
	wave_value = h;
}

void fragment() {
	// Flächennormale aus den Bildschirm-Ableitungen: facettierter Low-Poly-Look
	NORMAL = normalize(cross(dFdx(VERTEX), dFdy(VERTEX)));
	vec3 world_normal = (INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz;
	float k = smoothstep(-0.9, 0.9, wave_value);
	vec3 color = mix(deep_color.rgb, shallow_color.rgb, k);
	// Geneigte Facetten je nach Richtung heller/dunkler, damit die Wellen sichtbar werden
	color *= 0.85 + 0.6 * dot(world_normal.xz, vec2(0.7, 0.7)) * 6.0 + 0.15;
	color = mix(color, crest_color.rgb, smoothstep(0.75, 1.05, wave_value) * 0.7);
	// Flacher Blickwinkel spiegelt den Himmel
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	color = mix(color, sky_color.rgb, fresnel * 0.6);
	ALBEDO = color;
	ROUGHNESS = 0.25;
	SPECULAR = 0.7;
}
