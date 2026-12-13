// Lichtkegel eines Flakscheinwerfers bei Nacht, gerechnet wie Streulicht im Dunst:
//  - Gezeichnet werden nur die Rückseiten des Kegels (geht auch, wenn die Kamera im Kegel steht).
//    Für jeden Bildpunkt wird die Strecke berechnet, die der Blickstrahl durch den Lichtkegel
//    läuft (Sehne durch den Kegel). Am Rand ist sie kurz, in der Mitte lang: weicher Rand ganz
//    von selbst. Schaut man längs in den Strahl, wird sie lang und der Strahl hell.
//  - Das Licht verteilt sich mit dem Abstand auf eine größere Fläche und
//    der Dunst schluckt es (exponentiell).
//  - Vorwärtsstreuung (Henyey-Greenstein): Wer gegen die Lampe schaut, sieht den Strahl heller.
//  - Ziehende Dunstschwaden (Rauschen in Weltkoordinaten).
//  - Weicher Übergang, wo der Kegel Flugzeuge oder den Boden schneidet (Tiefenpuffer).
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 beam_color : source_color = vec3(0.82, 0.9, 1.0);
uniform float intensity = 1.0;
uniform float beam_length = 1700.0;
uniform float start_radius = 0.8;
uniform float spread = 0.028;
uniform vec3 source_pos;
uniform vec3 beam_dir = vec3(0.0, 1.0, 0.0);
uniform sampler2D depth_texture : hint_depth_texture, filter_linear_mipmap;

varying vec3 world_pos;

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

float noise(vec3 x) {
	vec3 i = floor(x);
	vec3 f = fract(x);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i + vec3(0, 0, 0)), hash(i + vec3(1, 0, 0)), f.x),
			mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
			mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x),
			mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 cam_pos = INV_VIEW_MATRIX[3].xyz;
	vec3 ray = normalize(world_pos - cam_pos);
	// Nächster Punkt der Strahlachse zum Blickstrahl
	vec3 w0 = cam_pos - source_pos;
	float b = dot(ray, beam_dir);
	float denom = max(1.0 - b * b, 0.0004);
	float s_ray = (b * dot(beam_dir, w0) - dot(ray, w0)) / denom;
	float s_axis = (dot(beam_dir, w0) - b * dot(ray, w0)) / denom;
	s_ray = max(s_ray, 0.0);
	vec3 p_ray = cam_pos + ray * s_ray;
	float along = clamp(dot(p_ray - source_pos, beam_dir), 0.0, beam_length);
	vec3 p_axis = source_pos + beam_dir * along;
	float d = length(p_ray - p_axis);
	float radius = start_radius + along * spread;
	// Sehne durch den Kegel, beim Blick längs des Strahls begrenzt
	float chord = 2.0 * sqrt(max(radius * radius - d * d, 0.0)) / sqrt(denom);
	chord = min(chord, 220.0);
	// Eigentlich 1/Radius²; das Auge gleicht viel aus, mit 1/Radius sieht es echter aus
	float density = 1.0 / radius * exp(-along * 0.0009) * (1.0 + 2.5 * exp(-along / 6.0));
	float u = along / beam_length;
	density *= smoothstep(1.0, 0.75, u) * smoothstep(0.0, 1.5, along);
	// Vorwärtsstreuung
	float g = 0.5;
	float cos_t = dot(beam_dir, -ray);
	float phase = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * cos_t, 1.5);
	phase = 0.3 + 0.7 * phase;
	// Dunstschwaden
	vec3 drift = vec3(TIME * 2.5, TIME * 0.4, TIME * 1.2);
	float haze = noise(p_ray * 0.035 + drift * 0.05) * 0.6 + noise(p_ray * 0.12 - drift * 0.1) * 0.4;
	haze = 0.45 + 0.9 * haze;
	// Weich, wo etwas im Weg steht, und nicht direkt vor der Kamera
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 ndc = vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
#endif
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	float scene_dist = -view.z / view.w;
	float p_depth = s_ray * normalize(VIEW).z; // Tiefe des hellsten Punkts
	float soft = clamp((scene_dist - p_depth) / 10.0 + 0.3, 0.0, 1.0);
	float near = smoothstep(0.5, 4.0, s_ray);
	float a = chord * density * phase * haze * soft * near * intensity * 0.13;
	// Weich in die Sättigung; was darüber liegt, geht in die Farbe (Leuchten an der Lampe)
	ALBEDO = beam_color * max(1.0, a * 0.7);
	ALPHA = 1.0 - exp(-a);
}
