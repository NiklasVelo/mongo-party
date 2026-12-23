extends "res://core/unlockable.gd"
## Ein Emote (Winken, Tanzen ...), gelesen aus assets/emotes/<id>.json.
## Anleitung und Dateiformat: docs/emotes.md. Seltenheit, Quelle und Bedingung wie bei der Kosmetik:
## core/unlockable.gd (Emotes gibt es von Anfang an, im Battle Pass, im Shop, durch
## Erfolge oder zu einem getragenen Kosmetikstück).

const MAX_ID_LENGTH := 32
## Bewegliche Teile -> Anzahl der Werte (Winkel in Grad, height in Metern)
## shift: Figur versetzen (vor, nach links), reach_*: links und rechts weiter aus dem Rumpf (+) oder hinein (-),
## head_shift: Kopf abgenommen, so weit von seinem Platz (vor, nach links, hoch; m, mit dem Rumpf gedreht),
## hat_flat: Hüte und Hochstehendes auf dem Kopf plattgedrückt (0 bis 1), siehe emote_hat.gd
const JOINTS := { "arm_l": 2, "arm_r": 2, "leg_l": 2, "leg_r": 2, "head": 3, "body": 3, "height": 1,
	"shift": 2, "reach_arms": 2, "reach_legs": 2, "hat_flat": 1, "head_shift": 3 }
const EFFECTS: Array[String] = ["", "tears", "confetti", "pee", "poop", "cigarette", "demon_shot", "flare", "piano", "juggle", "rotor", "head_spin"]
const MAX_HAND_TEXT := 3
const MAX_THUDS := 10
const MAX_SOUNDS := 10
const SOUND_FOLDER := "res://assets/sounds/"
## Endungen der Tondateien in SOUND_FOLDER zu einem Namen aus Sfx.SOUNDS (mehrere Fassungen: die erste genügt)
const SOUND_ENDINGS: Array[String] = [".wav", ".ogg", "_1.wav", "_1.ogg", "_L1.wav", "_L1.ogg", ".mp3"]
const MIN_DURATION := 1.0
const MAX_DURATION := 8.0
## Höchstlänge der Beschreibung (Spind, Shop)
const MAX_DESCRIPTION := 120

## Kurzer Ruf, der über dem Namen erscheint (darf leer sein).
var text := ""
## Kurze Rufe, die den Händen folgen (z. B. "6" und "7"); leer = keiner.
var hand_text_l := ""
var hand_text_r := ""
## Reihenfolge im Auswahlrad (klein = zuerst).
var order := 1000
## Dauer (s)
var duration := 2.0
## Nach so vielen Sekunden beginnt die Bewegung von vorn.
var cycle := 2.0
var effect := ""
## Endlos: Nach duration geht es bei loop_from (Sekunden) weiter, bis der Spieler abbricht. -1 = endet von selbst.
var loop_from := -1.0
## Augenblick fürs Vorschaubild im Spind und Shop, 0 bis 1 der Dauer
var thumb := 0.3

## Fließende Bewegung: läuft durch die Haltepunkte hindurch, statt an jedem kurz anzuhalten.
var flow := false
## Aufsetzer (Füße, Hände) mit Staub und dumpfem Ton: [Sekunde, Stärke 0..1, vor, nach links (m)]
var thuds: Array = []
## Töne zur Bewegung an der Figur: [Sekunde, Name aus Sfx.SOUNDS, Lautstärke in dB, Tonhöhe], nach Zeit sortiert.
## Jeder spielt einmal je Emote (nicht je cycle oder Schleife); Abbruch beendet laufende.
var sounds: Array = []

## Teil -> Array von [Zeitpunkt 0..1, Vector3] (mit flow dazu die Steigung, Vector3)
var _tracks: Dictionary = {}


