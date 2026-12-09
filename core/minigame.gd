class_name Minigame
extends Node3D
## Basisklasse für alle Minispiele.
##
## Lebenszyklus (läuft auf dem Server UND auf allen Clients, die die Runde sehen):
##   1. Szene wird unter Main/World als Knoten "Minigame" eingehängt (_ready läuft).
##   2. setup(players, teams)  – während des Intro-Screens: Level und Figuren aufbauen.
##   3. start()                – nach dem Countdown 3-2-1: das Spiel läuft.
##   4. Der Server ruft finish(ranking) auf -> Signal finished -> Framework vergibt Punkte.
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

## Nur auf dem Server: das Minispiel ist zu Ende.
signal finished(ranking: Array)

## Teilnehmende Spieler-IDs. Wer nicht drin ist, schaut zu.
var players: Array[int] = []
## Teams als Array von Arrays mit Spieler-IDs (immer zwei); leer bei "alle gegen alle".
var teams: Array = []
## Registry-Eintrag dieses Minispiels.
var info: MinigameInfo
## Namen der Teilnehmer beim Rundenstart (bleiben auch nach Verbindungsabbruch abrufbar).
var player_names: Dictionary = {}

var _finished := false


# --- Zum Überschreiben -----------------------------------------------------------

## Level und Spielfiguren aufbauen. players/teams sind bereits gesetzt.
func setup(_players: Array[int], _teams: Array) -> void:
	pass


## Spiel beginnt (nach dem Countdown).
func start() -> void:
	pass


## Nur Server: ein Spieler hat während der Runde die Verbindung verloren.
## Typischerweise: Spieler ausscheiden lassen bzw. prüfen, ob das Spiel vorbei ist.
func on_player_left(_id: int) -> void:
	pass


## Nur Server: Zeitlimit des Frameworks (info.max_duration) ist abgelaufen.
## Standard: alle Teilnehmer teilen sich den ersten Platz.
func force_finish() -> void:
	finish([players.duplicate()])


# --- Hilfsfunktionen -----------------------------------------------------------

## Nur Server: Minispiel beenden und Rangliste übergeben (mehrfacher Aufruf wird ignoriert).
func finish(ranking: Array) -> void:
	if _finished or not is_server():
		return
	_finished = true
	finished.emit(ranking)


func is_finished() -> bool:
	return _finished


func is_server() -> bool:
	return NetworkManager.is_server()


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
