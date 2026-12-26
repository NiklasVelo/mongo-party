extends RefCounted
## Abspielen fremder Bewegungen mit umschaltbarem Sync-Modus (Ticket 1997, Standard seit 2099).
## Einbinden per: const RemoteMotion := preload("res://core/remote_motion.gd")
##
## Eine Instanz pro fremdem Spieler. push() bekommt die Zustände (Zeitstempel des Absenders),
## sample() liefert, was gezeigt wird. Welcher Modus gilt, steht in der statischen
## Einstellung `config` (vom Spielleiter live umschaltbar, siehe GameManager.request_set_net_sync).
## Standard je Minispiel: DEFAULT_MODES (Extrapolation für Fahrzeuge, Flieger und Kartoffel,
## Hybrid für die Schießspiele); alle anderen Minispiele bleiben beim bisherigen Puffer.
##   AUS            bisheriges Verhalten, Wort für Wort der alte StateBuffer (Rückweg)
##   INTERPOLATION  um "delay" verzögert zwischen zwei Zuständen, nie raten (bleibt am neuesten stehen)
##   EXTRAPOLATION  immer vom neuesten Zustand mit Tempo und Drehrate vorausrechnen, "delay" < 0
##                  rechnet zusätzlich so weit in die Zukunft (Laufzeit ausgleichen)
##   HYBRID         kleiner Puffer; reicht er nicht, bis "horizon" vorausrechnen
## Neue Pakete, die das Gezeigte versetzen, werden nicht hart gesetzt, sondern als Versatz
## mit "smoothing" (1/s) abgebaut. Ab TELEPORT Meter wird gesprungen.
##
## Messwerte (stats()): Snapshot Age = wie alt der neueste Zustand gerade ist (Absenderuhr, ohne
## die kleinste Laufzeit), Lag = wie weit das Gezeigte hinter "jetzt" liegt, Prediction Error =
## wie weit ein neues Paket das Gezeigte versetzt hat (das, was man als Ruck sieht).

const StateBuffer := preload("res://core/state_buffer.gd")

enum Mode { OFF, INTERPOLATION, EXTRAPOLATION, HYBRID }
const MODE_NAMES := ["Aus (wie bisher)", "Interpolation", "Extrapolation", "Hybrid"] # loc
const MODE_KEYS := ["aus", "interpolation", "extrapolation", "hybrid"]
## Minispiele mit Vorhersage und ihr Standard (mit Niklas und Josh getestet, Ticket 2099).
## Alle anderen Minispiele spielen fremde Spieler wie bisher ab.
const DEFAULT_MODES := {
	"kartrennen": Mode.EXTRAPOLATION,
	"seifenkiste": Mode.EXTRAPOLATION,
	"rocket_mongos": Mode.EXTRAPOLATION,
	"hot_potato": Mode.EXTRAPOLATION,
	"flieger": Mode.EXTRAPOLATION,
	"sumo_ring": Mode.EXTRAPOLATION,
	"kissenschlacht": Mode.EXTRAPOLATION,
	"mongo_panzer": Mode.EXTRAPOLATION,
	"piratenschiffe": Mode.EXTRAPOLATION,
	"lasertag": Mode.HYBRID,
	"battle_royale": Mode.HYBRID,
	"liga_der_mongos": Mode.HYBRID,
	"scharfschuetzen": Mode.HYBRID,
	"mongo_mechs": Mode.HYBRID,
	"mongo_fighters": Mode.HYBRID,
}
## Minispiele mit Schalter (Reihenfolge im Menü) und ihre Namen dort
const GAMES := ["kartrennen", "seifenkiste", "hot_potato", "flieger", "sumo_ring", "mongo_panzer", "lasertag",
		"battle_royale", "liga_der_mongos", "scharfschuetzen", "mongo_fighters", "rocket_mongos",
		"kissenschlacht", "mongo_mechs", "piratenschiffe"]
