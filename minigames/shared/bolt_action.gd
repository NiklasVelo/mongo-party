extends RefCounted
## Repetiergewehr nach Art des Karabiners 98k: Kammerverschluss, Kastenmagazin für 5 Patronen,
## Patronen werden einzeln geladen. Reine Logik ohne Autoloads: Server und Spieler rechnen damit
## gleich (Scharfschützen, Sniper vs Runner). Test: tools/bolt_action_test.gd.
##
## Nach einem Schuss repetiert das Gewehr von selbst: Rückstoß abfangen, Kammerstängel hoch,
## zurück (die leere Hülse fliegt heraus), vor (die nächste Patrone wandert aus dem Magazin in
## den Lauf), runter. Erst dann ist der nächste Schuss möglich. Ist das Magazin leer, hält der
## Zubringer die Kammer offen (wie beim echten 98er), und es wird sofort nachgeladen.
## Nachladen: Kammer öffnen (eine Patrone im Lauf fliegt dabei heraus), Patronen einzeln ins
## Magazin drücken, Kammer schließen. stop_loading() bricht das Laden ab, sobald mindestens eine
## Patrone im Magazin ist (die angefangene zählt dann nicht).
##
## take_events() liefert, was seit dem letzten Aufruf passiert ist (für Animation und Klang).

enum Phase { READY, RECOIL, LIFT, PULL, LOAD, PUSH, LOWER }
enum Chamber { EMPTY, LIVE, SPENT }

const MAG_SIZE := 5
## Dauer der Abschnitte in Sekunden. Nach einem Schuss: RECOIL + LIFT + PULL + PUSH + LOWER.
const DURATION := {
	Phase.RECOIL: 0.28, # Gewehr fängt den Rückstoß ab, Hand geht zum Kammerstängel
	Phase.LIFT: 0.13,   # Kammerstängel hoch (Verriegelung lösen)
	Phase.PULL: 0.17,   # Kammer zurück, Hülse fliegt heraus
	Phase.LOAD: 0.42,   # eine Patrone ins Magazin drücken
	Phase.PUSH: 0.17,   # Kammer vor, Patrone in den Lauf
	Phase.LOWER: 0.13,  # Kammerstängel runter (verriegelt)
}

## Ereignisse (take_events): shot, lift, pull, eject_case, eject_round, load_start, round_in,
## push, chamber, lower, ready, dry
var collect_events := true

var phase: int = Phase.READY
## Restzeit des laufenden Abschnitts
var phase_left := 0.0
var chamber: int = Chamber.LIVE
var mag := MAG_SIZE - 1

var _reloading := false # Kammer ist zum Laden offen bzw. wird dafür geöffnet
var _want_reload := false # Nachladen gewünscht, sobald die Kammer zu ist
var _events: Array[StringName] = []


## Voll geladen, Kammer zu: Patrone im Lauf, vier im Magazin.
func reset() -> void:
	phase = Phase.READY
	phase_left = 0.0
	chamber = Chamber.LIVE
	mag = MAG_SIZE - 1
	_reloading = false
	_want_reload = false
	_events.clear()


## Schussbereite Patronen (Lauf + Magazin), höchstens MAG_SIZE.
func rounds() -> int:
	return mag + (1 if chamber == Chamber.LIVE else 0)


func can_fire() -> bool:
	return phase == Phase.READY and chamber == Chamber.LIVE


## Dauer vom Schuss bis zum nächsten möglichen Schuss (Magazin nicht leer).
static func cycle_time() -> float:
	return DURATION[Phase.RECOIL] + DURATION[Phase.LIFT] + DURATION[Phase.PULL] \
			+ DURATION[Phase.PUSH] + DURATION[Phase.LOWER]


func is_loading() -> bool:
	return _reloading


func is_busy() -> bool:
	return phase != Phase.READY


## Wie weit der laufende Abschnitt ist (0 bis 1).
func progress() -> float:
	var total: float = DURATION.get(phase, 0.0)
	return 1.0 - phase_left / total if total > 0.0 else 1.0


## Schießen. false: geht gerade nicht (Kammer offen, repetiert noch oder leer).
func fire() -> bool:
	if phase != Phase.READY:
		return false
	if chamber != Chamber.LIVE:
		_emit(&"dry")
		start_reload()
		return false
	chamber = Chamber.SPENT
	_emit(&"shot")
	if mag <= 0:
		# Letzte Patrone: der Zubringer hält die Kammer gleich offen, es wird nachgeladen
		_reloading = true
		_emit(&"load_start")
	_enter(Phase.RECOIL)
	return true


## Nachladen beginnen. Läuft gerade das Repetieren nach einem Schuss, bleibt die Kammer dabei
## gleich offen. false: Magazin ist schon voll.
func start_reload() -> bool:
	if rounds() >= MAG_SIZE or _reloading:
		return false
	match phase:
		Phase.READY:
			_reloading = true
			_emit(&"load_start")
			_enter(Phase.LIFT)
		Phase.RECOIL, Phase.LIFT, Phase.PULL:
			_reloading = true
			_emit(&"load_start")
		_:
			_want_reload = true # Kammer geht gerade zu: danach
	return true


