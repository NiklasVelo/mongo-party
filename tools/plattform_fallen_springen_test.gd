extends Node
## Test „Dauerspringer“ in Plattform-Fallen ohne Fenster (als Szene, weil das Spiel die Autoloads
## braucht):
##   godot --headless --path . res://tools/plattform_fallen_springen_test.tscn
## Eine fremde Figur hüpft ohne Pause auf ihrer Plattform. Ihr Client meldet wie im Spiel alle
## 0,05 s Position und Animation, und die Animation ist dabei nie „idle“/„run“ (am Boden steht die
## Figur nur ein Physikbild lang). Die Plattform muss trotzdem wackeln und fallen. Eine Figur, die
## hoch über einer Plattform umkehrt (ohne sie zu berühren), löst sie nicht aus.
## Endet mit 0 (alles gut) oder 1.

const MinigameRegistry := preload("res://core/minigame_registry.gd")
const GameScene := preload("res://minigames/plattform_fallen/plattform_fallen.tscn")
const Game := preload("res://minigames/plattform_fallen/plattform_fallen.gd")
const PLAYERS := 3
const SEND_INTERVAL := 0.05
## Sprungwerte wie in PlayerAvatar
const JUMP_VELOCITY := 8.0
const GRAVITY := 24.0

var _failed := 0
var _checks := 0


func _ready() -> void:
	NetworkManager.mode = NetworkManager.Mode.HOST
	for id in range(1, PLAYERS + 1):
		NetworkManager.players[id] = { "name": "Spieler %d" % id, "color": id, "ready": true, "order": id, "cosmetics": {} }
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_time_left = 10000.0
	await get_tree().process_frame
	_check(PlayerAvatar.JUMP_VELOCITY == JUMP_VELOCITY and PlayerAvatar.GRAVITY == GRAVITY,
			"Sprungwerte der Figur geändert, Test anpassen")
	await _test_jumper()
	await _test_high_turn()
	print("plattform_fallen_springen_test: %d Prüfungen, %d Fehler" % [_checks, _failed])
	get_tree().quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


func _start() -> Game:
	var game: Game = GameScene.instantiate()
	for id in range(1, PLAYERS + 1):
		game.players.append(id)
	game.info = MinigameRegistry.get_info("plattform_fallen")
	add_child(game)
	game.setup(game.players, [])
	return game


## Spieler 2 meldet `seconds` lang alle 0,05 s seinen Zustand; height(t) = Höhe über der Schicht.
func _feed(game: Game, base: Vector3, seconds: float, height: Callable, velocity: Callable) -> void:
	var t := 0.0
	while t < seconds:
		var anim := "jump" if velocity.call(t) > 0.0 else "fall"
		game._avatars._store_state(2, base + Vector3(0, height.call(t), 0), 0.0, anim,
				Time.get_ticks_usec() / 1000000.0)
		await get_tree().create_timer(SEND_INTERVAL).timeout
		t += SEND_INTERVAL


func _test_jumper() -> void:
	var game := _start()
	var base: Vector3 = game._spawn[2][0]
	var index: int = game._tile_index_at(base)
	_check(index >= 0, "Startplatz von Spieler 2 liegt auf keiner Plattform")
	var airtime := 2.0 * JUMP_VELOCITY / GRAVITY
	var height := func(t: float) -> float:
		var s := fmod(t, airtime)
		return JUMP_VELOCITY * s - GRAVITY / 2.0 * s * s
	var velocity := func(t: float) -> float:
		return JUMP_VELOCITY - GRAVITY * fmod(t, airtime)
	# Erst in der Luft, dann geht der Durchgang los
	await _feed(game, base, 0.3, func(_t: float) -> float: return 1.0, func(_t: float) -> float: return -1.0)
	_check(game._avatars.get_avatar(2).anim == "fall", "Figur von Spieler 2 zeigt nicht „fall“")
	game._running = true
	await _feed(game, base, 2.5, height, velocity)
	_check(game._tile_states[index] != Game.TileState.INTACT,
			"Plattform unter dem Dauerspringer ist nach 2,5 s noch heil")
	await _feed(game, base, 1.0, height, velocity)
	_check(game._tile_states[index] == Game.TileState.FALLEN,
			"Plattform unter dem Dauerspringer ist nach 3,5 s nicht gefallen")
	game.free()


func _test_high_turn() -> void:
	var game := _start()
	var base: Vector3 = game._spawn[2][0]
	var index: int = game._tile_index_at(base)
	# Sinkt bis 1,5 m über die Plattform und steigt wieder: keine Landung
	var height := func(t: float) -> float: return 1.5 + absf(t - 0.6) * 4.0
	var velocity := func(t: float) -> float: return 1.0 if t > 0.6 else -1.0
	await _feed(game, base, 0.3, func(_t: float) -> float: return 3.9, func(_t: float) -> float: return -1.0)
	game._running = true
	await _feed(game, base, 1.2, height, velocity)
	_check(game._tile_states[index] == Game.TileState.INTACT,
			"Plattform unter einer Figur 1,5 m darüber ausgelöst")
	game.free()