const GAME_NAMES := ["Kartrennen", "Seifenkistenrennen", "Heiße Kartoffel", "Flieger", "Sumo-Ring", "Mongo-Panzer",
		"Lasertag", "Mongo Royale", "Liga der Mongos", "Scharfschützen", "Mongo Fighters", "Rocket Mongos", "Kissenschlacht",
    "Mongo-Mechs", "Piratenschiffe"]
## Vorschlag für "delay" je Modus (das Menü setzt ihn beim Moduswechsel)
const MODE_DELAY := [0.12, 0.12, 0.0, 0.05]
const DELAY_RANGE := Vector2(-0.15, 0.4)
const HORIZON_RANGE := Vector2(0.0, 0.5)
const SMOOTHING_RANGE := Vector2(0.0, 40.0)
const MAX_ITEMS := 40
## Über so viele Sekunden wird für Tempo und Drehrate gemittelt (weniger Rauschen)
const VELOCITY_WINDOW := 0.08

## Einstellungen je Minispiel, siehe defaults(). Auf allen Rechnern gleich (der Server verteilt sie).
static var config: Dictionary = defaults()

var game_id := ""
## Ab diesem Abstand wird gesprungen statt geglättet (Teleport, Respawn)
var teleport := 8.0

var _legacy := StateBuffer.new()
var _items: Array = [] # [zeit, position, gier, daten]
var _offset := INF
var _smooth_pos := Vector3.ZERO
var _smooth_yaw := 0.0
var _last_t := 0.0 # zuletzt gezeigte Absenderzeit
var _last_key := [] # Modus und Verzögerung beim letzten Zeigen (Umschalten erkennen)
var _last_out: Array = [] # zuletzt gezeigt (mit Glättung)
# Messwerte (gleitende Mittel)
var _age := 0.0
var _lag := 0.0
var _error := 0.0
var _error_max := 0.0
var _samples := 0


func _init(p_game_id := "", p_teleport := 8.0) -> void:
	game_id = p_game_id
	teleport = p_teleport


static func clock() -> float:
	return Time.get_ticks_usec() / 1000000.0


# --- Einstellungen ----------------------------------------------------------------

## Standard eines Minispiels: der Modus aus DEFAULT_MODES (an), sonst aus.
static func game_defaults(id: String) -> Dictionary:
	var mode: int = DEFAULT_MODES.get(id, Mode.OFF)
	var shown := mode if mode != Mode.OFF else Mode.HYBRID # Vorschlag im Menü, falls jemand einschaltet
	var result := { "on": mode != Mode.OFF, "mode": shown, "delay": MODE_DELAY[shown], "horizon": 0.25,
			"smoothing": 12.0, "debug": false }
	if id == "hot_potato":
		result["raw_server"] = false # Server prüft Berührungen mit den neuesten statt gepufferten Positionen
	return result


static func defaults() -> Dictionary:
	var result := {}
	for id: String in GAMES:
		result[id] = game_defaults(id)
	return result


## Gültige Einstellung aus beliebigen (fremden) Daten; Unbekanntes fällt weg, Fehlendes ist Standard.
static func sanitize(raw: Variant) -> Dictionary:
	var result := defaults()
	if not raw is Dictionary:
		return result
	for id: String in GAMES:
		var src: Variant = raw.get(id)
		if not src is Dictionary:
			continue
		var dst: Dictionary = result[id]
		for key: String in dst:
			var value: Variant = src.get(key)
			if value == null:
				continue
			match key:
				"on", "debug", "raw_server":
					if value is bool:
						dst[key] = value
				"mode":
					if value is int and value >= 0 and value < MODE_NAMES.size():
						dst[key] = value
				"delay", "horizon", "smoothing":
					if (value is float or value is int) and is_finite(float(value)):
						var r: Vector2 = { "delay": DELAY_RANGE, "horizon": HORIZON_RANGE, "smoothing": SMOOTHING_RANGE }[key]
						dst[key] = clampf(float(value), r.x, r.y)
	return result


## Einstellung für ein Minispiel (Standard, wenn es keinen Schalter hat).
static func settings_for(id: String) -> Dictionary:
	return config.get(id, game_defaults(id))


