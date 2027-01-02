// Rand der Zone: eine Wand aus Glut, unten dicht und hell, nach oben durchsichtig. Durch sie hindurch erkennt man Figuren weiter.
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D heights : repeat_disable, filter_linear;
// Lage der Höhenkarte: halbe Kantenlänge, Mitte der Insel und Felder je Seite
uniform float half_size = 128.0;
uniform vec2 middle = vec2(0.0);
uniform float cells = 128.0;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 at = (wpos.xz - middle + half_size) / (half_size * 2.0);
	float up = max(wpos.y - max(texture(heights, (clamp(at, 0.0, 1.0) * cells + 0.5) / (cells + 1.0)).r, -0.7), 0.0);
	vec2 along = vec2(wpos.x + wpos.z * 0.61, wpos.z - wpos.x * 0.61);
	float flow = texture(noise_tex, vec2(along.x * 0.021, wpos.y * 0.012 - TIME * 0.045)).r;
	float flow2 = texture(noise_tex, vec2(along.y * 0.034 + 0.4, wpos.y * 0.02 - TIME * 0.08)).r;
	float fire = (flow + flow2) * 0.5;
	float low = exp(-up * 0.32);
	float tongue = smoothstep(0.42, 0.6, fire + low * 0.22);
	// Gitter, damit man auch bei ruhigem Bild sieht, dass da eine Wand steht
	float rows = smoothstep(0.93, 1.0, abs(fract(wpos.y * 0.25 + 0.5) * 2.0 - 1.0));
	float dist = length(VERTEX);
	float close = smoothstep(0.6, 4.5, dist);
	// Bis gut Haushöhe deutlich, darüber kaum mehr: Sonst läge ein roter Schleier über dem ganzen Himmel
	float high = exp(-up * 0.075);
	float alpha = (0.07 + 0.24 * tongue + rows * 0.08) * high + 0.4 * low * tongue + 0.32 * exp(-up * 1.6);
	alpha *= mix(0.3, 1.0, close) * smoothstep(60.0, 30.0, up);
	vec3 col = mix(vec3(1.0, 0.1, 0.05), vec3(1.0, 0.33, 0.08), clamp(low + tongue * 0.3, 0.0, 1.0));
	ALBEDO = col * (1.0 + 0.9 * low * tongue);
	ALPHA = clamp(alpha, 0.0, 0.72);
}
