extends RefCounted
## Lagen für tools/modus_schau.tscn --modus stichfest (Bilder mit --lagen …, gut mit --ohne-bot):
##   ansage   Ansage mit der größten Hand (alle Farben und Sonderkarten, mit --mutation kartenberg zehn)
##   start, erstesmal  Startmeldung, Erklärkarte beim ersten Mal (ohne --ohne-bot kommt beides nicht)
##   gewartet eigene Ansage steht, die anderen überlegen noch
##   tisch    voller Stich mit allen Kartenarten (ab 11 Spielern alle), Sonderkarten auf der eigenen Hand
##   zug      man selbst ist dran: erlaubte, graue und leuchtende Karten
##   maus     wie zug, dazu die Regel der Karte unter der Maus
##   gestohlen nach den Ansagen hat der Langfinger eine Karte gebracht (mit --mutation langfinger)
##   stich    der letzte Stich ist gewonnen, mit Bonus
##   abrechnung  Ende des Durchgangs, alle mit Punkten
##   schluss  letzter Durchgang vorbei, Siegerbild
##   probe_ansage, probe_bedienen, probe_trumpf, probe_ende   Übungsdurchgang für Neulinge (mit --probe --ohne-bot)
##   partie   echte Partie: alle sagen an und spielen wie die Bots; mit --sprung R.S ohne Pausen bis Durchgang R, Stich S
##   bild_…   Menübilder (assets/modi/stichfest*.webp): Tisch und Hand ohne Texte und Tafel

const HAND := ["rocket", "kaiju", "cannon", "potato", "mutiny", "parrot", "gold 10", "crab 12", "anchor 7", "palm 3", "shell 11"]
const TRICK := ["crab 5", "anchor 12", "palm 7", "shell 11", "gold 10", "rocket", "parrot", "potato", "mutiny", "kaiju", "crab 9", "cannon"]
const SCORES := [35, 20, -10, 45, 15, 0, 25, -5, 30, 10, -20, 40]


static func lage(game: Minigame, name: String) -> void:
	if name == "erstesmal": # die Erklärkarte vom ersten Start
		preload("res://minigames/shared/game_help.gd").forget_all()
		game.start()
		return
	if name == "start": # Startmeldung
		return
	if name.begins_with("probe"):
		await _practice(game, name)
		return
	game._help.clear()
	if name == "partie":
		await _match(game)
		return
	if name.begins_with("bild_"):
		_picture(game, name.trim_prefix("bild_"))
		return
	game._reading.clear()
	var me: int = game.local_id()
	var count: int = game._seats.size()
	match name:
		"ansage":
			_hand(game, HAND.slice(0, game._round_cards) if game._round_cards < 10 else HAND.slice(0, 9) + ["shell 11"])
		"gewartet":
			_hand(game, HAND.slice(0, game._round_cards))
			for id in game._seats.slice(0, ceili(count / 2.0)):
				game._bids[id] = 1
		"tisch":
			_play(game, HAND.slice(3, 9), TRICK.slice(0, count - 1) if count < 12 else TRICK, -1)
		"zug", "maus":
			_play(game, ["crab 12", "crab 2", "gold 4", "rocket", "parrot", "anchor 9"], ["crab 5", "gold 2", "crab 9"].slice(0, count - 1), me)
		"gestohlen":
			_hand(game, ["crab 12", "shell 7"])
			for id in game._seats:
				game._bids[id] = 1
			game._finish_bidding()
			return
		"stich":
			_play(game, ["crab 12", "gold 4", "potato"], _cycle(TRICK, 5, count - 1), me)
			game._play_card(me, _give(game, me, "crab 11"))
			return
		"abrechnung", "schluss":
			_play(game, [], [], -1)
			for i in count:
				game._bids[game._seats[i]] = [2, 1, 0, 1][i % 4]
				game._tricks[game._seats[i]] = [2, 0, 0, 1][i % 4]
			game._bonus[me] = 30
			if name == "schluss":
				game._finish_game()
			else:
				game._finish_round()
			return
	if name == "maus":
		game.get_viewport().warp_mouse(Vector2(700, 640))
		game.get_window().push_input(_motion(Vector2(700, 640)))
	game._sync_state()


## count Karten aus names ab from, am Ende geht es vorn weiter.
static func _cycle(names: Array, from: int, count: int) -> Array:
	return range(count).map(func(i: int) -> String: return names[(from + i) % names.size()])


## Spielt die Runde mit den Entscheidungen der Bots, nur Ansage und Karten kommen nicht übers Netz.
static func _match(game: Minigame) -> void:
	var stop := preload("res://core/cmdline.gd").get_value("sprung", "1.1").split(".")
	while game._phase != game.Phase.DONE:
		if game._phase == game.Phase.BIDDING and game._bids.is_empty():
			for id: int in game._seats:
				await game.get_tree().create_timer(0.02 if game._round < stop[0].to_int() else 0.35).timeout
				_bid(game, id)
		elif game._phase == game.Phase.PLAYING and game._trick_pause <= 0.0 and game._current >= 0:
			var done := 0
			for made: int in game._tricks.values():
				done += made
			var now := Vector2i(game._round, done + 1)
			var goal := Vector2i(stop[0].to_int(), stop[1].to_int())
			if now == goal and game._trick.is_empty() and not game.has_meta("da"):
				game.set_meta("da", true)
				_match(game) # läuft weiter, während das Werkzeug schon aufnimmt
				return
			await game.get_tree().create_timer(0.75 if game.has_meta("da") else 0.02).timeout
			var id: int = game._current
			if id >= 0:
				game._play_card(id, game.choose_card(game._hands[id], game._trick, game._tricks[id], game._bids[id], game._trump))
		await game.get_tree().process_frame


