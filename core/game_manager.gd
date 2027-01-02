extends Node
## Zentraler Spielzustand und Rundenablauf (Autoload "GameManager").
##
## Ablauf einer Partie (nur der Server steuert, Clients spiegeln den Zustand):
##   LOBBY -> ( [FINALE] -> [VOTE] -> [TEAM_DRAW] -> [MUTATION] -> INTRO -> COUNTDOWN -> PLAYING
##              -> ROUND_RESULTS -> STANDINGS ) x N
##         -> [AWARDS] -> FINAL_RESULTS -> LOBBY   (nach der letzten Runde ohne STANDINGS)
## Aus FINAL_RESULTS (Siegerehrung) geht es zurück in die Lobby, sobald der
## Spielleiter das will (frühestens nach FINAL_MIN_TIME Sekunden).
## TEAM_DRAW (Auslosung Solo/Team mit Animation) gibt es nur, wenn das Minispiel
## im Team gespielt werden kann. MUTATION (Ansage) gibt es nur in Runden mit Mutation.
## FINALE sagt die letzte Runde an (doppelte Punkte); die letzte Runde ist immer solo (_wants_solo).
## VOTE: Vor jeder zweiten Runde (Zufall) wählen alle zwischen drei Minispielen, danach lost der Server:
## jede Stimme ist ein Los (core/vote_draw.gd).
## AWARDS verleiht Spezialpreise (core/awards.gd).
## Im Team-Modus (team_match) bleiben die Teams aus der Lobby die ganze Partie gleich: kein TEAM_DRAW, kein Solo-Finale,
## und die Punkte zählen fürs Team (core/team_match.gd).
##
## Bei jeder Änderung schickt der Server den kompletten Zustand an alle
## (_rpc_sync_state). Jede Instanz reagiert darauf in _on_state_updated():
## Minispiel laden, starten oder entfernen. Server und Clients nutzen also
## denselben Code-Pfad.
##
## Punkte werden nach Spielernamen geführt. So bekommt ein Spieler, der sich mit
## demselben Namen neu verbindet, seine Punkte zurück.

const CmdLine := preload("res://core/cmdline.gd")
const MinigameRegistry := preload("res://core/minigame_registry.gd")
const ModeSettings := preload("res://core/mode_settings.gd")
const Teams := preload("res://core/teams.gd")
const TeamMatch := preload("res://core/team_match.gd")
const Highscores := preload("res://core/highscores.gd")
const ServerRecords := preload("res://core/server_records.gd")
const RemoteMotion := preload("res://core/remote_motion.gd")
const Awards := preload("res://core/awards.gd")
const VoteDraw := preload("res://core/vote_draw.gd")

## Zustand hat sich geändert (auf allen Instanzen).
signal state_changed
## Netz-Sync-Einstellung (RemoteMotion.config) hat sich geändert (auf allen Instanzen).
signal net_sync_changed

## Was den Start aus der Lobby verhindert (start_block), abgesehen von „nicht alle bereit“.
enum StartBlock { NONE, NO_TEAM, ONE_TEAM, LANGUAGE, NO_MODE }
enum Phase { LOBBY, FINALE, VOTE, TEAM_DRAW, MUTATION, INTRO, COUNTDOWN, PLAYING, ROUND_RESULTS, STANDINGS, AWARDS,
		FINAL_RESULTS }

const DEFAULT_ROUNDS := 10
const MIN_ROUNDS := 1
const MAX_ROUNDS := 50
## Punkte nach Platz (1., 2., 3., ...). Alle weiteren Plätze: 0.
const PLACE_POINTS: Array[int] = [10, 7, 5, 3, 2, 1]
## Ab so vielen Teilnehmern bekommen mehr Plätze Punkte, sonst ginge die halbe Runde leer aus.
const CROWD := 9
const CROWD_PLACE_POINTS: Array[int] = [15, 12, 10, 8, 6, 5, 4, 3, 2, 1]
## Dauer der automatischen Phasen in Sekunden.
const PHASE_DURATIONS := {
	Phase.FINALE: 5.5,
	Phase.VOTE: 10.0,
	Phase.MUTATION: 4.5,
	## Ladescreen mit Clip und Kurztext: lang genug zum Lesen. Der Server schaltet für alle gleichzeitig weiter.
	Phase.INTRO: 7.0,
	Phase.COUNTDOWN: 3.0,
	Phase.ROUND_RESULTS: 4.0,
	Phase.STANDINGS: 5.0,
	## Sicherheitsnetz: so lange wartet die Siegerehrung höchstens auf den Spielleiter.
	Phase.FINAL_RESULTS: 3600.0,
}
## So lange wartet das Intro (Ladescreen) höchstens auf Spieler, die nach PHASE_DURATIONS[INTRO]
## noch laden. Wer dann noch nicht fertig ist, steigt verspätet ein.
const INTRO_MAX := 9.0
## So lange nach dem Laden gilt noch das lange Zeitlimit der Verbindung (_be_patient).
const PATIENCE_AFTER := 10.0
## Vor so vielen Runden (Anteil) dürfen alle abstimmen, zwischen so vielen Minispielen.
const VOTE_CHANCE := 0.5
const VOTE_OPTIONS := 3
## Ende der Abstimmung: So lange wandert das Licht über die Karten (nur wenn mehrere gewinnen können) ...
const VOTE_DRAW_TIME := 2.4
## ... und so lange steht der Gewinner da, bevor es weitergeht.
const VOTE_WINNER_TIME := 1.6
## Die letzte Runde zählt so viel. Bei ganz kurzen Partien gibt es kein Finale.
const FINALE_FACTOR := 2
const FINALE_MIN_ROUNDS := 3
## Siegerehrung der Spezialpreise: Vorhang auf, dann je Preis so viele Sekunden.
const AWARDS_INTRO := 1.8
const AWARD_TIME := 3.0
## Bleibt in einem Minispiel für mindestens zwei nur eine Partei übrig, endet die Runde spätestens nach so
## vielen Sekunden. Die meisten merken es selbst und enden früher, mit eigener Schlussmeldung.
const ALONE_TIME := 12.0
## Frühestens nach dieser Zeit darf der Spielleiter eine neue Lobby öffnen.
const FINAL_MIN_TIME := 5.0

# --- Gespiegelter Zustand (Server -> alle) ------------------------------------
var phase: Phase = Phase.LOBBY
var rounds_total := DEFAULT_ROUNDS
## Aktuelle Runde, beginnend bei 1 (0 = keine Partie).
var round_index := 0
var minigame_id := ""
## Teilnehmer der aktuellen Runde.
var participants: Array[int] = []
## Teams der aktuellen Runde (Array von Arrays mit IDs), leer = alle gegen alle.
var teams: Array = []
## Wurde Solo/Team in dieser Runde ausgelost? (sonst stand der Modus fest)
var team_drawn := false
## Mutation der aktuellen Runde ("" = keine), siehe MutationInfo.
var mutation_id := ""
## Vom Spielleiter ein- und ausgeschaltete Minispiele und Mutationen, siehe ModeSettings.
var mode_settings: Dictionary = ModeSettings.defaults()
## Sprache für alles, was alle gemeinsam tippen, hören oder raten (Kennung, siehe Languages). Stellt der
## Spielleiter in der Lobby ein, mitten in der Partie bleibt sie gleich.
var server_language := _start_server_language()
## Zufallswert der Runde, auf allen Instanzen gleich (z. B. für die Auswahl einer Karte).
var round_seed := 0
## Ergebnis der letzten Runde: [{ id, name, color, place, points }], place 0 = nicht gewertet.
var round_results: Array = []
## Gesamtwertung: [{ name, color, total, connected, cosmetics }], absteigend sortiert. Im Team-Modus ist total der
## Stand des Teams, dazu kommt "team" (wer mit seinem Team gewinnt, hat die Partie gewonnen).
var standings: Array = []
## Team-Modus für die ganze Partie an? Stellt der Spielleiter in der Lobby ein, wie auch team_count.
var team_match := false
## So viele Teams stehen in der Lobby zur Wahl (2 bis Teams.MAX_TEAMS).
var team_count := TeamMatch.MIN_TEAMS
## Team-Modus: Spieler-ID -> festes Team (Index 0 bis 3). Wer fehlt, hat noch keins gewählt.
var team_picks: Dictionary = {}
## Team-Modus: festes Team je Eintrag in teams (leer in Solo-Minispielen und ohne Team-Modus).
var round_slots: Array[int] = []
## Team-Modus, Wertung der letzten Runde: [{ team, place, points, average, members }], siehe TeamMatch.score_round.
var team_results: Array = []
## Team-Modus, Gesamtwertung: [{ team, total, members: [{ name, color, connected, cosmetics }] }], bestes zuerst.
var team_standings: Array = []
## Ewiger Rekord des laufenden Minispiels: { "variant", "value", "name", "date" }, nach einem
## neuen Rekord zusätzlich "broken": true und "old" (vorheriger Eintrag oder {}). Ohne "name"
## gibt es noch keinen; "variant" ist eine Servernachricht (Loc.msg); {} = dieses Minispiel hat keine Rekorde.
var record: Dictionary = {}
## Bestenliste des laufenden Minispiels: { "title" (Servernachricht), "entries": [{ "value", "name", "date" }] }, nach
## der Runde neue Einträge mit "new": true. {} = dieses Minispiel hat keine.
var board: Dictionary = {}
## Laufende Abstimmung: { "options": [Kennungen], "votes": { Spieler-ID: Index }, "winner": -1 oder Index,
## "first": Platz der Karte, bei der das Licht losläuft (VoteDraw.path) }. {} = keine. Steht der Gewinner fest,
## ändern sich die Stimmen nicht mehr. Der Bildschirm zeigt ihn erst nach der Auslosung.
var vote: Dictionary = {}
## Spezialpreise der Partie: [{ "id", "title", "text", "name", "color", "cosmetics" }] (title und text als
## Servernachricht), erst nach der letzten Runde.
var awards: Array = []

# --- Lokal --------------------------------------------------------------------
## Das geladene Minispiel (oder null).
var minigame: Minigame = null
## Eigener Daumen zur letzten Runde: 1 hoch, -1 runter, 0 noch keiner.
var local_rating := 0
## Wird von der UI gesetzt, solange das Pausenmenü offen ist.
var local_menu_open := false
var _loaded_round := 0
## Ladescreen: Fortschritt 0..1 (1 = Minispiel aufgebaut). Clients laden die Szene im Hauptthread,
## sobald der Ladescreen steht (siehe _begin_loading).
var loading_progress := 0.0
var _loading_path := ""
## Clients: so viele Frames noch warten, bevor _poll_loading die Szene lädt
var _loading_frames := 0
var _minigame_started := false
var _phase_end_msec := 0
## Nur Server: Spieler, die das Minispiel dieser Runde fertig geladen haben.
var _loaded_ids: Dictionary = {}

