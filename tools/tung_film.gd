extends "res://tools/modus_schau.gd"
## Film vom Nachtbahnhof für Vorschauvideo, Lade-Clip und Menübild: gestellte Lagen aus tools/schau/tung_sahur.gd nacheinander,
## Bild für Bild aufgenommen (Movie-Maker), deshalb auch in Software-Grafik ruckelfrei:
##   godot --path . --fixed-fps 24 --write-movie ORDNER/bild.png --quit-after BILDER res://tools/tung_film.tscn
## cuts: [Lage, Sekunden]. still: ohne Anzeigen und Schrift, eine Fassung für alle Sprachen.

@export var cuts: Array = [["fahrt", 3.4], ["zug_clip", 4.9], ["flug", 3.4]]
@export var still := false


func _ready() -> void:
	var args := CmdLine.get_args()
	args["modus"] = "tung_sahur"
	args["spieler"] = "8"
	args["ohne-bot"] = ""
	args["bilder"] = "user://film"
	if still:
		args["ohne-text"] = ""
	super()


func _run(_stage: String) -> void:
	for cut: Array in cuts:
		await _play(cut[0], cut[1])
	while true: # --quit-after beendet den Film
		await get_tree().process_frame


func _play(stage: String, seconds: float) -> void:
	GameManager.phase = GameManager.Phase.INTRO
	var game: Minigame = load(_info.scene_path).instantiate()
	game.name = "Minigame"
	game.info = _info
	game.players = GameManager.participants.duplicate()
	for id in game.players:
		game.player_names[id] = NetworkManager.get_player_name(id)
	GameManager.minigame = game
	_world.add_child(game)
	game.setup(game.players, [])
	GameManager.phase = GameManager.Phase.PLAYING
	GameManager._phase_end_msec = Time.get_ticks_msec() + 3600000
	game.start()
	await preload("res://tools/schau/tung_sahur.gd").lage(game, stage)
	RenderingServer.render_loop_enabled = true
	var left := seconds
	while left > 0.0:
		await get_tree().process_frame
		left -= get_process_delta_time()
	if [stage, seconds] == cuts[-1]:
		return # der letzte Schnitt bleibt stehen
	GameManager.minigame = null
	game.queue_free()
	await get_tree().process_frame
