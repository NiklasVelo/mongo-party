extends Minigame
## Stichfest: Stichspiel mit Ansage an einem Tisch auf einem Schiffsdeck. Ursprünglich von Nico
## (GitHub: nicolasbecker2605-lab) geschrieben, für Mongo Party angepasst.
##
## Drei bis sieben Durchgänge (ausgewürfelt), die Kartenzahl wächst (round_plan). Jeder Durchgang: Alle
## sagen gleichzeitig an, wie viele Stiche sie machen; die Ansagen sind erst sichtbar, wenn alle angesagt
## haben. Dann wird reihum gespielt (Bedienpflicht, Gold ist Trumpf, Sonderkarten in card_deck.gd). Wer den
## Stich gewinnt, spielt den nächsten an. Am Ende des Durchgangs gibt es Punkte für getroffene Ansagen.
##
## Mutationen haben eine eigene Reihe von Durchgängen (MUTATION_PLANS); „Drehwind“ wechselt dazu den Trumpf,
## bei „Langfinger“ wandert nach den Ansagen eine zufällige Karte jeder Hand zum Nächsten in der Reihe.
##
## Der Server ist autoritativ: Er mischt (Saat der Runde), schickt jedem nur seine eigene Hand
## (_rpc_hand), prüft Ansagen und Karten und wertet die Stiche aus. Clients schicken nur die
## Ansage und die Kennung der Karte. Den übrigen Zustand bekommen alle per _rpc_state.
##
## Hilfen (minigames/shared/game_help.gd): Startmeldung, beim ersten Mal die Wertung als Karte,
## die Wertung in der Ansage-Phase unten, eine Legende über der Punktliste und Töne für „du bist
## dran“, „Stich gewonnen“ und das Ende eines Durchgangs.
##
## Probe (minigames/shared/practice.gd), nur wenn jemand Stichfest noch nicht kennt: Jeder spielt für sich einen Durchgang
## mit zwei festen Karten (lehrstich.gd) gegen die Karten, die schon auf dem Tisch liegen: ansagen, bedienen, trumpfen. Es
## ist immer genau ein Stich, also sieht man sofort, ob die Ansage stimmt. Rechnet nur der eigene Rechner, mit denselben
## Regeln und derselben Anzeige; was der Server währenddessen schickt, gilt erst danach.
##
## Nur Anzeige (ändert keine Regel): Die Karte, die den Stich gerade gewinnt, leuchtet auf dem
## Tisch; in der eigenen Hand leuchten die erlaubten Karten, die ihn nach dem aktuellen Stand
## gewinnen würden. Beides rechnet CardDeck.winning_index/would_win mit derselben Auswertung wie
## der Server (CardDeck.evaluate). Mit der Maus über einer Karte (Hand oder Tisch) steht ihre Regel.