# --- Nur Server ---------------------------------------------------------------
## Zufall der Auslosung nach der Abstimmung (Tests setzen eine feste Saat)
var _vote_rng := RandomNumberGenerator.new()
## Name (klein geschrieben) -> { "name", "total", "color", "cosmetics" }, im Team-Modus dazu "team"
var _scores: Dictionary = {}
## Team-Modus: Punkte je festem Team; nur Teams, die beim Start der Partie besetzt waren.
var _team_totals: Dictionary = {}
## Team-Modus: Name (klein geschrieben) -> festes Team, damit jeder nach einem Verbindungsabbruch zurückfindet.
var _team_by_name: Dictionary = {}
## Peer-ID -> Name-Schlüssel der Teilnehmer dieser Runde (auch nach Verbindungsabbruch).
var _round_names: Dictionary = {}
## Peers, die das aktuelle Minispiel geladen haben (Empfänger für Minispiel-RPCs).
var _viewers: Array[int] = []
var _phase_time_left := 0.0
var _played_ids: Array[String] = [] # Minispiele dieser Partie, in Reihenfolge
var _final_started_msec := 0
var _highscores: Highscores = null
## Eigene Rekordliste eines Servers der Serverliste (auf allen Instanzen, docs/serverliste.md)
var server_records: ServerRecords
## Mit Konten: Cache der Rekorde vom Dienst geladen bzw. wird gerade geladen
var _remote_records_loaded := false
var _remote_records_loading := false
## Nur Tests: Rekorde auch ohne offiziellen Server prüfen (nur im Speicher, nichts geht an den Dienst).
var test_records_local := false
signal remote_records_loaded
## Für die Spezialpreise: gespielte Runden der Partie und Zähler je Spieler (Aufbau: core/awards.gd)
var _history: Array = []
var _extras: Dictionary = {}
## Daumen zur letzten Runde, Peer-ID -> 1 oder -1. Wird nur als Summe gemeldet (_flush_ratings).
var _ratings: Dictionary = {}
var _rated_minigame := ""
var _round_aborted := false # vom Framework abgebrochen, kein Rekord
## Teilnehmer, die vor dem Start gegangen sind (Auslosung, Ansage, Ladescreen, Countdown). Das Minispiel
## erfährt es erst nach start(): Vorher kann es noch nicht enden.
var _left_early: Array[int] = []
var _alone_left := 0.0 # > 0: So lange noch, dann beendet das Framework die Runde (ALONE_TIME)
## Netz-Sync-Wunsch des Spielleiters, der wegen der Bremse noch wartet
var _net_sync_pending: Dictionary = {}


func _ready() -> void:
	_vote_rng.randomize()
	server_records = ServerRecords.new()
	server_records.name = "ServerRecords" # gleicher Pfad auf allen Rechnern (RPC)
	add_child(server_records)
	# Standard-Rundenzahl des Servers, z. B. --rounds 5
	if CmdLine.has_flag("rounds"):
		rounds_total = clampi(CmdLine.get_value("rounds").to_int(), MIN_ROUNDS, MAX_ROUNDS)
	# Zum Testen: --team-match 3 = Team-Modus mit drei Teams
	if CmdLine.has_flag("team-match"):
		team_match = true
		team_count = clampi(CmdLine.get_value("team-match").to_int(), TeamMatch.MIN_TEAMS, Teams.MAX_TEAMS)
	if CmdLine.has_flag("modes"):
		_apply_modes_argument(CmdLine.get_value("modes"))
	_apply_net_sync_argument()
	if CmdLine.has_flag("net-sync-cycle"):
		_start_net_sync_cycle()
	NetworkManager.player_registered.connect(_on_player_registered)
	NetworkManager.player_left.connect(_on_player_left)
	NetworkManager.disconnected.connect(_on_disconnected)
	NetworkManager.server_emote_played.connect(func(id: int) -> void: _count_extra(id, "emotes"))


func _process(delta: float) -> void:
	if _loading_path != "":
		_poll_loading()
	if not _net_sync_pending.is_empty() and NetworkManager.is_server():
		_flush_net_sync()
	if not NetworkManager.is_server() or phase == Phase.LOBBY:
		return
	_phase_time_left -= delta
	if _alone_left > 0.0 and phase == Phase.PLAYING and not (minigame and minigame.is_ending()):
		_alone_left -= delta
		if _alone_left <= 0.0:
			NetworkManager.log_info("Nur noch eine Partei da – Minispiel wird beendet")
			_abort_round([participants.duplicate()])
			return
	if _phase_time_left > 0.0:
		return
	# Ladescreen: auf Spieler warten, die noch laden, aber nicht länger als INTRO_MAX
	if phase == Phase.INTRO and not _everyone_loaded() \
			and _phase_time_left > PHASE_DURATIONS[Phase.INTRO] - INTRO_MAX:
		return
	if phase == Phase.PLAYING:
		# Absicherung: Minispiel hat sein eigenes Zeitlimit nicht eingehalten.
		NetworkManager.log_info("Zeitlimit des Frameworks erreicht – Minispiel wird beendet")
		_abort_round([])
	else:
		_advance()


## Minispiel von außen beenden; fallback: Rangliste, falls es selbst keine mehr liefert.
## Ist es schon entschieden und zeigt nur noch sein Siegerbild, zählt das Ergebnis ganz normal.
func _abort_round(fallback: Array) -> void:
	if minigame and minigame.finish_now():
		return
	_round_aborted = true
	if minigame:
		minigame.force_finish()
	if phase == Phase.PLAYING:
		_on_minigame_finished(fallback)


## Nach einem Weggang: Ist nur noch eine Partei da, läuft die Runde nicht mehr lange weiter. Was man auch
## allein spielen kann (min_players = 1), läuft normal zu Ende.
func _check_alone() -> void:
	if phase == Phase.PLAYING and minigame and _alone_left <= 0.0 and minigame.info.min_players >= 2 \
			and minigame.is_last_party():
		_alone_left = ALONE_TIME


# --- Abfragen -----------------------------------------------------------------

func is_in_lobby() -> bool:
	return phase == Phase.LOBBY


## Darf dieser Spieler gerade ein Emote machen? In Lobby, Rundenergebnis und Siegerehrung
## immer, im laufenden Minispiel nur, wo es nicht stört (info.emotes_while_playing).
func emotes_allowed(id: int) -> bool:
	match phase:
		Phase.LOBBY, Phase.ROUND_RESULTS, Phase.FINAL_RESULTS:
			return true
		Phase.AWARDS:
			return is_on_award_stage(id)
		Phase.PLAYING:
			var info := get_current_info()
			return info != null and info.emotes_while_playing and participants.has(id) \
					and (minigame == null or minigame.emotes_allowed_now(id))
	return false


## Nummer des Spezialpreises, der gerade verliehen wird, oder -1. early: so viele Sekunden früher.
func current_award(early := 0.0) -> int:
	if phase != Phase.AWARDS or awards.is_empty():
		return -1
	var time := awards.size() * AWARD_TIME - get_phase_time_left() + early
	return mini(int(time / AWARD_TIME), awards.size() - 1) if time >= 0.0 else -1


## Steht dieser Spieler gerade mit seinem Spezialpreis im Scheinwerferlicht?
func is_on_award_stage(id: int) -> bool:
	# Der Server nimmt es eine halbe Sekunde zu früh und zu spät an, die Uhren laufen nicht ganz gleich
	var slack := 0.5 if is_multiplayer_authority() and id != NetworkManager.local_id() else 0.0
	for early: float in [0.0, slack, -slack]:
		var index := current_award(early)
		if index >= 0 and NetworkManager.get_player_name(id).to_lower() == String(awards[index]["name"]).to_lower():
			return true
	return false


## Restzeit der aktuellen Phase in Sekunden (für Countdown-Anzeigen).
func get_phase_time_left() -> float:
	return maxf(0.0, (_phase_end_msec - Time.get_ticks_msec()) / 1000.0)


## Nur Server: gibt dem laufenden Minispiel mehr Zeit, z. B. für eine Probephase davor (minigames/shared/practice.gd).
func extend_play_time(seconds: float) -> void:
	if NetworkManager.is_server() and phase == Phase.PLAYING:
		_phase_time_left += seconds
		_phase_end_msec += int(seconds * 1000.0)


## Team-Index eines Spielers in der aktuellen Runde oder -1.
func get_team_of(id: int) -> int:
	for i in teams.size():
		if teams[i].has(id):
			return i
	return -1


## Ist die laufende Runde das Finale (doppelte Punkte)?
func is_finale() -> bool:
	return rounds_total >= FINALE_MIN_ROUNDS and is_last_round()


## Ist es die letzte Runde der Partie (auch in kurzen Partien ohne Finale)?
func is_last_round() -> bool:
	return round_index == rounds_total


## Kann die letzte Runde solo sein? Falsch nur, wenn für so viele Spieler bloß reine Team-Minispiele an sind.
func can_end_solo() -> bool:
	return MinigameRegistry.any_playable(NetworkManager.players.size(), CmdLine.has_flag("test-minigames"),
			unavailable_modes(), true)


## Darf der Spieler am eigenen Rechner die letzte Runde gerade bewerten?
func can_rate() -> bool:
	return phase in [Phase.ROUND_RESULTS, Phase.STANDINGS, Phase.FINAL_RESULTS] and minigame_id != "" \
			and participants.has(NetworkManager.local_id())


## Hat die letzte Runde einen Sieger (oder ein Siegerteam, auch mehrere gleichauf)?
## Nicht, wenn niemand gewertet wurde oder sich alle Gewerteten den 1. Platz teilen.
func has_round_winner() -> bool:
	var rated := 0
	var first := 0
	for r: Dictionary in round_results:
		rated += int(r["place"] > 0)
		first += int(r["place"] == 1)
	return first > 0 and (first < rated or rated == 1)


func get_current_info() -> MinigameInfo:
	return MinigameRegistry.get_info(minigame_id) if minigame_id != "" else null


func get_current_mutation() -> MutationInfo:
	var info := get_current_info()
	return info.get_mutation(mutation_id) if info else null


