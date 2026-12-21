extends Node
## Meldet Rundenergebnisse, Partie-Enden und Ereignisse an den Konto-Dienst (nur offizielle Server,
## docs/plan-konten.md, Etappe 5). Der Dienst rechnet daraus Zähler, Freischaltungen und Battle Pass
## und antwortet je Konto mit { fresh, progress }.
##
## Nie blockierend: Meldungen stehen in einer Warteschlange (auch auf Platte), gehen der Reihe nach
## raus und werden bei Netzfehlern später erneut geschickt. Der Dienst zählt jede Meldung genau einmal
## (round_key bzw. event_key), doppeltes Senden schadet also nicht.

## Antwort des Dienstes: { Kontonummer: { fresh: [...], progress: {...} } }
signal answered(players: Dictionary)
## Jede erfolgreiche Antwort (z. B. Rekorde: path "/v1/server/records")
signal replied(path: String, data: Dictionary)

const PATH := "user://ausstehend.json"
const RETRY_SECONDS := 10.0
const MAX_QUEUE := 500

var _queue: Array = []
var _busy := false
var _retry: Timer


func _ready() -> void:
	_retry = Timer.new()
	_retry.one_shot = true
	_retry.wait_time = RETRY_SECONDS
	_retry.timeout.connect(_next)
	add_child(_retry)


## Beim Start des offiziellen Servers: was beim letzten Mal nicht mehr rausging.
func resume() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	if parsed is Array and not parsed.is_empty():
		_queue = parsed
		NetworkManager.log_info("Konto-Dienst: %d ausstehende Meldungen werden nachgereicht" % _queue.size())
		_next()


func send(path: String, body: Dictionary) -> void:
	if _queue.size() >= MAX_QUEUE:
		_queue.pop_front() # Dienst lange weg: Ältestes fällt raus, das Spiel läuft weiter
	_queue.append({"path": path, "body": body})
	_save()
	_next()


func pending() -> int:
	return _queue.size()


func _next() -> void:
	if _busy or _queue.is_empty() or not _retry.is_stopped():
		return
	_busy = true
	var item: Dictionary = _queue[0]
	var r: Dictionary = await Account.report(String(item["path"]), item["body"])
	_busy = false
	if not r.ok and (r.status == 0 or r.status == 429 or r.status >= 500):
		NetworkManager.log_info("Konto-Dienst nicht erreichbar (%s), neuer Versuch in %d s" % [r.message, RETRY_SECONDS])
		_retry.start()
		return
	_queue.pop_front()
	_save()
	if r.ok:
		replied.emit(String(item["path"]), r.data)
	if r.ok and r.data.get("players") is Dictionary:
		answered.emit(r.data["players"])
	elif not r.ok:
		push_warning("Konto-Dienst hat eine Meldung abgelehnt (%s): %s" % [r.error, r.message])
	_next()


func _save() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(_queue))
