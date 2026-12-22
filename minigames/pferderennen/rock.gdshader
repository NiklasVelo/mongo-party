// Faltenrock: UV.x = rundherum (0 = vorn), UV.y = Bund (0) bis Saum (1). Die Schenkel heben den Stoff an
// (leg_l, leg_r = Winkel nach vorn relativ zum Rumpf), damit beim Laufen nichts durchsticht.
// motif: 0 Kometenflammen, 1 Wellen, 2 Blitze, 3 Zielflagge, 4 Zuckerguss
shader_type spatial;
render_mode cull_disabled;

uniform vec3 base : source_color = vec3(0.7, 0.1, 0.15);
uniform vec3 accent : source_color = vec3(1.0, 0.6, 0.2);
uniform vec3 extra : source_color = vec3(1.0);
uniform int motif = 0;
uniform float leg_l = 0.0;
uniform float leg_r = 0.0;
uniform float flow = 0.0;
uniform float len = 0.27;

const float PLEATS = 16.0;

vec3 cloth(vec2 uv) {
	float a = uv.x * TAU;
	vec2 dir = vec2(sin(a), -cos(a));
	float push_l = leg_l * -dir.y * (0.6 - 0.4 * dir.x);
	float push_r = leg_r * -dir.y * (0.6 + 0.4 * dir.x);
	float lift = 0.5 + clamp(max(max(push_l, push_r), 0.0) * 0.95, 0.0, 1.35);
	lift += flow * 0.12 * sin(TIME * 13.0 + a * 3.0) * uv.y;
	float fold = abs(fract(uv.x * PLEATS) - 0.5) * 2.0;
	float out_by = 0.012 + sin(lift) * len * uv.y + (fold - 0.5) * 0.035 * uv.y;
	vec2 waist = dir * vec2(0.148, 0.128);
	return vec3(waist.x + dir.x * out_by, 0.1 - cos(lift) * len * uv.y, waist.y + dir.y * out_by);
}

void vertex() {
	vec3 p = cloth(UV);
	vec3 du = cloth(UV + vec2(0.006, 0.0)) - cloth(UV - vec2(0.006, 0.0));
	vec3 dv = cloth(UV + vec2(0.0, 0.05)) - cloth(UV - vec2(0.0, 0.05));
	VERTEX = p;
	vec3 n = normalize(cross(du, dv) + vec3(0.0, 0.00001, 0.0));
	NORMAL = dot(n, vec3(sin(UV.x * TAU), 0.2, -cos(UV.x * TAU))) < 0.0 ? -n : n;
}

void fragment() {
	vec2 u = UV;
	vec3 col = base;
	if (motif == 0) {
		float flame = 0.62 + 0.2 * abs(sin(u.x * TAU * 5.0)) + 0.08 * sin(u.x * TAU * 13.0);
		col = mix(col, accent, step(flame, u.y));
		col = mix(col, extra, step(flame + 0.14, u.y));
	} else if (motif == 1) {
		float w1 = 0.5 + 0.06 * sin(u.x * TAU * 8.0);
		float w2 = 0.74 + 0.06 * sin(u.x * TAU * 8.0 + 2.0);
		col = mix(col, accent, step(w1, u.y));
		col = mix(col, extra, step(abs(u.y - w1), 0.025) + step(w2, u.y) * step(u.y, w2 + 0.09));
	} else if (motif == 2) {
		float cell = fract(u.x * 8.0) - 0.5;
		float bolt = cell + (u.y < 0.55 ? (u.y - 0.4) * 0.8 : (u.y - 0.78) * 0.8);
		col = mix(col, accent, step(abs(bolt), 0.09 * smoothstep(0.98, 0.6, u.y)) * step(0.22, u.y));
		col = mix(col, extra, step(0.9, u.y));
	} else if (motif == 3) {
		vec2 g = floor(vec2(u.x * 40.0, (u.y - 0.62) * 9.0));
		float check = mod(g.x + g.y, 2.0);
		col = mix(col, mix(extra, accent, check), step(0.62, u.y) * step(u.y, 0.84));
		col = mix(col, extra, step(0.92, u.y));
	} else {
		float drip = 0.34 + 0.16 * abs(sin(u.x * TAU * 6.0)) + 0.1 * sin(u.x * TAU * 5.0);
		col = mix(col, accent, step(u.y, drip));
		vec2 g = vec2(u.x * 44.0, u.y * 9.0);
		float h = fract(sin(dot(floor(g), vec2(12.99, 78.23))) * 43758.5);
		float sprinkle = step(0.62, h) * step(length((fract(g) - 0.5) * vec2(1.0, 2.2)), 0.3);
		col = mix(col, mix(vec3(1.0, 0.85, 0.3), extra, step(0.8, h)), sprinkle * step(u.y, drip - 0.04));
		col = mix(col, extra, step(0.9, u.y));
	}
	col = mix(col, vec3(0.13, 0.07, 0.14), step(0.975, u.y)); // Umriss am Saum
	ALBEDO = FRONT_FACING ? col : base * 0.45;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float lit = smoothstep(0.1, 0.14, dot(NORMAL, LIGHT) * min(ATTENUATION, 1.0));
	DIFFUSE_LIGHT += mix(vec3(0.22, 0.16, 0.28), vec3(1.0), lit) * LIGHT_COLOR / PI;
}