## Übernimmt die JSON-Daten. Liefert "" oder den Grund, warum die Datei nicht taugt.
## Verständlicher und genauer prüft tools/emotes_pruefen.py.
func read(new_id: String, data: Variant) -> String:
	if not data is Dictionary:
		return "kein gültiges JSON"
	if new_id == "" or new_id.length() > MAX_ID_LENGTH:
		return "Dateiname leer oder zu lang"
	if not data.get("name") is String or not data.get("text", "") is String:
		return "'name' und 'text' müssen Texte sein"
	if not data.get("description", "") is String or data.get("description", "").length() > MAX_DESCRIPTION:
		return "'description' muss ein kurzer Text sein"
	var unlock_error := read_unlock(data)
	if unlock_error != "":
		return unlock_error
	for key: String in ["hand_l", "hand_r"]:
		if not data.get(key, "") is String or data.get(key, "").length() > MAX_HAND_TEXT:
			return "'%s' muss ein kurzer Text sein" % key
	for key: String in ["order", "duration", "cycle", "thumb", "loop_from"]:
		if not _is_number(data.get(key, 1.0)):
			return "'%s' muss eine Zahl sein" % key
	if not str(data.get("effect", "")) in EFFECTS:
		return "effect '%s' gibt es nicht" % data["effect"]
	if not data.get("pose") is Dictionary or data["pose"].is_empty():
		return "'pose' fehlt"
	for joint: String in data["pose"]:
		if not JOINTS.has(joint):
			return "Körperteil '%s' gibt es nicht" % joint
		var track := _read_track(data["pose"][joint], JOINTS[joint])
		if track.is_empty():
			return "'%s' ist falsch aufgebaut" % joint
		_tracks[joint] = track
	if not data.get("flow", false) is bool:
		return "'flow' muss true oder false sein"
	flow = data.get("flow", false)
	if flow:
		for track: Array in _tracks.values():
			_add_slopes(track)
	var raw_thuds: Variant = data.get("thuds", [])
	if not raw_thuds is Array or raw_thuds.size() > MAX_THUDS:
		return "'thuds' ist falsch aufgebaut"
	for thud: Variant in raw_thuds:
		if not thud is Array or thud.size() != 4 or not thud.all(_is_number):
			return "'thuds' ist falsch aufgebaut"
	thuds = raw_thuds
	var sound_error := _read_sounds(data.get("sounds", []))
	if sound_error != "":
		return sound_error
	id = new_id
	title = data["name"]
	text = data.get("text", "")
	hand_text_l = data.get("hand_l", "")
	hand_text_r = data.get("hand_r", "")
	order = int(data.get("order", order))
	duration = clampf(data.get("duration", duration), MIN_DURATION, MAX_DURATION)
	cycle = clampf(data.get("cycle", duration), 0.2, duration)
	if data.has("loop_from"):
		loop_from = data["loop_from"]
		if loop_from < 0.0 or loop_from > duration - 0.2 or data.has("cycle"):
			return "'loop_from' muss vor dem Ende liegen (und ohne 'cycle')"
	effect = str(data.get("effect", ""))
	thumb = clampf(data.get("thumb", thumb), 0.0, 1.0)
	description = data.get("description", "")
	if description == "":
		description = text
	return ""


## Liefert "" oder den Grund, warum "sounds" nicht taugt.
func _read_sounds(raw: Variant) -> String:
	if not raw is Array or raw.size() > MAX_SOUNDS:
		return "'sounds' ist falsch aufgebaut"
	var last := 0.0
	for entry: Variant in raw:
		if not entry is Array or entry.size() != 4 or not entry[1] is String \
				or not (_is_number(entry[0]) and _is_number(entry[2]) and _is_number(entry[3])):
			return "'sounds' ist falsch aufgebaut"
		if entry[0] < last or entry[0] > MAX_DURATION:
			return "'sounds' muss nach Sekunden sortiert sein und im Emote liegen"
		if entry[2] < -40.0 or entry[2] > 6.0 or entry[3] < 0.25 or entry[3] > 4.0:
			return "'sounds': Lautstärke -40 bis 6 dB, Tonhöhe 0.25 bis 4"
		if not sound_exists(entry[1]):
			return "Ton '%s' gibt es nicht" % entry[1]
		last = entry[0]
	sounds = raw
	return ""


