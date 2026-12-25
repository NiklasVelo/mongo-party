extends RefCounted
## Übungsdurchgang von Stichfest für Neulinge, nur auf dem eigenen Rechner: zwei Karten in der Hand, eine niedrige und ein
## Trumpf. Im ersten Stich liegt die Farbe der niedrigen Karte, man muss bedienen und verliert; im zweiten sticht der Trumpf.
## So lernt man Ansage, Bedienpflicht, Trumpf und Wertung, und es ist immer genau ein Stich.
## Die Regeln kommen aus card_deck.gd, die Anzeige aus stichfest.gd (state() hat dieselbe Form wie der Stand vom Server).

const CardDeck := preload("res://minigames/stichfest/card_deck.gd")

const CARDS := 2
const TRICKS := 1
## Karte, mit der man bedient, und der Trumpf
const LOW := 4
const HIGH := 8
const DEAL_TIME := 0.7
const SHOW_TIME := 1.6

enum Step { BID, DEAL, PLAY, SHOW, END }

signal changed
signal trick_won(winner: int)
signal finished(bid: int, points: int)

var me := 0
var seats: Array[int] = []
var trump := CardDeck.TRUMP
var bot := false
var hand: Array[Dictionary] = []

var _step := Step.BID
var _left := 0.0
var _number := 0 # Stich 0 oder 1
var _bid := -1
var _trick: Array[Dictionary] = []
var _tricks: Dictionary = {}
var _colors: Array[String] = [] # Farbe des ersten und des zweiten Stichs


func begin() -> void:
	for color in CardDeck.COLORS:
		if color != trump and color != CardDeck.TRUMP and _colors.size() < 2:
			_colors.append(color)
	hand = [_card(_colors[0], LOW), _card(trump, HIGH)]
	for id in seats:
		_tricks[id] = 0
	changed.emit()


func tick(delta: float) -> void:
	if bot and _step == Step.BID:
		bid(TRICKS)
	elif bot and _step == Step.PLAY:
		play(hand[0])
	_left -= delta
	if _left > 0.0:
		return
	match _step:
		Step.DEAL:
			_deal()
		Step.SHOW:
			_trick.clear()
			_number += 1
			if _number < CARDS:
				_step = Step.DEAL
				_left = DEAL_TIME
			else:
				_step = Step.END
				finished.emit(_bid, points())
			changed.emit()


func bid(count: int) -> void:
	if _step != Step.BID:
		return
	_bid = count
	_step = Step.DEAL
	_left = DEAL_TIME
	changed.emit()


## Eigene Karte legen; was man nicht darf, geht auch hier nicht.
func play(card: Dictionary) -> void:
	if _step != Step.PLAY or not hand.has(card) or not CardDeck.can_play(card, hand, CardDeck.led_color(_trick)):
		return
	hand.erase(card)
	_trick.append({ "id": me, "card": card, "effective": card })
	var winner: int = CardDeck.evaluate(_trick, trump)["winner"]
	_tricks[winner] += 1
	_step = Step.SHOW
	_left = SHOW_TIME
	changed.emit()
	trick_won.emit(winner)


## Die anderen haben schon gelegt, alle in derselben Farbe; die höchste liegt beim Nächsten in der Reihe.
func _deal() -> void:
	var skip := LOW if _number == 0 else CardDeck.LUCKY_VALUE # die eigene Karte; die Glückszahl brächte einen Bonus
	var value := 12
	var at := seats.find(me)
	for k in range(1, seats.size()):
		if value == skip:
			value -= 1
		var card := _card(_colors[_number], maxi(1, value))
		_trick.append({ "id": seats[(at + k) % seats.size()], "card": card, "effective": card })
		value -= 1 if seats.size() > 5 else 3
	_step = Step.PLAY
	changed.emit()


func points() -> int:
	return CardDeck.calculate_score(_bid, _tricks[me], CARDS, 0)


## Was in stichfest.gd anders ist als der Stand vom Server.
func state() -> Dictionary:
	var phase: int = { Step.BID: 0, Step.END: 2 }.get(_step, 1) # Phase.BIDDING, ROUND_END, sonst PLAYING
	var bids := {}
	if _step != Step.BID:
		var winner: int = seats[(seats.find(me) + 1) % seats.size()]
		for id in seats:
			bids[id] = _bid if id == me else int(id == winner)
	return {
		"phase": phase, "round": 1, "rounds": 1, "trump": trump, "cards": CARDS, "bid_done": bids.keys(), "bids": bids,
		"tricks": _tricks.duplicate(), "trick": _trick.duplicate(true), "current": me if _step == Step.PLAY else -1,
		"reading": false, "result": "", "active": seats.duplicate(),
		"scores": { me: points() } if _step == Step.END else {},
	}


## Der eine Satz unten, passend zum Schritt.
func hint() -> String:
	match _step:
		Step.BID:
			return Loc.t("Zwei Karten: Wie viele Stiche gewinnst du damit?")
		Step.PLAY:
			if _number == 0:
				return Loc.t("%s liegt: Hast du %s, musst du %s legen.") % [_color(0), _color(0), _color(0)]
			return Loc.t("Nichts zum Bedienen: Jetzt sticht dein Trumpf!")
	return ""


func _color(index: int) -> String:
	return Loc.t(CardDeck.color_name(_colors[index]))


static func _card(color: String, value: int) -> Dictionary:
	return { "id": "probe_%s_%d" % [color, value], "type": CardDeck.NUMBER, "color": color, "value": value }
