extends Node
## Spieler-Profile (Autoload "PlayerProfiles"): Der Server führt je UID Erfolge, Freischaltungen
## und Getragenes (core/player_store.gd), entscheidet, wer was tragen darf, und schickt jedem
## seinen eigenen Stand. Der Client zeigt ihn nur an (CosmeticProgress).
##
## Gäste (ohne UID: Testbots, unlesbarer Schlüssel) tragen nur Stücke, die von Anfang an frei
## sind, und es wird nichts gespeichert.

const CmdLine := preload("res://core/cmdline.gd")
const PlayerStore := preload("res://core/player_store.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const BattlePass := preload("res://core/battle_pass/battle_pass.gd")

const AccountReporter := preload("res://core/account/account_reporter.gd")

## Client: Der Server meldet, ob er offiziell ist (nur mit Konten). Inoffizielle Server (Host-Modus,
## fremde Server) zählen nichts; die Lobby zeigt dann einen Hinweis.
signal server_info_changed
## Nur offizieller Server: Antwort des Konto-Dienstes auf eine Meldung (z. B. Rekorde, GameManager)
signal service_replied(path: String, data: Dictionary)

var _store: PlayerStore = null
var _last_phase := -1
## UID -> gezählte Runden der laufenden Partie. Ganz ohne zählt auch die Partie nicht.
var _match_rounds: Dictionary = {}
## Beginn der laufenden Runde (Time.get_ticks_msec), -1 = keine. Spielzeit für den Battle Pass.
var _round_started := -1
## Nur Server mit Konten: Peer-ID -> { unlocked } vom Dienst (Ticket bzw. /v1/server/worn)
var _account_info: Dictionary = {}
## Nur Server mit Konten: meldet an den Dienst (offizielle Server)
var _reporter: AccountReporter
## Eindeutiger Teil der round_key (Server-Start), damit Runden verschiedener Starts nie gleich heißen
var _boot := ""
var _event_counter := 0
## Client: Ist der Server, mit dem wir verbunden sind, offiziell? (nur mit Konten bekannt)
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
	if Account.enabled():
		_tell_server_info(id)


# --- Konten (docs/plan-konten.md, Etappe 5) ---------------------------------------------------
# Mit Konto führt der Konto-Dienst den Fortschritt. Der Server merkt sich nur, was jemand freigeschaltet
# hat (zum Prüfen beim Anziehen), und meldet als offizieller Server die Ergebnisse (AccountReporter).
# Der Client lädt seinen Stand selbst vom Dienst; nach jeder Runde schickt der Server die Antwort weiter.

func _uses_account(id: int) -> bool:
	return Account.enabled() and NetworkManager.get_account(id) != ""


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
	_set_server_info(official)


func _set_server_info(official: bool) -> void:
	server_official = official
	server_info_known = true
	server_info_changed.emit()


## Jemand ist im Menü umgezogen (beim Dienst gespeichert): dort holen und anziehen.
func _fetch_worn(id: int) -> void:
	var number := NetworkManager.get_account(id)
	var r: Dictionary = await Account.fetch_worn(number)
	if not r.ok or NetworkManager.get_account(id) != number:
		return
	set_account_info(id, r.data)
	NetworkManager.server_dress(id, _allowed(CosmeticRegistry.sanitize(r.data.get("equipped")), _account_data(id)))


## Ergebnis einer Runde/Partie an den Dienst (nur offizielle Server).
func _report_round(seconds: float) -> void:
	var players: Array = []
	for r: Dictionary in GameManager.round_results:
		var number := NetworkManager.get_account(int(r["id"]))
		players.append({"account_number": number, "place": int(r["place"]), "points": int(r["points"])})
		if number != "" and int(r["place"]) > 0:
			_match_rounds[number] = int(_match_rounds.get(number, 0)) + 1
	_reporter.send("/v1/server/results", {
		"round_key": "%s:%d:%d:%s" % [_boot, GameManager.round_seed, GameManager.round_index, GameManager.minigame_id],
		"kind": "round", "minigame": GameManager.minigame_id, "team_round": not GameManager.teams.is_empty(),
		"seconds": seconds, "players": players,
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


## Nur offizieller Server: weitere Meldung an den Dienst über die Warteschlange (Rekorde, Etappe 6).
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
			CosmeticProgress.apply_server_state(data, fresh, false, false)
		elif NetworkManager.is_peer_connected(id):
			_rpc_state.rpc_id(id, data, fresh, false, false)


func get_store() -> PlayerStore:
	if _store == null:
		_store = PlayerStore.new(CmdLine.get_value("profiles", PlayerStore.PATH))
	return _store


# --- Server: was jemand tragen darf -------------------------------------------------------

## Ein Spieler wird aufgenommen: liefert, was er trägt.
func server_join(id: int, player_name: String) -> Dictionary:
	if _uses_account(id):
		var info: Dictionary = _account_info.get(id, {})
		return _allowed(CosmeticRegistry.sanitize(info.get("equipped", {})), _account_data(id))
	var uid := NetworkManager.get_uid(id)
	if uid == "":
		return {}
	if _store == null:
		NetworkManager.log_info("Spieler-Speicher: " + ProjectSettings.globalize_path(get_store().path))
	if not get_store().join(uid, player_name):
		NetworkManager.log_info("Spieler-Speicher ist voll, %s spielt als Gast" % player_name)
	return _worn(get_store().get_progress(uid))


## Ein Spieler möchte das tragen (schon geprüfte Kennungen). Liefert, was davon er darf, merkt
## es sich und antwortet ihm.
func server_wear(id: int, wanted: Dictionary) -> Dictionary:
	if _uses_account(id):
		# Maßgeblich ist, was beim Dienst gespeichert ist (der Client hat es eben dort abgelegt).
		_fetch_worn(id)
		return NetworkManager.get_player_cosmetics(id)
	var allowed := _allowed(wanted, _progress(id))
	var uid := NetworkManager.get_uid(id)
	if uid != "":
		get_store().set_equipped(uid, allowed)
	if allowed != wanted:
		NetworkManager.log_info("%s darf nicht alles tragen: %s" % [NetworkManager.get_player_name(id),
				", ".join(wanted.values().filter(func(c: String) -> bool: return not allowed.values().has(c)))])
	_send_state(id, [], allowed)
	return allowed


func _progress(id: int) -> Dictionary:
	var uid := NetworkManager.get_uid(id)
	return get_store().get_progress(uid) if uid != "" else PlayerStore.start_progress()


func _worn(data: Dictionary) -> Dictionary:
	return _allowed(CosmeticRegistry.sanitize(data["equipped"]), data)


func _allowed(ids: Dictionary, data: Dictionary) -> Dictionary:
	var result := {}
	for slot: String in ids:
		if unlocks_everything() or CosmeticStats.is_unlocked(CosmeticRegistry.get_cosmetic(ids[slot]), data):
			result[slot] = ids[slot]
	return result


## Zum Entwickeln: --unlock-all beim Server (bzw. Host), nicht im veröffentlichten Spiel
static func unlocks_everything() -> bool:
	return OS.is_debug_build() and CmdLine.has_flag("unlock-all")


# --- Server: zählen -----------------------------------------------------------------------

func _on_state_changed() -> void:
	if GameManager.phase == _last_phase:
		return
	_last_phase = GameManager.phase
	if not NetworkManager.is_server():
		return
	if Account.enabled():
		_count_accounts()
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
			_count(func(id: int, uid: String, rivals: Array[int]) -> Dictionary:
				var key := "%d:%d:%s" % [GameManager.round_seed, GameManager.round_index, GameManager.minigame_id]
				var results := GameManager.round_results.filter(
						func(r: Dictionary) -> bool: return int(r["id"]) == id or not rivals.has(int(r["id"])))
				var counted := get_store().add_round(uid, results, id, GameManager.minigame_id,
						not GameManager.teams.is_empty(), key, seconds)
				if not counted.is_empty():
					_match_rounds[uid] = int(_match_rounds.get(uid, 0)) + 1
				return counted)
		GameManager.Phase.FINAL_RESULTS:
			_count(func(id: int, uid: String, rivals: Array[int]) -> Dictionary:
				# Nur wer mitgespielt hat (nicht wer gerade erst dazugekommen ist)
				if not _match_rounds.has(uid):
					return {}
				var names := rivals.map(NetworkManager.get_player_name)
				var standings := GameManager.standings.filter(
						func(s: Dictionary) -> bool: return not names.has(s["name"]))
				return get_store().add_match(uid, standings, NetworkManager.get_player_name(id),
						str(GameManager.round_seed)))


## Server mit Konten: Nur offizielle Server melden, der Dienst rechnet. Host-Modus und fremde
## Server zählen nichts.
func _count_accounts() -> void:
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
## nur auf dem Server. other: wer dabei der Gegenspieler war (zählt nicht, wenn es dieselbe UID
## ist, also gegen sich selbst im zweiten Fenster). Gäste ohne UID zählen nicht.
func server_count(id: int, key: String, other := 0) -> void:
	if not NetworkManager.is_server():
		return
	if Account.enabled():
		var number := NetworkManager.get_account(id)
		if number != "" and number != NetworkManager.get_account(other) and Account.is_official_server():
			_event_counter += 1
			_reporter.send("/v1/server/events", {"event_key": "%s:%d" % [_boot, _event_counter],
					"account_number": number, "key": key, "amount": 1})
		return
	var uid := NetworkManager.get_uid(id)
	if uid == "" or (other != 0 and get_store().resolve(NetworkManager.get_uid(other)) == get_store().resolve(uid)):
		return
	var counted := get_store().add_count(uid, key)
	if not counted.is_empty():
		_send_state(id, _fresh_ids(counted))


## Ruft action(id, uid, andere Verbindungen mit derselben UID) für jeden Spieler mit UID auf
## und schickt, was sich geändert hat. Ist dieselbe UID mehrfach verbunden (zweites Fenster oder
## Neuverbindung, während die alte noch nicht abgelaufen ist), zählt nur eine Verbindung, die
## neueste zuerst; gegen sich selbst spielen zählt nicht.
func _count(action: Callable) -> void:
	var by_uid: Dictionary = {}
	var ids := NetworkManager.get_sorted_ids()
	ids.reverse()
	for id in ids:
		var uid := NetworkManager.get_uid(id)
		if uid != "":
			by_uid.get_or_add(get_store().resolve(uid), []).append(id)
	for uid: String in by_uid:
		var own: Array = by_uid[uid]
		for id: int in own:
			var rivals: Array[int] = []
			rivals.assign(own.filter(func(other: int) -> bool: return other != id))
			var counted: Dictionary = action.call(id, uid, rivals)
			if counted.is_empty():
				continue
			for other in rivals:
				_send_state(other)
			_send_state(id, _fresh_ids(counted))
			break


## Was der Spieler gemeldet bekommt: neue Kosmetiks und erreichte Pass-Stufen („battle_pass:12“).
func _fresh_ids(counted: Dictionary) -> Array:
	var ids: Array = counted["fresh"].map(func(c: Cosmetic) -> String: return c.id)
	for tier: int in counted.get("tiers", []):
		ids.append(BattlePass.FRESH_PREFIX + str(tier))
	return ids


# --- Server -> Client: eigener Stand --------------------------------------------------------

## fresh: gerade freigeschaltete Kennungen (für die Meldung). worn: Antwort auf eine Auswahl,
## null = unaufgefordert.
func _send_state(id: int, fresh: Array = [], worn: Variant = null) -> void:
	var data := _progress(id)
	data["equipped"] = worn if worn != null else NetworkManager.get_player_cosmetics(id)
	var uid := NetworkManager.get_uid(id)
	var wants_import := uid != "" and get_store().wants_import(uid)
	if id == NetworkManager.local_id():
		CosmeticProgress.apply_server_state(data, fresh, worn != null, wants_import)
	elif NetworkManager.is_peer_connected(id):
		_rpc_state.rpc_id(id, data, fresh, worn != null, wants_import)


@rpc("authority", "call_remote", "reliable")
func _rpc_state(data: Dictionary, fresh: Array, is_answer: bool, wants_import: bool) -> void:
	CosmeticProgress.apply_server_state(data, fresh, is_answer, wants_import)


# --- Client -> Server: alter lokaler Fortschritt (nur einmal, auf Nachfrage) ------------------

func send_import(data: Dictionary) -> void:
	if NetworkManager.is_server():
		_server_import(NetworkManager.local_id(), data)
	else:
		_rpc_import.rpc_id(1, data)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_import(data: Dictionary) -> void:
	if NetworkManager.is_server():
		_server_import(multiplayer.get_remote_sender_id(), data)


func _server_import(id: int, data: Dictionary) -> void:
	var uid := NetworkManager.get_uid(id)
	if uid == "" or not NetworkManager.players.has(id) or not NetworkManager.allow_request(id, "import", 1000):
		return
	if not get_store().import_progress(uid, data):
		return
	var progress := get_store().get_progress(uid)
	NetworkManager.log_info("Bisheriger Fortschritt von %s übernommen: %d Stücke, %d Runden" % [
			NetworkManager.get_player_name(id), progress["unlocked"].size(), progress["counts"]["rounds"]])
	NetworkManager.server_dress(id, _worn(progress))
	_send_state(id)