## Laden abbrechen (Schießen oder Zielen). Geht nur, wenn eine Patrone zum Einführen da ist.
## true: Kammer wird jetzt geschlossen.
func stop_loading() -> bool:
	_want_reload = false
	if not _reloading or mag <= 0:
		return false
	match phase:
		Phase.LOAD:
			_enter(Phase.PUSH)
		Phase.RECOIL, Phase.LIFT, Phase.PULL:
			_reloading = false # nach dem Öffnen gleich wieder zu
		_:
			return false
	return true


func tick(delta: float) -> void:
	var guard := 0
	while delta > 0.0 and phase != Phase.READY and guard < 64:
		guard += 1
		if delta < phase_left:
			phase_left -= delta
			return
		delta -= phase_left
		_advance()


## Sekunden, bis wieder geschossen werden kann, wenn niemand eingreift (0 = jetzt).
func ready_in() -> float:
	if can_fire():
		return 0.0
	var copy := copy_state()
	copy.collect_events = false
	var time := 0.0
	var guard := 0
	while not copy.can_fire() and guard < 64:
		guard += 1
		if copy.phase == Phase.READY: # Kammer zu, aber leer: erst laden
			copy.start_reload()
		time += copy.phase_left
		copy._advance()
	return time


## Sekunden, bis das Nachladen fertig ist (0 = lädt nicht).
func reload_left() -> float:
	return ready_in() if _reloading else 0.0


func copy_state() -> RefCounted:
	var copy: RefCounted = get_script().new()
	copy.phase = phase
	copy.phase_left = phase_left
	copy.chamber = chamber
	copy.mag = mag
	copy._reloading = _reloading
	copy._want_reload = _want_reload
	return copy


## Stand ohne Animation übernehmen (Korrektur vom Server, nur bei geschlossener Kammer).
func set_rounds(count: int) -> void:
	if phase != Phase.READY:
		return
	count = clampi(count, 0, MAG_SIZE)
	chamber = Chamber.LIVE if count > 0 else Chamber.EMPTY
	mag = maxi(0, count - 1)


func take_events() -> Array[StringName]:
	var events := _events
	_events = []
	return events


## Stellung der Kammer für die Animation: x = Kammerstängel gedreht (0 zu, 1 hoch),
## y = Kammer zurückgezogen (0 vorn, 1 hinten), z = Fortschritt der Patrone beim Laden (0 bis 1).
func pose() -> Vector3:
	var p := _ease(progress())
	match phase:
		Phase.LIFT:
			return Vector3(p, 0, 0)
		Phase.PULL:
			return Vector3(1, p, 0)
		Phase.LOAD:
			return Vector3(1, 1, progress())
		Phase.PUSH:
			return Vector3(1, 1.0 - p, 0)
		Phase.LOWER:
			return Vector3(1.0 - p, 0, 0)
	return Vector3.ZERO


func _ease(t: float) -> float:
	return t * t * (3.0 - 2.0 * t)


func _enter(next: int) -> void:
	phase = next
	phase_left = DURATION.get(next, 0.0)
	match next:
		Phase.LIFT:
			_emit(&"lift")
		Phase.PULL:
			_emit(&"pull")
		Phase.PUSH:
			_emit(&"push")
		Phase.LOWER:
			_emit(&"lower")
		Phase.READY:
			_emit(&"ready")


## Ende des laufenden Abschnitts.
func _advance() -> void:
	match phase:
		Phase.RECOIL:
			_enter(Phase.LIFT)
		Phase.LIFT:
			_enter(Phase.PULL)
		Phase.PULL:
			# Auszieher wirft aus, was im Lauf steckt
			if chamber == Chamber.SPENT:
				_emit(&"eject_case")
			elif chamber == Chamber.LIVE:
				_emit(&"eject_round")
			chamber = Chamber.EMPTY
			if mag <= 0 and not _reloading:
				_reloading = true # Zubringer hält die Kammer offen: nachladen
				_emit(&"load_start")
			_enter(Phase.LOAD if _reloading and mag < MAG_SIZE else Phase.PUSH)
		Phase.LOAD:
			mag += 1
			_emit(&"round_in")
			_enter(Phase.LOAD if mag < MAG_SIZE else Phase.PUSH)
		Phase.PUSH:
			if chamber == Chamber.EMPTY and mag > 0:
				mag -= 1
				chamber = Chamber.LIVE
				_emit(&"chamber")
			_enter(Phase.LOWER)
		Phase.LOWER:
			_reloading = false
			_enter(Phase.READY)
			if _want_reload:
				_want_reload = false
				start_reload()


func _emit(event: StringName) -> void:
	if collect_events:
		_events.append(event)
