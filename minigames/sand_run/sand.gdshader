// Sandfelder in Sand Run, viele auf einmal (MultiMesh). Alles Bewegte rechnet der Shader aus der Uhr now:
// - ganze Felder: INSTANCE_CUSTOM = (Zeitpunkt des Betretens oder -1, 1 = weg, Zufall, Ebene). Betreten: sackt ab,
//   zittert, wird dunkel.
// - crumble: ein weggebrochenes Feld als 3 × 3 Klumpen (COLOR = Lage im Feld und Zufall je Klumpen),
//   INSTANCE_CUSTOM.x = Zeitpunkt des Falls.
shader_type spatial;

uniform float now = 0.0;
uniform bool crumble = false;
uniform float sink_time = 0.25; // setzt sand_view.gd aus SINK_TIME
// Blick auf die eigene Figur: Felder höherer Ebenen, die zwischen Kamera (eye) und Figur (focus) liegen, weichen aus.
uniform vec3 eye = vec3(0.0, 100.0, 0.0);
uniform vec3 focus = vec3(0.0, 100.0, 0.0);
uniform float focus_layer = 0.0;
uniform vec3 top_layer : source_color = vec3(0.93, 0.74, 0.42);
uniform vec3 mid_layer : source_color = vec3(0.86, 0.45, 0.27);
uniform vec3 low_layer : source_color = vec3(0.55, 0.42, 0.66);

varying vec3 world;
varying vec3 face;
varying vec2 spot;
varying float depth;
varying float press;
varying flat vec4 data;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

// 1 = ganz da, 0 = ausgewichen
float in_view(vec3 tile, float layer) {
	if (layer > focus_layer - 0.5) {
		return 1.0;
	}
	vec3 way = focus - eye;
	float t = clamp(dot(tile - eye, way) / max(dot(way, way), 0.01), 0.0, 1.0);
	return smoothstep(1.7, 3.0, distance(tile, eye + way * t));
}

void vertex() {
	data = INSTANCE_CUSTOM;
	face = NORMAL;
	depth = VERTEX.y;
	spot = VERTEX.xz;
	press = 0.0;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (crumble) {
		float t = now - data.x;
		if (t < 0.0 || t > 1.3) {
			VERTEX = vec3(0.0);
		} else {
			vec2 at = (COLOR.rg - 0.5) * 1.2;
			vec3 middle = vec3(at.x, -0.22, at.y);
			float turn = t * (COLOR.b - 0.5) * 9.0;
			vec3 p = (VERTEX - middle) * (1.0 - 0.75 * smoothstep(0.25, 1.25, t));
			p.xy = mat2(vec2(cos(turn), sin(turn)), vec2(-sin(turn), cos(turn))) * p.xy;
			p.yz = mat2(vec2(cos(turn * 0.7), sin(turn * 0.7)), vec2(-sin(turn * 0.7), cos(turn * 0.7))) * p.yz;
			middle.xz *= 1.0 + t * 0.55;
			middle.y -= 0.12 + (6.0 + 5.0 * COLOR.b) * t * t;
			VERTEX = middle + p;
			press = 1.0;
		}
	} else if (data.y > 0.5) {
		VERTEX = vec3(0.0); // weg
	} else if (data.x >= 0.0) {
		float t = clamp((now - data.x) / sink_time, 0.0, 1.0);
		press = smoothstep(0.0, 0.3, t);
		VERTEX.y -= 0.12 * t;
		VERTEX.x += sin(now * 70.0 + data.z * 40.0) * 0.025 * press;
		VERTEX.z += cos(now * 61.0 + data.z * 25.0) * 0.025 * press;
	}
	if (!IN_SHADOW_PASS) { // der Schatten bleibt, wie er ist
		VERTEX *= in_view(MODEL_MATRIX[3].xyz, data.w);
	}
}

void fragment() {
	vec3 sand = data.w < 0.5 ? top_layer : (data.w < 1.5 ? mid_layer : low_layer);
	vec3 col;
	if (face.y > 0.5) {
		// Windrippeln laufen über alle Felder hinweg, jedes Feld ist einen Hauch heller oder dunkler
		vec2 p = world.xz;
		float bend = noise(p * 0.35 + data.w * 7.0) * 11.0;
		float phase = p.x * 5.2 + p.y * 2.1 + bend;
		float grain = hash(floor(p * 38.0));
		col = sand * (0.95 + 0.06 * sin(phase) + 0.09 * (data.z - 0.5) + 0.07 * (grain - 0.5));
		col = mix(col, sand * 1.12, smoothstep(0.55, 0.9, noise(p * 0.6 + 3.0)) * 0.5);
		// Fugen: So sieht man, was mit einem Schritt wegbricht
		float edge = max(abs(spot.x), abs(spot.y));
		col *= 1.0 - 0.2 * smoothstep(0.545, 0.58, edge);
		NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(cos(phase) * 0.16, 0.0, cos(phase) * 0.06, 0.0)).xyz);
	} else {
		// Schnittkante: Schichten aus Sand und Stein
		float along = world.x + world.z;
		float band = depth + 0.05 * sin(along * 2.3) + 0.03 * noise(vec2(along * 3.0, 1.0));
		col = sand * (band > -0.14 ? 0.92 : (band > -0.24 ? 0.7 : (band > -0.33 ? 0.84 : 0.56)));
		col *= 0.92 + 0.14 * hash(floor(vec2(along * 9.0, depth * 14.0)));
	}
	col = mix(col, sand * vec3(0.5, 0.36, 0.3), press * 0.85);
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
