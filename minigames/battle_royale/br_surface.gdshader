// Alle festen Flächen auf der Insel von Mongo Royale in einem Material (br_mesher.gd). UV2.x sagt, was es ist, UV2.y die Höhe über
// dem Fuß, UV liegt in Metern auf der Fläche (Kisten: 0 bis 1). COLOR.a: Haube auf der Oberseite (1 keine, 0.6 Moos, 0.2 Schnee).
// Muster laufen in der Ferne aus, sonst flimmern sie. Statt gerechneten Rauschens eine kleine Textur: billig auf schwachen Karten.
shader_type spatial;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

const int PLASTER = 1;
const int WOOD = 2;
const int ROCK = 3;
const int LEAF = 4;
const int ROOF = 5;
const int RIBS = 6;
const int CRATE = 7;
const int BRICK = 8;
const int GLOW = 9;
const int METAL = 10;
const int FLOOR = 11;
const int BARK = 12;
const int ICE = 13;
const int STRIPES = 14;
const int LAVA = 15;
const int MUD = 16;

varying vec3 wpos;
varying vec3 wnormal;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 4375.85);
}

// 1 auf der Fläche, 0 in der Fuge; soft in Metern bzw. Anteil
float gap(float f, float width) {
	return smoothstep(0.0, width, f) * smoothstep(0.0, width, 1.0 - f);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	if (int(UV2.x + 0.5) == LEAF) {
		float sway = min(UV2.y, 4.0) * 0.02;
		VERTEX.x += sin(TIME * 1.6 + wpos.x * 0.35 + wpos.z * 0.2) * sway;
		VERTEX.z += cos(TIME * 1.3 + wpos.z * 0.35) * sway * 0.7;
	}
}

