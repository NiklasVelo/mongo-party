// Alles unter der Erde in Mongo Royale (br_metro_view.gd). Tageslicht gibt es dort nicht, deshalb rechnet der Shader das Licht selbst:
// COLOR.a ist die Helligkeit der Lampen an dieser Stelle, dazu kommen die Scheinwerfer der Züge. So sieht man den Schein im Tunnel,
// bevor der Zug kommt, ohne eine einzige echte Lampe. UV2.x = Art der Fläche, UV in Metern.
shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
// Je Zug: Lage der Scheinwerfer und Richtung
uniform vec3 lamp_at[2];
uniform vec3 lamp_way[2];

const int TILE = 1;
const int CONCRETE = 2;
const int SLABS = 3;
const int BALLAST = 4;
const int GLOW = 5;
const int METAL = 6;
const int STRIPE = 7;
const int BEAM = 8;

varying vec3 wpos;
varying vec3 wnormal;

float gap(float f, float width) {
	return smoothstep(0.0, width, f) * smoothstep(0.0, width, 1.0 - f);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	int kind = int(UV2.x + 0.5);
	vec3 col = COLOR.rgb;
	float near = 1.0 - smoothstep(8.0, 34.0, length(VERTEX));
	vec2 spot = wpos.xz + wpos.yy * vec2(0.73, 0.41);
	float big = texture(noise_tex, spot * 0.05).r - 0.5;
	float fine = texture(noise_tex, spot * 0.6).r - 0.5;
	if (kind == TILE) {
		vec2 t = UV / vec2(0.3, 0.15);
		t.x += 0.5 * mod(floor(t.y), 2.0);
		float line = gap(fract(t.x), 0.06) * gap(fract(t.y), 0.12);
		col *= mix(1.0, mix(0.66, 1.0, line), near) * (1.0 + big * 0.12);
	} else if (kind == CONCRETE) {
		col *= 1.0 + big * 0.5 + fine * 0.25;
	} else if (kind == SLABS) {
		vec2 t = UV / 0.6;
		float line = gap(fract(t.x), 0.03) * gap(fract(t.y), 0.03);
		col *= mix(1.0, mix(0.7, 1.0, line), near) * (1.0 + big * 0.18 + fine * 0.12);
	} else if (kind == BALLAST) {
		col *= 0.75 + texture(noise_tex, wpos.xz * 1.3).r * 0.9 * near + 0.25 * (1.0 - near) + big * 0.4;
	} else if (kind == METAL) {
		col *= 1.0 + big * 0.15;
	} else if (kind == STRIPE) { // Blindenleitstreifen: Noppen
		vec2 t = fract(UV / 0.1) - 0.5;
		col *= mix(1.0, 0.8 + 0.35 * smoothstep(0.42, 0.25, length(t)), near);
	}
	// Decke und Seiten dunkler als der Boden
	float shade = mix(0.72, 1.0, clamp(wnormal.y * 0.5 + 0.62, 0.0, 1.0)) * (0.94 + 0.06 * wnormal.x);
	vec3 light = vec3(1.0, 0.965, 0.9) * COLOR.a * shade;
	for (int i = 0; i < 2; i++) {
		vec3 way = wpos - lamp_at[i];
		float dist = max(length(way), 0.5);
		vec3 dir = way / dist;
		float cone = smoothstep(0.55, 0.97, dot(dir, lamp_way[i]));
		float hit = 0.45 + 0.55 * max(dot(wnormal, -dir), 0.0);
		// Der Kegel selbst, dazu der Schein, der von den Wänden um die Biegung kommt
		float beam = cone * hit * 3.2 / (1.0 + dist * dist * 0.0016) * smoothstep(90.0, 50.0, dist);
		float spill = smoothstep(-0.1, 0.7, dot(dir, lamp_way[i])) * exp(-dist * 0.045) * 0.9;
		light += vec3(1.0, 0.9, 0.66) * (beam + spill);
	}
	ALBEDO = kind == BEAM ? col * 5.0 : (kind == GLOW ? col * 1.7 : col * light);
}
