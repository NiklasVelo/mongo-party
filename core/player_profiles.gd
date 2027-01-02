extends Node
## Spieler-Profile (Autoload "PlayerProfiles", nur Spielserver und Host): Den Fortschritt (Erfolge,
## Freischaltungen, Battle Pass) führt der Konto-Dienst (docs/plan-konten.md). Der Server merkt sich je
## Spieler nur, was er freigeschaltet hat (zum Prüfen beim Anziehen), und meldet als offizieller Server
## die Ergebnisse (AccountReporter). Der Client lädt seinen Stand selbst vom Dienst.
##
## Gäste (ohne Konto: nur Testbots) tragen nur Stücke, die von Anfang an frei sind; nichts wird gezählt.

const CmdLine := preload("res://core/cmdline.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const AccountReporter := preload("res://core/account/account_reporter.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
## Frühestens nach so vielen ms fragt der Server noch einmal beim Dienst nach, was jemand freigeschaltet hat.
const REFRESH_PAUSE := 5000

## Client: Der Server meldet, ob er offiziell ist. Inoffizielle Server (Host-Modus, fremde Server)
## zählen nichts; die Lobby zeigt dann einen Hinweis.
signal server_info_changed
## Nur offizieller Server: Antwort des Konto-Dienstes auf eine Meldung (z. B. Rekorde, GameManager)
signal service_replied(path: String, data: Dictionary)

var _last_phase := -1
## Spieler-ID -> gezählte Runden der laufenden Partie. Ganz ohne zählt auch die Partie nicht.
var _match_rounds: Dictionary = {}
## Beginn der laufenden Runde (Time.get_ticks_msec), -1 = keine. Spielzeit für den Battle Pass.
var _round_started := -1
## Peer-ID -> { unlocked, equipped } vom Dienst (Ticket bzw. /v1/server/worn)
var _account_info: Dictionary = {}
## Peer-ID -> letzte Nachfrage beim Dienst (Time.get_ticks_msec), siehe server_refresh
var _refreshed: Dictionary = {}
## Peer-ID -> Nummer der letzten Nachfrage nach dem Getragenen (_fetch_worn)
var _worn_asks: Dictionary = {}
## Meldet an den Dienst (nur offizielle Server)
var _reporter: AccountReporter
## Eindeutiger Teil der round_key (Server-Start), damit Runden verschiedener Starts nie gleich heißen
var _boot := ""
var _event_counter := 0
## Client: Ist der Server, mit dem wir verbunden sind, offiziell?
var server_official := false
var server_info_known := false


func _ready() -> void:
	NetworkManager.player_registered.connect(_on_player_registered)
	NetworkManager.disconnected.connect(func(_reason: String) -> void:
		server_info_known = false
		server_info_changed.emit())
	GameManager.state_changed.connect(_on_state_changed)
	_boot = "%d-%d" % [Time.get_unix_time_from_system(), randi() % 100000]
	_reporter = AccountReporter.new()
	add_child(_reporter)
	_reporter.answered.connect(_on_reported)
	_reporter.replied.connect(func(path: String, data: Dictionary) -> void: service_replied.emit(path, data))
	_resume_reporter.call_deferred() # Account ist ein späterer Autoload


func _resume_reporter() -> void:
	if Account.is_official_server():
		_reporter.resume()


func _on_player_registered(id: int) -> void:
	if not _uses_account(id):
		_send_state(id)
	_tell_server_info(id)


func _uses_account(id: int) -> bool:
	return NetworkManager.get_account(id) != ""


## Vom Dienst beim Einlösen des Tickets (bzw. beim Host aus dem eigenen Stand): unlocked, equipped.
func set_account_info(id: int, info: Dictionary) -> void:
	_account_info[id] = {
		"unlocked": info.get("unlocked", []) if info.get("unlocked") is Array else [],
		"equipped": info.get("equipped", {}) if info.get("equipped") is Dictionary else {},
	}


func _account_data(id: int) -> Dictionary:
	var info: Dictionary = _account_info.get(id, {})
	return CosmeticStats.normalize({"unlocked": info.get("unlocked", [])})


func _tell_server_info(id: int) -> void:
	var official := Account.is_official_server()
	if id == NetworkManager.local_id():
		_set_server_info(official)
	elif NetworkManager.is_peer_connected(id):
		_rpc_server_info.rpc_id(id, official)


@rpc("authority", "call_remote", "reliable")
func _rpc_server_info(official: bool) -> void:
	_set_server_info(official and Account.joined_official)


func _set_server_info(official: bool) -> void:
	server_official = official
	server_info_known = true
	server_info_changed.emit()


## Jemand ist im Menü umgezogen (beim Dienst gespeichert): dort holen und anziehen.
func _fetch_worn(id: int) -> void:
	var number := NetworkManager.get_account(id)
	# Laufende Nummer: Kommen zwei Antworten vertauscht an, zählt nur die der letzten Nachfrage
	# (sonst zog eine ältere, später eintreffende Antwort die Figur wieder auf den alten Stand zurück).
	for old: int in _worn_asks.keys():
		if not NetworkManager.players.has(old):
			_worn_asks.erase(old)
	var ask := int(_worn_asks.get(id, 0)) + 1
	_worn_asks[id] = ask
	var r: Dictionary = await Account.fetch_worn(number)
	if not r.ok or NetworkManager.get_account(id) != number or int(_worn_asks.get(id, 0)) != ask:
		return
	set_account_info(id, r.data)
	NetworkManager.server_dress(id, _allowed(CosmeticRegistry.sanitize(r.data.get("equipped")), _account_data(id)))


## Der Spieler hat etwas Neues (z. B. ein Emote gekauft oder sein Rad geändert): beim Dienst nachfragen,
## was er freigeschaltet hat. Höchstens alle REFRESH_PAUSE ms je Spieler. Gäste haben nichts zu holen.
func server_refresh(id: int) -> void:
	if not _uses_account(id):
		return
	var now := Time.get_ticks_msec()
	if _refreshed.has(id) and now - int(_refreshed[id]) < REFRESH_PAUSE:
		return
	for old: int in _refreshed.keys():
		if not NetworkManager.players.has(old):
			_refreshed.erase(old)
	_refreshed[id] = now
	_fetch_worn(id)


## Nur Server: so viele Ergebnisse sind noch auf dem Weg zum Konto-Dienst.
func pending_reports() -> int:
	return _reporter.pending()


## Darf der Spieler dieses Emote machen? Nur, was er freigeschaltet hat (Gäste: was jeder hat). Ist es
## noch gesperrt, fragt der Server einmal beim Dienst nach (vielleicht gerade gekauft).
func server_may_emote(id: int, emote_id: String) -> bool:
	var emote := EmoteRegistry.get_emote(emote_id)
	if emote == null:
		return false
	if emote.source == "worn": # geht nur, solange man das Stück dazu trägt (das der Server schon geprüft hat)
		return EmoteRegistry.worn_emote(NetworkManager.get_player_cosmetics(id)) == emote
	if unlocks_everything():
		return true
	var data := _account_data(id) if _uses_account(id) else _guest_progress(id)
	if CosmeticStats.is_unlocked(emote, data):
		return true
	server_refresh(id)
	return false


## Ergebnis einer Runde/Partie an den Dienst (nur offizielle Server).
func _report_round(seconds: float) -> void:
	var players: Array = []
	for r: Dictionary in GameManager.round_results:
		var id := int(r["id"])
		var number := GameManager.minigame.get_account_of(id) if GameManager.minigame else NetworkManager.get_account(id)
		players.append({"account_number": number, "place": int(r["place"]), "points": int(r.get("base", r["points"]))})
		if number != "" and int(r["place"]) > 0:
			_match_rounds[number] = int(_match_rounds.get(number, 0)) + 1
	_reporter.send("/v1/server/results", {
		"round_key": "%s:%d:%d:%s" % [_boot, GameManager.round_seed, GameManager.round_index, GameManager.minigame_id],
		"kind": "round", "minigame": GameManager.minigame_id, "team_round": not GameManager.teams.is_empty(),
		"seconds": seconds, "players": players,
		"game_version": GameVersion.current(), "finished_at": int(Time.get_unix_time_from_system()), # für die Gesamtrangliste
	})


func _report_match() -> void:
	var by_name := {}
	for id in NetworkManager.get_sorted_ids():
		by_name[NetworkManager.get_player_name(id)] = NetworkManager.get_account(id)
	var players: Array = []
	for s: Dictionary in GameManager.standings:
		var number: String = by_name.get(s["name"], "")
		players.append({"account_number": number, "total": int(s["total"]), "played": _match_rounds.has(number)})
	if not _match_rounds.is_empty():
		_reporter.send("/v1/server/results", {"round_key": "%s:%d:match" % [_boot, GameManager.round_seed],
				"kind": "match", "players": players})


## Nur offizieller Server: weitere Meldung an den Dienst über die Warteschlange (Rekorde).
func report_to_service(path: String, body: Dictionary) -> void:
	if Account.is_official_server():
		_reporter.send(path, body)


## Antwort des Dienstes an die Spieler weitergeben (Meldung „Neu freigeschaltet“, Battle-Pass-Leiste).
func _on_reported(players: Dictionary) -> void:
	for id in NetworkManager.get_sorted_ids():
		var entry: Variant = players.get(NetworkManager.get_account(id))
		if not entry is Dictionary or not entry.get("progress") is Dictionary:
			continue
		var data: Dictionary = entry["progress"]
		var fresh: Array = entry.get("fresh", []) if entry.get("fresh") is Array else []
		if _account_info.has(id):
			_account_info[id]["unlocked"] = data.get("unlocked", [])
		if id == NetworkManager.local_id():
			CosmeticProgress.apply_server_state(data, fresh, false)
		elif NetworkManager.is_peer_connected(id):
			_rpc_state.rpc_id(id, data, fresh, false)


# --- Server: was jemand tragen darf -------------------------------------------------------

## Ein Spieler wird aufgenommen: liefert, was er trägt (Gäste: nichts).
func server_join(id: int, _player_name: String) -> Dictionary:
	if not _uses_account(id):
		return {}
	var info: Dictionary = _account_info.get(id, {})
	return _allowed(CosmeticRegistry.sanitize(info.get("equipped", {})), _account_data(id))


## Ein Spieler möchte das tragen (schon geprüfte Kennungen). Liefert, was davon er darf.
func server_wear(id: int, wanted: Dictionary) -> Dictionary:
	if _uses_account(id):
		# Maßgeblich ist, was beim Dienst gespeichert ist (der Client hat es eben dort abgelegt).
		_fetch_worn(id)
		return NetworkManager.get_player_cosmetics(id)
	var allowed := _allowed(wanted, _guest_progress(id))
	_send_state(id, [], allowed)
	return allowed


## Gäste haben den Startstand. Tests (tools/kosmetik_menue_test.gd) können ihnen über
## set_account_info mehr freischalten; im Spiel bekommen Gäste nie Kontodaten.
func _guest_progress(id: int) -> Dictionary:
	var data := CosmeticStats.start_progress()
	for cosmetic_id: Variant in _account_info.get(id, {}).get("unlocked", []):
		if cosmetic_id is String and not data["unlocked"].has(cosmetic_id):
			data["unlocked"].append(cosmetic_id)
	return data


func _allowed(ids: Dictionary, data: Dictionary) -> Dictionary:
	var result := {}
	for slot: String in ids:
		if unlocks_everything() or CosmeticStats.is_unlocked(CosmeticRegistry.get_cosmetic(ids[slot]), data):
			result[slot] = ids[slot]
	return result


## Zum Entwickeln: --unlock-all beim Server (bzw. Host), nicht im veröffentlichten Spiel
static func unlocks_everything() -> bool:
	return OS.is_debug_build() and CmdLine.has_flag("unlock-all")


# --- Server: melden -----------------------------------------------------------------------

## Nur offizielle Server melden, der Dienst rechnet. Host-Modus und fremde Server zählen nichts.
func _on_state_changed() -> void:
	if GameManager.phase == _last_phase:
		return
	_last_phase = GameManager.phase
	if not NetworkManager.is_server():
		return
	match GameManager.phase:
		GameManager.Phase.LOBBY:
			_match_rounds.clear()
			_round_started = -1
		GameManager.Phase.PLAYING:
			_round_started = Time.get_ticks_msec()
		GameManager.Phase.ROUND_RESULTS:
			var seconds := (Time.get_ticks_msec() - _round_started) / 1000.0 if _round_started >= 0 else 0.0
			_round_started = -1
			if Account.is_official_server():
				_report_round(seconds)
		GameManager.Phase.FINAL_RESULTS:
			if Account.is_official_server():
				_report_match()


## Ein Minispiel meldet ein Ereignis des Spielers id (z. B. "tung_hits": ein Treffer als Jäger),
## nur auf dem Server. other: wer dabei der Gegenspieler war (zählt nicht, wenn es dasselbe Konto
## ist). Gäste zählen nicht.
func server_count(id: int, key: String, other := 0) -> void:
	if not NetworkManager.is_server():
		return
	var number := NetworkManager.get_account(id)
	if number != "" and number != NetworkManager.get_account(other) and Account.is_official_server():
		_event_counter += 1
		_reporter.send("/v1/server/events", {"event_key": "%s:%d" % [_boot, _event_counter],
				"account_number": number, "key": key, "amount": 1})


# --- Server -> Client: Stand eines Gastes ----------------------------------------------------

## Gäste bekommen den Startstand. worn: Antwort auf eine Auswahl, null = unaufgefordert.
func _send_state(id: int, fresh: Array = [], worn: Variant = null) -> void:
	var data := _guest_progress(id)
	data["equipped"] = worn if worn != null else NetworkManager.get_player_cosmetics(id)
	if id == NetworkManager.local_id():
		CosmeticProgress.apply_server_state(data, fresh, worn != null)
	elif NetworkManager.is_peer_connected(id):
		_rpc_state.rpc_id(id, data, fresh, worn != null)


@rpc("authority", "call_remote", "reliable")
func _rpc_state(data: Dictionary, fresh: Array, is_answer: bool) -> void:
	if Account.is_logged_in() and not Account.joined_official:
		return # fremder Server: Den Stand eines Kontos kennt nur der Dienst
	CosmeticProgress.apply_server_state(data, fresh, is_answer)
