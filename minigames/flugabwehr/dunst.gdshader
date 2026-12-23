// Nebelbank: weiche Schwaden auf einer Fläche, die sich um die Hochachse zur Kamera dreht. Viele davon als MultiMesh
// (dunst.gd). Je Bank: COLOR = Farbe und Dichte, INSTANCE_CUSTOM.x = Saat.
// Läuft an Boden, Wänden und Figuren weich aus (Tiefenpuffer) und verschwindet dicht vor der Kamera.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;

varying flat float bank_seed;
varying flat vec2 size;
varying flat float near_fade;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	bank_seed = INSTANCE_CUSTOM.x * 50.0;
	size = vec2(length(MODEL_MATRIX[0].xyz), length(MODEL_MATRIX[1].xyz));
	vec3 at = MODEL_MATRIX[3].xyz;
	at.x += sin(TIME * 0.05 + bank_seed) * size.x * 0.12; // zieht langsam hin und her
	vec3 to = INV_VIEW_MATRIX[3].xyz - at;
	float away = length(to.xz);
	near_fade = smoothstep(5.0, 24.0, away);
	vec3 fwd = normalize(vec3(to.x, 0.0, to.z) + vec3(0.0001));
	vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), fwd));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side * size.x, 0.0), vec4(0.0, size.y, 0.0, 0.0), vec4(fwd, 0.0), vec4(at, 1.0));
	if (near_fade <= 0.0) {
		VERTEX = vec3(0.0); // ganz nah: gar nicht erst zeichnen
	}
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = 1.0 - UV.y;
	vec2 p = vec2(UV.x * size.x, y * size.y * 1.8) * 0.085 + bank_seed;
	float n = noise(p + vec2(TIME * 0.06, 0.0)) * 0.55 + noise(p * 2.3 + vec2(TIME * 0.11, -TIME * 0.03)) * 0.3
			+ noise(p * 4.9 - vec2(TIME * 0.09, 0.0)) * 0.15;
	float body = (1.0 - x * x) * smoothstep(1.0, 0.25, y + (0.5 - n) * 0.8) * smoothstep(0.0, 0.08, y);
	float depth = textureLod(depth_texture, SCREEN_UV, 0.0).r;
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec4 ndc = vec4(vec3(SCREEN_UV, depth) * 2.0 - 1.0, 1.0);
#else
	vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth, 1.0);
#endif
	vec4 view = INV_PROJECTION_MATRIX * ndc;
	float behind = -view.z / view.w + VERTEX.z; // Abstand zu dem, was dahinter liegt
	ALBEDO = COLOR.rgb * (0.75 + 0.5 * n);
	ALPHA = clamp(body * smoothstep(0.18, 0.58, n) * COLOR.a * near_fade * smoothstep(0.0, 5.0, behind), 0.0, 1.0);
}
