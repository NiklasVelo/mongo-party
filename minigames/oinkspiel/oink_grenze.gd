extends RefCounted
## Obergrenze für Oinks, nur auf dem Server. Jeder Client meldet nur seine Gesamtzahl; gezählt wird höchstens MIC_RATE
## bzw. mit der Taste KEY_RATE je Sekunde. Was durch einen Netzhänger auf einmal kommt, wird nachgezählt (bis BACKLOG),
## der Rest verfällt. Ein ehrlicher Client stößt nie an die Grenze: Der Zähler und die Taste halten sie selbst ein.
##
## Die Taste ist mit Absicht langsamer als das Mikrofon: Wer in echt oinkt, schafft 2 bis 3 in der Sekunde.

const MIC_RATE := 4.0
const KEY_RATE := 2.0
const BURST := 2.0
const BACKLOG := 6

var counts: Dictionary = {} ## id -> gezählte Oinks

var _state: Dictionary = {} # id -> { "total", "waiting", "tokens", "key" }


func add_player(id: int) -> void:
	counts[id] = 0
	_state[id] = { "total": 0, "waiting": 0, "tokens": BURST, "key": false }


func forget(id: int) -> void:
	_state.erase(id)


## Meldung eines Clients: total = alle Oinks dieser Runde, seit er dabei ist. Unsinn zählt nicht.
func report(id: int, total: int, with_key: bool) -> void:
	if not _state.has(id):
		return
	var state: Dictionary = _state[id]
	state["key"] = with_key
	if total <= state["total"]:
		return
	state["waiting"] = mini(BACKLOG, state["waiting"] + mini(total - int(state["total"]), BACKLOG))
	state["total"] = total


## Zeit vergeht. Gibt zurück, wer wie viele neue Oinks bekommen hat: { id: Zahl }.
func step(delta: float) -> Dictionary:
	var fresh := {}
	for id: int in _state:
		var state: Dictionary = _state[id]
		state["tokens"] = minf(BURST, state["tokens"] + delta * (KEY_RATE if state["key"] else MIC_RATE))
		var taken := mini(state["waiting"], int(state["tokens"] + 0.001))
		if taken > 0:
			state["waiting"] -= taken
			state["tokens"] -= taken
			counts[id] += taken
			fresh[id] = taken
	return fresh


## Die Wertung beginnt: Probe-Oinks zählen nicht.
func start_counting() -> void:
	for id: int in counts:
		counts[id] = 0
	for state: Dictionary in _state.values():
		state["waiting"] = 0