## Passt mindestens ein eingeschaltetes Minispiel zur Spielerzahl (im Team-Modus: zu den Teams)?
func has_playable_minigame() -> bool:
	if team_match and get_team_sizes().size() < TeamMatch.MIN_TEAMS:
		return false
	return CmdLine.has_flag("minigame") or MinigameRegistry.any_playable(NetworkManager.players.size(),
			CmdLine.has_flag("test-minigames"), unavailable_modes(), false, get_team_sizes())


## Team-Modus: festes Team eines Spielers oder -1.
func get_fixed_team(id: int) -> int:
	return int(team_picks.get(id, -1)) if team_match else -1


## Team-Modus: Mitgliederzahl der besetzten Teams (nur, wer gerade da ist); ohne Team-Modus leer.
func get_team_sizes() -> Array[int]:
	var sizes: Array[int] = []
	if team_match:
		sizes.assign(TeamMatch.head_counts(team_picks, NetworkManager.players.keys(), Teams.MAX_TEAMS).filter(
				func(heads: int) -> bool: return heads > 0))
	return sizes


## Team-Modus: Spieler, die noch kein Team haben.
func get_teamless() -> Array[int]:
	return NetworkManager.get_sorted_ids().filter(func(id: int) -> bool: return team_match and not team_picks.has(id))


## Warum lässt sich die Partie nicht starten? (ohne die Frage, ob alle bereit sind)
func start_block() -> StartBlock:
	if team_match and not get_teamless().is_empty():
		return StartBlock.NO_TEAM
	if team_match and get_team_sizes().size() < TeamMatch.MIN_TEAMS:
		return StartBlock.ONE_TEAM
	if is_blocked_by_language():
		return StartBlock.LANGUAGE
	return StartBlock.NONE if has_playable_minigame() else StartBlock.NO_MODE


## Zählt in dieser Runde der Durchschnitt der Mitglieder? (Team-Modus in einem Solo-Minispiel ohne Team-Variante)
func is_average_round() -> bool:
	return team_match and minigame_id != "" and teams.is_empty()


## Minispiele, die nicht drankommen: ausgeschaltete und die ohne Inhalte in der Serversprache.
func unavailable_modes(settings := mode_settings) -> Array:
	return settings["off"] + MinigameRegistry.without_content(server_language)


## Liegt es nur an der Serversprache, dass kein eingeschaltetes Minispiel passt?
func is_blocked_by_language() -> bool:
	return not has_playable_minigame() and MinigameRegistry.any_playable(NetworkManager.players.size(),
			CmdLine.has_flag("test-minigames"), mode_settings["off"], false, get_team_sizes())


## Nur Server: Clients, die das aktuelle Minispiel geladen haben (ohne den Server selbst).
func get_viewers() -> Array[int]:
	var result: Array[int] = []
	for id in _viewers:
		if id != NetworkManager.local_id() and NetworkManager.players.has(id):
			result.append(id)
	return result


# --- Anfragen (nur der Spielleiter darf) ----------------------------------------

func request_set_rounds(count: int) -> void:
	if NetworkManager.is_server():
		_server_set_rounds(NetworkManager.local_id(), count)
	else:
		_rpc_set_rounds.rpc_id(1, count)


## Spielleiter in der Lobby: Minispiele und Mutationen einstellen (Aufbau: ModeSettings).
func request_set_modes(settings: Dictionary) -> void:
	if NetworkManager.is_server():
		_server_set_modes(NetworkManager.local_id(), settings)
	else:
		_rpc_set_modes.rpc_id(1, settings)


## Spielleiter in der Lobby: Team-Modus an oder aus, und mit wie vielen Teams.
func request_set_team_match(on: bool, count: int) -> void:
	if NetworkManager.is_server():
		_server_set_team_match(NetworkManager.local_id(), on, count)
	else:
		_rpc_set_team_match.rpc_id(1, on, count)


## Lobby im Team-Modus: Spieler id in ein Team setzen. Sich selbst darf jeder, andere nur der Spielleiter.
## team -1 = das kleinste (Bots).
func request_set_team(id: int, team: int) -> void:
	if NetworkManager.is_server():
		_server_set_team(NetworkManager.local_id(), id, team)
	else:
		_rpc_set_team.rpc_id(1, id, team)


## Spielleiter in der Lobby: alle zufällig auf die Teams verteilen.
func request_shuffle_teams() -> void:
	if NetworkManager.is_server():
		_server_shuffle_teams(NetworkManager.local_id())
	else:
		_rpc_shuffle_teams.rpc_id(1)


## Spielleiter in der Lobby: Serversprache einstellen.
func request_set_server_language(id: String) -> void:
	if NetworkManager.is_server():
		_server_set_server_language(NetworkManager.local_id(), id)
	else:
		_rpc_set_server_language.rpc_id(1, id)


## Spielleiter, jederzeit (auch während der Runde): Netz-Sync (Vorhersage fremder Spieler)
## der Minispiele umschalten (Aufbau: RemoteMotion.defaults()). Tickets 1997 und 2099.
func request_set_net_sync(settings: Dictionary) -> void:
	if NetworkManager.is_server():
		_server_set_net_sync(NetworkManager.local_id(), settings)
	else:
		_rpc_set_net_sync.rpc_id(1, settings)


## Spielleiter in der Siegerehrung: alle zurück in eine neue Lobby.
func request_new_lobby() -> void:
	if NetworkManager.is_server():
		_server_new_lobby(NetworkManager.local_id())
	else:
		_rpc_new_lobby.rpc_id(1)


## Abstimmung: index in vote["options"]. Umentscheiden geht, bis alle gewählt haben.
func request_vote(index: int) -> void:
	if NetworkManager.is_server():
		_server_vote(NetworkManager.local_id(), index)
	else:
		_rpc_vote.rpc_id(1, index)


## Daumen hoch (1) oder runter (-1) für das Minispiel der letzten Runde, 0 nimmt ihn zurück.
func request_rating(value: int) -> void:
	local_rating = clampi(value, -1, 1)
	if NetworkManager.is_server():
		_server_rate(NetworkManager.local_id(), local_rating, round_index)
	else:
		_rpc_rate.rpc_id(1, local_rating, round_index)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_vote(index: int) -> void:
	if NetworkManager.is_server():
		_server_vote(multiplayer.get_remote_sender_id(), index)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_rate(value: int, round: int) -> void:
	if NetworkManager.is_server():
		_server_rate(multiplayer.get_remote_sender_id(), value, round)


func request_start_game() -> void:
	if NetworkManager.is_server():
		_server_start_game(NetworkManager.local_id())
	else:
		_rpc_start_game.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_rounds(count: int) -> void:
	if NetworkManager.is_server():
		_server_set_rounds(multiplayer.get_remote_sender_id(), count)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_modes(settings: Dictionary) -> void:
	if NetworkManager.is_server():
		_server_set_modes(multiplayer.get_remote_sender_id(), settings)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_team_match(on: bool, count: int) -> void:
	if NetworkManager.is_server():
		_server_set_team_match(multiplayer.get_remote_sender_id(), on, count)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_team(id: int, team: int) -> void:
	if NetworkManager.is_server():
		_server_set_team(multiplayer.get_remote_sender_id(), id, team)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_shuffle_teams() -> void:
	if NetworkManager.is_server():
		_server_shuffle_teams(multiplayer.get_remote_sender_id())


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_server_language(id: String) -> void:
	if NetworkManager.is_server():
		_server_set_server_language(multiplayer.get_remote_sender_id(), id)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_set_net_sync(settings: Dictionary) -> void:
	if NetworkManager.is_server():
		_server_set_net_sync(multiplayer.get_remote_sender_id(), settings)


@rpc("authority", "call_remote", "reliable")
func _rpc_net_sync(settings: Dictionary) -> void:
	_apply_net_sync(settings)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_new_lobby() -> void:
	if NetworkManager.is_server():
		_server_new_lobby(multiplayer.get_remote_sender_id())


## Client -> Server: Minispiel der Runde round geladen.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_loaded(round: int) -> void:
	if NetworkManager.is_server() and round == round_index:
		var id := multiplayer.get_remote_sender_id()
		_loaded_ids[id] = true
		_end_patience(id)


## Nur Server: Hat dieser Client das Minispiel der Runde schon geladen? Vorher kennt er dessen Knoten nicht.
func has_loaded(id: int) -> bool:
	return _loaded_ids.has(id)


## Nur Server: Haben alle verbundenen Spieler das Minispiel geladen? (Der Server lädt sofort.)
func _everyone_loaded() -> bool:
	for id: int in NetworkManager.players:
		if id != NetworkManager.local_id() and not _loaded_ids.has(id):
			return false
	return true


@rpc("any_peer", "call_remote", "reliable")
func _rpc_start_game() -> void:
	if NetworkManager.is_server():
		_server_start_game(multiplayer.get_remote_sender_id())


# --- Server: Ablauf ------------------------------------------------------------

func _server_set_rounds(sender: int, count: int) -> void:
	if sender != NetworkManager.get_leader_id() or not is_in_lobby():
		return
	rounds_total = clampi(count, MIN_ROUNDS, MAX_ROUNDS)
	_broadcast_state()


func _server_set_modes(sender: int, settings: Dictionary) -> void:
	if sender != NetworkManager.get_leader_id() or not is_in_lobby() \
			or not NetworkManager.allow_request(sender, "modes", 50):
		return
	var clean := ModeSettings.sanitize(settings)
	if not clean.is_empty():
		mode_settings = clean
	# Auch nach einer Ablehnung, damit das Menü wieder den gültigen Stand zeigt
	_broadcast_state()


func _server_set_team_match(sender: int, on: bool, count: int) -> void:
	if sender != NetworkManager.get_leader_id() or not is_in_lobby():
		return # ohne Bremse wie die Rundenzahl: Sonst zeigt das Zahlenfeld nach schnellem Drücken etwas anderes
	if on != team_match:
		NetworkManager.log_info("Team-Modus %s" % ("an" if on else "aus"))
		_scores.clear() # Stand der letzten Partie: noch ohne bzw. mit Teams geführt
	team_match = on
	team_count = clampi(count, TeamMatch.MIN_TEAMS, Teams.MAX_TEAMS)
	if not on:
		_team_by_name.clear()
	# Aus: niemand hat mehr ein Team. Weniger Teams: Wer in einem weggefallenen war, wählt neu.
	for id: int in team_picks.keys():
		if not on or team_picks[id] >= team_count:
			team_picks.erase(id)
	_broadcast_state()


