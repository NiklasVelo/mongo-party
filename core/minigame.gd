class_name Minigame
extends Node3D
## Basisklasse für alle Minispiele.
##
## Lebenszyklus (läuft auf dem Server UND auf allen Clients, die die Runde sehen):
##   1. Szene wird unter Main/World als Knoten "Minigame" eingehängt (_ready läuft).
##   2. setup(players, teams)  – während des Intro-Screens: Level und Figuren aufbauen.
##   3. start()                – nach dem Countdown 3-2-1: das Spiel läuft.
##   4. Der Server ruft finish(ranking) auf -> Signal finished -> Framework vergibt Punkte.
##      Hat das Minispiel ein eigenes Siegerbild, stattdessen finish_after(ranking).
##   5. Nach dem Ergebnis-Screen wird die Szene wieder entfernt.
##
## Die Punktevergabe macht das Framework. Das Minispiel liefert nur die Rangliste:
## ein Array von Plätzen, jeder Platz ist ein Array von Spieler-IDs.
## Beispiel: [[id_a], [id_b, id_c], [id_d]] -> A 1., B und C gemeinsam 2., D 3.
## Im Team-Modus steht pro Platz ein ganzes Team.
## Mit make_ranking() lässt sich die Rangliste aus Punktzahlen bauen.
##
## Netzwerk: Der Server entscheidet. Mit rpc_clients() schickt er Ereignisse an
## alle Clients, die die Runde sehen; mit rpc_server() schickt ein Client Eingaben
## an den Server. Funktionen, die so aufgerufen werden, brauchen eine @rpc-Annotation.

const TeamNames := preload("res://core/teams.gd")

## Nur auf dem Server: das Minispiel ist zu Ende.
signal finished(ranking: Array)

## Teilnehmende Spieler-IDs. Wer nicht drin ist, schaut zu.
var players: Array[int] = []
## Teams als Array von Arrays mit Spieler-IDs (immer zwei); leer bei "alle gegen alle".
var teams: Array = []
## Registry-Eintrag dieses Minispiels.
var info: MinigameInfo
## Kennung der Mutation dieser Runde, "" = keine (schon vor setup() gesetzt).
var mutation := ""
## Namen der Teilnehmer beim Rundenstart (bleiben auch nach Verbindungsabbruch abrufbar).
var player_names: Dictionary = {}

var _finished := false
## Nur Server: Das Spiel ist entschieden, das Siegerbild steht noch (finish_after).
var _end_fixed := false
var _end_ranking: Array = []
## Wer beim Spielende noch da war: Peer-ID -> Kontonummer. Geht er während des Siegerbilds, zählt er trotzdem.
var _end_present: Dictionary = {}
## Nur Server: in dieser Runde gemeldete Werte, [{ "ids", "name", "value" }]
var _record_entries: Array = []
var _board_entries: Array = [] # ebenso, für die Bestenliste


# --- Zum Überschreiben -----------------------------------------------------------

## Level und Spielfiguren aufbauen. players/teams sind bereits gesetzt.
func setup(_players: Array[int], _teams: Array) -> void:
	pass


## Spiel beginnt (nach dem Countdown).
func start() -> void:
	pass


## Darf dieser Spieler gerade ein Emote machen? Gilt zusätzlich zu `info.emotes_while_playing`;
## ein Minispiel kann es nur für einen Abschnitt erlauben (Mongo Royale: im Flugzeug).
func emotes_allowed_now(_id: int) -> bool:
	return true


## Nur Server: ein Spieler hat während der Runde die Verbindung verloren.
## Typischerweise: Spieler ausscheiden lassen bzw. prüfen, ob das Spiel vorbei ist.
## Kommt nie vor start(): Wer im Ladescreen oder Countdown geht, wird direkt nach start() gemeldet.
func on_player_left(_id: int) -> void:
	pass


