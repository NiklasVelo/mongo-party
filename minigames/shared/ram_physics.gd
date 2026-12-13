extends RefCounted
## Rammphysik für Fahrzeuge (Rocket Mongos, Kartrennen): Wer in einen anderen hineinfährt, schubst
## ihn spürbar weg. Wie stark, hängt von der Annäherung und der Masse ab; wer rammt (schneller in den
## anderen hineinfährt), gibt zusätzlich einen Teil seines eigenen Tempos weiter und wird selbst
## kaum gebremst. Ein Frontalzusammenstoß gleich schneller Autos ist ein fairer Abpraller.
##
## Gerechnet wird nur auf dem Server, aus den Zuständen, die die Fahrer melden (Position, Tempo).
## Das Ergebnis ist je Auto eine Tempoänderung (dv), die der Server an die Fahrer schickt; jeder
## Fahrer rechnet sie in sein eigenes Fahrzeug ein. So entscheidet nicht der schnellere Rechner,
## wer wen geschubst hat. Keine Autoloads: im Test direkt nutzbar.
## Einbinden per: const RamPhysics := preload("res://minigames/shared/ram_physics.gd")
##
## Körper sind Dictionaries: { "id": int, "pos": Vector3, "vel": Vector3, "mass": float, "radius": float }.
## "pos" ist die Mitte des Fahrzeugs (am Boden reicht y = 0), gestoßen wird nur waagerecht.

## Unter dieser Annäherung (m/s) ist es nur ein Berühren, kein Rempler (das Auseinanderschieben macht
## jeder Fahrer selbst, siehe push_apart).
const MIN_CLOSING := 2.5
## Wie elastisch der Stoß ist (0 = plump, 1 = Flummi)
const RESTITUTION := 0.35
## Der Rammende gibt zusätzlich diesen Anteil seines Vorsprungs (eigenes Tempo in den anderen hinein
## minus dessen Gegenhalten) an den Getroffenen weiter ...
const RAM_TRANSFER := 0.7
## ... und spürt dafür nur diesen Anteil des Rückstoßes.
const RAMMER_RECOIL := 0.45
## Ab so viel Vorsprung (m/s) gilt einer als Rammender, sonst ist es ein Abpraller unter Gleichen.
const RAM_MARGIN := 1.5
## Anteil des Stoßes, der den Getroffenen anhebt (er hüpft ein Stück)
const LIFT := 0.22
## Mehr als das (m/s) gibt kein einzelner Stoß
const MAX_DV := 30.0
## So lange (s) zählt dasselbe Paar nicht noch einmal: Die Meldungen der Fahrer kommen mit Verzögerung,
## bis dahin stecken die Autos beim Server noch ineinander.
const PAIR_COOLDOWN := 0.5
## Spielraum (m): Jeder Fahrer schiebt sein Auto selbst aus den anderen heraus (push_apart), deshalb
## stehen sich zwei Rammende beim Server oft genau auf Abstand gegenüber. Bis so weit darüber zählt es noch.
const CONTACT_SLOP := 0.35
## Höher als das (Anteil der Radien) übereinander: Einer fliegt über den anderen, kein Stoß.
const VERTICAL_SHARE := 0.9

var _cooldown: Dictionary = {} # "a:b" -> Restzeit


## Ein Schritt: alle Paare prüfen. Liefert die Rempler dieses Schritts, je einer:
## { "a", "b": IDs, "dv_a", "dv_b": Tempoänderung, "point": Berührpunkt, "strength": Annäherung (m/s),
##   "rammer": ID des Rammenden oder 0 }
func step(bodies: Array, delta: float) -> Array[Dictionary]:
	for key: String in _cooldown.keys():
		_cooldown[key] -= delta
		if _cooldown[key] <= 0.0:
			_cooldown.erase(key)
	var hits: Array[Dictionary] = []
	for i in bodies.size():
		for j in range(i + 1, bodies.size()):
			var a: Dictionary = bodies[i]
			var b: Dictionary = bodies[j]
			var key := pair_key(a["id"], b["id"])
			if _cooldown.has(key):
				continue
			var hit := resolve(a, b)
			if hit.is_empty():
				continue
			_cooldown[key] = PAIR_COOLDOWN
			hits.append(hit)
	return hits


