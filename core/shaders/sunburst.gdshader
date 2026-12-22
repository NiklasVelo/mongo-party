shader_type spatial;
// Strahlenkranz hinter dem Thron (ui/victory_screen.gd): drehende Strahlen in der Farbe des Siegers, Ringe, die nach
// außen laufen, und Glitzer. Auf einer Fläche, die zur Kamera zeigt.
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;

uniform vec3 tint : source_color = vec3(1.0, 0.8, 0.25);

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r = length(p);
	float ang = atan(p.y, p.x);
	float rays = smoothstep(0.25, 0.9, sin(ang * 12.0 + TIME * 0.35)) * 0.6 + smoothstep(0.4, 1.0, sin(ang * 7.0 - TIME * 0.5)) * 0.4;
	float ring = smoothstep(0.08, 0.0, abs(fract(r * 1.6 - TIME * 0.18) - 0.5)) * 0.25;
	vec2 g = p * 16.0;
	vec2 cell = floor(g);
	float h = hash(cell);
	float spark = smoothstep(0.16, 0.0, length(fract(g) - 0.5)) * step(0.86, h) * pow(0.5 + 0.5 * sin(TIME * 3.0 + h * 60.0), 6.0);
	float fade = smoothstep(1.0, 0.15, r);
	ALBEDO = tint * (rays * 0.34 + ring + 0.22 * exp(-r * r * 7.0)) * fade + vec3(1.0, 0.95, 0.8) * spark * fade;
}