void fragment() {
	int kind = int(UV2.x + 0.5);
	vec3 base = COLOR.rgb;
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(16.0, 60.0, dist);
	vec2 spot = wpos.xz + wpos.yy * vec2(0.73, 0.41);
	float big = texture(noise_tex, spot * 0.027).r - 0.5;
	float fine = (texture(noise_tex, spot * 0.31).r - 0.5) * near;
	float rough = 0.9;
	float metal = 0.0;
	vec3 col = base * (1.0 + big * 0.22 + fine * 0.2);
	vec3 glow = vec3(0.0);
	if (kind == PLASTER) {
		float stain = smoothstep(1.1, 0.0, UV2.y + big * 1.4);
		col = mix(col, col * vec3(0.66, 0.6, 0.52), stain * 0.6);
	} else if (kind == WOOD || kind == FLOOR) {
		float wide = kind == FLOOR ? 0.3 : 0.26;
		float row = UV.y / wide;
		float id = floor(row);
		float along = UV.x / 2.4 + hash(vec2(id, 3.0));
		float tone = hash(vec2(id, floor(along)));
		float grain = texture(noise_tex, vec2(UV.x * 0.09 + tone, UV.y * 1.3)).r - 0.5;
		float line = gap(fract(row), 0.09) * mix(1.0, gap(fract(along), 0.012), 0.8);
		col = base * mix(1.0, (0.86 + 0.24 * tone + grain * 0.5) * mix(0.5, 1.0, line), max(near, 0.25));
		col *= 1.0 + big * 0.12;
	} else if (kind == ROCK) {
		float layer = texture(noise_tex, vec2(wpos.y * 0.19 + big * 0.25, 0.37)).r;
		col = base * (0.78 + 0.5 * layer + fine * 0.5);
	} else if (kind == LEAF) {
		float clump = texture(noise_tex, spot * 0.19).r;
		col = base * (0.62 + 0.75 * clump) * mix(0.82, 1.14, clamp(wnormal.y * 0.5 + 0.5, 0.0, 1.0));
		col.r *= 1.0 + big * 0.5;
	} else if (kind == ROOF) {
		float row = UV.y / 0.36;
		float id = floor(row);
		float across = UV.x / 0.3 + 0.5 * mod(id, 2.0);
		float tone = hash(vec2(id, floor(across)));
		float shape = 0.66 + 0.34 * smoothstep(0.0, 0.35, fract(row)) * gap(fract(across), 0.16);
		col = base * mix(1.0, (0.84 + 0.32 * tone) * shape, max(near, 0.2)) * (1.0 + big * 0.3);
	} else if (kind == RIBS) {
		float wave = sin(UV.x * 20.0);
		float rust = smoothstep(0.56, 0.72, texture(noise_tex, spot * vec2(0.12, 0.12)).r + 0.25 * smoothstep(0.5, 0.0, UV2.y));
		col = base * mix(0.92, 0.8 + 0.26 * wave, near) * (1.0 + big * 0.16);
		col = mix(col, vec3(0.2, 0.08, 0.035), rust * 0.6);
		rough = 0.6;
	} else if (kind == CRATE) {
		vec2 edge = min(UV, 1.0 - UV);
		float border = min(edge.x, edge.y);
		float frame = step(border, 0.12);
		float brace = step(abs(UV.x - UV.y), 0.085) * (1.0 - frame);
		float planks = gap(fract(UV.x * 6.0), 0.07);
		float tone = hash(vec2(floor(UV.x * 6.0), 1.0));
		float wood = texture(noise_tex, vec2(UV.x * 1.4, UV.y * 0.1)).r - 0.5;
		col = base * (0.62 + 0.16 * tone) * mix(0.55, 1.0, planks);
		col = mix(col, base * 1.12, max(frame, brace));
		col *= (1.0 + wood * 0.5) * mix(0.6, 1.0, smoothstep(0.0, 0.02, abs(border - 0.12))) * mix(0.7, 1.0, smoothstep(0.0, 0.03, border));
	} else if (kind == BRICK) {
		vec2 b = UV / vec2(0.62, 0.3);
		b.x += 0.5 * mod(floor(b.y), 2.0);
		float tone = hash(floor(b));
		float line = gap(fract(b.x), 0.06) * gap(fract(b.y), 0.12);
		col = base * mix(1.0, (0.8 + 0.36 * tone) * mix(0.62, 1.0, line), max(near, 0.3)) * (1.0 + big * 0.2);
	} else if (kind == GLOW) {
		col = vec3(0.0);
		glow = base * 1.9;
	} else if (kind == METAL) {
		rough = 0.42;
		metal = 0.35;
	} else if (kind == BARK) {
		float groove = texture(noise_tex, vec2(UV.x * 0.9, UV.y * 0.07)).r;
		col = base * (0.6 + 0.8 * groove);
	} else if (kind == ICE) {
		float crack = abs(texture(noise_tex, wpos.xz * 0.043).r - 0.5) + 0.6 * abs(texture(noise_tex, wpos.xz * 0.11).r - 0.5);
		col = mix(vec3(0.9, 0.98, 1.0), base * (0.9 + big * 0.5), smoothstep(0.005, 0.03, crack));
		col = mix(col, vec3(0.95), smoothstep(0.55, 0.75, texture(noise_tex, wpos.xz * 0.017).r) * 0.7);
		rough = 0.18;
	} else if (kind == STRIPES) { // Absperrung: schräge Streifen in der Farbe und Weiß
		col = mix(vec3(0.85), base, step(0.5, fract((UV.x + UV.y) * 1.6)));
	} else if (kind == LAVA) { // dunkle Kruste, in den Rissen glüht es und zieht langsam weiter
		float a = texture(noise_tex, wpos.xz * 0.05 + TIME * vec2(0.004, 0.002)).r;
		float b = texture(noise_tex, wpos.xz * 0.13 - TIME * vec2(0.003, 0.005)).r;
		float crack = smoothstep(0.13, 0.0, abs(a - 0.5) + abs(b - 0.5) * 0.7);
		col = vec3(0.05, 0.035, 0.035) * (0.7 + b);
		glow = base * (crack * 1.9 + smoothstep(0.55, 0.75, a) * 0.5);
	} else if (kind == MUD) { // stehendes Wasser: trüb, mit Entengrütze
		float weed = texture(noise_tex, wpos.xz * 0.09).r + (texture(noise_tex, wpos.xz * 0.5).r - 0.5) * 0.35;
		col = mix(base * (0.8 + big * 0.5), vec3(0.16, 0.27, 0.05), smoothstep(0.5, 0.58, weed));
		rough = mix(0.12, 0.8, smoothstep(0.5, 0.58, weed));
	}
	// Haube auf allem, was nach oben zeigt
	if (COLOR.a < 0.9 && kind != GLOW) {
		bool snow = COLOR.a < 0.4;
		float up = wnormal.y + fine * 0.5 + big * 0.35;
		float cap = snow ? smoothstep(0.42, 0.56, up) : smoothstep(0.72, 0.9, up);
		vec3 top = snow ? vec3(0.8, 0.86, 0.95) : vec3(0.11, 0.2, 0.05) * (1.0 + big);
		col = mix(col, top, cap);
		rough = mix(rough, 0.95, cap);
	}
	// Dunkler zum Boden hin
	col *= mix(0.68, 1.0, smoothstep(-0.15, 0.8, UV2.y));
	ALBEDO = clamp(col, 0.0, 1.0);
	EMISSION = glow;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.35;
}
