// Blick durchs Bootsfenster (U-Boot im Dunkeln): dunkler Rand, bei einem Treffer roter Alarm, versenkt ein blauer Schleier.
shader_type canvas_item;

uniform float alarm = 0.0;
uniform float flooded = 0.0;

void fragment() {
	vec2 p = abs(UV - 0.5) * 2.0;
	float edge = pow(length(pow(p, vec2(3.0))), 1.4);
	float rim = smoothstep(0.35, 1.5, edge);
	vec3 color = mix(vec3(0.0, 0.004, 0.008), vec3(0.95, 0.08, 0.05), alarm);
	float alpha = rim * (0.55 + 0.4 * alarm);
	float wave = 0.5 + 0.5 * sin(UV.x * 9.0 + TIME * 1.4 + sin(UV.y * 11.0 - TIME) * 1.5);
	color = mix(color, vec3(0.02, 0.2, 0.32) * (0.7 + 0.5 * wave), flooded * (1.0 - alarm * rim));
	COLOR = vec4(color, max(alpha, flooded * 0.5));
}
