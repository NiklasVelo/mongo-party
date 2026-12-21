extends RefCounted
## Kamera für die Figurenvorschau (Spind, Shop): rückt so weit weg, dass Figur und Sockel ganz im
## Bild sind, egal wie breit oder hoch das Vorschaufenster gerade ist. Blick nach +Z.

## Figur samt Hut und Sockel (Sockel: Radius 0.95, Oberkante 0, Unterkante -0.12).
const FIGURE := { "bottom": -0.14, "top": 2.5, "radius": 0.97 }
## Schuhe: Figur bis zur Hüfte, Sockel ganz.
const FEET := { "bottom": -0.14, "top": 1.15, "radius": 0.97 }
## Kart und Flugzeug: größer, aber flach.
const VEHICLE := { "bottom": -0.14, "top": 1.9, "radius": 2.1 }
## Rand um das Motiv, Anteil des halben Blickwinkels.
const MARGIN := 0.9


## pitch < 0: Blick schräg von oben. aspect: Breite / Höhe des Vorschaufensters.
static func frame(camera: Camera3D, box: Dictionary, pitch: float, aspect: float) -> void:
	var half_v := deg_to_rad(camera.fov) / 2.0 * MARGIN
	var half_h := atan(tan(deg_to_rad(camera.fov) / 2.0) * maxf(aspect, 0.1)) * MARGIN
	var bottom: float = box["bottom"]
	var top: float = box["top"]
	var radius: float = box["radius"]
	var center := Vector3(0, (bottom + top) / 2.0, 0)
	camera.rotation = Vector3(pitch, PI, 0)
	var basis := Basis.from_euler(camera.rotation)
	var back := basis.z
	var corners: Array[Vector3] = []
	for y: float in [bottom, top]:
		for x: float in [-radius, radius]:
			for z: float in [-radius, radius]:
				corners.append(Vector3(x, y, z))
	var distance := 1.0
	while distance < 40.0:
		var position := center + back * distance
		var fits := true
		for corner in corners:
			var local := basis.inverse() * (corner - position) # Kamera schaut nach -Z (lokal)
			if local.z >= -0.05 or absf(atan(local.y / -local.z)) > half_v \
					or absf(atan(local.x / -local.z)) > half_h:
				fits = false
				break
		if fits:
			camera.position = position
			return
		distance += 0.05
	camera.position = center + back * distance