## Nur Server: Zeitlimit des Frameworks (info.max_duration) ist abgelaufen.
## Muss sofort ein Ergebnis liefern. Wer am Spielende finish_after() nutzt, ruft hier danach finish_now().
## Standard: alle Teilnehmer teilen sich den ersten Platz.
func force_finish() -> void:
	finish([players.duplicate()])


## Wonach der Rekord getrennt geführt wird, z. B. die Strecke oder lineup(). Leer = ein Rekord
## für das ganze Minispiel. Läuft auf dem Server nach setup().
func record_variant() -> String:
	return ""


## record_variant() zum Anzeigen, als Servernachricht. Der Rekord selbst wird immer unter dem deutschen Text geführt.
## Nur überschreiben, wenn record_variant() selbst aus Teilen zusammengesetzt ist.
func record_label() -> Dictionary:
	var variant := record_variant()
	return lineup_message() if variant == lineup() else Loc.msg(variant)


# --- Hilfsfunktionen -----------------------------------------------------------

## Nur Server: Minispiel beenden und Rangliste übergeben (mehrfacher Aufruf wird ignoriert).
## Steht schon eine Rangliste aus finish_after() fest, gilt die.
func finish(ranking: Array) -> void:
	if _finished or not is_server():
		return
	_finished = true
	finished.emit(_end_ranking if _end_fixed else ranking)


## So lange bleibt das eigene Siegerbild des Minispiels stehen, bevor die Ergebnistafel kommt.
const WINNER_TIME := 3.0


## Nur Server: wie finish(), aber die Ergebnistafel kommt erst nach seconds, damit man das Siegerbild
## des Minispiels sieht. Die Rangliste steht ab jetzt fest: Weitere Aufrufe zählen nicht, und wer jetzt noch
## geht, behält Platz und Rekord. Reicht die Zeit bis max_duration nicht, wird die Wartezeit kürzer.
func finish_after(ranking: Array, seconds := WINNER_TIME) -> void:
	if _finished or _end_fixed or not is_server():
		return
	_end_fixed = true
	_end_ranking = ranking.duplicate(true)
	for id in players:
		if NetworkManager.players.has(id):
			_end_present[id] = NetworkManager.get_account(id)
	if GameManager.minigame == self and GameManager.phase == GameManager.Phase.PLAYING:
		seconds = minf(seconds, GameManager.get_phase_time_left() - 0.2)
	if seconds <= 0.0:
		finish_now()
		return
	var timer := Timer.new() # als Kind: Verschwindet das Minispiel vorher, passiert nichts mehr
	timer.one_shot = true
	timer.wait_time = seconds
	timer.timeout.connect(finish_now)
	add_child(timer)
	timer.start()


## Nur Server: Läuft gerade die Wartezeit von finish_after(), endet sie sofort. true, wenn es so war.
func finish_now() -> bool:
	if not is_ending():
		return false
	finish(_end_ranking)
	return true


## Nur Server: Steht das Ergebnis schon fest, während noch das Siegerbild zu sehen ist?
func is_ending() -> bool:
	return _end_fixed and not _finished


## Nur Server: Wird der Spieler gewertet? Er muss noch da sein oder es beim Spielende gewesen sein.
func still_counts(id: int) -> bool:
	return NetworkManager.players.has(id) or _end_present.has(id)


## Nur Server: Kontonummer eines Spielers, auch wenn er während des Siegerbilds gegangen ist ("" = Gast).
func get_account_of(id: int) -> String:
	return NetworkManager.get_account(id) if NetworkManager.players.has(id) else String(_end_present.get(id, ""))


func is_finished() -> bool:
	return _finished


## Läuft diese Runde mit der Mutation mutation_id (aus der info.tres)?
func has_mutation(mutation_id: String) -> bool:
	return mutation == mutation_id


func is_server() -> bool:
	return NetworkManager.is_server()


