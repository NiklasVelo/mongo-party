shader_type canvas_item;
// Leuchtrahmen einer Karte (ui/vote_screen.gd), liegt auf einem ColorRect, das ringsum margin Pixel
// größer ist als die Karte: weiches Glühen, ein Licht, das um den Rand läuft, und ein Glanzstreifen
// über der Fläche. active 0 = nur dünner Rand, 1 = gewählt.

uniform float time = 0.0;
uniform vec2 rect_size = vec2(400.0, 420.0);
uniform float margin = 40.0;
uniform float radius = 18.0;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.25, 1.0);
uniform float active = 0.0;
uniform float flash = 0.0;
uniform bool self_time = false; // Zeit selbst zählen (PartyTheme.glow)

float box(vec2 p, vec2 half_size, float r) {
	vec2 q = abs(p) - half_size + r;
	return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

void fragment() {
	float now = self_time ? TIME : time;
	vec2 p = (UV - 0.5) * rect_size;
	vec2 half_size = rect_size * 0.5 - margin;
	float d = box(p, half_size, radius);
	float ang = atan(p.y * half_size.x / half_size.y, p.x) / 6.2831853;

	float width = mix(1.5, 4.0, active);
	float line = 1.0 - smoothstep(width - 1.0, width + 1.0, abs(d));
	// Zwei Lichter laufen gegenüber um den Rand
	float run = fract(ang * 2.0 - now * mix(0.12, 0.45, active));
	float light = pow(run, 5.0);
	float glow = exp(-max(d, 0.0) / mix(7.0, 15.0, active)) * step(0.0, d);
	float pulse = 0.8 + 0.2 * sin(now * 4.0);

	float alpha = line * (0.45 + 0.55 * active) + line * light;
	alpha += glow * (0.10 + active * 0.55 * pulse + light * 0.45);
	vec3 col = mix(tint.rgb, vec3(1.0), clamp(line * light * 0.8 + flash * 0.6, 0.0, 1.0));

	// Glanzstreifen über der Karte
	float inside = 1.0 - smoothstep(-1.0, 0.0, d);
	float s = dot(p / rect_size, normalize(vec2(1.0, 0.45)));
	float sweep = exp(-pow((s - (fract(now * 0.22) * 3.0 - 1.4)) * 11.0, 2.0));
	alpha += inside * (sweep * mix(0.06, 0.2, active) + flash * 0.75);
	COLOR = vec4(col, clamp(alpha, 0.0, 1.0) * tint.a);
}