## Gibt es zu dem Namen eine Tondatei? (Sfx selbst braucht Autoloads, tools/emote_test.gd läuft ohne. Dass der
## Name auch in Sfx.SOUNDS steht, prüfen tools/emotes_pruefen.py und Character beim Abspielen.)
static func sound_exists(sound: String) -> bool:
	return sound.is_valid_identifier() and SOUND_ENDINGS.any(
			func(ending: String) -> bool: return ResourceLoader.exists(SOUND_FOLDER + sound + ending))


func is_emote() -> bool:
	return true


## Läuft es, bis der Spieler abbricht?
func is_endless() -> bool:
	return loop_from >= 0.0


## Nimmt die Figur dabei den Kopf ab? Dann endet es, sobald sie nicht mehr ruhig steht oder sitzt (Character).
func takes_head_off() -> bool:
	return _tracks.has("head_shift")


## Bewegt dieses Emote das Körperteil?
func has_joint(joint: String) -> bool:
	return _tracks.has(joint)


## Werte eines Körperteils nach time Sekunden, weich zwischen den Zeitpunkten.
func sample(joint: String, time: float) -> Vector3:
	var track: Array = _tracks.get(joint, [])
	if track.is_empty():
		return Vector3.ZERO
	if is_endless() and time >= duration:
		time = loop_from + fposmod(time - loop_from, duration - loop_from)
	var t := fposmod(time, cycle) / cycle
	if flow:
		return _sample_flow(track, t)
	for i in track.size():
		if t < float(track[i][0]):
			if i == 0:
				return track[0][1]
			var from: float = track[i - 1][0]
			var f := (t - from) / maxf(0.0001, float(track[i][0]) - from)
			return (track[i - 1][1] as Vector3).lerp(track[i][1], smoothstep(0.0, 1.0, f))
	return track.back()[1]


## Kubisch durch die Haltepunkte (Hermite) mit den Steigungen aus _add_slopes.
static func _sample_flow(track: Array, t: float) -> Vector3:
	if t <= float(track[0][0]):
		return track[0][1]
	var low := 0
	var high := track.size() - 1
	if t >= float(track[high][0]):
		return track[high][1]
	while high - low > 1:
		var mid := (low + high) >> 1
		if t < float(track[mid][0]):
			high = mid
		else:
			low = mid
	var a: Array = track[low]
	var b: Array = track[high]
	var width: float = b[0] - a[0]
	var f := (t - float(a[0])) / width
	var f2 := f * f
	var f3 := f2 * f
	return (a[1] as Vector3) * (2.0 * f3 - 3.0 * f2 + 1.0) + (a[2] as Vector3) * width * (f3 - 2.0 * f2 + f) \
			+ (b[1] as Vector3) * (3.0 * f2 - 2.0 * f3) + (b[2] as Vector3) * width * (f3 - f2)


## Steigung je Haltepunkt (harmonisches Mittel, monoton): schwingt nie über die Haltepunkte hinaus, Füße
## und Hände am Boden bleiben also am Boden. An Umkehrpunkten und an den Enden 0.
static func _add_slopes(track: Array) -> void:
	for i in track.size():
		var slope := Vector3.ZERO
		if i > 0 and i < track.size() - 1:
			var before: float = track[i][0] - track[i - 1][0]
			var after: float = track[i + 1][0] - track[i][0]
			for axis in 3:
				var d0: float = (track[i][1][axis] - track[i - 1][1][axis]) / before
				var d1: float = (track[i + 1][1][axis] - track[i][1][axis]) / after
				if d0 * d1 > 0.0:
					var w0 := 2.0 * after + before
					var w1 := after + 2.0 * before
					slope[axis] = (w0 + w1) / (w0 / d0 + w1 / d1)
		track[i].append(slope)


static func _read_track(raw: Variant, count: int) -> Array:
	var track: Array = []
	if not raw is Array:
		return []
	var last := -1.0
	for key: Variant in raw:
		if not key is Array or key.size() != count + 1 or not key.all(_is_number):
			return []
		if key[0] <= last or key[0] < 0.0 or key[0] > 1.0:
			return []
		last = key[0]
		var value := Vector3.ZERO
		for i in count:
			value[i] = key[i + 1]
		track.append([last, value])
	return track


static func _is_number(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)