## Nur Server: meldet vor finish() einen Wert für den ewigen Rekord (info.record muss gesetzt
## sein). ids: wem er gehört, also [spieler_id] oder ein ganzes Team. Zählt nur, wenn die Runde
## regulär endet und alle aus ids dann noch da sind. Darf nie direkt einen Wert aus einem
## Client-RPC bekommen.
func report_record(ids: Array, value: float) -> void:
	if not is_server() or _finished or _end_fixed or ids.is_empty() or info == null \
			or info.record == MinigameInfo.Record.NONE:
		return
	if not ids.all(is_participant):
		return
	if not is_finite(value) or value < info.record_min or (info.record_max > 0.0 and value > info.record_max):
		NetworkManager.log_info("Rekord von %s verworfen, unmöglicher Wert: %s" % [get_player_name(ids[0]), value])
		return
	_record_entries.append({ "ids": ids.duplicate(), "name": " & ".join(ids.map(get_player_name)), "value": value })


## Nur Server: meldet vor finish() einen Wert für die Bestenliste (info.board muss gesetzt sein).
## Mehrere Werte je Spieler sind erlaubt, der beste zählt. Sonst gilt dasselbe wie für report_record.
func report_board(id: int, value: float) -> void:
	if not is_server() or _finished or not is_participant(id) or info == null \
			or info.board == MinigameInfo.Record.NONE:
		return
	var fastest := info.board == MinigameInfo.Record.FASTEST
	if not is_finite(value) or info.board_limit > 0.0 and (value < info.board_limit if fastest else value > info.board_limit):
		NetworkManager.log_info("Wert von %s verworfen, unmöglich: %s" % [get_player_name(id), value])
		return
	_board_entries.append({ "ids": [id], "name": get_player_name(id), "value": value })


## Nur Server (GameManager): gemeldete Werte, deren Spieler noch alle verbunden sind.
func get_record_entries() -> Array:
	return _still_connected(_record_entries)


func get_board_entries() -> Array:
	return _still_connected(_board_entries)


func _still_connected(entries: Array) -> Array:
	return entries.filter(func(entry: Dictionary) -> bool:
		return entry["ids"].all(still_counts))


## Nur Server: Sind noch alle Teilnehmer da? (sonst ist ein Punkterekord nicht vergleichbar)
func all_players_present() -> bool:
	return players.all(func(id: int) -> bool: return NetworkManager.players.has(id))


## Nur Server: Ist von mehreren Parteien (Teams, sonst Spieler) nur noch höchstens eine verbunden?
## (Wer allein angefangen hat, spielt weiter.)
func is_last_party() -> bool:
	var parties: Array = teams if is_team_mode() else players.map(func(id: int) -> Array: return [id])
	var here := parties.filter(func(party: Array) -> bool:
		return party.any(func(id: int) -> bool: return NetworkManager.players.has(id)))
	return parties.size() > 1 and here.size() <= 1


## Besetzung der Runde, z. B. „4 Spieler“ oder „2 Teams zu 3“ (für record_variant).
func lineup() -> String:
	return Loc.german(lineup_message())


func lineup_message() -> Dictionary:
	if is_team_mode():
		return Loc.msg("%d Teams zu %d", [teams.size(), teams[0].size()])
	return Loc.msg_n("%d Spieler", "%d Spieler", players.size())


# --- Bausteine für Servernachrichten (Loc.msg, docs/sprachen.md) ----------------------------------

## Name einer Gruppe: im Team-Modus der (übersetzbare) Teamname zum Team-Index, sonst der Spielername zur ID.
func group_label(group: int) -> Variant:
	return Loc.msg(TeamNames.team_name(group)) if is_team_mode() else get_player_name(group)


## Namen der Sieger, jeder einmal: im Team-Modus ihre Teams.
func winner_labels(ids: Array) -> Array:
	var labels: Array = []
	for id: int in ids:
		var label: Variant = group_label(get_team_of(id) if is_team_mode() else id)
		if not labels.has(label):
			labels.append(label)
	return labels


## „Anna gewinnt!“ bzw. „Anna & Ben gewinnen!“, labels z. B. aus winner_labels().
static func winner_message(labels: Array) -> Dictionary:
	return Loc.msg_n("%s gewinnt!", "%s gewinnen!", labels.size(), [Loc.list(labels, " & ")])


