extends CanvasLayer
## Probephase: Vor der echten Runde darf jeder den Modus einmal ausprobieren, ohne dass etwas zählt. Vorbild ist der
## Probe-Ritt im Ritterturnier. Sie kommt nur, wenn mindestens ein Teilnehmer den Modus noch nicht kennt (gemerkt je
## Rechner in GameHelp, sein Rechner meldet es in setup()); kennen ihn alle, geht es ohne Wartezeit los.
##
## Der Baustein klärt, ob geprobt wird, hält auf allen Rechnern die Zeit, verlängert das Zeitlimit der Runde um die Probe
## und zeigt überall dasselbe Bild: Absperrband rundum und ein Schild „PROBE“ mit Restzeit, am Ende „Jetzt gilt's!“.
## Was geprobt wird, macht das Minispiel selbst und räumt es bei ended wieder ab.
##
##   const Practice := preload("res://minigames/shared/practice.gd")
##   _practice = Practice.make(self, "showdown")        # in setup(), auf jedem Rechner
##   _practice.began.connect(…); _practice.ended.connect(…)
##   if _practice.wanted(): _practice.begin(15.0, true)  # Server, in start() oder später
##   _practice.done()                                   # Client: Der eigene Spieler hat es begriffen
##   _practice.verdict(true, "Getroffen!")              # Client: großer Haken oder großes Kreuz
##
## began und ended kommen auf jedem Rechner, beim Server zuletzt: Was er danach schickt, kommt auch danach an.
## Testbots (--bot) kennen jeden Modus; mit --probe gilt jeder Rechner als Neuling. Ohne Bildschirm (Tests) gibt es
## sonst nie eine Probe, Tests schalten sie mit test_mode ein.

const GameHelp := preload("res://minigames/shared/game_help.gd")
const HudKit := preload("res://minigames/shared/hud_kit.gd")
const CmdLine := preload("res://core/cmdline.gd")
const SELF_PATH := "res://minigames/shared/practice.gd"

## So lange steht „Jetzt gilt's!“; so viel Zeit legt der Baustein auch aufs Zeitlimit der Runde drauf.
const GO_TIME := 1.6
## Haben es alle begriffen, ist nach so vielen Sekunden Schluss (man sieht noch die letzte Rückmeldung).
const DONE_TIME := 1.4
const VERDICT_TIME := 2.2

## Tests und Prüfbilder: 1 = immer Neuling, 0 = nie, -1 = wie im Spiel.
static var test_mode := -1

signal began
## real: Danach beginnt die echte Runde (false: Das Spiel ist vorbei, es war niemand mehr da).
signal ended(real: bool)

var mode_id := ""
var running := false
var left := 0.0
## Kennt der Spieler an diesem Rechner den Modus noch nicht?
var is_new_here := false

## So weit über dem unteren Rand steht das Schild unten rechts (höher, wo dort schon eine Anzeige liegt).
var sign_bottom := 34.0

var _game: Minigame
var _early := false # endet, sobald alle fertig sind
var _newcomers: Dictionary = {} # nur Server: Peer-ID -> true
var _done: Dictionary = {} # nur Server: wer es begriffen hat
var _said_done := false
var _tape: Tape
var _sign: Sign
var _verdict: Verdict
var _verdict_left := 0.0
var _go: Label
var _go_left := 0.0


static func make(game: Minigame, p_mode_id: String) -> CanvasLayer:
	var node: CanvasLayer = load(SELF_PATH).new()
	node.mode_id = p_mode_id
	node.name = "Practice" # gleicher Pfad auf allen Rechnern, sonst kommen die Nachrichten nicht an
	node._game = game
	game.add_child(node)
	return node


## Kennt der Spieler an diesem Rechner den Modus noch nicht?
static func is_newcomer(p_mode_id: String) -> bool:
	if test_mode >= 0:
		return test_mode == 1
	if CmdLine.has_flag("probe"):
		return true
	return DisplayServer.get_name() != "headless" and GameHelp.is_new(p_mode_id)


func _ready() -> void:
	layer = 3 # über dem HUD der Minispiele, unter GameHelp und „Du schaust zu“
	visible = false
	if NetworkManager.is_dedicated_server():
		return
	_tape = Tape.new()
	add_child(_tape)
	_sign = Sign.new()
	add_child(_sign)
	_verdict = Verdict.new()
	add_child(_verdict)
	_go = Label.new()
	_go.text = "Jetzt gilt's!"
	_go.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_go.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_go.set_anchors_and_offsets_preset(Control.PRESET_HCENTER_WIDE)
	_go.offset_top = -70
	_go.offset_bottom = 30
	PartyTheme.make_title(_go, 78)
	_go.visible = false
	add_child(_go)
	if _game.is_participant() and is_newcomer(mode_id):
		is_new_here = true
		_send(&"_rpc_newcomer")


# --- Server --------------------------------------------------------------------------------------

