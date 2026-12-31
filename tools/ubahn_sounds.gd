extends "res://tools/kar98k_sounds.gd"
## Schneidet die Geräusche der U-Bahn (Mongo Royale) aus echten CC0-Aufnahmen von freesound.org (Quellen mit URL und Urheber in
## assets/sounds/QUELLEN.md) und speichert sie als 16-Bit-Mono-WAV:
##   ubahn_fahrt     Fahrt im Wagen, Schleife (Sound 474747)
##   ubahn_grollen   ein Zug kommt durch den Tunnel, tiefes Grollen, Schleife (Sound 124011)
##   ubahn_bremse    Bremsen quietschen (Sound 160540)
##   ubahn_tuer_auf  Türen gehen auf (Sound 121878)
##   ubahn_tuer_zu   Warnton (selbst erzeugt), dann schließen die Türen (Sound 825946)
##   ubahn_gong      Gong vor der Durchsage (Sound 419491)
## Die Aufnahmen liegen nicht im Repo. Ihre HQ-Vorschauen (OGG, Dateinamen wie auf freesound) in einen Ordner laden und aufrufen:
##   godot --headless --path . --script tools/ubahn_sounds.gd -- ORDNER

const RIDE := "474747_3902754-hq.ogg"
const TUNNEL := "124011_296888-hq.ogg"
const BRAKES := "160540_764466-hq.ogg"
const DOORS_OPEN := "121878_637126-hq.ogg"
const DOORS_CLOSE := "825946_13767615-hq.ogg"
const CHIME := "419491_4284968-hq.ogg"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Ordner mit den Aufnahmen fehlt: ... --script tools/ubahn_sounds.gd -- ORDNER")
		quit(1)
		return
	_dir = args[0]
	_save_loudness("ubahn_fahrt", _seamless(_cut(_load(RIDE), 59.0, 69.0), 1.5), -14.0)
	_save_loudness("ubahn_grollen", _seamless(_cut(_load(TUNNEL), 8.5, 15.0), 1.2), -13.0)
	var squeal := _cut(_load(BRAKES), 2.05, 4.45)
	_save_loudness("ubahn_bremse", _fade(_overlap(squeal, squeal, 1.0), 0.5, 0.35), -16.0)
	_save_loudness("ubahn_tuer_auf", _fade(_cut(_load(DOORS_OPEN), 1.35, 3.1), 0.02, 0.5), -16.0)
	_save_loudness("ubahn_tuer_zu", _closing(_cut(_load(DOORS_CLOSE), 29.62, 30.85)), -15.0)
	_save_loudness("ubahn_gong", _fade(_cut(_load(CHIME), 0.0, 2.45), 0.002, 0.4), -16.0)
	quit()


## Ende in den Anfang überblenden, dann läuft es als Schleife ohne Naht.
func _seamless(data: PackedFloat32Array, blend: float) -> PackedFloat32Array:
	var n := int(blend * RATE)
	var out := data.slice(0, data.size() - n)
	for i in n:
		var f := float(i) / n
		out[i] = data[i] * sqrt(f) + data[data.size() - n + i] * sqrt(1.0 - f)
	return out


## Zwei Stücke, die sich um blend Sekunden überlappen.
func _overlap(a: PackedFloat32Array, b: PackedFloat32Array, blend: float) -> PackedFloat32Array:
	var n := int(blend * RATE)
	var out := a.duplicate()
	var start := a.size() - n
	out.resize(start + b.size())
	for i in b.size():
		var f := minf(1.0, float(i) / n)
		out[start + i] = (out[start + i] * sqrt(1.0 - f) if i < n else 0.0) + b[i] * sqrt(f)
	return out


## Drei Pieptöne, nach 1,2 s die Türen.
func _closing(doors: PackedFloat32Array) -> PackedFloat32Array:
	var peak := 0.0001
	for v in doors:
		peak = maxf(peak, absf(v))
	var out := PackedFloat32Array()
	out.resize(int(1.2 * RATE) + doors.size())
	for beep in 3:
		var from := int(beep * 0.34 * RATE)
		var count := int(0.17 * RATE)
		for i in count:
			var t := float(i) / RATE
			var edge := minf(1.0, minf(float(i), float(count - i)) / (0.006 * RATE))
			out[from + i] += (sin(TAU * 1180.0 * t) + 0.3 * sin(TAU * 2360.0 * t)) * 0.3 * edge
	var faded := _fade(doors, 0.03, 0.3)
	for i in faded.size():
		out[int(1.2 * RATE) + i] += faded[i] / peak * 0.8
	return out
