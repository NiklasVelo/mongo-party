// Gemeinsam für haus_schaden und haus_licht (kaiju_schaden.gd): welcher Teil des Hauses fehlt. Lagen im Haus (Fuß = 0).
// bite_*: herausgebrochene Ecken; keep_*: beim Einsturz zeigt jedes Bruchstück nur seinen Teil desselben Netzes.
instance uniform vec3 bite_a_lo = vec3(99.0);
instance uniform vec3 bite_a_hi = vec3(98.0);
instance uniform vec3 bite_b_lo = vec3(99.0);
instance uniform vec3 bite_b_hi = vec3(98.0);
instance uniform vec3 keep_lo = vec3(-99.0);
instance uniform vec3 keep_hi = vec3(99.0);
// x: Risse 0..1, y: Ruß und Glut 0..1, z: Höhe des Hauses, w: Versatz des Musters
instance uniform vec4 harm = vec4(0.0, 0.0, 10.0, 0.0);

// Darüber ist alles weg: Aufbauten auf flachen Dächern (Bäume, Wassertürme), die sonst über der Bruchstelle schwebten
instance uniform float roof_top = 99.0;

varying vec3 spot;

vec3 hash3(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.xxy + p.yxx) * p.zyx);
}

// Bruchkante in Ziegelstufen. Alle Bruchstücke rechnen mit demselben Feld, die Kanten passen also ineinander.
bool gone(vec3 p) {
	if (p.y > roof_top) {
		return true;
	}
	vec3 jag = hash3(floor((p + vec3(0.11, 0.13, 0.07)) / vec3(0.72, 0.42, 0.72)) + 50.0) * vec3(0.7, 0.8, 0.7);
	if (all(greaterThan(p, bite_a_lo + jag)) && all(lessThan(p, bite_a_hi - jag))) {
		return true;
	}
	if (all(greaterThan(p, bite_b_lo + jag)) && all(lessThan(p, bite_b_hi - jag))) {
		return true;
	}
	vec3 q = p + jag - 0.4;
	return any(lessThan(q, keep_lo)) || any(greaterThanEqual(q, keep_hi));
}

vec3 to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
}