static func _bid(game: Minigame, id: int) -> void:
	if game._phase != game.Phase.BIDDING or game._bids.has(id):
		return
	game._bids[id] = game.choose_bid(game._hands[id], game._round_cards, game._active.size(), game._trump)
	if game._bids.size() >= game._active.size():
		game._finish_bidding()
	else:
		game._sync_state()


static func _picture(game: Minigame, name: String) -> void:
	var hands := {
		"tisch": [], "springflut": ["gold 8", "crab 11", "rocket", "anchor 9", "palm 12", "shell 7", "cannon", "gold 3"],
		"ebbe": ["rocket"], "drehwind": ["crab 12", "crab 7", "gold 9", "palm 10"],
		"kartenberg": HAND.slice(0, 9) + ["shell 11"], "langfinger": ["crab 12", "anchor 9", "gold 5", "kaiju"],
	}
	var tricks := {
		"tisch": ["crab 5", "rocket", "gold 10", "kaiju", "palm 7", "mutiny", "shell 11", "anchor 12"],
		"springflut": ["crab 4", "crab 8", "gold 2"], "ebbe": ["shell 6", "potato", "shell 10"],
		"drehwind": ["gold 10", "crab 2", "gold 7"], "kartenberg": ["palm 4", "gold 6", "palm 9"],
		"langfinger": ["shell 8", "shell 2", "parrot"],
	}
	_play(game, hands[name], tricks[name].slice(0, game._seats.size()), -1)
	if name == "langfinger":
		game._new_card = card("kaiju")["id"]
		game._hand_key = ""
	game._sync_state()
	game._help.hide()
	for part: CanvasItem in [game._clock, game._plate, game._board, game._hint_label]:
		part.modulate.a = 0.0
	if name == "tisch":
		game._camera.fov = 50.0


static func card(text: String) -> Dictionary:
	var parts := text.split(" ")
	for one: Dictionary in game_deck():
		if parts.size() == 1 and one["type"] == parts[0]:
			return one
		if parts.size() == 2 and one["color"] == parts[0] and one["value"] == parts[1].to_int():
			return one
	return {}


static func game_deck() -> Array[Dictionary]:
	return preload("res://minigames/stichfest/card_deck.gd").create_deck()


static func _motion(at: Vector2) -> InputEventMouseMotion:
	var event := InputEventMouseMotion.new()
	event.position = at
	event.global_position = at
	return event


static func _hand(game: Minigame, names: Array) -> void:
	game._my_hand.clear() # sonst gilt die letzte Karte als vom Langfinger gebracht
	game._hands[game.local_id()] = names.map(card)
	game._send_hand(game.local_id())


static func _give(game: Minigame, id: int, name: String) -> Dictionary:
	var one := card(name)
	game._hands[id].append(one)
	return one


## Mitten im Durchgang: die Karten trick liegen, current (-1 = niemand) ist dran.
static func _play(game: Minigame, hand: Array, trick: Array, current: int) -> void:
	var deck := preload("res://minigames/stichfest/card_deck.gd")
	var count: int = game._seats.size()
	game._phase = game.Phase.PLAYING
	game._round = mini(3, game._plan.size())
	game._timer = 13.0
	game._clock.set_time(13.0)
	_hand(game, hand)
	for i in count:
		var id: int = game._seats[i]
		game._bids[id] = [2, 1, 0, 3][i % 4]
		game._tricks[id] = [1, 1, 0, 1, 0, 2][i % 6]
		game._scores[id] = SCORES[i]
	game._trick.clear()
	var before := {}
	for i in trick.size():
		var one := card(trick[i])
		var effective: Dictionary = deck.effective_card(one, before)
		# Ohne die eigene Karte, wenn man selbst noch dran ist
		game._trick.append({ "id": game._seats[(i + (1 if trick.size() < count else 0)) % count], "card": one, "effective": effective })
		before = effective
	game._current = current
	game._last_result = Loc.msg("%s spielt %s", [game.get_player_name(game._seats[-1]), deck.card_message(card(trick[-1]))]) if not trick.is_empty() else {}


static func _practice(game: Minigame, name: String) -> void:
	var lesson: RefCounted = game._lesson
	if name == "probe_ansage":
		return
	lesson.bid(1)
	for trick in 2:
		while lesson._step != lesson.Step.PLAY:
			await game.get_tree().process_frame
		if name == "probe_bedienen" or name == "probe_trumpf" and trick == 1:
			return
		await game.get_tree().process_frame
		lesson.play(lesson.hand[0])
	while lesson._step != lesson.Step.END:
		await game.get_tree().process_frame
