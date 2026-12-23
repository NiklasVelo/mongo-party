extends SceneTree
## Tests der Emotes ohne Fenster und ohne Autoloads:
##   godot --headless --path . --script tools/emote_test.gd
## Endet mit 0 (alles gut) oder 1. Vorher einmal importieren (godot --headless --import).

const Registry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const BattlePass := preload("res://core/battle_pass/battle_pass.gd")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")

var _failed := 0
var _checks := 0


func _initialize() -> void:
	_test_files()
	_test_ids()
	_test_broken_files()
	_test_sampling()
	_test_six_seven()
	print("%d Prüfungen, %d Fehler" % [_checks, _failed])
	quit(1 if _failed > 0 else 0)


func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_failed += 1
		printerr("FEHLER: ", what)


## Jede Datei wird gefunden und liefert zu jeder Zeit brauchbare Werte.
func _test_files() -> void:
	var files := Array(DirAccess.get_files_at(Registry.FOLDER)).filter(
			func(f: String) -> bool: return f.ends_with(".json"))
	_check(not files.is_empty(), "keine Emote-Dateien gefunden")
	_check(Registry.all().size() + Registry.all_worn().size() == files.size(), "nicht alle Emote-Dateien sind gültig")
	var last := -1
	for emote in Registry.all():
		_check(emote.order >= last, emote.id + " steht an falscher Stelle")
		last = emote.order
		_check(Registry.get_emote(emote.id) == emote, emote.id + " wird nicht gefunden")
		_check(emote.is_emote() and emote.rarity_name() != "" and emote.unlock_text() != "", emote.id + " ohne Seltenheit/Bedingung")
		_check(emote.source != "pass" or BattlePass.REWARDS.get(emote.unlock_count) == emote.id,
				emote.id + ": Stufe passt nicht zum Battle Pass")
		_check(not FileAccess.file_exists("res://assets/kosmetik/%s.json" % emote.id), emote.id + " heißt wie eine Kosmetik")
		for joint: String in Emote.JOINTS:
			for i in 101:
				_check(emote.sample(joint, emote.duration * i / 100.0).is_finite(), emote.id + " liefert Unsinn")
	for effect in Emote.EFFECTS.slice(1):
		var node := EmoteEffect.make(effect)
		_check(node.mesh != null and node.amount < 100, "Effekt %s taugt nicht" % effect)
		node.free()


## Falsches aus dem Netzwerk.
func _test_ids() -> void:
	for id: String in ["", "gibtsnicht", "../../core/main", "winken.json", "WINKEN", "x".repeat(100000)]:
		_check(Registry.get_emote(id) == null, "unbekannte Kennung angenommen: " + id.left(40))


func _test_broken_files() -> void:
	var good := { "name": "X", "duration": 2, "rarity": "common", "source": "start", "unlock": { "type": "start" },
		"pose": { "head": [[0, 1, 2, 3]] } }
	_check(Emote.new().read("x", good) == "", "gültige Datei abgelehnt")
	for raw: Variant in [null, 5, "x", [], {}, { "name": "X" }, { "name": 5, "pose": { "head": [[0, 1, 2, 3]] } }]:
		_check(Emote.new().read("x", raw) != "", "kaputte Datei angenommen: %s" % [raw])
	for change: Dictionary in [{ "duration": "lang" }, { "cycle": NAN }, { "effect": "feuer" }, { "text": 5 },
			{ "pose": {} }, { "pose": { "nase": [[0, 1]] } }, { "pose": { "head": [] } }, { "pose": { "head": [[0, 1]] } },
			{ "pose": { "head": 5 } }, { "pose": { "height": [[0, "x"]] } }, { "pose": { "height": [[0, INF]] } },
			{ "pose": { "height": [[0.5, 1], [0.2, 1]] } }, { "pose": { "height": [[0, 1], [2, 1]] } },
			# Seltenheit, Quelle und Bedingung wie bei der Kosmetik
			{ "rarity": "mythisch" }, { "rarity": 5 }, { "source": "pass", "unlock": { "type": "wins", "count": 3 } },
			{ "source": "shop", "unlock": { "type": "shop" } }, { "source": "earned", "unlock": { "type": "start" } },
			{ "source": "worn", "unlock": { "type": "worn" } }, { "source": "shop", "unlock": { "type": "worn", "cosmetic": "beethoven" } },
			{ "source": "earned", "unlock": { "type": "zaubern" } }, { "unlock": 5 }, { "description": "x".repeat(200) }]:
		_check(Emote.new().read("x", good.merged(change, true)) != "", "kaputte Datei angenommen: %s" % change)
	_check(Emote.new().read("x".repeat(40), good) != "", "zu langer Dateiname angenommen")
	_check(Emote.new().read("x", good.merged({ "source": "shop", "unlock": { "type": "shop" }, "price": 300 }, true)) == "",
			"Shop-Emote mit Preis abgelehnt")
	_check(Emote.new().read("x", good.merged({ "source": "pass", "unlock": { "type": "pass", "count": 3 } }, true)) == "",
			"Emote im Battle Pass abgelehnt")
	var missing := good.duplicate()
	missing.erase("rarity")
	_check(Emote.new().read("x", missing) != "", "Emote ohne Seltenheit angenommen")


func _test_sampling() -> void:
	var emote := Emote.new()
	emote.read("x", { "name": "X", "duration": 99, "cycle": 2, "rarity": "rare", "source": "earned",
		"unlock": { "type": "wins", "count": 5 }, "pose": { "height": [[0, 0], [0.5, 1], [1, 0]] } })
	_check(emote.duration == Emote.MAX_DURATION, "Dauer nicht begrenzt")
	_check(is_equal_approx(emote.sample("height", 1.0).x, 1.0), "Mitte falsch")
	_check(is_equal_approx(emote.sample("height", 0.5).x, 0.5), "Zwischenwert falsch")
	_check(is_equal_approx(emote.sample("height", 3.0).x, 1.0), "Wiederholung falsch")
	_check(emote.sample("arm_l", 1.0) == Vector3.ZERO and not emote.has_joint("arm_l"), "fehlendes Teil bewegt sich")


## Six Seven: wird gefunden, steht hinten im Rad und die Arme wiegen gegengleich auf und ab.
func _test_six_seven() -> void:
	var emote := Registry.get_emote("six_seven")
	_check(emote != null, "six_seven nicht gefunden")
	if emote == null:
		return
	_check(emote.hand_text_r == "6" and emote.hand_text_l == "7" and emote.text == "" and emote.order >= 90, "six_seven: Zahlen nicht an den Händen oder Platz im Rad falsch")
	_check(emote.has_joint("arm_l") and emote.has_joint("arm_r"), "six_seven bewegt die Arme nicht")
	var swaps := 0
	var upper := 0.0
	for i in int(emote.duration * 60.0): # die obere Hand wechselt mehrmals
		var apart := emote.sample("arm_r", i / 60.0).x - emote.sample("arm_l", i / 60.0).x
		if absf(apart) > 25.0 and signf(apart) != upper:
			upper = signf(apart)
			swaps += 1
	_check(swaps == 6, "six_seven: Hände wechseln %d statt 6 Mal" % swaps)
	var end := emote.thumb * emote.duration # Schlussbild: beide gleich hoch
	_check(end > emote.duration * 0.7 and emote.sample("arm_l", end).x > 80.0
			and absf(emote.sample("arm_l", end).x - emote.sample("arm_r", end).x) < 3.0, "six_seven: zum Schluss nicht beide Hände gleich hoch")
