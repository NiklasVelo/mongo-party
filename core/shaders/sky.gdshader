// Himmel mit ziehenden Wolken. Ersetzt automatisch jeden ProceduralSky (siehe VisualStyle)
// und übernimmt dessen Farben. Wolken: Rauschen auf eine gedachte Wolkendecke projiziert,
// mit harter Kante (flacher Comic-Look) und hellerer Oberseite. Ohne Texturen.
shader_type sky;

uniform vec4 top_color : source_color = vec4(0.35, 0.55, 0.85, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.8, 0.85, 0.9, 1.0);
uniform vec4 ground_horizon_color : source_color = vec4(0.8, 0.85, 0.9, 1.0);
uniform vec4 ground_bottom_color : source_color = vec4(0.3, 0.3, 0.3, 1.0);
uniform vec4 cloud_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float cloud_cover = 0.52;
uniform float cloud_speed = 0.006;
uniform float sky_curve = 0.15;
uniform float energy = 1.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
			mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 4; i++) {
		v += noise(p) * a;
		p *= 2.03;
		a *= 0.5;
	}
	return v;
}

void sky() {
	vec3 d = EYEDIR;
	vec3 col;
	if (d.y >= 0.0) {
		col = mix(horizon_color.rgb, top_color.rgb, clamp(pow(d.y, sky_curve * 3.0), 0.0, 1.0));
	} else {
		col = mix(ground_horizon_color.rgb, ground_bottom_color.rgb, clamp(pow(-d.y, 0.4), 0.0, 1.0));
	}
	// Sonne: Scheibe und weicher Hof
	if (LIGHT0_ENABLED) {
		float s = max(dot(d, LIGHT0_DIRECTION), 0.0);
		col += LIGHT0_COLOR * (smoothstep(0.9993, 0.9996, s) * 3.0 + pow(s, 120.0) * 0.25);
	}
	// Wolken (nicht im Cubemap-Pass, der für Reflexionen/Umgebungslicht genutzt wird)
	if (d.y > 0.0 && !AT_CUBEMAP_PASS) {
		vec2 uv = d.xz / (d.y + 0.12) * 0.7 + vec2(TIME * cloud_speed, TIME * cloud_speed * 0.4);
		float n = fbm(uv);
		float mask = smoothstep(cloud_cover, cloud_cover + 0.03, n) * smoothstep(0.0, 0.12, d.y);
		float shade = smoothstep(cloud_cover + 0.02, cloud_cover + 0.2, fbm(uv + vec2(0.04, 0.06)));
		vec3 cc = mix(cloud_color.rgb * mix(horizon_color.rgb, vec3(1.0), 0.4) * 0.82, cloud_color.rgb, shade);
		col = mix(col, cc, mask * 0.92);
	}
	COLOR = col * energy;
}