func _server_set_team(sender: int, id: int, team: int) -> void:
	if not is_in_lobby() or not team_match or not NetworkManager.players.has(sender) or not NetworkManager.players.has(id) \
			or (sender != id and sender != NetworkManager.get_leader_id()) or team < -1 or team >= team_count \
			or (team == -1 and team_picks.has(id)) or not NetworkManager.allow_request(sender, "team", 50):
		return
	_put_in_team(id, team if team >= 0 else _smallest_team(range(team_count)))
	_broadcast_state()


func _server_shuffle_teams(sender: int) -> void:
	if sender != NetworkManager.get_leader_id() or not is_in_lobby() or not team_match \
			or not NetworkManager.allow_request(sender, "team_shuffle", 200):
		return
	var picks := TeamMatch.distribute(NetworkManager.get_sorted_ids(), team_count)
	for id: int in picks:
		_put_in_team(id, picks[id])
	_broadcast_state()


func _put_in_team(id: int, team: int) -> void:
	team_picks[id] = team
	_team_by_name[NetworkManager.get_player_name(id).to_lower()] = team


func _smallest_team(allowed: Array) -> int:
	return TeamMatch.smallest(TeamMatch.head_counts(team_picks, NetworkManager.players.keys(), Teams.MAX_TEAMS), allowed)


## Team-Modus: Wer zurückkommt, ist wieder in seinem Team. Neue kommen in der laufenden Partie ins kleinste Team, in der
## Lobby wählen sie selbst.
func _team_on_join(id: int) -> void:
	var allowed: Array = range(team_count) if is_in_lobby() else _team_totals.keys()
	var old: int = _team_by_name.get(NetworkManager.get_player_name(id).to_lower(), -1)
	if allowed.has(old):
		_put_in_team(id, old)
	elif not is_in_lobby():
		_put_in_team(id, _smallest_team(allowed))


func _server_set_server_language(sender: int, id: String) -> void:
	if sender != NetworkManager.get_leader_id() or not is_in_lobby() \
			or not NetworkManager.allow_request(sender, "server_language", 50):
		return
	if server_language_choices().has(id) and id != server_language:
		server_language = id
		NetworkManager.log_info("Serversprache: " + id)
	# Auch nach einer Ablehnung, damit das Auswahlfeld wieder den gültigen Stand zeigt
	_broadcast_state()


## Was der Spielleiter wählen kann: fertige Sprachen, dazu die gerade eingestellte und die aus --server-lang.
func server_language_choices() -> Array[String]:
	return Languages.choices([server_language, _start_server_language()])


## Server: --server-lang en (auch unfertige Sprachen), sonst Deutsch.
static func _start_server_language() -> String:
	var wish := CmdLine.get_value("server-lang", ServerConfig.current().language)
	if wish != "" and not Languages.exists(wish):
		push_warning("--server-lang: Sprache „%s“ gibt es nicht" % wish)
	return wish if Languages.exists(wish) else Languages.ORIGINAL


func _server_set_net_sync(sender: int, settings: Dictionary) -> void:
	if sender != NetworkManager.get_leader_id():
		# Abgelehnt: dem Absender den gültigen Stand zurückschicken, damit sein Menü stimmt
		if sender != NetworkManager.local_id() and NetworkManager.is_peer_connected(sender):
			_rpc_net_sync.rpc_id(sender, RemoteMotion.config)
		return
	# Zu schnell hintereinander: nicht verwerfen, sondern gleich nachreichen (_process)
	_net_sync_pending = settings
	_flush_net_sync()


func _flush_net_sync() -> void:
	if _net_sync_pending.is_empty() \
			or not NetworkManager.allow_request(NetworkManager.get_leader_id(), "net_sync", 50):
		return
	var clean := RemoteMotion.sanitize(_net_sync_pending)
	_net_sync_pending = {}
	NetworkManager.rpc_all(self, &"_rpc_net_sync", clean)
	_apply_net_sync(clean)
	NetworkManager.log_info("Netz-Sync: " + ", ".join(RemoteMotion.GAMES.map(func(id: String) -> String:
		var g: Dictionary = clean[id]
		return "%s %s" % [id, RemoteMotion.MODE_KEYS[g["mode"]] if g["on"] else "aus"])))


func _apply_net_sync(settings: Dictionary) -> void:
	var clean := RemoteMotion.sanitize(settings)
	if clean == RemoteMotion.config:
		return
	RemoteMotion.config = clean
	net_sync_changed.emit()


## Server: --net-sync MODUS, --net-sync-debug, --potato-raw (siehe RemoteMotion.from_cmdline).
func _apply_net_sync_argument() -> void:
	if CmdLine.has_flag("net-sync") or CmdLine.has_flag("net-sync-debug") or CmdLine.has_flag("potato-raw"):
		_apply_net_sync(RemoteMotion.from_cmdline(CmdLine.get_value("net-sync", "standard"),
				CmdLine.has_flag("net-sync-debug"), CmdLine.has_flag("potato-raw")))


## Zum Testen (Bot als Spielleiter): schaltet während der Runde alle 6 s den Netz-Sync-Modus
## aller Minispiele mit Schalter weiter (aus, Interpolation, Extrapolation, Hybrid), über den Server.
func _start_net_sync_cycle() -> void:
	var timer := Timer.new()
	timer.wait_time = 6.0
	timer.autostart = true
	add_child(timer)
	var step := [0]
	timer.timeout.connect(func() -> void:
		if phase != Phase.PLAYING or not NetworkManager.is_local_leader():
			return
		step[0] = (step[0] + 1) % RemoteMotion.MODE_KEYS.size()
		var wish := RemoteMotion.config.duplicate(true)
		for id: String in RemoteMotion.GAMES:
			wish[id]["on"] = step[0] > 0
			if step[0] > 0:
				wish[id]["mode"] = step[0]
				wish[id]["delay"] = RemoteMotion.MODE_DELAY[step[0]]
		NetworkManager.log_info("Netz-Sync-Wechsel angefragt: " + RemoteMotion.MODE_KEYS[step[0]])
		request_set_net_sync(wish))


## Zum Testen: --modes sumo_ring,malerei schaltet alle anderen Minispiele aus.
func _apply_modes_argument(list: String) -> void:
	var wanted := list.split(",", false)
	var off := []
	for info in MinigameRegistry.all_infos():
		if not wanted.has(info.id):
			off.append(info.id)
	var clean := ModeSettings.sanitize({ "off": off })
	if clean.is_empty():
		push_warning("--modes: kein bekanntes Minispiel in '%s'" % list)
	else:
		mode_settings = clean


func _server_new_lobby(sender: int) -> void:
	if sender != NetworkManager.get_leader_id() or phase != Phase.FINAL_RESULTS:
		return
	if Time.get_ticks_msec() - _final_started_msec < int((FINAL_MIN_TIME - 0.2) * 1000.0):
		return
	_server_return_to_lobby()


func _server_start_game(sender: int) -> void:
	if sender != NetworkManager.get_leader_id() or not is_in_lobby():
		return
	if not NetworkManager.all_ready() or start_block() != StartBlock.NONE:
		return
	NetworkManager.log_info("Partie gestartet mit %d Runden, Serversprache %s" % [rounds_total, server_language])
	_scores.clear()
	_team_totals.clear()
	if team_match:
		for team in TeamMatch.occupied(team_picks, NetworkManager.players.keys(), team_count):
			_team_totals[team] = 0
		NetworkManager.log_info("Team-Modus: " + ", ".join(_team_totals.keys().map(func(team: int) -> String:
			return "%s (%s)" % [Teams.fixed_name(team), ", ".join(NetworkManager.get_sorted_ids().filter(
					func(id: int) -> bool: return team_picks[id] == team).map(NetworkManager.get_player_name))])))
	for id in NetworkManager.get_sorted_ids():
		_ensure_score_entry(id)
	round_index = 0
	_played_ids.clear()
	_history.clear()
	_extras.clear()
	awards = []
	_next_round()


## Nächste Runde der Partie: erst Ansage des Finales und Abstimmung (falls es sie gibt), dann _start_round.
func _next_round() -> void:
	_flush_ratings()
	if not _can_start_round():
		return
	round_index += 1
	# Das alte Minispiel ist vorbei, das neue steht noch nicht fest
	minigame_id = ""
	mutation_id = ""
	participants = []
	teams = []
	round_slots = []
	team_results = []
	team_drawn = false
	round_results = []
	record = {}
	board = {}
	vote = {}
	if is_finale() and not CmdLine.has_flag("quick"):
		_set_phase(Phase.FINALE)
	else:
		_vote_or_start()


func _vote_or_start() -> void:
	var options := _choose_vote_options()
	if options.is_empty():
		_start_round(null, true)
		return
	vote = { "options": options, "votes": {}, "winner": -1, "first": 0 }
	NetworkManager.log_info("Abstimmung: " + ", ".join(options))
	_set_phase(Phase.VOTE)


## Minispiele für die Abstimmung ([] = diese Runde keine). Es stehen immer genau VOTE_OPTIONS zur Wahl.
## Zum Testen: --vote an / --vote aus.
func _choose_vote_options() -> Array:
	var forced := CmdLine.get_value("vote", "")
	if CmdLine.has_flag("minigame") or forced == "aus" or (forced != "an" and CmdLine.has_flag("quick")):
		return []
	if forced != "an" and randf() >= VOTE_CHANCE:
		return []
	var options := MinigameRegistry.pick_several(VOTE_OPTIONS, NetworkManager.players.size(), _played_ids,
			CmdLine.has_flag("test-minigames"), unavailable_modes(), _wants_solo(), get_team_sizes())
	return options if options.size() == VOTE_OPTIONS else []


func _server_vote(sender: int, index: int) -> void:
	if phase != Phase.VOTE or vote["winner"] >= 0 or not NetworkManager.players.has(sender) \
			or index < 0 or index >= vote["options"].size() or not NetworkManager.allow_request(sender, "vote", 50):
		return
	vote["votes"][sender] = index
	if not _finish_vote_if_complete():
		_broadcast_state()


## Haben alle abgestimmt, geht es sofort weiter.
func _finish_vote_if_complete() -> bool:
	if phase != Phase.VOTE or vote["winner"] >= 0:
		return false
	for id: int in NetworkManager.players:
		if not vote["votes"].has(id):
			return false
	_finish_vote()
	return true