## Gilt für dieses Minispiel ein neuer Modus (sonst: heutiges Verhalten)?
static func is_active(id: String) -> bool:
	var s := settings_for(id)
	return s["on"] and s["mode"] != Mode.OFF


static func mode_of(id: String) -> int:
	return settings_for(id)["mode"] if is_active(id) else Mode.OFF


## Name des Standardmodus eines Minispiels (für das Menü).
static func default_mode_name(id: String) -> String:
	return MODE_NAMES[DEFAULT_MODES.get(id, Mode.OFF)]


## Kommandozeile des Servers: --net-sync aus|interpolation|extrapolation|hybrid schaltet alle
## Minispiele mit Schalter in den Modus („standard“ oder ohne Wert: DEFAULT_MODES),
## --net-sync-debug zeigt/loggt Messwerte, --potato-raw lässt den Server in der Heißen
## Kartoffel mit Rohwerten messen.
static func from_cmdline(mode_key: String, debug: bool, potato_raw: bool) -> Dictionary:
	var result := defaults()
	var mode := MODE_KEYS.find(mode_key.to_lower())
	for id: String in GAMES:
		if mode == Mode.OFF:
			result[id]["on"] = false
		elif mode > 0:
			result[id]["on"] = true
			result[id]["mode"] = mode
			result[id]["delay"] = MODE_DELAY[mode]
		result[id]["debug"] = debug
	result["hot_potato"]["raw_server"] = potato_raw
	return result


# --- Puffer -----------------------------------------------------------------------

## Neuer Zustand des Absenders. now nur für Tests.
func push(time: float, pos: Vector3, yaw: float, data: Variant = null, now := -1.0) -> void:
	if now < 0.0:
		now = clock()
	var before: Array = _show(now, false) if not _items.is_empty() else []
	_legacy.push(time, pos, yaw, data, now)
	_offset = minf(_offset + 0.0004, now - time)
	if not _items.is_empty() and time <= float(_items[-1][0]):
		return
	_items.append([time, pos, yaw, data])
	if _items.size() > MAX_ITEMS:
		_items.pop_front()
	if before.is_empty():
		_smooth_pos = Vector3.ZERO
		_smooth_yaw = 0.0
		return
	# Wie weit versetzt das neue Paket das Gezeigte? Das wäre ohne Glättung der Ruck.
	var after := _show(now, false)
	var jump: Vector3 = before[0] - after[0]
	var err := jump.length()
	_error = lerpf(_error, err, 0.1)
	_error_max = maxf(_error_max, err)
	if _mode() != Mode.OFF:
		if err > teleport:
			_smooth_pos = Vector3.ZERO
			_smooth_yaw = 0.0
		else:
			_smooth_pos += jump
			_smooth_yaw = wrapf(_smooth_yaw + wrapf(float(before[1]) - float(after[1]), -PI, PI), -PI, PI)


func is_empty() -> bool:
	return _items.is_empty()


## [position, gier, daten] zum Zeigen; leer, wenn noch nichts da ist. delta baut die Glättung ab.
func sample(delta := 0.0, now := -1.0) -> Array:
	if _items.is_empty():
		return []
	if now < 0.0:
		now = clock()
	var mode := _mode()
	var shown := _show(now, true)
	var last := float(_items[-1][0])
	var sender_now := now - _offset
	_age = lerpf(_age, sender_now - last, 0.05)
	_lag = lerpf(_lag, sender_now - _last_t, 0.05)
	_samples += 1
	var key := [mode, settings_for(game_id)["delay"]]
	if mode == Mode.OFF:
		_last_key = key
		_last_out = shown
		return shown
	# Live umgeschaltet: vom bisher Gezeigten aus überblenden statt springen
	if key != _last_key and not _last_out.is_empty() \
			and (_last_out[0] as Vector3).distance_to(shown[0]) < teleport:
		_smooth_pos = _last_out[0] - shown[0]
		_smooth_yaw = wrapf(float(_last_out[1]) - float(shown[1]), -PI, PI)
	_last_key = key
	var smoothing := float(settings_for(game_id)["smoothing"])
	var k := 1.0 if smoothing <= 0.0 else 1.0 - exp(-smoothing * delta)
	_smooth_pos = _smooth_pos.lerp(Vector3.ZERO, k)
	_smooth_yaw = lerpf(_smooth_yaw, 0.0, k)
	_last_out = [shown[0] + _smooth_pos, shown[1] + _smooth_yaw, shown[2]]
	return _last_out


