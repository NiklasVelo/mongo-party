extends RefCounted
## Nur Server: prüft die Tasten eines Spielers und misst seine Zeit.
##
## Jedes Zeichen kostet ein Guthaben, das mit MAX_RATE pro Sekunde nachwächst. Angespart werden
## darf ein wenig, weil nach einem Netzwerk-Hänger viele Tasten auf einmal ankommen. Reicht es
## nicht, hat kein Mensch getippt (eingefügt, Skript): Die ganze Meldung wird abgelehnt und der
## Spieler auf seinen letzten anerkannten Stand zurückgesetzt. Danach zählt PENALTY Sekunden lang
## nichts, sonst würde ein Skript einfach so lange weiterprobieren, bis es durch ist. `epoch` zählt die Ablehnungen:
## Tasten, die noch vor dem Zurücksetzen abgeschickt wurden, tragen die alte Nummer.

const Typist := preload("res://minigames/fast_typers/typist.gd")

enum Result { OK, IGNORED, REJECTED }

## Zeichen pro Sekunde, schneller tippt kein Mensch (18 sind 1080 Anschläge pro Minute).
const MAX_RATE := 18.0
## Pause nach einer Ablehnung (Sekunden). Der Spieler selbst wartet LOCK_TIME, damit seine ersten
## Tasten danach sicher wieder zählen.
const PENALTY := 2.0
const LOCK_TIME := PENALTY + 0.5
const START_CREDIT := 8.0
const MAX_CREDIT := 50.0
## So viele Tasten dürfen höchstens in einer Meldung stehen.
const MAX_KEYS := 64

var typist: Typist
var epoch := 0
## Zeit im Ziel (Sekunden seit Start), -1 = noch nicht fertig.
var finish_time := -1.0

var _credit := START_CREDIT
var _last_time := 0.0


func _init(text: String) -> void:
	typist = Typist.new(text)


## time: Sekunden seit dem Start, nach der Uhr des Servers.
func apply(keys: String, p_epoch: int, time: float) -> Result:
	if typist.is_done() or p_epoch != epoch:
		return Result.IGNORED
	_credit = minf(MAX_CREDIT, _credit + maxf(0.0, time - _last_time) * MAX_RATE)
	_last_time = time
	var cost := keys.length() - keys.count(Typist.BACKSPACE)
	if keys.length() > MAX_KEYS or cost > _credit:
		epoch += 1
		_credit = -PENALTY * MAX_RATE
		typist.wrong = ""
		return Result.REJECTED
	_credit -= cost
	for key in keys:
		typist.press(key)
	if typist.is_done():
		finish_time = time
	return Result.OK
