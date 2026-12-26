extends RefCounted
## Faire Treffer trotz Lag (Task 3276): Ein Schuss zählt gegen das, was der Schütze gesehen hat, nicht gegen die Stelle,
## an der die Figur beim Server gerade steht. Einbinden: AvatarSync.use_rewind(), Regeln in docs/framework.md.
##
##   Client: claims() sagt je Gegner nahe der Schussbahn, welchen Stand er zeigt: [ID, Absenderzeit, Position].
##   Server: führt je Spieler einen kurzen Verlauf dessen, was die Clients zu sehen bekommen (dieselbe RemoteMotion samt
##           Vorausrechnung und Glättung; ohne Netz-Sync die gemeldeten Zustände), und schlägt dort nach (seen()).
##
## Den Angaben glaubt der Server nicht: Die Zeit muss plausibel sein und zählt höchstens so weit zurück, wie die Leitung
## des Schützen erklärt (Ping + SLACK, nie über MAX_REWIND). Die Position darf nur TOLERANCE vom eigenen Verlauf abweichen.
## Wer selbst hängt, sieht alte Bilder und bekommt sie nicht gutgeschrieben.

const RemoteMotion := preload("res://core/remote_motion.gd")

## So weit (s) wird für einen Schützen höchstens zurückgerechnet.
const MAX_REWIND := 0.3
## Spielraum (s) über dem gemessenen Ping: Bildrate, Sendetakt, schwankende Laufzeit.
const SLACK := 0.12
## Ein noch älteres Bild (s): Dieser Schuss trifft den Gegner nicht mehr.
const TOO_OLD := 0.6
## So viel (s) darf eine Angabe vor der Uhr des Servers liegen, sonst ist sie erfunden.
const FUTURE := 0.03
## So weit (m) darf die gezeigte Figur vom Verlauf des Servers abweichen (verlorene Pakete beim Schützen).
const TOLERANCE := 0.5
## So lange (s) reicht der Verlauf.
const KEEP := 1.5