## Absenderzeit, die sample() bei now zeigt (vor der Grenze durch „horizon“), und die Uhr des Absenders (LagFair).
func view_time(now: float) -> float:
	return sender_time(now) - float(settings_for(game_id)["delay"])


func sender_time(now: float) -> float:
	return now - _offset


## Neuester empfangener Zustand (für Server-Prüfungen und Debug-Geister).
func newest() -> Array:
	return [] if _items.is_empty() else _items[-1]


## Messwerte: age, lag, error (gleitend, Sekunden bzw. Meter), error_max (seit dem letzten Abruf mit reset).
func stats(reset := false) -> Dictionary:
	var result := { "age": _age, "lag": _lag, "error": _error, "error_max": _error_max, "samples": _samples }
	if reset:
		_error_max = 0.0
	return result


func _mode() -> int:
	return mode_of(game_id)


## Gezeigter Zustand ohne Glättung. record: Abspielzeit für den Messwert merken.
func _show(now: float, record: bool) -> Array:
	var mode := _mode()
	if mode == Mode.OFF:
		if record:
			_last_t = now - _legacy._offset - StateBuffer.DELAY
		return _legacy.sample(now)
	var s := settings_for(game_id)
	var t := now - _offset - float(s["delay"])
	var horizon := float(s["horizon"])
	var tn := float(_items[-1][0])
	if mode == Mode.EXTRAPOLATION:
		if record:
			_last_t = minf(t, tn + horizon)
		return _extrapolate(_items.size() - 1, t - tn, horizon)
	# Interpolation (und Hybrid, solange der Puffer reicht)
	while _items.size() > 2 and float(_items[1][0]) <= t:
		_items.pop_front()
	var a: Array = _items[0]
	if _items.size() == 1 or t <= float(a[0]):
		if record:
			_last_t = float(a[0])
		return [a[1], a[2], a[3]]
	var b: Array = _items[1]
	var ta := float(a[0])
	var tb := float(b[0])
	if t >= tb:
		if mode == Mode.INTERPOLATION:
			if record:
				_last_t = tb
			return [b[1], b[2], b[3]]
		if record:
			_last_t = minf(t, tb + horizon)
		return _extrapolate(_items.size() - 1, t - tb, horizon)
	if record:
		_last_t = t
	if (a[1] as Vector3).distance_to(b[1]) > teleport:
		return [b[1], b[2], b[3]] # Teleport: nicht durch die Welt gleiten
	var f := (t - ta) / maxf(tb - ta, 0.001)
	return [(a[1] as Vector3).lerp(b[1], f), lerp_angle(float(a[2]), float(b[2]), f), b[3]]


## Vom Zustand index aus ahead Sekunden (höchstens horizon) mit Tempo und Drehrate weiterrechnen.
func _extrapolate(index: int, ahead: float, horizon: float) -> Array:
	var b: Array = _items[index]
	ahead = clampf(ahead, 0.0, horizon)
	if ahead <= 0.0 or index == 0:
		return [b[1], b[2], b[3]]
	# Älteren Zustand mindestens VELOCITY_WINDOW zurück suchen (sonst rauscht die Schätzung)
	var j := index - 1
	while j > 0 and float(b[0]) - float(_items[j][0]) < VELOCITY_WINDOW:
		j -= 1
	var a: Array = _items[j]
	var dt := maxf(float(b[0]) - float(a[0]), 0.001)
	if (a[1] as Vector3).distance_to(b[1]) > teleport:
		return [b[1], b[2], b[3]]
	var vel: Vector3 = (b[1] - a[1]) / dt
	var yaw_rate := wrapf(float(b[2]) - float(a[2]), -PI, PI) / dt
	return [b[1] + vel * ahead, float(b[2]) + yaw_rate * ahead, b[3]]
