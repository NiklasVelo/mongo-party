shader_type spatial;
// Leuchtende Flächen eines beschädigten Hauses: Der Strom ist weg. Mit harm.y (Brand) flackert Feuer hinter einzelnen Fenstern.
render_mode unshaded, cull_disabled;
#include "res://minigames/kaiju_alarm/shader/haus_bruch.gdshaderinc"

void vertex() {
	spot = VERTEX;
}

void fragment() {
	if (gone(spot)) {
		discard;
	}
	vec3 room = hash3(floor(vec3(spot.x * 0.6, (spot.y - 3.2) / 3.0, spot.z * 0.6)) + 80.0 + harm.w);
	float fire = harm.y * step(0.35, room.x);
	float flicker = 0.75 + 0.25 * sin(TIME * (7.0 + 6.0 * room.y) + room.z * 6.28);
	vec3 dead = COLOR.rgb * 0.08 + vec3(0.12, 0.13, 0.17);
	ALBEDO = to_linear(dead);
	if (FRONT_FACING) {
		ALBEDO = mix(ALBEDO, vec3(2.3, 0.62, 0.1) * flicker, fire);
	}
}
