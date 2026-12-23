// Publikum (minigames/shared/crowd.gd): eine Person je Instanz, Hüpfen und Armeheben rechnet die Grafikkarte.
// UV.x sagt, welches Körperteil: 0 = Rumpf (Farbe der Instanz), 1 = Kopf (Haut), 2 = Arm.
// INSTANCE_CUSTOM: x = Takt-Versatz, y = Hautton, z = Block, w = Temperament.
shader_type spatial;
render_mode specular_disabled;

uniform float beat = 0.0;
uniform float mood = 0.0;
uniform float cheer[8];

const float SHOULDER = 0.98;

varying vec3 tint;

void vertex() {
	float wild = cheer[int(INSTANCE_CUSTOM.z + 0.5)];
	float phase = INSTANCE_CUSTOM.x * TAU;
	float eager = INSTANCE_CUSTOM.w;
	// Ab halber Stimmung heben die Ersten die Arme, beim Jubel fast alle
	float raise = clamp(max(smoothstep(eager, eager + 0.25, mood * 1.1 - 0.15), wild * 1.3 - eager * 0.3), 0.0, 1.0);
	if (UV.x > 1.5) {
		float a = raise * 2.75 + sin(beat * 1.3 + phase) * (0.06 + 0.25 * raise);
		float c = cos(a);
		float s = sin(a);
		vec3 arm = VERTEX - vec3(0.0, SHOULDER, 0.0);
		VERTEX = vec3(arm.x, arm.y * c - arm.z * s + SHOULDER, arm.y * s + arm.z * c);
		NORMAL = vec3(NORMAL.x, NORMAL.y * c - NORMAL.z * s, NORMAL.y * s + NORMAL.z * c);
	}
	float power = max(mood * (0.35 + 0.65 * eager), wild);
	VERTEX.y += abs(sin(beat + phase)) * (0.015 + 0.3 * power);
	VERTEX.x += sin(beat * 0.5 + phase) * 0.03 * VERTEX.y;
	vec3 skin = mix(vec3(0.95, 0.72, 0.56), vec3(0.32, 0.19, 0.12), INSTANCE_CUSTOM.y);
	vec3 srgb = UV.x > 0.5 && UV.x < 1.5 ? skin : COLOR.rgb;
	tint = pow(srgb, vec3(2.2));
}

void fragment() {
	ALBEDO = tint;
	ROUGHNESS = 0.9;
}
