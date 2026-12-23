// Spielball: gepanzerte Kugel aus zwölf Platten; die Fugen leuchten in der Farbe des Teams, das zuletzt dran war.
shader_type spatial;

uniform vec3 plate : source_color = vec3(0.93, 0.94, 0.97);
uniform vec3 core : source_color = vec3(0.2, 0.22, 0.3);
uniform vec3 glow : source_color = vec3(1.0, 0.9, 0.6);
uniform float heat = 0.0; // 0..1 nach Tempo

varying vec3 dir;

void vertex() {
	dir = normalize(VERTEX);
}

void fragment() {
	vec3 d = normalize(dir);
	const float A = 0.5257311;
	const float B = 0.8506508;
	vec3 q = abs(d);
	// Die zwölf Plattenmitten sind die Ecken eines Ikosaeders
	float c1 = dot(q, vec3(0.0, A, B));
	float c2 = dot(q, vec3(A, B, 0.0));
	float c3 = dot(q, vec3(B, 0.0, A));
	float best = max(c1, max(c2, c3));
	float second = max(min(c1, c2), min(max(c1, c2), c3));
	float mirror = best == c1 ? dot(q, vec3(0.0, -A, B)) : (best == c2 ? dot(q, vec3(-A, B, 0.0)) : dot(q, vec3(B, 0.0, -A)));
	float gap = best - max(second, mirror);
	float seam = 1.0 - smoothstep(0.03, 0.05, gap);
	float hub = smoothstep(0.955, 0.962, best);
	float rim = smoothstep(0.94, 0.945, best) - hub;
	ALBEDO = mix(mix(plate, core, max(hub, rim)), glow * 0.5, seam);
	EMISSION = glow * (seam * (1.1 + 1.6 * heat) + rim * (0.7 + heat));
	ROUGHNESS = 0.4;
	METALLIC = 0.1;
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION += glow * fresnel * (0.25 + 0.6 * heat);
}