const CardDeck := preload("res://minigames/stichfest/card_deck.gd")
const CharacterScene := preload("res://core/character/character.tscn")
const ArmchairScene := preload("res://core/props/armchair.tscn")
const CmdLine := preload("res://core/cmdline.gd")
const BotLevel := preload("res://core/bot_level.gd")
const Scenery := preload("res://minigames/stichfest/piratendeck.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Board := preload("res://minigames/stichfest/stich_tafel.gd")
const CardArt := preload("res://minigames/stichfest/karten_bild.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Practice := preload("res://minigames/shared/practice.gd")
const Lesson := preload("res://minigames/stichfest/lehrstich.gd")
const PadPlay := preload("res://minigames/shared/pad_play.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const GOAL := "Sag an, wie viele Stiche du machst, und triff es genau!" # loc
## Frage über den Ansage-Knöpfen, mit kurzer Erklärung, was ein Stich ist
const BID_QUESTION := "Wie viele Stiche glaubst du in diesem Durchgang zu gewinnen?" # loc
const BID_EXPLANATION := "Ein Stich: Jeder legt eine Karte, die stärkste gewinnt ihn. Klick deine Zahl an." # loc
## Farbe des Leuchtens (Karte gewinnt gerade / würde gewinnen)
const GLOW_COLOR := Color(1.0, 0.82, 0.25)
## Wertung in einer Zeile (wie CardDeck.calculate_score)
const SCORING_TEXT := "Genau getroffen: 10 + 5 je Stich  ·  daneben: −5 je Stich  ·  Ansage 0: ±10 je Karte" # loc

## Gewicht je Zahl der Durchgänge: meistens 5, selten 3 oder 7.
const ROUND_WEIGHTS := { 3: 1, 4: 2, 5: 3, 6: 2, 7: 1 }
## Karten im ersten und im letzten Durchgang, je nach Spielerzahl (mehr Spieler: weniger Karten).
const HAND_RANGE := { 2: [3, 8], 3: [2, 6], 4: [2, 5], 6: [1, 4], 12: [1, 3] }
## Eigene Reihen der Mutationen; round_plan kürzt sie bei vielen Spielern im selben Verhältnis.
const MUTATION_PLANS := {
	"springflut": [1, 2, 4, 8], "ebbe": [6, 5, 4, 3, 2, 1], "drehwind": [4, 4, 4, 4],
	"kartenberg": [10, 10, 10], "langfinger": [2, 4, 2, 4, 2, 4, 2],
}
## Trumpf je Durchgang bei „Drehwind“
const WIND_TRUMPS: Array[String] = ["crab", "anchor", "palm", "shell"]
const MAX_HAND := 10
## So viele Karten werden je Durchgang höchstens ausgespielt (Hand × Spieler).
const MAX_DEALT := 48
## Grobe Dauer beim Planen: Sekunden je gespielter Karte und je Durchgang (Ansage und Abrechnung).
const PACE_CARD := 4.0
const PACE_ROUND := 12.0
## Länger soll ein Plan nach dieser Schätzung nicht dauern.
const PLAN_TIME := 640.0
## Spätestens dann soll Schluss sein (max_duration ohne Siegerbild): Lassen sich alle sehr viel Zeit, werden
## die restlichen Durchgänge kleiner, statt dass das Framework mitten im Stich abbricht.
const TIME_LIMIT := 1180.0
const BID_TIME := 12.0
## Überlegzeit pro Karte (für jeden, der mitspielt).
const PLAY_TIME := 15.0
## Nur wer eine ganze Überlegzeit verstreichen ließ (abwesend), bekommt nur noch so lange,
## bis er selbst wieder eine Karte spielt.
const AFK_TIME := 5.0
## Probe: höchstens so lange, früher, wenn alle fertig sind
const PRACTICE_TIME := 22.0
const TRICK_PAUSE := 1.8
const ROUND_RESULT_TIME := 4.0
## Platz für Ansage-Knöpfe und Handkarten unten: zehn Karten (MAX_HAND) passen nebeneinander.
const HAND_WIDTH := 1060.0
const SEAT_RADIUS := 3.1
const TABLE_RADIUS := 2.0
const TABLE_TOP := 1.05

enum Phase { BIDDING, PLAYING, ROUND_END, DONE }

# --- Nur Server ---
var _rng := RandomNumberGenerator.new()
var _active: Array[int] = [] # noch verbundene Mitspieler
var _hands: Dictionary = {} # id -> Array[Dictionary]
var _bids: Dictionary = {}
var _tricks: Dictionary = {}
var _scores: Dictionary = {}
var _afk: Dictionary = {}
var _trick: Array[Dictionary] = []
var _phase := Phase.BIDDING
var _round := 0
var _elapsed := 0.0 # gespielte Zeit (s)
var _round_cards := 0
var _timer := 0.0
var _trick_pause := 0.0
var _starter := -1 # spielt den aktuellen Stich an
var _current := -1
var _last_result := {}
var _round_points: Dictionary = {}
var _bonus: Dictionary = {} # id -> Bonuspunkte dieses Durchgangs (zählen nur bei getroffener Ansage)
var _sync_timer := 0.0
var _reading: Dictionary = {} # id -> Restzeit: Diese Spieler lesen noch die Erklärkarte (nur Durchgang 1)
var _has_read: Dictionary = {} # id -> true: hatte seine Lesezeit schon

# --- Alle Rechner ---
var _plan: Array[int] = [] # Karten je Durchgang; jeder rechnet ihn aus der Saat, gültig ist der des Servers
var _trump := CardDeck.TRUMP
var _new_card := "" # Kennung der Karte, die ein Langfinger gerade gebracht hat
var _seats: Array[int] = [] # Sitzordnung, gleich auf allen Rechnern
var _characters: Dictionary = {}
var _my_hand: Array[Dictionary] = []
var _state: Dictionary = {}
var _is_bot := false
var _bot_timer := -1.0
var _bot_key := ""

var _table_cards: Node3D
var _table_key := ""
var _table_entries: Array[Dictionary] = [] # Stich, wie er auf dem Tisch liegt (für die Tooltips)
var _table_winner := -1 # Index der gerade gewinnenden Karte auf dem Tisch, -1 = keine
var _glow_material: StandardMaterial3D # Leuchtrahmen; Emission beim Bauen an (Shader-Variante)
var _glow_frame: MeshInstance3D
var _glow_time := 0.0
var _tooltip: PanelContainer
var _tooltip_label: Label
var _hud: CanvasLayer
var _status_label: Label
var _result_label: Label
var _board: Board
var _clock: HudKit.Clock
var _plate: PanelContainer # Statuszeile unter der Uhr
var _scenery: Scenery
var _hint_label: Label
var _bottom: VBoxContainer # Hinweis, Ansage und Hand
var _bid_box: HBoxContainer
var _card_box: HBoxContainer
var _hand_key := ""
var _help: CanvasLayer
var _seen_turn := false # war der lokale Spieler im letzten Stand dran?
var _seen_phase := -1
var _card_open := false # zeigt die Hilfe gerade die Erklärkarte?
var _practice: Practice
var _lesson: Lesson # nur während der Probe
var _waiting_state: Dictionary = {} # Stand des Servers, der während der Probe kam
@onready var _camera: Camera3D = $Camera


## Wie viele Durchgänge es gibt (3 bis 7, ROUND_WEIGHTS).
static func roll_rounds(rng: RandomNumberGenerator) -> int:
	var total := 0
	for weight: int in ROUND_WEIGHTS.values():
		total += weight
	var rest := rng.randi_range(1, total)
	for rounds: int in ROUND_WEIGHTS:
		rest -= ROUND_WEIGHTS[rounds]
		if rest <= 0:
			return rounds
	return 5


## Karten je Durchgang für so viele Spieler: die Reihe der Mutation oder rounds Durchgänge mit wachsender Hand.
## Passt die Reihe nicht ins Deck oder dauert sie zu lange, werden alle Hände im selben Verhältnis kleiner.
static func round_plan(count: int, rounds: int, p_mutation := "") -> Array[int]:
	var wish: Array = []
	if MUTATION_PLANS.has(p_mutation):
		wish = MUTATION_PLANS[p_mutation]
	else:
		var hands: Array = [1, 1]
		for limit: int in HAND_RANGE:
			if count <= limit:
				hands = HAND_RANGE[limit]
				break
		for i in rounds:
			wish.append(floori(lerpf(hands[0], hands[1], float(i) / maxi(1, rounds - 1)) + 0.001))
	var plan: Array[int] = []
	for percent in range(100, 0, -5):
		plan.clear()
		for cards: int in wish:
			plan.append(clampi(roundi(cards * percent / 100.0), 1, most_cards(count)))
		if plan_time(plan, count) <= PLAN_TIME:
			break
	return plan


## Höchste Handgröße für so viele Spieler (Deck, Zeit und Platz im Bild).
static func most_cards(count: int) -> int:
	return clampi(mini(MAX_DEALT, CardDeck.create_deck().size()) / maxi(1, count), 1, MAX_HAND)


## Geschätzte Dauer in Sekunden, wenn Menschen je Karte so lange überlegen.
static func plan_time(plan: Array[int], count: int, pace := PACE_CARD) -> float:
	var seconds := 0.0
	for cards in plan:
		seconds += PACE_ROUND + cards * (count * pace + TRICK_PAUSE)
	return seconds


## Plan einer Partie aus der Saat (Zahl der Durchgänge würfelt nur der Normalfall).
static func make_plan(rng: RandomNumberGenerator, count: int, p_mutation := "") -> Array[int]:
	return round_plan(count, roll_rounds(rng), p_mutation)


## Trumpf eines Durchgangs (ab 1).
static func round_trump(number: int, p_mutation := "") -> String:
	return WIND_TRUMPS[(number - 1) % WIND_TRUMPS.size()] if p_mutation == "drehwind" else CardDeck.TRUMP


func setup(p_players: Array[int], _p_teams: Array) -> void:
	_rng.seed = GameManager.round_seed
	_is_bot = CmdLine.has_flag("bot") and not NetworkManager.is_dedicated_server()
	_seats.assign(p_players)
	_seats.sort()
	_active.assign(_seats)
	for id in _seats:
		_scores[id] = 0
	_plan = make_plan(_rng, _seats.size(), mutation)
	_trump = round_trump(1, mutation)
	_build_ship()
	_add_characters()
	_position_camera()
	PadPlay.make(self)
	if not NetworkManager.is_dedicated_server():
		_build_hud()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_help = GameHelp.make(self, "stichfest")
	_help.step_bottom = 290.0 # über Ansage-Knöpfen und Handkarten
	_help.intro_center = 0.36
	# Neben der Punktetafel und unter der Statuszeile, auch wenn dort zwölf Ergebnisse stehen
	_help.goal_width = 620.0
	_help.note_width = 620.0
	_help.note_top = 0.365
	_practice = Practice.make(self, "stichfest")
	_practice.sign_bottom = 250.0 # über den Handkarten
	_practice.began.connect(_on_practice_began)
	_practice.ended.connect(_on_practice_ended)
	_apply_state(_state_data())


func start() -> void:
	if is_server():
		NetworkManager.log_info("Stichfest: Plan %s" % " ".join(_plan.map(func(cards: int) -> String: return str(cards))))
		if _practice.wanted():
			_practice.begin(PRACTICE_TIME, true)
		else:
			_start_round(1)
	if _practice.is_new_here: # lernt es in der Probe statt auf der Karte
		return
	var steps: Array = [ # loc
		"Ansage: Wie viele Stiche glaubst du in diesem Durchgang zu gewinnen? Die anderen sehen es erst, wenn alle angesagt haben.",
		"Spielen: Bedienen ist Pflicht, Trumpf (goldener Rand) sticht. Maus auf eine Karte: ihre Regel. Leuchtende Karten gewinnen gerade.",
		"Genau getroffen: 10 + 5 je Stich. Daneben: −5 je Stich Abstand. Ansage 0: +10 oder −10 je Karte.",
	] if is_participant() else []
	_card_open = _help.intro(GOAL, "", Color.WHITE, steps)
	if _card_open:
		rpc_server(&"_rpc_reading", true)


func on_player_left(id: int) -> void:
	if not is_server() or not _active.has(id):
		return
	if _phase == Phase.DONE: # Siegerbild: nichts mehr überschreiben
		_active.erase(id)
		_sync_state()
		return
	_active.erase(id)
	_hands.erase(id)
	_bids.erase(id)
	_reading.erase(id)
	_last_result = Loc.msg("%s hat das Schiff verlassen.", [get_player_name(id)])
	if _practice.running and _active.size() > 1: # der erste Durchgang beginnt erst
		_sync_state()
		return
	# Allein gäbe es keine Stiche mehr zu gewinnen
	if _active.is_empty() or (_active.size() == 1 and _seats.size() > 1):
		_finish_game()
		return
	if _phase == Phase.BIDDING and _bids.size() >= _active.size():
		_finish_bidding()
	elif _phase == Phase.PLAYING and _trick_pause <= 0.0:
		_current = _next_player()
		_timer = _turn_time(_current)
		if _current < 0:
			_resolve_trick()
	_sync_state()


func force_finish() -> void:
	if is_server():
		_finish_game()
		finish_now()


func _process(delta: float) -> void:
	if is_server():
		_server_tick(delta)
	if _lesson:
		_lesson.tick(delta)
	elif _is_bot and is_participant() and not _practice.running:
		_bot_tick(delta)
	if _card_open and not _help.is_card_open():
		_card_open = false
		rpc_server(&"_rpc_reading", false)
	if _hud != null:
		_update_timer_text(delta)
		_update_glow(delta)
		_update_tooltip()


# --- Server ------------------------------------------------------------------------

func _server_tick(delta: float) -> void:
	if _phase == Phase.DONE or GameManager.phase != GameManager.Phase.PLAYING or _practice.running:
		return
	_elapsed += delta
	# Die Uhr der ersten Ansage läuft erst, wenn keiner mehr die Erklärkarte liest
	for id: int in _reading.keys():
		_reading[id] -= delta
		if _reading[id] <= 0.0:
			_reading.erase(id)
	if _reading.is_empty():
		_timer = maxf(0.0, _timer - delta)
	match _phase:
		Phase.BIDDING:
			if _timer <= 0.0:
				_finish_bidding()
		Phase.PLAYING:
			if _trick_pause > 0.0:
				_trick_pause -= delta
				if _trick_pause <= 0.0:
					_after_trick()
			elif _timer <= 0.0 and _current >= 0:
				_afk[_current] = true
				_play_card(_current, choose_card(_hands.get(_current, []), _trick, _tricks.get(_current, 0),
						_bids.get(_current, 0), _trump))
		Phase.ROUND_END:
			if _timer <= 0.0:
				if _round >= _plan.size() or _fitting_cards(_round + 1) <= 0:
					_finish_game()
				else:
					_start_round(_round + 1)
	# Ab und zu den ganzen Zustand schicken (Uhr; Nachzügler unter den Zuschauern)
	_sync_timer -= delta
	if _sync_timer <= 0.0:
		_sync_timer = 1.0
		rpc_clients(&"_rpc_state", _state_data())


func _start_round(number: int) -> void:
	_round = number
	_round_cards = maxi(1, _fitting_cards(number))
	_plan[number - 1] = _round_cards
	_trump = round_trump(number, mutation)
	_phase = Phase.BIDDING
	_timer = BID_TIME
	_trick_pause = 0.0
	_bids.clear()
	_tricks.clear()
	_trick.clear()
	_round_points.clear()
	_bonus.clear()
	_current = -1
	if number == 1:
		_last_result = Loc.msg("%d Durchgänge mit %s Karten",
				[_plan.size(), Loc.list(_plan.map(func(cards: int) -> String: return str(cards)), " · ")])
	else:
		_last_result = Loc.msg("Durchgang %d: Wie viele Stiche glaubst du zu gewinnen?", [number])
	var deck := CardDeck.create_deck()
	CardDeck.shuffle(deck, _rng)
	var offset := 0
	for id in _active:
		var hand: Array[Dictionary] = []
		hand.assign(deck.slice(offset, offset + _round_cards))
		offset += _round_cards
		_hands[id] = hand
		_tricks[id] = 0
		_send_hand(id)
	NetworkManager.log_info("Stichfest: Durchgang %d mit %d Karten" % [number, _round_cards])
	_sync_state()


## Karten des Durchgangs nach Plan, weniger, wenn sonst die Zeit nicht reicht, selbst wenn alle jede
## Überlegzeit voll ausnutzen. 0 = nicht einmal ein Durchgang mit einer Karte passt noch.
func _fitting_cards(number: int) -> int:
	var left := TIME_LIMIT - _elapsed - BID_TIME - ROUND_RESULT_TIME
	return mini(_plan[number - 1], floori(left / (_active.size() * PLAY_TIME + TRICK_PAUSE)))


## Nur der Besitzer erfährt seine Karten.
func _send_hand(id: int) -> void:
	var hand: Array = _hands.get(id, [])
	if id == local_id() and not NetworkManager.is_dedicated_server():
		_rpc_hand(hand)
	elif NetworkManager.is_peer_connected(id) and GameManager.get_viewers().has(id):
		_rpc_hand.rpc_id(id, hand)


func _finish_bidding() -> void:
	if _phase != Phase.BIDDING:
		return
	for id in _active:
		if not _bids.has(id):
			_bids[id] = choose_bid(_hands[id], _round_cards, _active.size(), _trump)
			_afk[id] = true
	_phase = Phase.PLAYING
	_reading.clear()
	_trick.clear()
	_starter = _seats[(_round - 1) % _seats.size()]
	_current = _next_player()
	_timer = _turn_time(_current)
	var parts: Array = []
	for id in _seats:
		if _bids.has(id):
			parts.append("%s %d" % [get_player_name(id), _bids[id]])
	_last_result = Loc.msg("Ansagen: %s", [Loc.list(parts)])
	if has_mutation("langfinger"):
		_steal_cards()
		_last_result = Loc.msg("Langfinger! Eine Karte ist zum Nächsten gewandert. Ansagen: %s", [Loc.list(parts)])
	NetworkManager.log_info("Stichfest: " + Loc.german(_last_result))
	_sync_state()


## „Langfinger“: Aus jeder Hand wandert eine zufällige Karte zum Nächsten in der Reihe.
func _steal_cards() -> void:
	var order := _seats.filter(func(id: int) -> bool: return _active.has(id))
	var stolen: Array[Dictionary] = []
	for id: int in order:
		var hand: Array = _hands[id]
		stolen.append(hand.pop_at(_rng.randi_range(0, hand.size() - 1)))
	for i in order.size():
		var next: int = order[(i + 1) % order.size()]
		_hands[next].append(stolen[i])
		_send_hand(next)


func _turn_time(id: int) -> float:
	return AFK_TIME if _afk.get(id, false) else PLAY_TIME


## Wer im aktuellen Stich als Nächster dran ist (ab dem Anspieler reihum), -1 = alle haben gespielt.
func _next_player() -> int:
	var played := {}
	for entry in _trick:
		played[entry["id"]] = true
	var start := _seats.find(_starter)
	for k in _seats.size():
		var id: int = _seats[(start + k) % _seats.size()]
		if _active.has(id) and not played.has(id):
			return id
	return -1


func _rpc_play_checked(id: int, card_id: String) -> void:
	if _phase != Phase.PLAYING or _trick_pause > 0.0 or id != _current:
		return
	var hand: Array = _hands.get(id, [])
	for card: Dictionary in hand:
		if card["id"] == card_id:
			_afk.erase(id)
			_play_card(id, card)
			return


func _play_card(id: int, card: Dictionary) -> void:
	var hand: Array[Dictionary] = []
	hand.assign(_hands.get(id, []))
	var index := -1
	for i in hand.size():
		if hand[i]["id"] == card.get("id", ""):
			index = i
	if index < 0 or not CardDeck.can_play(card, hand, CardDeck.led_color(_trick)):
		return
	hand.remove_at(index)
	_hands[id] = hand
	_send_hand(id)
	var previous: Dictionary = {} if _trick.is_empty() else _trick[-1]["effective"]
	_trick.append({ "id": id, "card": card, "effective": CardDeck.effective_card(card, previous) })
	_last_result = Loc.msg("%s spielt %s", [get_player_name(id), CardDeck.card_message(card)])
	_current = _next_player()
	_timer = _turn_time(_current)
	if _current < 0:
		_resolve_trick()
	_sync_state()


func _resolve_trick() -> void:
	var result := CardDeck.evaluate(_trick, _trump)
	var winner: int = result["winner"]
	var bonus: int = result["bonus"]
	_tricks[winner] = int(_tricks.get(winner, 0)) + 1
	_bonus[winner] = int(_bonus.get(winner, 0)) + bonus
	_last_result = Loc.msg("%s gewinnt den Stich!", [get_player_name(winner)])
	if bonus != 0:
		_last_result = Loc.msg("%s gewinnt den Stich! Bonus: %+d (nur bei getroffener Ansage).", [get_player_name(winner), bonus])
	NetworkManager.log_info("Stichfest: Stich an %s (Bonus %d)" % [get_player_name(winner), bonus])
	_starter = winner
	_current = -1
	_trick_pause = TRICK_PAUSE
	rpc_clients(&"_rpc_cheer", winner)
	_rpc_cheer(winner)


func _after_trick() -> void:
	_trick.clear()
	var empty := _active.all(func(id: int) -> bool: return _hands.get(id, []).is_empty())
	if empty:
		_finish_round()
		return
	_current = _next_player()
	_timer = _turn_time(_current)
	_last_result = {}
	_sync_state()


func _finish_round() -> void:
	_phase = Phase.ROUND_END
	_timer = ROUND_RESULT_TIME
	_current = -1
	var parts: Array = []
	for id in _active:
		var bonus: int = int(_bonus.get(id, 0))
		var points := CardDeck.calculate_score(_bids[id], _tricks[id], _round_cards, bonus)
		_round_points[id] = points
		_scores[id] += points
		if bonus != 0 and _tricks[id] == _bids[id]:
			parts.append(Loc.msg("%s %+d (Bonus %+d)", [get_player_name(id), points, bonus]))
		else:
			parts.append(Loc.msg("%s %+d", [get_player_name(id), points]))
	_last_result = Loc.msg("Durchgang %d vorbei: %s", [_round, Loc.list(parts)])
	NetworkManager.log_info("Stichfest: " + Loc.german(_last_result))
	_sync_state()


func _finish_game() -> void:
	if _phase == Phase.DONE:
		return
	_practice.stop(false)
	_phase = Phase.DONE
	_current = -1
	_trick.clear()
	var ranking := make_ranking(_scores)
	var names: Array = ranking[0].map(func(id: int) -> String: return get_player_name(id)) if not ranking.is_empty() else []
	_last_result = winner_message(names)
	_sync_state()
	finish_after(ranking)


# --- Bots und automatische Karten (auch für den Server bei Zeitablauf) ------------------

## Ansage aus der Hand: Summe der Gewinnchancen aller Karten (CardDeck.CHANCES).
static func choose_bid(hand: Array, cards: int, player_count: int, trump := CardDeck.TRUMP) -> int:
	var expected := 0.0
	for card: Dictionary in hand:
		expected += CardDeck.win_chance(card, player_count, trump)
	return clampi(roundi(expected), 0, cards)


## Braucht man noch Stiche: die schwächste Karte, die den Stich gerade gewänne, sonst abwerfen; beim
## Anspielen die stärkste. Braucht man keine mehr: die stärkste, die nicht gewänne, sonst die schwächste.
static func choose_card(hand: Array, trick: Array[Dictionary], tricks: int, bid: int, trump := CardDeck.TRUMP) -> Dictionary:
	var typed: Array[Dictionary] = []
	typed.assign(hand)
	var led := CardDeck.led_color(trick)
	var valid := typed.filter(func(card: Dictionary) -> bool: return CardDeck.can_play(card, typed, led))
	if valid.is_empty():
		return {}
	valid.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return CardDeck.strength(a, trump) < CardDeck.strength(b, trump))
	var want := tricks < bid
	if trick.is_empty():
		return valid[-1] if want else valid[0]
	var winning := valid.filter(func(card: Dictionary) -> bool: return CardDeck.would_win(trick, card, 0, trump))
	var losing := valid.filter(func(card: Dictionary) -> bool: return not winning.has(card))
	if want:
		return winning[0] if not winning.is_empty() else valid[0]
	return losing[-1] if not losing.is_empty() else valid[0]


## Nur Testbots (--bot): spielt wie ein Mensch über dieselben RPCs.
func _bot_tick(delta: float) -> void:
	var phase: int = _state.get("phase", Phase.DONE)
	var key := ""
	if phase == Phase.BIDDING and not _state.get("bid_done", []).has(local_id()) and not _my_hand.is_empty():
		key = "bid%d" % _state.get("round", 0)
	elif phase == Phase.PLAYING and _state.get("current", -1) == local_id():
		key = "play%d_%d" % [_state.get("round", 0), _my_hand.size()]
	if key == "" or key == _bot_key:
		_bot_timer = -1.0
		return
	if _bot_timer < 0.0:
		_bot_timer = BotLevel.reaction(randf_range(0.5, 1.3))
		return
	_bot_timer -= delta
	if _bot_timer > 0.0:
		return
	_bot_timer = -1.0
	_bot_key = key
	if phase == Phase.BIDDING:
		var bid := choose_bid(_my_hand, _state.get("cards", 0), _state.get("active", []).size(), _trump)
		NetworkManager.log_info("Stichfest: Ansage %d" % bid)
		_send_bid(bid)
	else:
		var me := local_id()
		var trick: Array[Dictionary] = []
		trick.assign(_state.get("trick", []))
		var card := choose_card(_my_hand, trick, _state.get("tricks", {}).get(me, 0), _state.get("bids", {}).get(me, 0), _trump)
		if not card.is_empty():
			NetworkManager.log_info("Stichfest: Karte %s" % CardDeck.card_name(card))
			_send_card(card)


# --- Netz ----------------------------------------------------------------------------

func _send_bid(bid: int) -> void:
	if _lesson:
		_lesson.bid(bid)
		return
	rpc_server(&"_rpc_bid", int(_state.get("round", 0)), bid)


func _send_card(card: Dictionary) -> void:
	if _lesson:
		_lesson.play(card)
		return
	rpc_server(&"_rpc_play", str(card["id"]))


@rpc("any_peer", "call_remote", "reliable")
func _rpc_bid(number: int, bid: int) -> void:
	if not is_server() or _phase != Phase.BIDDING or number != _round:
		return
	var id := get_sender_id()
	if not _active.has(id) or _bids.has(id) or bid < 0 or bid > _round_cards:
		return
	_bids[id] = bid
	_afk.erase(id)
	_reading.erase(id)
	if _bids.size() >= _active.size():
		_finish_bidding()
	else:
		_sync_state()


## Client zeigt beim ersten Mal die Erklärkarte (on) bzw. hat sie zugemacht. Zählt nur einmal je Spieler,
## nur in der ersten Ansage und höchstens so lange, wie die Karte steht.
@rpc("any_peer", "call_remote", "reliable")
func _rpc_reading(on: bool) -> void:
	if not is_server():
		return
	var id := get_sender_id()
	var before := _reading.size()
	if not on:
		_reading.erase(id)
	elif _round == 1 and _phase == Phase.BIDDING and _active.has(id) and not _bids.has(id) and not _has_read.has(id):
		_reading[id] = GameHelp.CARD_TIME
	_has_read[id] = true
	if _reading.size() != before:
		_sync_state()


@rpc("any_peer", "call_remote", "reliable")
func _rpc_play(card_id: String) -> void:
	if is_server():
		_rpc_play_checked(get_sender_id(), card_id)


@rpc("authority", "call_remote", "reliable")
func _rpc_hand(hand: Array) -> void:
	# Gleich viele Karten, aber eine fremde darunter: Die hat der Langfinger gebracht
	_new_card = ""
	if hand.size() == _my_hand.size():
		for card: Dictionary in hand:
			if not _my_hand.has(card):
				_new_card = card["id"]
	_my_hand.assign(hand)
	_refresh_hud()


@rpc("authority", "call_remote", "reliable")
func _rpc_state(data: Dictionary) -> void:
	_receive_state(data)


@rpc("authority", "call_remote", "reliable")
func _rpc_cheer(winner: int) -> void:
	if winner == local_id() and not NetworkManager.is_dedicated_server():
		Sfx.play("richtig", -8.0, 0.0, self)
	for id: int in _characters:
		# Die eigene Figur bleibt sitzen: Stehend verdeckt sie die Karte, mit der man gewonnen hat
		_characters[id].anim = "cheer" if id == winner and id != local_id() else "sit"
	if _characters.has(winner):
		_scenery.celebrate((_characters[winner] as Character).global_position)
	get_tree().create_timer(TRICK_PAUSE).timeout.connect(func() -> void:
		for character: Character in _characters.values():
			if is_instance_valid(character):
				character.anim = "sit")


func _sync_state() -> void:
	var data := _state_data()
	rpc_clients(&"_rpc_state", data)
	_receive_state(data)


func _receive_state(data: Dictionary) -> void:
	if _lesson:
		_waiting_state = data # der Übungstisch bleibt liegen
	else:
		_apply_state(data)


# --- Probe ----------------------------------------------------------------------------

func _on_practice_began() -> void:
	if _hud == null or not is_participant():
		return
	_lesson = Lesson.new()
	_lesson.me = local_id()
	_lesson.seats.assign(_seats)
	_lesson.trump = _trump
	_lesson.bot = _is_bot
	_lesson.changed.connect(_show_lesson)
	_lesson.trick_won.connect(_rpc_cheer)
	_lesson.finished.connect(_on_lesson_finished)
	_waiting_state = _state
	_lesson.begin()


## Der Übungstisch mit derselben Anzeige wie in der echten Runde.
func _show_lesson() -> void:
	_my_hand.assign(_lesson.hand)
	var data := _state.duplicate()
	data.merge(_lesson.state(), true)
	data["time"] = _practice.left
	_apply_state(data)


func _on_lesson_finished(bid: int, points: int) -> void:
	if bid == Lesson.TRICKS:
		_practice.verdict(true, tr("Genau 1 Stich, wie angesagt: %+d!") % points, 3.5)
	else:
		_practice.verdict(false, tr("%d angesagt, 1 gemacht: %+d. Triff es genau!") % [bid, points], 3.5)
	get_tree().create_timer(1.8).timeout.connect(func() -> void: # erst lesen
		if is_inside_tree():
			_practice.done())


## Tisch leer, die echte Runde beginnt.
func _on_practice_ended(real: bool) -> void:
	if _lesson:
		_lesson = null
		_my_hand.clear()
		_hand_key = "-"
		_new_card = ""
		_apply_state(_waiting_state)
	if not real:
		return
	if is_server():
		_start_round(1)
	if _practice.is_new_here:
		get_tree().create_timer(Practice.GO_TIME).timeout.connect(func() -> void:
			if is_inside_tree() and not is_finished():
				_help.intro(GOAL))


func _state_data() -> Dictionary:
	# Ansagen sind geheim, bis alle angesagt haben
	var bidding := _phase == Phase.BIDDING
	return {
		"phase": int(_phase),
		"round": _round,
		"rounds": _plan.size(),
		"plan": _plan.duplicate(),
		"trump": _trump,
		"cards": _round_cards,
		"bid_done": _bids.keys(),
		"bids": {} if bidding else _bids.duplicate(),
		"tricks": _tricks.duplicate(),
		"scores": _scores.duplicate(),
		"points": _round_points.duplicate(),
		"trick": _trick.duplicate(true),
		"current": _current,
		"time": _timer if _phase != Phase.PLAYING or _trick_pause <= 0.0 else 0.0,
		"reading": not _reading.is_empty(),
		"result": _last_result,
		"active": _active.duplicate(),
	}


func _apply_state(data: Dictionary) -> void:
	_state = data
	_trump = data.get("trump", CardDeck.TRUMP)
	_refresh_hud()
	_update_table_cards()
	_update_scenery()
	_help_feedback()


## Töne und Hinweise zum neuen Stand (nur Anzeige).
func _help_feedback() -> void:
	if _help == null or NetworkManager.is_dedicated_server():
		return
	var phase: int = _state.get("phase", Phase.DONE)
	var playing: bool = is_participant() and _state.get("active", []).has(local_id())
	var my_turn: bool = playing and phase == Phase.PLAYING and _state.get("current", -1) == local_id()
	if my_turn and not _seen_turn:
		Sfx.play("pieps", -8.0, 0.0, self)
	if my_turn and not _seen_turn and _lesson == null:
		_help.explain_once("dran", "Du bist dran: Klick eine helle Karte an. Graue darfst du gerade nicht spielen.") # loc
	_seen_turn = my_turn
	if phase != _seen_phase:
		if phase == Phase.ROUND_END and _seen_phase != -1:
			Sfx.play("gong", -10.0, 0.0, self)
			if playing and _lesson == null:
				_help.explain_once("abrechnung", tr("Abgerechnet: Plus gibt es nur für eine genau getroffene Ansage."))
		elif phase == Phase.DONE and _seen_phase != -1:
			var scores: Dictionary = _state.get("scores", {})
			for id: int in _characters:
				_characters[id].anim = "cheer" if scores.get(id) == scores.values().max() else "sit"
		_seen_phase = phase
	var bidding: bool = playing and phase == Phase.BIDDING
	_help.step(SCORING_TEXT if bidding and _lesson == null else "")
	if phase == Phase.DONE:
		_help.clear()


# --- Welt ----------------------------------------------------------------------------

func _build_ship() -> void:
	_scenery = Scenery.new()
	add_child(_scenery)
	# Bug immer vom eigenen Platz weg: gleiches Bild für alle, und der Mast steht nie vor der Kamera
	var view := _view_dir()
	_scenery.rotation.y = atan2(view.x, view.z)
	$Sun.rotation.y += _scenery.rotation.y
	_scenery.build(self, TABLE_RADIUS, TABLE_TOP)
	for id in _seats:
		_scenery.add_seat(id, _seat_dir(id), TABLE_TOP)
	_table_cards = Node3D.new()
	_table_cards.position.y = TABLE_TOP + 0.01
	add_child(_table_cards)
	# Leuchtender Rahmen unter der Karte, die den Stich gerade gewinnt (Material nur einmal bauen)
	_glow_material = StandardMaterial3D.new()
	_glow_material.albedo_color = GLOW_COLOR
	_glow_material.emission_enabled = true
	_glow_material.emission = GLOW_COLOR
	_glow_material.emission_energy_multiplier = 2.0
	_glow_frame = MeshInstance3D.new()
	var frame_mesh := BoxMesh.new()
	frame_mesh.size = Vector3(0.86, 0.012, 1.12)
	_glow_frame.mesh = frame_mesh
	_glow_frame.material_override = _glow_material
	_glow_frame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glow_frame.visible = false
	_glow_frame.position.y = _table_cards.position.y
	add_child(_glow_frame)


## Münzen für gewonnene Stiche und der Leuchtbogen vor dem Spieler, der dran ist.
func _update_scenery() -> void:
	if _scenery == null or NetworkManager.is_dedicated_server():
		return
	for id in _seats:
		_scenery.set_tricks(id, int(_state.get("tricks", {}).get(id, 0)))
	var current: int = _state.get("current", -1) if _state.get("phase", Phase.DONE) == Phase.PLAYING else -1
	_scenery.set_turn(_seat_dir(current) if _seats.has(current) else Vector3.ZERO, _seats.size())


## Richtung vom Tisch zum Platz eines Spielers.
func _seat_dir(id: int) -> Vector3:
	var angle := TAU * _seats.find(id) / maxf(1.0, _seats.size()) + PI / 2.0
	return Vector3(cos(angle), 0.0, sin(angle))


## Platz, von dem aus dieser Rechner zuschaut.
func _view_dir() -> Vector3:
	if is_participant():
		return _seat_dir(local_id())
	return _seat_dir(_seats[0]) if not _seats.is_empty() else Vector3.BACK


func _add_characters() -> void:
	for id in _seats:
		var dir := _seat_dir(id)
		var chair: Node3D = ArmchairScene.instantiate()
		chair.position = dir * SEAT_RADIUS
		chair.rotation.y = atan2(dir.x, dir.z) # Vorderseite (-Z) zum Tisch
		add_child(chair)
		var character: Character = CharacterScene.instantiate()
		add_child(character)
		character.setup_for_player(id)
		character.transform = chair.transform * Transform3D(Basis(), Armchair.SIT_OFFSET)
		character.anim = "sit"
		_characters[id] = character


func _position_camera() -> void:
	var dir := _view_dir()
	# Hoch hinter dem eigenen Platz, steil auf den Tisch: die eigene Figur verdeckt die Mitte nicht
	_camera.position = dir * (SEAT_RADIUS + 2.4) + Vector3.UP * 6.4
	_camera.look_at(Vector3(0, TABLE_TOP, 0) - dir * 0.9, Vector3.UP)


## Die Karten des aktuellen Stichs auf dem Tisch.
func _update_table_cards() -> void:
	if _table_cards == null:
		return
	var trick: Array[Dictionary] = []
	trick.assign(_state.get("trick", []))
	var key := str(trick.map(func(entry: Dictionary) -> String: return "%d:%s" % [entry["id"], entry["card"]["id"]]))
	if key == _table_key:
		return
	_table_key = key
	_table_entries = trick
	var result := CardDeck.evaluate(trick, _trump)
	_table_winner = result["index"]
	for child in _table_cards.get_children():
		_table_cards.remove_child(child)
		child.queue_free()
	# Jede Karte liegt vor dem, der sie gespielt hat, lesbar von der eigenen Kamera aus
	var view := _view_dir()
	var card_scale := clampf(9.0 / _seats.size(), 0.74, 1.0) # in großen Runden kleiner, damit jede Karte frei liegt
	for i in trick.size():
		var entry: Dictionary = trick[i]
		var card: Dictionary = entry["effective"]
		var root := Node3D.new()
		root.scale = Vector3.ONE * card_scale
		root.position = _seat_dir(entry["id"]) * (1.2 if card_scale > 0.9 else 1.36) + Vector3.UP * 0.01 * i
		root.rotation.y = atan2(view.x, view.z)
		_build_table_card(root, card, tr("gefressen") if i == int(result["eaten"]) else (tr("versenkt") if result["sunk"].has(i) else ""))
		_table_cards.add_child(root)
		if i == _table_winner:
			# Die gewinnende Karte liegt etwas höher auf ihrem Leuchtrahmen
			root.position.y += 0.03
			_glow_frame.position = _table_cards.position + root.position - Vector3.UP * 0.012
			_glow_frame.rotation = root.rotation
			_glow_frame.scale = root.scale
		if i == trick.size() - 1 and _table_cards.is_inside_tree() and not NetworkManager.is_dedicated_server():
			# Die neue Karte fliegt vom Platz des Spielers auf den Tisch
			var goal := root.position
			root.position = _seat_dir(entry["id"]) * 2.4 + Vector3.UP * 0.7
			var tween := root.create_tween()
			tween.tween_property(root, "position", goal, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if i == _table_winner: # der Leuchtrahmen fliegt mit, sonst liegt er kurz leer auf dem Tisch
				var frame_goal := _glow_frame.position
				_glow_frame.position += root.position - goal
				tween.parallel().tween_property(_glow_frame, "position", frame_goal, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_glow_frame.visible = _table_winner >= 0


func _build_table_card(root: Node3D, card: Dictionary, mark := "") -> void:
	if NetworkManager.is_dedicated_server():
		return
	var trump: bool = card.get("color", "") == _trump
	for part: Array in [[Vector3(0.68, 0.02, 0.94), GLOW_COLOR.darkened(0.1) if trump else Color(0.97, 0.94, 0.86), 0.0],
			[Vector3(0.6, 0.02, 0.86), CardDeck.card_color(card).darkened(0.55 if mark != "" else 0.0), 0.004]]:
		var node := MeshInstance3D.new()
		var mesh := BoxMesh.new()
		mesh.size = part[0]
		node.mesh = mesh
		var material := StandardMaterial3D.new()
		material.albedo_color = part[1]
		material.roughness = 0.7
		node.material_override = material
		node.position.y = part[2]
		root.add_child(node)
	var number: bool = card.get("type", "") == CardDeck.NUMBER
	var words := _card_text(card)
	if number:
		words = words.get_slice(" ", 0)
	var lines: Array = [[words.replace(" ", "\n").replace("-", "-\n"), 44, 0.27, Color.WHITE]]
	if number:
		lines.append([str(card["value"]), 150, -0.12, Color.WHITE])
	for line: Array in lines:
		var label := Label3D.new()
		label.text = line[0]
		label.font_size = line[1]
		label.modulate = line[3]
		if line[1] > 100:
			label.font = PartyTheme.TitleFont
		label.pixel_size = 0.0031
		label.outline_size = 14
		label.outline_modulate = PartyTheme.INK
		label.line_spacing = -8.0
		label.position = Vector3(0, 0.018, line[2])
		label.rotation.x = -PI / 2.0
		root.add_child(label)
	if mark != "":
		_add_stamp(root, mark)
	# Bild der Karte: bei Zahlen klein in den Ecken, sonst groß in der Mitte
	var texture: Texture2D = CardArt.picture(card)
	for spot: Vector3 in ([Vector3(-0.2, 0.016, -0.33), Vector3(0.2, 0.016, -0.33)] if number else [Vector3(0, 0.016, -0.13)]):
		var sprite := Sprite3D.new()
		sprite.texture = texture
		sprite.pixel_size = (0.16 if number else 0.48) / texture.get_width()
		sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		sprite.position = spot
		sprite.rotation.x = -PI / 2.0
		if mark != "":
			sprite.modulate = Color(0.45, 0.45, 0.45)
		root.add_child(sprite)


## Stempel „gefressen“ oder „versenkt“: rotes Band quer über der (abgedunkelten) Karte.
func _add_stamp(root: Node3D, text: String) -> void:
	var stamp := Node3D.new()
	stamp.position.y = 0.035
	stamp.rotation.y = 0.3
	root.add_child(stamp)
	var band := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.8, 0.01, 0.23)
	band.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.72, 0.08, 0.06)
	material.roughness = 0.7
	band.material_override = material
	stamp.add_child(band)
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.pixel_size = 0.0031
	label.outline_size = 8
	label.outline_modulate = PartyTheme.INK
	label.position.y = 0.012
	label.rotation.x = -PI / 2.0
	stamp.add_child(label)


# --- Anzeige -------------------------------------------------------------------------

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	add_child(_hud)
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(root)

	var plate := PanelContainer.new()
	_plate = plate
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate_style := HudKit.Draw.panel().duplicate() as StyleBoxFlat
	plate_style.set_content_margin_all(6)
	plate_style.content_margin_left = 18
	plate_style.content_margin_right = 18
	plate.add_theme_stylebox_override("panel", plate_style)
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 0)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.add_child(top)
	_status_label = PartyTheme.title("", 26)
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(_status_label)
	_result_label = _make_label(16)
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(_result_label)

	var kit := HudKit.make(self)
	_clock = HudKit.Clock.new(_round_text())
	_clock.urgent = 5.0
	kit.add(_clock, HudKit.TOP)
	kit.add(plate, HudKit.TOP, Vector2(0, 78))
	_board = Board.new()
	kit.add(_board, HudKit.TOP_RIGHT)

	var bottom := VBoxContainer.new()
	bottom.anchor_left = 0.5
	bottom.anchor_right = 0.5
	bottom.anchor_top = 1.0
	bottom.anchor_bottom = 1.0
	bottom.offset_left = -HAND_WIDTH / 2.0
	bottom.offset_right = HAND_WIDTH / 2.0
	bottom.offset_top = -250
	bottom.offset_bottom = -12
	bottom.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom.alignment = BoxContainer.ALIGNMENT_END
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom = bottom
	root.add_child(bottom)
	MenuPad.window(bottom, func() -> void: pass) # Ansage und Karten mit dem Steuerkreuz, B tut nichts
	_hint_label = _make_label(18)
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Dunkle Fläche dahinter: Der Hinweis liegt über Figuren, Namen und Tisch
	_hint_label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var hint_style := HudKit.Draw.flat(Color(PartyTheme.NIGHT, 0.78), 8)
	hint_style.content_margin_left = 14
	hint_style.content_margin_right = 14
	_hint_label.add_theme_stylebox_override("normal", hint_style)
	bottom.add_child(_hint_label)
	_bid_box = HBoxContainer.new()
	_bid_box.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_child(_bid_box)
	_card_box = HBoxContainer.new()
	_card_box.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_box.add_theme_constant_override("separation", 8)
	bottom.add_child(_card_box)

	# Eigener Tooltip für Karten in der Hand und auf dem Tisch (sofort, gleiches Aussehen)
	_tooltip = PanelContainer.new()
	_tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip.visible = false
	var tip_style := StyleBoxFlat.new()
	tip_style.bg_color = PartyTheme.NIGHT
	tip_style.border_color = GLOW_COLOR
	tip_style.set_border_width_all(2)
	tip_style.set_corner_radius_all(6)
	tip_style.set_content_margin_all(8)
	_tooltip.add_theme_stylebox_override("panel", tip_style)
	root.add_child(_tooltip)
	_tooltip_label = _make_label(16)
	_tooltip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_label.custom_minimum_size.x = 300
	_tooltip.add_child(_tooltip_label)


func _make_label(font_size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 6)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _update_timer_text(delta: float) -> void:
	if _state.get("phase", Phase.DONE) == Phase.DONE:
		return
	if not _state.get("reading", false):
		_state["time"] = maxf(0.0, float(_state.get("time", 0.0)) - delta)
	# Liegt ein fertiger Stich, ist niemand dran: Die Uhr bleibt stehen, statt rot 0:00 zu zeigen
	if _state["phase"] != Phase.PLAYING or _state.get("current", -1) >= 0:
		_clock.set_time(float(_state.get("time", 0.0)))
	_plate.reset_size() # schrumpft auch wieder, wenn der Text kürzer wird
	_status_label.text = _status_text()


func _round_text() -> String:
	return tr("Durchgang %d/%d") % [maxi(1, _state.get("round", 1)), _state.get("rounds", _plan.size())]


func _status_text() -> String:
	match _state.get("phase", Phase.DONE):
		Phase.BIDDING:
			return tr("Ansagen · Trumpf: %s") % tr(CardDeck.color_name(_trump))
		Phase.PLAYING:
			var current: int = _state.get("current", -1)
			if current < 0:
				return ""
			return tr("Du bist dran") if current == local_id() else tr("%s ist dran") % get_player_name(current)
		Phase.ROUND_END:
			return tr("Abrechnung")
	return tr("Ende")


## Anderes Eingabegerät (pad_play.gd)
func refill_keys() -> void:
	if not _state.is_empty():
		_refresh_hud()


func _refresh_hud() -> void:
	if _hud == null:
		return
	_clock.set_caption(_round_text())
	_status_label.text = _status_text()
	_status_label.visible = _status_label.text != ""
	_result_label.text = Loc.render(_state.get("result"))
	_result_label.visible = _result_label.text != ""
	# Lange Zeilen (Ansagen und Punkte aller) umbrechen, kurze bestimmen die Breite selbst
	var long := _result_label.text.length() > 60
	_result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if long else TextServer.AUTOWRAP_OFF
	_result_label.custom_minimum_size.x = 540.0 if long else 0.0
	_update_scores()
	var phase: int = _state.get("phase", Phase.DONE)
	var playing: bool = is_participant() and _state.get("active", []).has(local_id())
	var my_turn: bool = phase == Phase.PLAYING and _state.get("current", -1) == local_id()
	var bid_open: bool = phase == Phase.BIDDING and not _state.get("bid_done", []).has(local_id())
	_update_bid_buttons(playing and bid_open)
	_update_card_buttons(playing and my_turn)
	if _lesson:
		_hint_label.text = _lesson.hint()
	elif not playing:
		_hint_label.text = ""
	elif bid_open:
		_hint_label.text = "%s\n%s" % [tr(BID_QUESTION), tr(PadPlay.text(BID_EXPLANATION))]
	elif phase == Phase.BIDDING:
		_hint_label.text = "Warte auf die anderen Ansagen …"
	elif my_turn:
		_hint_label.text = tr(PadPlay.text("Klick eine Karte an. Bedienen ist Pflicht, %s ist Trumpf. Karte mit der Maus berühren: Regel.")) \
				% tr(CardDeck.color_name(_trump)) # loc
		if _winning_cards().has(true):
			_hint_label.text += "\n" + tr("Leuchtende Karten würden den Stich gerade gewinnen.")
	else:
		_hint_label.text = ""
	if MenuPad.using and _hint_label.text != "" and (playing and bid_open or my_turn):
		_hint_label.text = tr(_hint_label.text) + "\n" + Keybinds.fill(tr("Controller: Steuerkreuz wählt, {jump} bestätigt"))
	_hint_label.visible = _hint_label.text != ""
	_bottom.visible = phase != Phase.DONE and int(_state.get("round", 0)) > 0 # sonst hielte es den Controller fest


func _update_scores() -> void:
	var bids: Dictionary = _state.get("bids", {})
	var tricks: Dictionary = _state.get("tricks", {})
	var scores: Dictionary = _state.get("scores", {})
	var done: Array = _state.get("bid_done", [])
	var active: Array = _state.get("active", [])
	var playing: bool = _state.get("phase", Phase.DONE) == Phase.PLAYING
	var rows: Array = []
	for id in _seats:
		var made := int(tricks.get(id, 0))
		var state := 0
		if bids.has(id):
			state = 1 if made == int(bids[id]) else (-1 if made > int(bids[id]) else 0)
		rows.append({ "name": get_player_name(id), "color": NetworkManager.get_player_color(id), "score": int(scores.get(id, 0)),
				"tricks": made, "bid": str(bids[id]) if bids.has(id) else ("✓" if done.has(id) else "?"), "state": state,
				"own": id == local_id(), "turn": playing and _state.get("current", -1) == id, "gone": not active.has(id) })
	_board.set_rows(rows)


func _update_bid_buttons(enabled: bool) -> void:
	var count: int = _state.get("cards", 0) + 1
	if _bid_box.get_child_count() != count:
		for child in _bid_box.get_children():
			child.queue_free()
			_bid_box.remove_child(child)
		for bid in count:
			var button := Button.new()
			button.text = str(bid)
			button.custom_minimum_size = Vector2(62, 52)
			button.add_theme_font_override("font", PartyTheme.TitleFont)
			button.add_theme_font_size_override("font_size", 26)
			button.pressed.connect(func() -> void: _send_bid(bid))
			_bid_box.add_child(button)
	_bid_box.visible = enabled


func _update_card_buttons(my_turn: bool) -> void:
	var key := _trump + str(_my_hand.map(func(card: Dictionary) -> String: return card["id"]))
	if key != _hand_key:
		_hand_key = key
		for child in _card_box.get_children():
			child.queue_free()
			_card_box.remove_child(child)
		for card in _my_hand:
			_card_box.add_child(_make_card_button(card))
	var trick: Array[Dictionary] = []
	trick.assign(_state.get("trick", []))
	var led := CardDeck.led_color(trick)
	var winning := _winning_cards()
	for i in _card_box.get_child_count():
		var button: Button = _card_box.get_child(i)
		var playable := my_turn and CardDeck.can_play(_my_hand[i], _my_hand, led)
		button.disabled = not playable
		if playable: # nur solche markiert der Controller von selbst, sonst zuerst die Ansage
			button.remove_from_group(MenuPad.QUIET)
		else:
			button.add_to_group(MenuPad.QUIET)
		button.modulate = Color.WHITE if playable or not my_turn else Color(0.55, 0.55, 0.55)
		button.get_node("Glow").visible = winning[i]
	_card_box.visible = not _my_hand.is_empty() and is_participant()


func _make_card_button(card: Dictionary) -> Button:
	var button := Button.new()
	button.custom_minimum_size = Vector2(96, 136)
	MenuPad.reach(button)
	var background := CardDeck.card_color(card)
	var trump: bool = card.get("color", "") == _trump
	for state in ["normal", "hover", "pressed", "disabled"]:
		var style := StyleBoxFlat.new()
		style.bg_color = GLOW_COLOR.darkened(0.12) if trump else Color(0.97, 0.94, 0.86)
		style.border_color = PartyTheme.GOLD if state == "hover" else style.bg_color.darkened(0.25)
		style.set_border_width_all(3 if state == "hover" else 2)
		style.set_corner_radius_all(11)
		style.shadow_color = Color(0, 0, 0, 0.35)
		style.shadow_size = 5
		button.add_theme_stylebox_override(state, style)
	var art := CardArt.new()
	art.color = background
	art.trump = trump
	art.texture = CardArt.picture(card)
	art.number = card.get("type", "") == CardDeck.NUMBER
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	button.add_child(art)
	if art.number:
		var symbol := _card_label(str(card["value"]), 36, Color.WHITE)
		symbol.add_theme_font_override("font", PartyTheme.TitleFont)
		symbol.add_theme_color_override("font_outline_color", PartyTheme.INK)
		symbol.add_theme_constant_override("outline_size", 7)
		symbol.position = Vector2(4, 29)
		symbol.size = Vector2(88, 50)
		button.add_child(symbol)
	var name_label := _card_label(_card_text(card).replace("-", "- "), 14, Color.WHITE)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART # vor der Größe, sonst wächst das Schild mit dem Text
	name_label.add_theme_constant_override("line_spacing", -5)
	name_label.position = Vector2(8, 91)
	name_label.size = Vector2(80, 38)
	button.add_child(name_label)
	if card["id"] == _new_card:
		var fresh := _card_label("neu", 13, PartyTheme.INK)
		fresh.add_theme_stylebox_override("normal", HudKit.Draw.flat(GLOW_COLOR, 6))
		fresh.position = Vector2(50, 72)
		fresh.size = Vector2(40, 18)
		button.add_child(fresh)
	# Leuchtrahmen: Diese Karte würde den Stich nach dem aktuellen Stand gewinnen
	var glow := Panel.new()
	glow.name = "Glow"
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var glow_style := StyleBoxFlat.new()
	glow_style.draw_center = false
	glow_style.border_color = GLOW_COLOR
	glow_style.set_border_width_all(4)
	glow_style.set_corner_radius_all(11)
	glow_style.set_expand_margin_all(3)
	glow_style.shadow_color = Color(GLOW_COLOR, 0.75)
	glow_style.shadow_size = 14
	glow.add_theme_stylebox_override("panel", glow_style)
	var tag := _card_label("gewinnt", 12, GLOW_COLOR)
	tag.add_theme_stylebox_override("normal", HudKit.Draw.flat(PartyTheme.NIGHT, 6)) # deckt die Ecksymbole ab
	tag.position = Vector2(17, 3)
	tag.size = Vector2(62, 18)
	tag.add_theme_color_override("font_outline_color", Color.BLACK)
	tag.add_theme_constant_override("outline_size", 4)
	glow.add_child(tag)
	glow.visible = false
	button.add_child(glow)
	button.pressed.connect(func() -> void: _send_card(card))
	return button


## Name einer Karte in der eigenen Sprache (CardDeck.card_name ist deutsch, fürs Log)
func _card_text(card: Dictionary) -> String:
	return Loc.render(CardDeck.card_message(card))


func _card_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


## Für jede Handkarte: Würde sie den laufenden Stich nach dem aktuellen Stand gewinnen? Nur erlaubte
## Karten, nur solange man im Stich noch nicht gespielt hat; dieselbe Auswertung wie beim Server.
func _winning_cards() -> Array[bool]:
	var result: Array[bool] = []
	result.resize(_my_hand.size())
	result.fill(false)
	if _state.get("phase", Phase.DONE) != Phase.PLAYING or not is_participant():
		return result
	var trick: Array[Dictionary] = []
	trick.assign(_state.get("trick", []))
	var me := local_id()
	if trick.any(func(entry: Dictionary) -> bool: return int(entry["id"]) == me):
		return result
	var led := CardDeck.led_color(trick)
	for i in _my_hand.size():
		var card := _my_hand[i]
		result[i] = CardDeck.can_play(card, _my_hand, led) and CardDeck.would_win(trick, card, me, _trump)
	return result


## Rahmen der gewinnenden Tischkarte pulsiert leicht (nur Werte ändern, keine Material-Features).
func _update_glow(delta: float) -> void:
	if _glow_frame == null or not _glow_frame.visible:
		return
	_glow_time += delta
	_glow_material.emission_energy_multiplier = 1.6 + 0.8 * sin(_glow_time * 4.0)


## Text für den Tooltip einer Karte auf dem Tisch (Papagei: als was er zählt).
func _table_hint(index: int) -> String:
	var entry: Dictionary = _table_entries[index]
	var card: Dictionary = entry["card"]
	var effective: Dictionary = entry["effective"]
	var text := "%s (%s): %s" % [_card_text(card), get_player_name(int(entry["id"])), tr(CardDeck.card_hint(card, _trump))]
	if card.get("type", "") == CardDeck.PARROT:
		text += "\n" + tr("Zählt hier als %s: %s") % [_card_text(effective), tr(CardDeck.card_hint(effective, _trump))]
	var result := CardDeck.evaluate(_table_entries, _trump)
	if result["sunk"].has(index):
		text += "\n" + tr("Von der Kanone versenkt.")
	elif index == int(result["eaten"]):
		text += "\n" + tr("Vom Kaiju gefressen.")
	if index == _table_winner:
		text += "\n" + tr("Gewinnt den Stich gerade.")
	return text


## Karte unter der Maus: zuerst die Hand, dann der Tisch (Strahl von der Kamera auf die Tischplatte).
func _hovered_hint(mouse: Vector2) -> String:
	if _card_box.is_visible_in_tree():
		for i in mini(_card_box.get_child_count(), _my_hand.size()):
			var button: Control = _card_box.get_child(i)
			if button.get_global_rect().has_point(mouse):
				var card := _my_hand[i]
				return "%s: %s" % [_card_text(card), tr(CardDeck.card_hint(card, _trump))]
	if _table_entries.is_empty() or _camera == null:
		return ""
	var origin := _camera.project_ray_origin(mouse)
	var normal := _camera.project_ray_normal(mouse)
	var hit: Variant = Plane(Vector3.UP, TABLE_TOP + 0.02).intersects_ray(origin, normal)
	if hit == null:
		return ""
	# Oberste Karte zuerst (später gespielte liegen höher)
	for i in range(mini(_table_cards.get_child_count(), _table_entries.size()) - 1, -1, -1):
		var root: Node3D = _table_cards.get_child(i)
		var local: Vector3 = root.to_local(hit)
		if absf(local.x) <= 0.31 and absf(local.z) <= 0.43:
			return _table_hint(i)
	return ""


func _update_tooltip() -> void:
	var mouse := _hud.get_viewport().get_mouse_position()
	var focus := _hud.get_viewport().gui_get_focus_owner() if MenuPad.using else null
	if focus and _card_box.is_ancestor_of(focus): # Controller: die Regel der markierten Karte
		mouse = focus.get_global_rect().get_center() - Vector2(0, 40)
	var text := _hovered_hint(mouse)
	_tooltip.visible = text != ""
	if text == "":
		return
	_tooltip_label.text = text
	_tooltip.reset_size()
	var screen := _hud.get_viewport().get_visible_rect().size
	var pos := mouse + Vector2(18, -_tooltip.size.y - 12)
	pos.x = clampf(pos.x, 4.0, screen.x - _tooltip.size.x - 4.0)
	pos.y = clampf(pos.y, 4.0, screen.y - _tooltip.size.y - 4.0)
	_tooltip.position = pos
