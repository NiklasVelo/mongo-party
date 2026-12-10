extends Node
## Kosmetik des lokalen Spielers (Autoload "CosmeticProgress"): zählt Erfolge, schaltet frei,
## speichert in user://kosmetik.json und meldet die getragenen Stücke dem Server.
##
## Gezählt wird nur, was der Server als Rundenergebnis bzw. Endstand verteilt. Der Speicherort
## hängt nicht an der Spielversion, der Fortschritt übersteht also Updates.

const CmdLine := preload("res://core/cmdline.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const UnlockToast := preload("res://ui/unlock_toast.gd")

## Auswahl oder Fortschritt hat sich geändert.
signal changed

const PATH := "user://kosmetik.json"
## Erst nach dieser Pause geht eine Auswahl an den Server (Durchklicken im Menü).
const SEND_DELAY := 0.3

var _data: Dictionary = CosmeticStats.normalize(null)
var _last_phase := -1
var _rounds_in_match := 0
var _send_timer: Timer
var _toast: UnlockToast
## Testbots und der dedizierte Server speichern nichts.
var _persistent := true


func _ready() -> void:
	if CmdLine.has_flag("server"):
		return
	_persistent = not CmdLine.has_flag("bot")
	if _persistent:
		_load()
	else:
		_dress_bot()
	CosmeticStats.collect_unlocks(_data) # die freien Stücke ohne Meldung
	_last_phase = GameManager.phase
	_send_timer = Timer.new()
	_send_timer.one_shot = true
	_send_timer.wait_time = SEND_DELAY
	_send_timer.timeout.connect(_send)
	add_child(_send_timer)
	NetworkManager.joined.connect(_send, CONNECT_DEFERRED)
	GameManager.state_changed.connect(_on_state_changed)


# --- Für die Oberfläche --------------------------------------------------------------

func is_unlocked(cosmetic: Cosmetic) -> bool:
	# Zum Ansehen beim Entwickeln: --unlock-all (nicht im veröffentlichten Spiel)
	if OS.is_debug_build() and CmdLine.has_flag("unlock-all"):
		return true
	return CosmeticStats.is_unlocked(cosmetic, _data)


## Fortschritt [erreicht, nötig]
func get_progress(cosmetic: Cosmetic) -> Array[int]:
	return CosmeticStats.progress(cosmetic, _data)


func unlocked_count() -> int:
	var count := 0
	for cosmetic in CosmeticRegistry.all():
		count += 1 if is_unlocked(cosmetic) else 0
	return count


## Getragene Stücke { Platz: Kennung }, nur bekannte und freigeschaltete.
func get_equipped() -> Dictionary:
	var ids := CosmeticRegistry.sanitize(_data["equipped"])
	for slot: String in ids.keys():
		if not is_unlocked(CosmeticRegistry.get_cosmetic(ids[slot])):
			ids.erase(slot)
	return ids


## Stück anlegen; id "" = Platz leeren.
func equip(slot: String, id: String) -> void:
	if id == "":
		_data["equipped"].erase(slot)
	else:
		var cosmetic := CosmeticRegistry.get_cosmetic(id)
		if cosmetic == null or cosmetic.slot != slot or not is_unlocked(cosmetic):
			return
		_data["equipped"][slot] = id
	_save()
	changed.emit()
	if _send_timer:
		_send_timer.start()


# --- Server informieren ---------------------------------------------------------------

func _send() -> void:
	if not NetworkManager.has_joined():
		return
	var wanted := get_equipped()
	if NetworkManager.get_player_cosmetics(NetworkManager.local_id()) != wanted:
		NetworkManager.request_set_cosmetics(wanted)


# --- Erfolge zählen --------------------------------------------------------------------

func _on_state_changed() -> void:
	if GameManager.phase == _last_phase:
		return
	_last_phase = GameManager.phase
	match GameManager.phase:
		GameManager.Phase.LOBBY:
			_rounds_in_match = 0
			_send() # während der Partie Geändertes nachreichen
		GameManager.Phase.ROUND_RESULTS:
			var key := "%d:%d:%s" % [GameManager.round_seed, GameManager.round_index, GameManager.minigame_id]
			if CosmeticStats.add_round(_data, GameManager.round_results, NetworkManager.local_id(),
					GameManager.minigame_id, not GameManager.teams.is_empty(), key):
				_rounds_in_match += 1
				_after_counting()
		GameManager.Phase.FINAL_RESULTS:
			# Nur wer mitgespielt hat (nicht wer gerade erst dazugekommen ist)
			if _rounds_in_match > 0 and CosmeticStats.add_match(_data, GameManager.standings,
					NetworkManager.get_player_name(NetworkManager.local_id()), str(GameManager.round_seed)):
				_after_counting()


func _after_counting() -> void:
	var fresh := CosmeticStats.collect_unlocks(_data)
	_save()
	changed.emit()
	for cosmetic in fresh:
		NetworkManager.log_info("Kosmetik freigeschaltet: " + cosmetic.title)
		if _toast == null:
			_toast = UnlockToast.new()
			add_child(_toast)
		_toast.show_unlock(cosmetic.title, cosmetic.unlock_text())


# --- Speichern ---------------------------------------------------------------------------

func _load() -> void:
	if not FileAccess.file_exists(PATH):
		return
	var json := JSON.new()
	var parsed: Variant = null
	if json.parse(FileAccess.get_file_as_string(PATH)) == OK:
		parsed = json.data
	if not parsed is Dictionary:
		# Kaputte Datei zur Seite legen und frisch anfangen
		push_warning("Kosmetik-Fortschritt ist beschädigt und wird neu angelegt")
		DirAccess.rename_absolute(PATH, PATH + ".kaputt")
	_data = CosmeticStats.normalize(parsed)


## Erst daneben schreiben, dann umbenennen: ein Absturz kann die Datei so nicht zerstören.
func _save() -> void:
	if not _persistent:
		return
	var temp := PATH + ".neu"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Kosmetik-Fortschritt kann nicht gespeichert werden")
		return
	var ok := file.store_string(JSON.stringify(_data, "\t"))
	file.close()
	if ok:
		DirAccess.rename_absolute(temp, PATH)


## Testbots tragen zufällige Stücke, dann sieht man sie in Testläufen.
func _dress_bot() -> void:
	for slot in Cosmetic.SLOTS:
		var choices := CosmeticRegistry.all().filter(func(c: Cosmetic) -> bool: return c.slot == slot)
		if choices.is_empty() or randf() < 0.25:
			continue
		var cosmetic: Cosmetic = choices.pick_random()
		_data["unlocked"].append(cosmetic.id)
		_data["equipped"][slot] = cosmetic.id