## Vergisst einen Körper (z. B. Spieler weg, Anstoß): seine Paare dürfen sofort wieder.
func forget(id: int) -> void:
	for key: String in _cooldown.keys():
		var parts := key.split(":")
		if int(parts[0]) == id or int(parts[1]) == id:
			_cooldown.erase(key)


func clear() -> void:
	_cooldown.clear()


static func pair_key(a: int, b: int) -> String:
	return "%d:%d" % [mini(a, b), maxi(a, b)]


## Stoß zwischen zwei Körpern; {} wenn sie sich nicht berühren oder kaum aufeinander zufahren.
static func resolve(a: Dictionary, b: Dictionary) -> Dictionary:
	var pa: Vector3 = a["pos"]
	var pb: Vector3 = b["pos"]
	var ra: float = a.get("radius", 1.0)
	var rb: float = b.get("radius", 1.0)
	var offset := pb - pa
	if absf(offset.y) > (ra + rb) * VERTICAL_SHARE:
		return {}
	var flat := Vector3(offset.x, 0.0, offset.z)
	var dist := flat.length()
	if dist >= ra + rb + CONTACT_SLOP:
		return {}
	var va: Vector3 = a["vel"]
	var vb: Vector3 = b["vel"]
	var n := flat / dist if dist > 0.001 else _fallback_normal(va, vb)
	var closing := (va - vb).dot(n)
	if closing < MIN_CLOSING:
		return {}
	var ma := maxf(0.1, float(a.get("mass", 1.0)))
	var mb := maxf(0.1, float(b.get("mass", 1.0)))
	var j := (1.0 + RESTITUTION) * closing / (1.0 / ma + 1.0 / mb)
	var dv_a := -n * j / ma
	var dv_b := n * j / mb
	# Wer fährt selbst in den anderen hinein? (Tempo entlang der Stoßrichtung)
	var drive_a := maxf(0.0, va.dot(n))
	var drive_b := maxf(0.0, -vb.dot(n))
	var rammer := 0
	if drive_a - drive_b > RAM_MARGIN:
		rammer = a["id"]
		dv_b += n * RAM_TRANSFER * (drive_a - drive_b) * (2.0 * ma / (ma + mb))
		dv_a *= RAMMER_RECOIL
		dv_b.y += LIFT * dv_b.length()
	elif drive_b - drive_a > RAM_MARGIN:
		rammer = b["id"]
		dv_a -= n * RAM_TRANSFER * (drive_b - drive_a) * (2.0 * mb / (ma + mb))
		dv_b *= RAMMER_RECOIL
		dv_a.y += LIFT * dv_a.length()
	else:
		dv_a.y += LIFT * 0.5 * dv_a.length()
		dv_b.y += LIFT * 0.5 * dv_b.length()
	return { "a": a["id"], "b": b["id"], "dv_a": dv_a.limit_length(MAX_DV), "dv_b": dv_b.limit_length(MAX_DV),
			"point": pa + n * ra + Vector3(0, offset.y * 0.5, 0), "strength": closing, "rammer": rammer }


## Für den Fahrer selbst: So weit muss das eigene Auto (pos, Radius) zur Seite, damit es nicht im
## anderen steckt. Nur waagerecht; Vector3.ZERO, wenn sie sich nicht berühren.
static func push_apart(pos: Vector3, radius: float, other: Vector3, other_radius: float) -> Vector3:
	var off := Vector3(pos.x - other.x, 0.0, pos.z - other.z)
	if absf(pos.y - other.y) > (radius + other_radius) * VERTICAL_SHARE:
		return Vector3.ZERO
	var d := off.length()
	var overlap := radius + other_radius - d
	if overlap <= 0.0:
		return Vector3.ZERO
	return (off / d if d > 0.001 else Vector3.RIGHT) * overlap


## Genau übereinander: Stoßrichtung aus der Fahrtrichtung.
static func _fallback_normal(va: Vector3, vb: Vector3) -> Vector3:
	var rel := Vector3(va.x - vb.x, 0.0, va.z - vb.z)
	return rel.normalized() if rel.length() > 0.01 else Vector3.RIGHT
