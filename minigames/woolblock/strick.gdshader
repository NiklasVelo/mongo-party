// Gestrickte Wolle: Reihen aus V-Maschen, Rand mit dicker Naht. Die Grundfarbe bleibt klar erkennbar,
// denn nach ihr wird gespielt. wrap = 1 für Wollknäuel (gewickelte Fäden statt Maschen).
shader_type spatial;

uniform vec3 tint : source_color = vec3(0.9, 0.2, 0.2);
uniform float half_size = 1.47;
uniform float wrap = 0.0;

varying vec3 local;
varying vec3 face;

void vertex() {
	local = VERTEX;
	face = NORMAL;
}

void fragment() {
	float light;
	if (wrap > 0.5) {
		vec3 d = normalize(local);
		float patch_id = floor(d.x * 1.5 + 2.0) + floor(d.y * 1.5 + 2.0) * 3.0;
		vec3 axis = normalize(vec3(sin(patch_id * 2.1), cos(patch_id * 1.3), sin(patch_id * 4.7)));
		light = 0.5 + 0.5 * sin(dot(d, axis) * 46.0);
	} else {
		vec2 p = face.y > 0.5 || face.y < -0.5 ? local.xz : (abs(face.x) > 0.5 ? local.zy : local.xy);
		vec2 q = p * vec2(4.0, 5.0);
		float x = fract(q.x) - 0.5;
		float stitch = fract(q.y + abs(x) * 1.3);
		light = smoothstep(0.0, 0.3, stitch) * smoothstep(1.0, 0.7, stitch) * smoothstep(0.0, 0.1, abs(x)) * smoothstep(0.5, 0.42, abs(x));
		if (face.y > 0.5) {
			float edge = max(abs(p.x), abs(p.y));
			float along = abs(p.x) > abs(p.y) ? p.y : p.x;
			float seam = step(half_size - 0.16, edge);
			light = mix(light, 0.35 + 0.65 * abs(sin(along * 14.0)), seam);
		}
	}
	ALBEDO = tint * mix(0.52, 0.8, light); // dunkel genug, dass Orange im Sonnenlicht nicht gelb wird
	ROUGHNESS = 1.0;
	SPECULAR = 0.1;
	float fuzz = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = tint * fuzz * 0.08;
}