## Kennt noch jemand, der da ist, den Modus nicht?
func wanted() -> bool:
	return _game.is_server() and _newcomers.keys().any(func(id: int) -> bool: return NetworkManager.players.has(id))


## Nur Server: Hat sich dieser Spieler als neu gemeldet?
func is_newcomer_id(id: int) -> bool:
	return _newcomers.has(id)


## Probe beginnen. early: Sie endet auch vorher, sobald alle Spieler done() gemeldet haben.
func begin(seconds: float, early := false) -> void:
	if not _game.is_server() or running:
		return
	_early = early
	_done.clear()
	GameManager.extend_play_time(seconds + GO_TIME)
	NetworkManager.log_info("Probe in %s: %.0f s, neu dabei: %s" % [mode_id, seconds, ", ".join(_newcomers.keys().map(_game.get_player_name))])
	_send_all(&"_rpc_begin", [seconds])
	_on_begin(seconds)


## Probe beenden (von selbst nach Ablauf der Zeit). real = false: Es kommt keine echte Runde mehr.
func stop(real := true) -> void:
	if not _game.is_server() or not running:
		return
	NetworkManager.log_info("Probe in %s vorbei%s" % [mode_id, "" if real else " (keiner mehr da)"])
	_send_all(&"_rpc_end", [real])
	_on_end(real)


func _server_tick() -> void:
	if _game.is_finished() or _game.is_ending():
		stop(false)
	elif left <= 0.0 or _game.is_last_party():
		stop()
	elif _early and _game.players.all(func(id: int) -> bool: return _done.has(id) or not NetworkManager.players.has(id)):
		left = minf(left, DONE_TIME)


@rpc("any_peer", "call_remote", "reliable")
func _rpc_newcomer() -> void:
	var id := _game.get_sender_id()
	# Meldet sich jemand erst nach dem Start (sehr langsamer Rechner), läuft die Runde schon
	if _game.is_server() and _game.players.has(id) and not running and GameManager.phase != GameManager.Phase.PLAYING:
		_newcomers[id] = true


@rpc("any_peer", "call_remote", "reliable")
func _rpc_done() -> void:
	var id := _game.get_sender_id()
	if _game.is_server() and running and _game.players.has(id):
		_done[id] = true


# --- Alle Rechner ----------------------------------------------------------------------------------

## Der eigene Spieler hat es begriffen (probieren darf er weiter). Mehrfach rufen schadet nicht.
func done() -> void:
	if running and not _said_done and _game.is_participant():
		_said_done = true
		_send(&"_rpc_done")


## Große Rückmeldung in der Mitte: grüner Haken oder rotes Kreuz mit einem kurzen Satz.
func verdict(good: bool, text: String, seconds := VERDICT_TIME) -> void:
	if _verdict == null or not running:
		return
	_verdict.show_verdict(good, Keybinds.fill(Loc.t(text)))
	_verdict_left = seconds
	Sfx.play("richtig" if good else "falsch", -10.0)


func verdict_text() -> String:
	return _verdict.text if _verdict and _verdict.visible else ""


@rpc("authority", "call_remote", "reliable")
func _rpc_begin(seconds: float) -> void:
	_on_begin(seconds)


@rpc("authority", "call_remote", "reliable")
func _rpc_end(real: bool) -> void:
	_on_end(real)


func _on_begin(seconds: float) -> void:
	if not _game.is_server():
		NetworkManager.log_info("Probe in %s beginnt" % mode_id)
	running = true
	left = seconds
	_said_done = false
	if _sign:
		visible = true
		_sign.total = seconds
		_tape.visible = true
		_sign.offset_bottom = -sign_bottom
		_sign.offset_top = -sign_bottom - Sign.SIZE.y
		_sign.visible = true
		if _game.is_participant():
			GameHelp.mark_seen(mode_id)
	began.emit()
	if CmdLine.has_flag("bot"):
		done()


func _on_end(real: bool) -> void:
	if not running:
		return
	if not _game.is_server():
		NetworkManager.log_info("Probe in %s vorbei" % mode_id)
	running = false
	left = 0.0
	if _sign:
		_tape.visible = false
		_sign.visible = false
		_verdict.visible = false
		_verdict_left = 0.0
		_go.visible = real
		_go_left = GO_TIME if real else 0.0
		if real:
			PartyTheme.pop(_go, 1.6, 0.35)
			Sfx.play("gong", -8.0)
	ended.emit(real)


func _process(delta: float) -> void:
	if running:
		left = maxf(0.0, left - delta)
		if _sign:
			_sign.show_left(left)
		if _game.is_server():
			_server_tick()
	if _verdict_left > 0.0:
		_verdict_left -= delta
		_verdict.modulate.a = clampf(_verdict_left / 0.25, 0.0, 1.0)
		_verdict.visible = _verdict_left > 0.0
	if _go_left > 0.0:
		_go_left -= delta
		_go.modulate.a = clampf(_go_left / 0.3, 0.0, 1.0)
		_go.visible = _go_left > 0.0