## Auslosen: Jede Stimme ist ein Los, Minispiele ohne Stimme gewinnen nie. Hat niemand gewählt, haben alle
## die gleiche Chance.
func _finish_vote() -> void:
	var counts := VoteDraw.counts(vote)
	vote["winner"] = VoteDraw.pick(counts, _vote_rng)
	vote["first"] = _vote_rng.randi_range(0, VoteDraw.candidates(counts).size() - 1)
	for id: int in vote["votes"]:
		if vote["votes"][id] == vote["winner"]:
			_count_extra(id, "wishes")
	NetworkManager.log_info("Ausgelost: %s (Stimmen %s)" % [vote["options"][vote["winner"]], counts])
	_report_vote()
	_phase_time_left = vote_reveal_time()
	_broadcast_state()


## Dauer vom Ende der Abstimmung bis zur Runde; kurz, wenn nur ein Minispiel gewinnen kann.
func vote_reveal_time() -> float:
	return VOTE_WINNER_TIME + (VOTE_DRAW_TIME if VoteDraw.candidates(VoteDraw.counts(vote)).size() > 1 else 0.0)


## Nur Summen, nie wer was gewählt hat (Statistik im Admin-Portal). Bots (ohne Konto) zählen nicht.
func _report_vote() -> void:
	var counts: Array[int] = []
	counts.resize(vote["options"].size())
	counts.fill(0)
	var voters := 0
	for id: int in vote["votes"]:
		if NetworkManager.get_account(id) != "":
			counts[vote["votes"][id]] += 1
			voters += 1
	if voters == 0:
		return
	var options: Array = []
	for i in counts.size():
		options.append({ "minigame": vote["options"][i], "title": _title_of(vote["options"][i]), "votes": counts[i], "won": i == vote["winner"] })
	PlayerProfiles.report_to_service("/v1/server/votes", { "key": _anonymous_key(), "options": options })


func _server_rate(sender: int, value: int, round: int) -> void:
	# Bots (ohne Konto) zählen nicht
	if round != round_index or _rated_minigame == "" or not participants.has(sender) \
			or NetworkManager.get_account(sender) == "" \
			or not phase in [Phase.ROUND_RESULTS, Phase.STANDINGS, Phase.AWARDS, Phase.FINAL_RESULTS]:
		return
	if value == 0:
		_ratings.erase(sender)
	else:
		_ratings[sender] = clampi(value, -1, 1)


## Daumen der letzten Runde als Summe an den Konto-Dienst, sobald die nächste beginnt.
func _flush_ratings() -> void:
	var up := 0
	var down := 0
	for id: int in _ratings:
		if _ratings[id] > 0:
			up += 1
		else:
			down += 1
	if _rated_minigame != "" and up + down > 0:
		PlayerProfiles.report_to_service("/v1/server/ratings", { "key": _anonymous_key(),
				"minigame": _rated_minigame, "title": _title_of(_rated_minigame), "up": up, "down": down })
	_ratings.clear()
	_rated_minigame = ""


func _title_of(id: String) -> String:
	var info := MinigameRegistry.get_info(id)
	return info.title if info else id


## Schlüssel gegen doppeltes Zählen, bewusst ohne Bezug zur Runde: So lässt sich die Meldung im
## Dienst nicht mit dem Rundenergebnis (das Konten nennt) zusammenführen.
func _anonymous_key() -> String:
	return Crypto.new().generate_random_bytes(16).hex_encode()


## Nur Server: Zähler für die Spezialpreise (Emotes, erfüllte Wünsche, Rekorde).
func _count_extra(id: int, what: String) -> void:
	if phase == Phase.LOBBY or not NetworkManager.players.has(id):
		return
	_count_extra_name(NetworkManager.get_player_name(id), what)


func _count_extra_name(player_name: String, what: String) -> void:
	var entry: Dictionary = _extras.get_or_add(player_name.to_lower(), {})
	entry[what] = int(entry.get(what, 0)) + 1


## Nach der letzten Runde: Spezialpreise verleihen (falls es welche gibt), dann Siegerehrung.
func _finish_match() -> void:
	var table: Array = _build_standings()
	for s: Dictionary in table:
		s["key"] = String(s["name"]).to_lower()
	awards = Awards.build(_history, table, _extras, Awards.RANK_AWARDS if team_match else []).map(func(a: Dictionary) -> Dictionary:
		var entry: Dictionary = _scores[a["key"]]
		return { "id": a["id"], "title": a["title"], "text": a["text"], "name": entry["name"],
				"color": entry["color"], "cosmetics": entry.get("cosmetics", {}) })
	if not awards.is_empty():
		NetworkManager.log_info("Spezialpreise: " + ", ".join(awards.map(func(a: Dictionary) -> String:
			return "%s: %s" % [Loc.german(a["title"]), a["name"]])))
	_set_phase(Phase.FINAL_RESULTS if awards.is_empty() else Phase.AWARDS)


## Beendet die Partie, wenn niemand mehr da ist oder kein eingeschaltetes Minispiel mehr passt.
func _can_start_round() -> bool:
	if NetworkManager.players.is_empty():
		_server_return_to_lobby()
		return false
	# Mitten in der Partie sind so viele gegangen (oder gekommen), dass kein eingeschaltetes
	# Minispiel mehr passt: lieber aufhören, als ein ausgeschaltetes zu spielen.
	if not has_playable_minigame():
		NetworkManager.log_info("Kein eingeschaltetes Minispiel passt mehr, die Partie endet")
		_finish_match()
		return false
	return true


## chosen: Ergebnis der Abstimmung (null = Zufall). counted: round_index ist schon weitergezählt.
func _start_round(chosen: MinigameInfo = null, counted := false) -> void:
	if not _can_start_round():
		return
	var ids := NetworkManager.get_sorted_ids()
	if not counted:
		round_index += 1
	vote = {}
	var info := chosen
	# Während der Abstimmung können Spieler gegangen oder gekommen sein: Passt die Wahl nicht mehr, entscheidet der Zufall
	if info == null or not MinigameRegistry.fits(info, ids.size(), unavailable_modes(), get_team_sizes()):
		info = MinigameRegistry.pick(ids.size(), _played_ids, CmdLine.has_flag("test-minigames"),
				unavailable_modes(), _wants_solo(), get_team_sizes())
	# Zum Testen: --minigame ID spielt immer dieses Minispiel
	var forced := MinigameRegistry.get_info(CmdLine.get_value("minigame", ""))
	if forced:
		info = forced
	minigame_id = info.id
	_played_ids.append(info.id)
	round_seed = randi()
	participants = ids
	if team_match:
		team_drawn = false
		round_slots = TeamMatch.occupied(team_picks, ids, Teams.MAX_TEAMS) if info.has_team_match_teams(get_team_sizes()) else ([] as Array[int])
		teams = TeamMatch.groups(team_picks, ids, round_slots)
	else:
		var count := _choose_team_count(info, ids.size())
		round_slots = []
		teams = Teams.make_teams(ids, count) if count > 0 else []
	var team_mode := not teams.is_empty()
	_name_teams(info) # gleich für die Log-Ausgabe
	mutation_id = _choose_mutation(info, ids.size())
	round_results = []
	team_results = []
	record = {}
	board = {}
	_round_aborted = false
	_left_early.clear()
	_round_names.clear()
	for id in ids:
		_round_names[id] = _ensure_score_entry(id)
	_viewers = ids.duplicate()
	_loaded_ids.clear()
	NetworkManager.log_info("Runde %d/%d: %s (%d Spieler, %s%s)" % [round_index, rounds_total, info.title,
			ids.size(), Teams.versus_text(teams) if team_mode else "Solo",
			", Mutation: " + get_current_mutation().title if mutation_id != "" else ""])
	# Auslosung nur zeigen, wenn es um Teams geht und sie nicht schon feststehen
	_set_phase(Phase.TEAM_DRAW if (team_drawn or team_mode) and not team_match else _phase_after_draw())


## Namen und Farben der Teams dieser Runde: die des Minispiels, sonst im Team-Modus die der festen Teams (deren Index
## kann abweichen, wenn ein Team leer ist), sonst Standard.
func _name_teams(info: MinigameInfo) -> void:
	if info == null:
		Teams.set_override([], [])
	elif round_slots.is_empty() or not info.team_names.is_empty():
		Teams.set_override(info.team_names, info.team_colors)
	else:
		Teams.set_override(round_slots.map(Teams.fixed_name), round_slots.map(Teams.fixed_color))


func _phase_after_draw() -> Phase:
	return Phase.MUTATION if mutation_id != "" else Phase.INTRO


## Würfelt die Mutation der Runde aus ("" = keine).
## Zum Testen: --mutation ID erzwingt sie, sobald das Minispiel sie hat, --mutation aus keine.
func _choose_mutation(info: MinigameInfo, player_count: int) -> String:
	var forced := CmdLine.get_value("mutation", "")
	if forced == "aus":
		return ""
	if info.get_mutation(forced) and info.get_mutation(forced).fits_language(server_language):
		return forced
	var mutation := ModeSettings.roll_mutation(mode_settings, info, player_count, randf(), server_language)
	return mutation.id if mutation else ""


## Die letzte Runde wird nie im Team gespielt, damit jeder für sich noch aufholen kann. Nur wenn kein
## solo spielbares Minispiel passt, geht es normal weiter. Zum Testen hat --mode team Vorrang. Mit festen Teams
## (Team-Modus) gibt es das nicht, dort holt das Team auf.
func _wants_solo() -> bool:
	return not team_match and is_last_round() and CmdLine.get_value("mode", "") != "team"


## Solo oder Team, und wie viele Teams? Liefert die Team-Anzahl (0 = solo).
## Teams gibt es nur, wenn alle gleich groß sein können (Teams.team_counts), außer das Minispiel
## erlaubt ungleiche Teams (uneven_teams).
## Kann das Minispiel beides, entscheidet der Zufall: erst Solo/Team 50:50, dann
## eine der möglichen Team-Anzahlen. In der letzten Runde dann immer solo, ohne Auslosung.
## Zum Testen: --mode solo / --mode team erzwingt einen Modus, --team-size N die Teamgröße.
func _choose_team_count(info: MinigameInfo, player_count: int) -> int:
	var counts := info.team_counts_for(player_count)
	var size := CmdLine.get_value("team-size", "").to_int()
	if size > 0:
		counts = counts.filter(func(c: int) -> bool: return c * size == player_count)
	var can_team := not counts.is_empty()
	var can_solo := info.supports_solo or not can_team
	var forced := CmdLine.get_value("mode", "")
	# Mit team_sizes gibt es auch erzwungen keine ungleichen Teams
	if forced == "team" and info.supports_teams and player_count >= 2 \
			and not (counts.is_empty() and not info.team_sizes.is_empty()):
		if counts.is_empty():
			counts = [2]
		can_team = true
		can_solo = false
	elif (forced == "solo" or _wants_solo()) and can_solo:
		can_team = false
	team_drawn = can_team and can_solo
	if not can_team or (team_drawn and randf() < 0.5):
		return 0
	return counts.pick_random()