## Verlauf eines Spielers beim Server.
class Track:
	var motion: RemoteMotion
	var game_id := ""
	## [Absenderzeit, Position, Blickrichtung, Animation], aufsteigend
	var records: Array = []
	var _live := false # aus RemoteMotion (true) oder aus den gemeldeten Zuständen
	# Ohne Netz-Sync: Uhr und Verzögerung wie in PlayerAvatar.apply_remote
	var _offset := INF
	var _arrival := -1.0
	var _gap := 0.05
	var _last_step := -1.0

	func _init(p_game_id: String, teleport: float) -> void:
		game_id = p_game_id
		motion = RemoteMotion.new(game_id, teleport)

	func push(time: float, pos: Vector3, facing: float, anim: String, now: float) -> void:
		motion.push(time, pos, facing, anim, now)
		_offset = minf(_offset, now - time)
		if _arrival >= 0.0:
			_gap = maxf(now - _arrival, _gap * 0.97)
		_arrival = now
		if not RemoteMotion.is_active(game_id):
			_add([time, pos, facing, anim], false)

	## Einmal je Physikschritt: merken, was die Clients jetzt zu sehen bekommen.
	func step(delta: float, now: float) -> void:
		if _arrival < 0.0:
			return
		_offset += 0.1 * delta
		if RemoteMotion.is_active(game_id):
			var shown := motion.sample(delta, now)
			_add([motion.view_time(now), shown[0], shown[1], shown[2]], true)

	func _add(record: Array, live: bool) -> void:
		if live != _live: # mitten im Spiel umgeschaltet: andere Zeitrechnung
			records.clear()
			_live = live
		# Findet die Uhr ein schnelleres Paket, springt sie vor, nie zurück
		if not records.is_empty() and float(record[0]) <= float(records[-1][0]):
			if not live:
				return
			record[0] = float(records[-1][0]) + 0.0001
		records.append(record)
		while records.size() > 2 and float(records[1][0]) < float(record[0]) - KEEP:
			records.pop_front()

	## Absenderzeit, die ein Client ohne eigene Laufzeit gerade zeigt.
	func view_now(now: float) -> float:
		return motion.view_time(now) if _live else now - _offset - clampf(0.05 + _gap, 0.1, 0.6)

	## Jünger kann kein Bild sein.
	func newest_possible(now: float) -> float:
		return maxf(view_now(now), (motion.sender_time(now) if _live else now - _offset))

	## [Position, Blickrichtung, Animation] zu einer Absenderzeit.
	func at(time: float) -> Array:
		var i := records.size() - 1
		while i > 0 and float(records[i][0]) > time:
			i -= 1
		var a: Array = records[i]
		if i == records.size() - 1 or time <= float(a[0]):
			return [a[1], a[2], a[3]]
		var b: Array = records[i + 1]
		var f := (time - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
		if (a[1] as Vector3).distance_to(b[1]) > motion.teleport:
			return [a[1], a[2], a[3]] # gesprungen: nichts dazwischen
		return [(a[1] as Vector3).lerp(b[1], f), lerp_angle(a[2], b[2], f), a[3]]


var game_id := ""
var teleport := 6.0
## Zählt für Log und Tests: Schüsse mit Angaben, davon gekürzt, verworfen (erfunden) und zu alt.
var stats := { "claims": 0, "capped": 0, "rejected": 0, "too_old": 0 }

var _tracks: Dictionary = {}


func _init(p_game_id := "", p_teleport := 6.0) -> void:
	game_id = p_game_id
	teleport = p_teleport


## Nur Tests: feste Uhrzeit (s), negativ = echte Uhr
static var fixed_clock := -1.0


static func clock() -> float:
	return fixed_clock if fixed_clock >= 0.0 else Time.get_ticks_usec() / 1000000.0


# --- Client ------------------------------------------------------------------------------------------

## Was dieser Rechner gerade zeigt, für alle fremden Figuren nahe der Schussbahn: [[ID, Absenderzeit, Position], …]
static func claims(avatars: Dictionary, origin: Vector3, dir: Vector3) -> Array:
	var result: Array = []
	for id: int in avatars:
		var avatar: PlayerAvatar = avatars[id]
		if avatar.is_local or not is_finite(avatar.shown_time):
			continue
		var to := avatar.global_position + Vector3.UP - origin
		var along := maxf(0.0, to.dot(dir))
		if (to - dir * along).length() < 3.0 + along * 0.15: # auch gestreute Kugeln
			result.append([id, avatar.shown_time, avatar.global_position])
	return result


# --- Server ------------------------------------------------------------------------------------------

func push(id: int, time: float, pos: Vector3, facing: float, anim: String, now := -1.0) -> void:
	if not _tracks.has(id):
		_tracks[id] = Track.new(game_id, teleport)
	_tracks[id].push(time, pos, facing, anim, clock() if now < 0.0 else now)


func step(delta: float, now := -1.0) -> void:
	for track: Track in _tracks.values():
		track.step(delta, clock() if now < 0.0 else now)


func forget(id: int) -> void:
	_tracks.erase(id)


## Wie weit ein Schütze mit diesem Ping (s) zurückliegen darf.
static func allowed_age(ping: float) -> float:
	return clampf(ping + SLACK, SLACK, MAX_REWIND)


## Angaben eines Clients prüfen: ID -> [Absenderzeit, Position]. Unsinn fällt weg.
static func parse(raw: Array) -> Dictionary:
	var result := {}
	for entry: Variant in raw.slice(0, 16):
		if entry is Array and entry.size() == 3 and entry[0] is int and entry[1] is float and entry[2] is Vector3 \
				and is_finite(entry[1]) and (entry[2] as Vector3).is_finite():
			result[entry[0]] = [entry[1], entry[2]]
	return result


## Wo der Schütze die Figur id gesehen hat: [Position, Blickrichtung, Animation]. Leer: Sein Bild war zu alt, der Schuss
## trifft sie nicht. null: weder Verlauf noch Ping, dann zählt die Figur, wie sie hier steht. claim: Eintrag aus parse() oder leer, dann zählt sein Ping.
func seen(id: int, claim: Array, ping: float, now := -1.0) -> Variant:
	var track: Track = _tracks.get(id)
	if track == null or track.records.is_empty():
		return null
	if now < 0.0:
		now = clock()
	var view := track.view_now(now)
	if not claim.is_empty() and float(claim[0]) > track.newest_possible(now) + FUTURE:
		stats["rejected"] += 1
		claim = []
	if claim.is_empty():
		return track.at(view - minf(ping, MAX_REWIND)) if ping > 0.0 else null
	stats["claims"] += 1
	var age := view - float(claim[0])
	if age > TOO_OLD:
		stats["too_old"] += 1
		return []
	if age > allowed_age(ping):
		stats["capped"] += 1
	var result := track.at(maxf(float(claim[0]), view - allowed_age(ping)))
	result[0] += ((claim[1] as Vector3) - result[0]).limit_length(TOLERANCE)
	return result


# --- Strahl gegen Figuren -----------------------------------------------------------------------------

## Erster Treffer von from nach to: { "position", "id" }, id -1 = Karte; leer = nichts. bodies: ID -> [Fußpunkt, Höhe, Radius].
static func cast(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, bodies: Dictionary, mask := 1) -> Dictionary:
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, mask))
	var result := {} if hit.is_empty() else { "position": hit["position"], "id": -1 }
	var end: Vector3 = to if hit.is_empty() else hit["position"]
	var best := from.distance_to(end)
	for id: int in bodies:
		var body: Array = bodies[id]
		var at := ray_capsule(from, to, body[0], body[1], body[2])
		if at >= 0.0 and at < best:
			best = at
			result = { "position": from + (to - from).normalized() * at, "id": id }
	return result


## Entfernung von from bis zur stehenden Kapsel (feet = tiefster Punkt), -1 = daneben oder from steckt darin.
static func ray_capsule(from: Vector3, to: Vector3, feet: Vector3, height: float, radius: float) -> float:
	var low := feet + Vector3.UP * radius
	var high := feet + Vector3.UP * maxf(radius, height - radius)
	if Geometry3D.get_closest_point_to_segment(from, low, high).distance_to(from) <= radius:
		return -1.0
	var best := INF
	for center: Vector3 in [low, high]:
		var ball := Geometry3D.segment_intersects_sphere(from, to, center, radius)
		if not ball.is_empty():
			best = minf(best, from.distance_to(ball[0]))
	# Mantel dazwischen (Zylinder um die Y-Achse)
	var way := (to - from).normalized()
	var flat := Vector2(way.x, way.z)
	var off := Vector2(from.x - feet.x, from.z - feet.z)
	var a := flat.length_squared()
	if a > 0.000001:
		var b := off.dot(flat)
		var root := b * b - a * (off.length_squared() - radius * radius)
		if root >= 0.0:
			var t := (-b - sqrt(root)) / a
			var y := from.y + way.y * t
			if t >= 0.0 and t <= from.distance_to(to) and y >= low.y and y <= high.y:
				best = minf(best, t)
	return best if best < INF else -1.0