## Name eines Spielers – funktioniert auch, wenn er die Verbindung schon verloren hat.
var _spectate_banner: CanvasLayer


## Zeigt oben „Du schaust zu: <Name>“. In jedem Frame aufrufen, in dem man jemandem folgt;
## sonst verschwindet die Anzeige von selbst.
func show_spectating(id: int) -> void:
	if NetworkManager.is_dedicated_server() or id < 0:
		return
	if _spectate_banner == null:
		_spectate_banner = preload("res://core/spectate_banner.gd").new()
		add_child(_spectate_banner)
	_spectate_banner.show_name(get_player_name(id), NetworkManager.get_player_color(id).lightened(0.3))


func get_player_name(id: int) -> String:
	if NetworkManager.players.has(id):
		return NetworkManager.get_player_name(id)
	return player_names.get(id, "?")


func local_id() -> int:
	return NetworkManager.local_id()


## Nimmt der lokale Spieler (bzw. id) an dieser Runde teil?
func is_participant(id: int = -1) -> bool:
	return players.has(local_id() if id == -1 else id)


## Darf das Minispiel gerade die Maus einfangen? (Spiel läuft, kein Menü offen)
func can_capture_mouse() -> bool:
	return GameManager.phase == GameManager.Phase.PLAYING and not GameManager.local_menu_open


## Spielt diese Runde im Team-Modus?
func is_team_mode() -> bool:
	return not teams.is_empty()


## Team-Index eines Spielers oder -1.
func get_team_of(id: int) -> int:
	for i in teams.size():
		if teams[i].has(id):
			return i
	return -1


## Nur Server: ruft method per RPC bei allen Clients auf, die diese Runde sehen.
## Der Server selbst wird NICHT aufgerufen – er ändert seinen Zustand direkt.
func rpc_clients(method: StringName, ...args: Array) -> void:
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			callv("rpc_id", [peer, method] + args)


## Client -> Server. Im Host-Modus wird die Funktion direkt aufgerufen.
## Im Empfänger liefert get_sender_id() den Absender.
func rpc_server(method: StringName, ...args: Array) -> void:
	if is_server():
		callv(method, args)
	else:
		callv("rpc_id", [1, method] + args)


## Absender eines RPCs (bei direktem Aufruf im Host-Modus: die eigene ID).
func get_sender_id() -> int:
	var id := multiplayer.get_remote_sender_id()
	return id if id != 0 else local_id()


## Rangliste aus einem Wert pro Team (Index wie in teams). Gleiche Werte = gleicher Platz.
func make_team_ranking(score_by_team: Array, higher_is_better: bool = true) -> Array:
	var per_player := {}
	for i in teams.size():
		for id: int in teams[i]:
			per_player[id] = float(score_by_team[i]) / teams[i].size()
	return make_ranking(per_player, higher_is_better)


## Baut aus Punktzahlen (id -> Zahl) eine Rangliste. Gleiche Werte = gleicher Platz.
## Im Team-Modus werden die Werte pro Team addiert und ganze Teams platziert.
## Teilnehmer ohne Eintrag zählen mit 0.
func make_ranking(score_by_player: Dictionary, higher_is_better: bool = true) -> Array:
	var groups: Array = [] # Array von [Wert, Array[int]]
	if teams.is_empty():
		for id in players:
			groups.append([float(score_by_player.get(id, 0)), [id]])
	else:
		for team: Array in teams:
			var total := 0.0
			for id: int in team:
				total += float(score_by_player.get(id, 0))
			groups.append([total, team.duplicate()])
	groups.sort_custom(func(a: Array, b: Array) -> bool:
		return a[0] > b[0] if higher_is_better else a[0] < b[0])
	var ranking: Array = []
	var last_value = null
	for group: Array in groups:
		if last_value != null and is_equal_approx(group[0], last_value):
			ranking[-1].append_array(group[1])
		else:
			ranking.append(group[1].duplicate())
		last_value = group[0]
	return ranking