## Nächste Phase nach Ablauf der Zeit.
func _advance() -> void:
	match phase:
		Phase.FINALE:
			_vote_or_start()
		Phase.VOTE:
			if vote["winner"] < 0:
				_finish_vote()
			else:
				_start_round(MinigameRegistry.get_info(vote["options"][vote["winner"]]), true)
		Phase.TEAM_DRAW:
			_set_phase(_phase_after_draw())
		Phase.MUTATION:
			_set_phase(Phase.INTRO)
		Phase.INTRO:
			_set_phase(Phase.COUNTDOWN)
		Phase.COUNTDOWN:
			_set_phase(Phase.PLAYING)
		Phase.ROUND_RESULTS:
			# Nach der letzten Runde direkt zu Preisen und Siegerehrung (kein Zwischenstand mehr)
			if round_index >= rounds_total:
				_finish_match()
			else:
				_set_phase(Phase.STANDINGS)
		Phase.STANDINGS:
			if round_index >= rounds_total:
				_finish_match()
			else:
				_next_round()
		Phase.AWARDS:
			_set_phase(Phase.FINAL_RESULTS)
		Phase.FINAL_RESULTS:
			_server_return_to_lobby()


func _set_phase(new_phase: Phase) -> void:
	phase = new_phase
	_alone_left = 0.0
	if phase == Phase.PLAYING:
		var info := get_current_info()
		_phase_time_left = info.max_duration if info else 180.0
	elif phase == Phase.TEAM_DRAW and not CmdLine.has_flag("quick"):
		_phase_time_left = Teams.draw_duration(team_drawn, teams)
	elif phase == Phase.AWARDS and not CmdLine.has_flag("quick"):
		_phase_time_left = AWARDS_INTRO + awards.size() * AWARD_TIME
	elif phase == Phase.VOTE:
		_phase_time_left = PHASE_DURATIONS[Phase.VOTE] # auch mit --quick --vote an
	elif phase == Phase.FINAL_RESULTS and CmdLine.has_flag("quick"):
		_phase_time_left = FINAL_MIN_TIME + 2.0 # Testmodus: automatisch zurück in die Lobby
	elif CmdLine.has_flag("quick"):
		_phase_time_left = 1.0 # Testmodus: alle Zwischenscreens nur 1 Sekunde
	else:
		_phase_time_left = PHASE_DURATIONS.get(phase, 0.0)
	if phase == Phase.FINAL_RESULTS:
		_final_started_msec = Time.get_ticks_msec()
		NetworkManager.log_info("Endstand: " + ", ".join(team_standings.map(
			func(s: Dictionary) -> String: return "%s %d" % [Teams.fixed_name(s["team"]), s["total"]]) if team_match else standings.map(
			func(s: Dictionary) -> String: return "%s %d" % [s["name"], s["total"]])))
	_broadcast_state()
	if phase == Phase.PLAYING and minigame:
		# Erst jetzt, denn vor dem Start kann ein Minispiel noch nicht enden
		for id: int in _left_early.duplicate():
			if phase == Phase.PLAYING and participants.has(id):
				minigame.on_player_left(id)
		_left_early.clear()
		_check_alone()


func _on_minigame_finished(ranking: Array) -> void:
	if phase != Phase.PLAYING:
		return
	round_results = _score_round(ranking)
	_history.append({ "team": not teams.is_empty(), "results": round_results.map(func(r: Dictionary) -> Dictionary:
		return { "key": String(r["name"]).to_lower(), "place": r["place"], "points": r["points"] }) })
	_rated_minigame = minigame_id
	_ratings.clear()
	_update_record()
	_update_board()
	if Account.is_official_server() and not _round_aborted and minigame != null:
		_report_records()
	NetworkManager.log_info("Rundenergebnis: " + ", ".join(round_results.map(
		func(r: Dictionary) -> String: return "%s %s +%d" % ["%d." % r["place"] if r["place"] > 0 else "-", r["name"], r["points"]])))
	if team_match:
		NetworkManager.log_info("Teamwertung: " + ", ".join(team_results.map(func(t: Dictionary) -> String:
			return "%d. %s +%d%s" % [t["place"], Teams.fixed_name(t["team"]), t["points"],
					" (Schnitt %.2f)" % t["average"] if t["average"] >= 0.0 else ""])))
	_set_phase(Phase.ROUND_RESULTS)


func _server_return_to_lobby() -> void:
	NetworkManager.log_info("Zurück in die Lobby")
	_flush_ratings()
	phase = Phase.LOBBY
	vote = {}
	awards = []
	round_index = 0
	minigame_id = ""
	mutation_id = ""
	participants = []
	teams = []
	round_slots = []
	team_results = []
	team_drawn = false
	round_results = []
	record = {}
	board = {}
	_viewers.clear()
	_round_names.clear()
	_broadcast_state()
	NetworkManager.server_reset_ready()


## Punkte für einen Platz (1 = bester) bei so vielen Teilnehmern. Es zählt, wer die Runde
## begonnen hat: Geht jemand mittendrin, ändert das die Punkte der anderen nicht.
static func points_for_place(place: int, player_count: int) -> int:
	var table := CROWD_PLACE_POINTS if player_count >= CROWD else PLACE_POINTS
	return table[place - 1] if place >= 1 and place <= table.size() else 0


## Verteilt Punkte nach Platzierung. Gleicher Platz = gleiche Punkte,
## der nächste Platz folgt direkt (1., 2., 2., 3.).
## Wer während der Runde die Verbindung verloren hat, wird nicht gewertet (außer erst beim Siegerbild);
## die anderen rücken auf. Im Finale zählt alles FINALE_FACTOR-fach; "base" sind die einfachen Punkte
## (für Battle Pass und Erfolge, dort gibt es keinen Bonus).
## Im Team-Modus gehen die Punkte ans Team (_score_teams). "points" je Spieler sind dann nach Team-Runden die seines
## Teams, nach Solo-Runden seine einfachen Einzelpunkte, aus denen der Durchschnitt entsteht.
func _score_round(ranking: Array) -> Array:
	var factor := FINALE_FACTOR if is_finale() else 1
	var cleaned: Array = []
	for group in ranking:
		var still_here: Array = group.filter(func(id: int) -> bool:
			return _round_names.has(id) and (minigame.still_counts(id) if minigame else NetworkManager.players.has(id)))
		if not still_here.is_empty():
			cleaned.append(still_here)

	var results: Array = []
	var seen := {}
	for place_index in cleaned.size():
		var base := points_for_place(place_index + 1, participants.size())
		var points := base * factor
		for id in cleaned[place_index]:
			if seen.has(id):
				continue
			seen[id] = true
			var entry: Dictionary = _scores[_round_names[id]]
			if not team_match:
				entry["total"] += points
			results.append({ "id": id, "name": entry["name"], "color": entry["color"],
					"place": place_index + 1, "points": points, "base": base })
	# Teilnehmer ohne Platzierung (z. B. Verbindung verloren) bekommen nichts.
	for id in participants:
		if not seen.has(id) and _round_names.has(id):
			var entry: Dictionary = _scores[_round_names[id]]
			results.append({ "id": id, "name": entry["name"], "color": entry["color"], "place": 0, "points": 0, "base": 0 })
	if team_match:
		_score_teams(results, factor)
	return results


## Team-Modus: Jede Runde gibt dem Team einmal Platzpunkte (PLACE_POINTS), egal wie viele mitspielen.
func _score_teams(results: Array, factor: int) -> void:
	var members := {}
	for team: int in _team_totals:
		members[team] = []
	for r: Dictionary in results:
		r["points"] = r["base"]
		members[_scores[_round_names[r["id"]]]["team"]].append(r)
	for team: int in _team_totals:
		if members[team].is_empty(): # in dieser Runde war niemand da
			members.erase(team)
	team_results = TeamMatch.score_round(members, not teams.is_empty(), PLACE_POINTS, factor)
	for row: Dictionary in team_results:
		_team_totals[row["team"]] += row["points"]
		if not teams.is_empty():
			for r: Dictionary in row["members"]:
				r["points"] = row["points"] if r["place"] > 0 else 0


## Legt (falls nötig) den Punkte-Eintrag eines Spielers an und gibt den Schlüssel zurück.
func _ensure_score_entry(id: int) -> String:
	var player_name := NetworkManager.get_player_name(id)
	var key := player_name.to_lower()
	if not _scores.has(key):
		_scores[key] = { "name": player_name, "total": 0, "color": 0 }
	_scores[key]["color"] = NetworkManager.get_player(id).get("color", 0)
	_scores[key]["cosmetics"] = NetworkManager.get_player_cosmetics(id)
	if team_match:
		_scores[key]["team"] = team_picks[id]
	return key


func _build_standings() -> Array:
	var connected := {}
	for id: int in NetworkManager.players:
		connected[NetworkManager.get_player_name(id).to_lower()] = true
	var list: Array = []
	for key: String in _scores:
		var entry: Dictionary = _scores[key]
		list.append({ "name": entry["name"], "color": entry["color"],
				"total": entry["total"], "connected": connected.has(key),
				"cosmetics": entry.get("cosmetics", {}) })
		if team_match:
			list[-1]["team"] = entry["team"]
			list[-1]["total"] = _team_totals[entry["team"]]
	if team_match: # Teams bleiben zusammen, innerhalb nach Beitritt
		var order := list.duplicate()
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			if a["total"] != b["total"]:
				return a["total"] > b["total"]
			return a["team"] < b["team"] if a["team"] != b["team"] else order.find(a) < order.find(b))
	else:
		list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["total"] > b["total"])
	return list


## Gesamtwertung der Teams aus der Liste der Spieler (_build_standings).
func _build_team_standings(list: Array) -> Array:
	var rows := {}
	if team_match:
		for s: Dictionary in list:
			var row: Dictionary = rows.get_or_add(s["team"], { "team": s["team"], "total": s["total"], "members": [] })
			row["members"].append({ "name": s["name"], "color": s["color"], "connected": s["connected"], "cosmetics": s["cosmetics"] })
	return rows.values()


