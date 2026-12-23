// Notenbahn von Klavier-Hero: schwarzer Klavierlack mit goldenen Kanten, je Taste eine Spur in ihrer Farbe. Unbeleuchtet,
// damit die Noten immer gleich gut zu lesen sind. press = eben angeschlagen (0..1 je Spur), mood = Farbe der eigenen Serie.
shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled;

uniform vec3 lane_colors[4] : source_color;
uniform vec4 press = vec4(0.0);
uniform vec3 mood : source_color = vec3(0.8, 0.83, 0.9);
uniform float energy = 0.0;
uniform float width = 4.3; // Meter
uniform float reach = 32.0;

void fragment() {
	float x = (UV.x - 0.5) * width; // Meter von der Mitte
	float far = (1.0 - UV.y) * reach; // Meter bis zur Trefferlinie
	float at = x + 2.0;
	int lane = clamp(int(floor(at)), 0, 3);
	float inside = abs(fract(at) - 0.5) * 2.0; // 0 = Mitte der Spur, 1 = Rand
	vec3 tint = lane_colors[lane];
	vec3 color = mix(vec3(0.012, 0.01, 0.022), vec3(0.022, 0.018, 0.045), 1.0 - inside);
	// Die Spur glimmt zur Trefferlinie hin in ihrer Farbe, nach einem Anschlag kurz stärker
	float near = exp(-far * 0.42);
	color += tint * (0.09 + 0.26 * press[lane]) * near * (1.0 - 0.6 * inside);
	color += tint * press[lane] * 0.05 * exp(-far * 0.08);
	// Trennlinien
	float line = abs(at - round(at));
	float thin = fwidth(at) * 0.9 + 0.012;
	color = mix(color, vec3(0.2, 0.18, 0.34), (1.0 - smoothstep(thin * 0.6, thin, line)) * step(0.5, at) * step(at, 3.5));
	// Zielfelder an der Trefferlinie
	vec2 box = abs(vec2(fract(at) - 0.5, far - 0.36)) - vec2(0.43, 0.3);
	float edge = max(box.x, box.y);
	color += tint * (1.0 - smoothstep(0.0, 0.035, abs(edge))) * (0.45 + press[lane]);
	// Goldkante mit laufendem Licht, bei langen Serien heller
	float rim = smoothstep(width * 0.5 - 0.13, width * 0.5 - 0.11, abs(x));
	float run = pow(0.5 + 0.5 * sin(far * 0.55 + TIME * 5.0), 10.0);
	color = mix(color, vec3(0.62, 0.36, 0.08) + mood * (run * (0.35 + 1.3 * energy) + 0.5 * energy), rim);
	ALBEDO = color;
}