func _send(method: StringName) -> void:
	if _game.is_server():
		call(method)
	else:
		rpc_id(1, method)


func _send_all(method: StringName, args: Array) -> void:
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			callv("rpc_id", [peer, method] + args)


# --- Aussehen --------------------------------------------------------------------------------------

## Absperrband rund um den Bildschirm: gelb-dunkle Schrägstreifen. Heißt in jedem Modus: Das hier zählt nicht.
class Tape extends Control:
	const WIDTH := 12.0
	const STRIPE := 26.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		resized.connect(queue_redraw)

	func _draw() -> void:
		for band: Rect2 in [Rect2(0, 0, size.x, WIDTH), Rect2(0, size.y - WIDTH, size.x, WIDTH),
				Rect2(0, 0, WIDTH, size.y), Rect2(size.x - WIDTH, 0, WIDTH, size.y)]:
			draw_rect(band, PartyTheme.INK)
			var wide := band.size.x > band.size.y
			var length := band.size.x if wide else band.size.y
			var at := 0.0
			while at < length:
				var a := minf(at + STRIPE * 0.55, length)
				var shift := minf(WIDTH, length - a)
				var stripe := PackedVector2Array([Vector2(at + shift, 0), Vector2(a + shift, 0), Vector2(a, WIDTH), Vector2(at, WIDTH)])
				if not wide:
					stripe = PackedVector2Array([Vector2(0, at), Vector2(0, a), Vector2(WIDTH, a + shift), Vector2(WIDTH, at + shift)])
				for i in stripe.size():
					stripe[i] += band.position
				if a - at > 1.0:
					draw_colored_polygon(stripe, PartyTheme.GOLD)
				at += STRIPE


## Schild unten rechts, leicht schief wie ein Stempel: „PROBE“, darunter „zählt nicht“, daneben die Restzeit als Ring.
class Sign extends Control:
	const SIZE := Vector2(250, 84)
	var total := 1.0
	var _left := 0.0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
		offset_left = -SIZE.x - 34
		offset_right = -34
		pivot_offset = SIZE / 2.0
		rotation = -0.05

	func show_left(seconds: float) -> void:
		if ceili(seconds * 10.0) != ceili(_left * 10.0):
			_left = seconds
			queue_redraw()

	func _draw() -> void:
		draw_style_box(HudKit.Draw.panel(PartyTheme.GOLD, Color(PartyTheme.NIGHT, 0.92), 4), Rect2(Vector2.ZERO, SIZE))
		HudKit.Draw.title(self, Vector2(16, 45), Loc.t("PROBE"), 38, PartyTheme.GOLD, 154)
		HudKit.Draw.text(self, Vector2(18, 69), Loc.t("zählt nicht"), 18, Color.WHITE, 154)
		var middle := Vector2(SIZE.x - 42, SIZE.y / 2.0)
		draw_arc(middle, 26, 0, TAU, 40, Color(1, 1, 1, 0.18), 7.0, true)
		draw_arc(middle, 26, -PI / 2.0, -PI / 2.0 + TAU * clampf(_left / maxf(total, 0.1), 0.0, 1.0), 40, PartyTheme.GOLD, 7.0, true)
		HudKit.Draw.title(self, middle + Vector2(-25, 9), str(ceili(_left)), 24, Color.WHITE, 50, HORIZONTAL_ALIGNMENT_CENTER)


## Haken oder Kreuz mit einem kurzen Satz.
class Verdict extends Control:
	const HEIGHT := 72.0
	const SIZE_MAX := 960.0
	const FONT := 28
	var text := ""
	var _good := true

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		visible = false
		anchor_left = 0.5
		anchor_right = 0.5
		anchor_top = 0.66
		anchor_bottom = 0.66

	func show_verdict(good: bool, p_text: String) -> void:
		_good = good
		text = p_text
		var width := minf(SIZE_MAX, 100.0 + PartyTheme.TitleFont.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT).x)
		offset_left = -width / 2.0
		offset_right = width / 2.0
		offset_top = -HEIGHT / 2.0
		offset_bottom = HEIGHT / 2.0
		pivot_offset = Vector2(width, HEIGHT) / 2.0
		modulate.a = 1.0
		visible = true
		queue_redraw()
		PartyTheme.pop(self, 1.35, 0.25)

	func _draw() -> void:
		var color := HudKit.GREEN if _good else HudKit.RED
		draw_style_box(HudKit.Draw.panel(color, Color(PartyTheme.NIGHT, 0.92), 4), Rect2(Vector2.ZERO, size))
		HudKit.Draw.symbol(self, &"check" if _good else &"cross", Vector2(42, HEIGHT / 2.0), 19.0, color)
		HudKit.Draw.title(self, Vector2(78, HEIGHT / 2.0 + 10), text, FONT, Color.WHITE, size.x - 94)