# --- Server: ewige Rekorde (siehe docs/framework.md, „Rekorde“) --------------------------------

func _get_highscores() -> Highscores:
	if server_records.active():
		return server_records.store()
	if _highscores == null:
		# Rekorde liegen im Konto-Dienst, hier nur ein Cache (docs/plan-konten.md, Etappe 6)
		_highscores = Highscores.new()
		PlayerProfiles.service_replied.connect(_on_service_replied)
		_load_remote_records()
	return _highscores


## Mit Konten: alle Rekorde vom Dienst in den Cache (beim ersten Bedarf; danach hält der Server ihn selbst
## aktuell, die Antworten des Dienstes auf seine Meldungen gleichen ihn an).
func _load_remote_records() -> void:
	if _remote_records_loading:
		return
	_remote_records_loading = true
	var r: Dictionary = await Account.fetch_records()
	_remote_records_loading = false
	if r.ok:
		_highscores.load_data(r.data)
		_remote_records_loaded = true
		NetworkManager.log_info("Rekorde vom Konto-Dienst: %d Rekorde, %d Bestenlisten" % [
				(r.data.get("records", {}) as Dictionary).size(), (r.data.get("boards", {}) as Dictionary).size()])
	else:
		NetworkManager.log_info("Rekorde vom Konto-Dienst nicht geladen: " + String(r.message))
	remote_records_loaded.emit()


## Antwort des Dienstes auf eine Rekord-Meldung: Er entscheidet endgültig, Cache angleichen.
func _on_service_replied(path: String, data: Dictionary) -> void:
	if path != "/v1/server/records" or _highscores == null:
		return
	var key := String(data.get("key", ""))
	if data.get("record") is Dictionary and data["record"].get("record") is Dictionary:
		_highscores.set_record(key, data["record"]["record"])
	if data.get("board") is Dictionary:
		_highscores.set_board(key, data["board"].get("board"))


## Nur offizieller Server mit Konten: Werte der Runde an den Dienst (über die Warteschlange).
func _report_records() -> void:
	var body := { "key": _record_key(), "date": Time.get_date_string_from_system(),
			"game_version": GameVersion.current(), "finished_at": int(Time.get_unix_time_from_system()) }
	if minigame.info.record != MinigameInfo.Record.NONE:
		body["fastest"] = minigame.info.record == MinigameInfo.Record.FASTEST
		body["record"] = minigame.get_record_entries().map(func(e: Dictionary) -> Dictionary:
			return { "value": e["value"], "players": (e["ids"] as Array).map(_record_player) })
	if minigame.info.board != MinigameInfo.Record.NONE:
		body["board_fastest"] = minigame.info.board == MinigameInfo.Record.FASTEST
		body["board"] = minigame.get_board_entries().map(func(e: Dictionary) -> Dictionary:
			var player := _record_player(e["ids"][0])
			player["value"] = e["value"]
			return player)
	if not (body.get("record", []) as Array).is_empty() or not (body.get("board", []) as Array).is_empty():
		PlayerProfiles.report_to_service("/v1/server/records", body)


func _record_player(id: int) -> Dictionary:
	return { "account_number": minigame.get_account_of(id), "name": minigame.get_player_name(id) }


## Zentrale Rekorde zählen nur auf offiziellen Servern; andere zeigen sie nur an. Server der Serverliste führen ihre eigenen.
func _records_count() -> bool:
	return server_records.active() or Account.is_official_server() or test_records_local


func _record_key() -> String:
	return Highscores.make_key(minigame.info.id, _record_variant())


## Runden mit Mutation haben ihren eigenen Rekord.
func _record_variant() -> String:
	var variant := minigame.record_variant()
	var mutation := get_current_mutation()
	if mutation:
		variant += (", " if variant != "" else "") + "Mutation " + mutation.title # noloc: Schlüssel in der Datenbank
	return variant


## Derselbe Text zum Anzeigen, als Servernachricht ({} = keiner).
func _record_label() -> Dictionary:
	var parts: Array = [minigame.record_label()] if minigame.record_variant() != "" else []
	var mutation := get_current_mutation()
	if mutation:
		parts.append(Loc.msg("Mutation %s", [Loc.msg(mutation.title)]))
	return Loc.list(parts) if not parts.is_empty() else {}


## Schickt allen den bisherigen Rekord des gerade geladenen Minispiels.
func _show_record() -> void:
	if minigame == null:
		return
	if Account.is_hosted_server():
		if not server_records.active():
			return # noch keine Antwort vom Dienst: lieber nichts zeigen als die zentralen
		server_records.store().set_label(_record_key(), _record_label())
	elif not _remote_records_loaded:
		var shown := minigame
		_get_highscores()
		if _remote_records_loading:
			await remote_records_loaded # erster Start: Stand vom Dienst abwarten
		# Runde inzwischen vorbei: minigame ist null, und eine freigegebene alte Instanz gilt auch als null
		if minigame == null or minigame != shown:
			return
	if minigame.info.board != MinigameInfo.Record.NONE:
		board = { "title": Loc.msg(minigame.info.board_title), "entries": _get_highscores().get_board(_record_key()) }
	if minigame.info.record != MinigameInfo.Record.NONE:
		record = _get_highscores().get_record(_record_key())
		record["variant"] = _record_label()
	if not record.is_empty() or not board.is_empty():
		_broadcast_state()


## Rundenende: Hat jemand den Rekord gebrochen?
func _update_record() -> void:
	if _round_aborted or minigame == null or minigame.info.record == MinigameInfo.Record.NONE \
			or not _records_count():
		return
	var fastest := minigame.info.record == MinigameInfo.Record.FASTEST
	var best := Highscores.best_entry(minigame.get_record_entries(), fastest)
	if best.is_empty():
		return
	var result := _get_highscores().submit(_record_key(), best["value"], best["name"], fastest,
			Time.get_date_string_from_system())
	if result.is_empty():
		return
	record = result
	record["broken"] = true
	record["variant"] = _record_label()
	for holder in String(best["name"]).split(" & "):
		_count_extra_name(holder, "records")
	NetworkManager.log_info("Neuer Rekord: %s von %s" % [
			Highscores.format_value(best["value"], fastest, minigame.info.record_unit), best["name"]])


## Rundenende: Kommt jemand in die Bestenliste?
func _update_board() -> void:
	if _round_aborted or minigame == null or minigame.info.board == MinigameInfo.Record.NONE \
			or not _records_count():
		return
	var fastest := minigame.info.board == MinigameInfo.Record.FASTEST
	var entries := _get_highscores().submit_board(_record_key(), minigame.get_board_entries(), fastest,
			Time.get_date_string_from_system())
	if entries.is_empty():
		return
	board = { "title": Loc.msg(minigame.info.board_title), "entries": entries }
	for entry: Dictionary in entries:
		if entry.has("new"):
			NetworkManager.log_info("Bestenliste „%s“: %s von %s" % [Loc.german(board["title"]),
					Highscores.format_value(entry["value"], fastest, minigame.info.record_unit), entry["name"]])


# --- Server: Spieler kommen und gehen --------------------------------------------

func _on_player_registered(id: int) -> void:
	if team_match:
		_team_on_join(id)
	if phase != Phase.LOBBY:
		var key := NetworkManager.get_player_name(id).to_lower()
		if _scores.has(key):
			NetworkManager.log_info("%s ist zurück und behält %d Punkte" % [_scores[key]["name"], _scores[key]["total"]] if not team_match
					else "%s ist zurück in %s" % [_scores[key]["name"], Teams.fixed_name(team_picks[id])])
			NetworkManager.server_set_color(id, _scores[key]["color"]) # alte Farbe, falls frei
		_ensure_score_entry(id)
		# Wer bei Auslosung, Ansage oder Intro dazukommt, lädt das Minispiel noch und schaut zu.
		# Sonst wartet er auf die nächste Runde.
		if phase in [Phase.TEAM_DRAW, Phase.MUTATION, Phase.INTRO]:
			_viewers.append(id)
	_broadcast_state()


func _on_player_left(id: int, _info: Dictionary) -> void:
	var had_team := team_picks.erase(id) # das Team merkt sich _team_by_name
	if phase == Phase.LOBBY:
		if had_team:
			_broadcast_state()
		return
	_viewers.erase(id)
	if NetworkManager.players.is_empty():
		if minigame and phase == Phase.PLAYING:
			minigame.finish_now() # Ergebnis stand schon fest: Punkte und Rekorde noch melden
		NetworkManager.log_info("Alle Spieler sind weg")
		_server_return_to_lobby()
		return
	if minigame and phase == Phase.PLAYING:
		minigame.on_player_left(id)
		_check_alone()
	elif phase in [Phase.TEAM_DRAW, Phase.MUTATION, Phase.INTRO, Phase.COUNTDOWN]:
		_left_early.append(id)
	elif phase == Phase.VOTE and vote["winner"] < 0: # nach dem Auslosen bleiben die Stimmen stehen
		vote["votes"].erase(id)
		if _finish_vote_if_complete():
			return
	_broadcast_state()


# --- Synchronisierung ------------------------------------------------------------

func _broadcast_state() -> void:
	if not NetworkManager.is_server():
		return
	standings = _build_standings()
	team_standings = _build_team_standings(standings)
	var state := _get_state()
	NetworkManager.rpc_all(self, &"_rpc_sync_state", state)
	_apply_state(state)


func _get_state() -> Dictionary:
	return {
		"phase": phase,
		"rounds_total": rounds_total,
		"round_index": round_index,
		"round_seed": round_seed,
		"minigame_id": minigame_id,
		"mutation_id": mutation_id,
		"mode_settings": mode_settings.duplicate(true),
		"server_language": server_language,
		"net_sync": RemoteMotion.config.duplicate(true),
		"participants": participants.duplicate(),
		"teams": teams.duplicate(true),
		"team_drawn": team_drawn,
		"team_match": team_match,
		"team_count": team_count,
		"team_picks": team_picks.duplicate(),
		"round_slots": round_slots.duplicate(),
		"team_results": team_results.duplicate(true),
		"team_standings": team_standings.duplicate(true),
		"round_results": round_results.duplicate(true),
		"standings": standings.duplicate(true),
		"record": record.duplicate(true),
		"board": board.duplicate(true),
		"own_records": server_records.active(),
		"vote": vote.duplicate(true),
		"awards": awards.duplicate(true),
		"time_left": _phase_time_left,
	}


