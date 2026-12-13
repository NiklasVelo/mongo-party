// Lichtkegel eines Flakscheinwerfers bei Nacht, gerechnet wie Streulicht im Dunst.
// Das Mesh ist nur eine geschlossene Hülle (etwas größer als der Kegel, mit Deckeln); gezeichnet
// werden ihre Rückseiten, so gibt es für jeden Blickstrahl genau einen Bildpunkt, auch wenn die
// Kamera in der Hülle steht. Der Shader schneidet den Blickstrahl selbst mit dem Lichtkegel
// (Kegelgleichung) und mit dem Anfang (Glas) und dem Ende des Strahls und kennt so die Strecke,
// die der Blick durch das Licht läuft. Darüber wird das Streulicht aufsummiert (drei Stützstellen):
//  - Licht verteilt sich mit dem Abstand auf eine größere Fläche, der Dunst schluckt es,
//  - Vorwärtsstreuung (Henyey-Greenstein): gegen die Lampe gesehen heller,
//  - ziehende Dunstschwaden (Rauschen in Weltkoordinaten),
//  - was hinter Flugzeugen oder dem Boden liegt, zählt nicht (Tiefenpuffer).
// Der Rand ist dadurch weich und der Kegel von allen Seiten rund, auch am Anfang und an der Spitze.
shader_type spatial;
render_mode unshaded, blend_add, cull_front, depth_draw_never, depth_test_disabled, shadows_disabled, fog_disabled;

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

// Helligkeit pro Meter Blickweg an einer Stelle along (m ab dem Glas)
float density(float along) {
	float radius = start_radius + along * spread;
	float d = exp(-along * 0.0009) / radius * (1.0 + 2.5 * exp(-along / 6.0));
	return d * smoothstep(beam_length, beam_length * 0.7, along);
}

void fragment() {
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	vec3 ray = normalize(world_pos - cam);
	vec3 b = beam_dir;
	// Kegel: Spitze hinter dem Glas, Radius start_radius am Glas, wächst um spread je Meter
	vec3 apex = source_pos - b * (start_radius / spread);
	float cos2 = 1.0 / (1.0 + spread * spread);
	vec3 co = cam - apex;
	float vb = dot(ray, b);
	float cb = dot(co, b);
	float qa = vb * vb - cos2;
	float qb = 2.0 * (vb * cb - cos2 * dot(ray, co));
	float qc = cb * cb - cos2 * dot(co, co);
	// Bis wohin ist der Blick frei? (Tiefenpuffer -> Strecke entlang des Blickstrahls)
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 ndc = vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
#endif
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	float scene_z = -view.z / view.w;
	float t_far = scene_z / max(normalize(VIEW).z, 0.0001);
	// Abschnitt des Blickstrahls im (vorderen) Kegel
	float t0 = 0.0;
	float t1 = t_far;
	bool inside_start = qc >= 0.0 && cb > 0.0;
	float disc = qb * qb - 4.0 * qa * qc;
	if (abs(qa) < 1e-6) {
		float tl = -qc / qb;
		if (inside_start) { t1 = min(t1, tl > 0.0 ? tl : t1); } else { t0 = max(t0, tl); }
	} else if (disc < 0.0) {
		if (!inside_start) { discard; }
	} else {
		float sq = sqrt(disc);
		float r1 = (-qb - sq) / (2.0 * qa);
		float r2 = (-qb + sq) / (2.0 * qa);
		float lo = min(r1, r2);
		float hi = max(r1, r2);
		// Liegt die Mitte zwischen den Wurzeln im vorderen Kegel? Sonst ist es das Äußere.
		vec3 wm = co + ray * (lo + hi) * 0.5;
		bool between = dot(wm, b) > 0.0 && dot(wm, b) * dot(wm, b) >= cos2 * dot(wm, wm);
		if (between) {
			t0 = max(t0, lo);
			t1 = min(t1, hi);
		} else if (inside_start) {
			t1 = min(t1, lo > 0.0 ? lo : hi);
		} else {
			t0 = max(t0, hi);
		}
	}
	// Nur zwischen Glas und Ende des Strahls
	float a0 = dot(cam - source_pos, b);
	if (abs(vb) > 1e-5) {
		float ts = -a0 / vb;
		float te = (beam_length - a0) / vb;
		t0 = max(t0, min(ts, te));
		t1 = min(t1, max(ts, te));
	} else if (a0 < 0.0 || a0 > beam_length) {
		discard;
	}
	t0 = max(t0, 0.3);
	if (t1 <= t0) {
		discard;
	}
	float len = t1 - t0;
	float sum = 0.0;
	float haze = 0.0;
	vec3 drift = vec3(TIME * 2.5, TIME * 0.4, TIME * 1.2);
	for (int k = 0; k < 3; k++) {
		float tk = t0 + len * (float(k) + 0.5) / 3.0;
		vec3 pk = cam + ray * tk;
		float n = noise(pk * 0.035 + drift * 0.05) * 0.6 + noise(pk * 0.12 - drift * 0.1) * 0.4;
		// Weicher Rand: zur Kegelwand hin dünner (der echte Strahl hat keinen harten Rand)
		float ak = a0 + vb * tk;
		float rk = length(pk - source_pos - b * ak) / (start_radius + max(ak, 0.0) * spread);
		sum += density(ak) * (0.45 + 0.9 * n) * smoothstep(1.0, 0.35, rk);
	}
	sum *= len / 3.0;
	// Vorwärtsstreuung
	float g = 0.5;
	float cos_t = dot(b, -ray);
	float phase = (1.0 - g * g) / pow(1.0 + g * g - 2.0 * g * cos_t, 1.5);
	phase = 0.3 + 0.7 * phase;
	float near = smoothstep(0.3, 3.0, t0 + len * 0.5);
	float a = sum * phase * near * intensity * 0.13;
	// Weich in die Sättigung; was darüber liegt, geht in die Farbe (Leuchten an der Lampe)
	ALBEDO = beam_color * max(1.0, a * 0.7);
	ALPHA = 1.0 - exp(-a);
}
