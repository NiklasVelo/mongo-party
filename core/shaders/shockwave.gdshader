shader_type canvas_item;
// Druckwelle hinter den Zahlen 3-2-1-Los (ui/round_overlay.gd): Ring und Strahlen in der Farbe der Zahl, das
// Spielbild dahinter wird am Ring kurz verzerrt. t = Sekunden seit der Zahl.

uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float t = 9.0;
uniform float aspect = 1.78;
uniform vec4 tint : source_color = vec4(1.0, 0.8, 0.25, 1.0);

void fragment() {
	vec2 p = (UV - 0.5) * vec2(aspect, 1.0) * 2.0;
	float r = length(p);
	float fade = exp(-t * 3.6);
	float front = 0.15 + 2.2 * (1.0 - exp(-t * 2.4));
	float ring = exp(-pow((r - front) * 7.0, 2.0)) * fade;
	vec2 dir = p / max(r, 0.001);
	vec3 col = textureLod(screen, SCREEN_UV - vec2(dir.x / aspect, dir.y) * ring * 0.05, 0.0).rgb;
	float ang = atan(p.y, p.x);
	float rays = smoothstep(0.72, 1.0, sin(ang * 18.0 + t * 2.0)) * smoothstep(front + 0.1, front - 0.7, r) * smoothstep(0.12, 0.4, r);
	float core = exp(-r * r * 9.0) * fade;
	col = mix(col, tint.rgb, clamp(ring * 0.75 + rays * fade * 0.45 + core * 0.5, 0.0, 0.9));
	float alpha = smoothstep(0.004, 0.05, ring + rays * fade + core);
	COLOR = vec4(col, alpha);
}