@rpc("authority", "call_remote", "reliable")
func _rpc_sync_state(state: Dictionary) -> void:
	_apply_state(state)


## Übernimmt den Zustand und lädt/startet/entfernt das Minispiel passend zur Phase.
func _apply_state(state: Dictionary) -> void:
	var old_phase := phase
	phase = state["phase"]
	rounds_total = state["rounds_total"]
	round_index = state["round_index"]
	round_seed = state["round_seed"]
	minigame_id = state["minigame_id"]
	mutation_id = state["mutation_id"]
	mode_settings = state["mode_settings"]
	if server_language != state["server_language"]:
		server_language = state["server_language"]
		NetworkManager.log_info("Serversprache: " + server_language)
	if state.has("net_sync"):
		_apply_net_sync(state["net_sync"])
	participants.assign(state["participants"])
	teams = state["teams"]
	team_drawn = state["team_drawn"]
	team_match = state["team_match"]
	team_count = state["team_count"]
	team_picks = state["team_picks"]
	round_slots.assign(state["round_slots"])
	team_results = state["team_results"]
	team_standings = state["team_standings"]
	round_results = state["round_results"]
	standings = state["standings"]
	server_records.announced = state.get("own_records") is bool and state["own_records"]
	if NetworkManager.is_server() or (Account.joined_official and not NetworkManager.joined_as_guest):
		record = state["record"]
		board = state["board"]
	else: # fremder Server: nichts ungeprüft übernehmen
		record = ServerRecords.clean_record(state.get("record"))
		board = ServerRecords.clean_board(state.get("board"))
	vote = state.get("vote", {})
	awards = state.get("awards", [])
	if phase != old_phase and phase in [Phase.LOBBY, Phase.PLAYING]:
		local_rating = 0
	_name_teams(get_current_info())
	_phase_end_msec = Time.get_ticks_msec() + int(state["time_left"] * 1000.0)
	if phase != old_phase and not NetworkManager.is_server():
		NetworkManager.log_info("Phase: %s (Runde %d/%d)" % [Phase.keys()[phase], round_index, rounds_total])
		if phase == Phase.COUNTDOWN and record.has("name"):
			if server_records.shown(): # gelesen von tools/server_rekorde_lauf.sh
				NetworkManager.log_info(server_records.headline())
			NetworkManager.log_info("Bisheriger Rekord: %s" % record["name"])
		if phase == Phase.ROUND_RESULTS and record.get("broken", false):
			NetworkManager.log_info("Neuer Rekord: %s" % record["name"])

	_be_patient()
	match phase:
		Phase.INTRO:
			if _loaded_round != round_index and _loading_path == "":
				_begin_loading()
		Phase.PLAYING:
			if minigame and not _minigame_started:
				_minigame_started = true
				minigame.start()
		Phase.ROUND_RESULTS:
			_hide_minigame_hud()
		Phase.FINALE, Phase.VOTE, Phase.STANDINGS, Phase.AWARDS, Phase.FINAL_RESULTS:
			_unload_minigame()
		Phase.LOBBY:
			_unload_minigame()
			_loaded_round = 0
	# Außerhalb des Spiels braucht man immer eine sichtbare Maus.
	if phase != Phase.PLAYING and not NetworkManager.is_dedicated_server():
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	state_changed.emit()


## Wer gerade lädt, steht still und darf deshalb nicht aus der Runde fliegen: Der Server wartet auf jeden, der noch nicht fertig
## gemeldet hat (auch noch nach dem Start). Der Client wartet auf den Server, solange nicht gespielt wird, und nicht erst ab dem Intro:
## Diese Ansage kann in der Leitung liegen bleiben, während der Server schon lädt. Das Ende steht in _end_patience.
func _be_patient() -> void:
	if not NetworkManager.is_server():
		if phase != Phase.PLAYING:
			NetworkManager.set_patient(1, true)
	elif phase == Phase.INTRO:
		for id: int in NetworkManager.players:
			if not _loaded_ids.has(id):
				NetworkManager.set_patient(id, true)


## Nach dem Laden gilt das lange Zeitlimit noch etwas weiter: Die Bestätigungen für alles, was liegen blieb, kommen erst ein Bild
## später, und die ersten Bilder dauern lange. Gälte gleich wieder das kurze, trennte ENet gerade jetzt.
func _end_patience(id: int) -> void:
	var round := round_index
	get_tree().create_timer(PATIENCE_AFTER).timeout.connect(func() -> void:
		if round == round_index and (NetworkManager.is_server() or phase in [Phase.COUNTDOWN, Phase.PLAYING]): # sonst wird schon wieder gewartet
			NetworkManager.set_patient(id, false))


## Minispiel laden, immer im Hauptthread. Der Server lädt sofort (er muss vor dem Start bereit sein),
## Clients einen Frame später (siehe _poll_loading), damit der Ladescreen schon steht.
## Nicht im Hintergrund-Thread (ResourceLoader.load_threaded_request): Das bleibt in Godot 4.7.2 ab
## und zu für immer stehen, wenn es Skripte lädt, die noch nicht im Cache liegen (gemessen mit einer
## Wegwerf-Szene unter Last: ~1 von 5 Ladevorgängen der Kaiju-Szene, mit und ohne Sub-Threads; im
## Hauptthread 0 von 48). Der Client bleibt dann im Ladescreen hängen, bekommt keine Nachrichten mehr
## und fliegt nach dem Zeitlimit von ENet aus der Runde; ein load() derselben Szene wartet ewig mit.
func _begin_loading() -> void:
	_unload_minigame()
	loading_progress = 0.0
	var info := get_current_info()
	if info == null:
		push_error("Minispiel '%s' unbekannt" % minigame_id)
		return
	if NetworkManager.is_server():
		NetworkManager.flush() # so laden die Clients gleichzeitig, nicht erst nach dem Server
		_load_minigame(load(info.scene_path))
		return
	_loading_path = info.scene_path
	_loading_frames = 2
	# Netzwerkpakete anhalten, bis das Minispiel steht: Der Server schickt ihm evtl. schon
	# Nachrichten. ENet puffert sie, danach werden sie in der richtigen Reihenfolge verarbeitet.
	get_tree().multiplayer_poll = false


func _poll_loading() -> void:
	if _loading_frames > 0:
		# Erst den Ladescreen zeichnen, dann (kurz stehend) laden
		_loading_frames -= 1
		loading_progress = 0.1
		return
	var path := _loading_path
	_loading_path = ""
	_load_minigame(load(path))
	get_tree().multiplayer_poll = true
	_end_patience(1)
	# Zu spät fertig geworden (sehr langsamer Rechner): direkt starten
	if minigame and phase == Phase.PLAYING and not _minigame_started:
		_minigame_started = true
		minigame.start()


func _load_minigame(scene: PackedScene) -> void:
	_unload_minigame()
	var info := get_current_info()
	var world := get_tree().root.get_node_or_null("Main/World")
	if info == null or world == null or scene == null or not phase in [Phase.INTRO, Phase.COUNTDOWN, Phase.PLAYING]:
		if info == null or world == null or scene == null:
			push_error("Minispiel '%s' kann nicht geladen werden" % minigame_id)
		return
	var node := scene.instantiate()
	if not node is Minigame:
		push_error("Wurzelknoten von %s erbt nicht von Minigame" % info.scene_path)
		node.free()
		return
	minigame = node
	minigame.name = "Minigame" # gleicher Pfad auf allen Instanzen -> RPCs funktionieren
	minigame.info = info
	minigame.players = participants.duplicate()
	minigame.teams = teams.duplicate(true)
	minigame.mutation = mutation_id
	for id in participants:
		minigame.player_names[id] = NetworkManager.get_player_name(id)
	world.add_child(minigame)
	if NetworkManager.is_server():
		minigame.finished.connect(_on_minigame_finished)
	_loaded_round = round_index
	_minigame_started = false
	minigame.setup(minigame.players, minigame.teams)
	if NetworkManager.is_server():
		_show_record.call_deferred()
	elif multiplayer.has_multiplayer_peer() and NetworkManager.mode == NetworkManager.Mode.CLIENT:
		_rpc_loaded.rpc_id(1, round_index)
	loading_progress = 1.0
	if team_match and not teams.is_empty(): # gelesen von tools/team_modus_lauf.sh
		NetworkManager.log_info("Teams der Runde: " + ", ".join(range(teams.size()).map(func(i: int) -> String:
			return "%s (%s)" % [Teams.fixed_name(round_slots[i]), ", ".join(minigame.teams[i].map(minigame.get_player_name))])))


## Das HUD des Minispiels (seine CanvasLayer) ausblenden, damit es nicht über dem
## Ergebnis-Screen liegt. Die 3D-Szene bleibt im Hintergrund sichtbar.
func _hide_minigame_hud() -> void:
	if minigame == null:
		return
	for layer in minigame.find_children("*", "CanvasLayer", true, false):
		(layer as CanvasLayer).visible = false


func _unload_minigame() -> void:
	_loading_path = ""
	get_tree().multiplayer_poll = true
	if minigame == null:
		return
	# Sofort aus dem Baum nehmen, damit das nächste Minispiel denselben Namen bekommt.
	minigame.get_parent().remove_child(minigame)
	minigame.queue_free()
	minigame = null
	_minigame_started = false


func _on_disconnected(_reason: String) -> void:
	server_records.reset()
	# Lokalen Zustand komplett zurücksetzen.
	_unload_minigame()
	phase = Phase.LOBBY
	rounds_total = DEFAULT_ROUNDS
	round_index = 0
	minigame_id = ""
	mutation_id = ""
	mode_settings = ModeSettings.defaults()
	server_language = _start_server_language()
	_apply_net_sync(RemoteMotion.defaults())
	participants = []
	teams = []
	round_slots = []
	team_results = []
	team_drawn = false
	round_results = []
	record = {}
	board = {}
	vote = {}
	awards = []
	local_rating = 0
	_history.clear()
	_extras.clear()
	_ratings.clear()
	_rated_minigame = ""
	standings = []
	team_match = false
	team_count = TeamMatch.MIN_TEAMS
	team_picks = {}
	team_standings = []
	_team_totals.clear()
	_team_by_name.clear()
	_scores.clear()
	_viewers.clear()
	_loaded_round = 0
	local_menu_open = false
	state_changed.emit()
