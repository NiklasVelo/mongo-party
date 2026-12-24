extends Node
## Ein Rechner im Netztest von Sand Run, gestartet von tools/sand_run_lauf.sh: spielt ganz normal mit und schreibt am
## Ende auf, wie der Sand bei ihm aussieht und wer noch läuft. Das Skript vergleicht danach alle Rechner.

const NetzSelbstlauf := preload("res://tools/netz_selbstlauf.gd")
const MainScene := preload("res://core/main.tscn")

var _over := false


func _ready() -> void:
	if NetzSelbstlauf.run_if_direct(get_tree(), "tools/sand_run_lauf.sh"):
		set_process(false)
		return
	# So heißt die Hauptszene im echten Spiel; der GameManager sucht sie unter /root/Main
	get_tree().root.add_child.call_deferred(MainScene.instantiate())
	process_priority = 100 # nach dem Minispiel


func _process(_delta: float) -> void:
	var game := GameManager.minigame
	if _over or not is_instance_valid(game) or game.get("_field") == null or not game._game_over:
		return
	_over = true
	var field: RefCounted = game._field
	print("ENDE sand=%d rest=%d/%d/%d laeuft=%s" % [hash(field.states), field.standing(0), field.standing(1), field.standing(2),
			",".join(game._alive.map(func(id: int) -> String: return game.get_player_name(id)))])
