extends Node
## Kosmetik des lokalen Spielers (Autoload "CosmeticProgress"): zeigt den Stand an, den der
## Server führt (PlayerProfiles), und meldet ihm die getragenen Stücke.
##
## Auf dem Rechner liegt nur der zuletzt gesehene Stand, damit das Kosmetik-Fenster auch im
## Hauptmenü etwas zeigt. user://kosmetik.json ist der Fortschritt aus der Zeit davor: Er wird
## nur noch gelesen, und jeder Server übernimmt ihn höchstens einmal.

const CmdLine := preload("res://core/cmdline.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const UnlockToast := preload("res://ui/unlock_toast.gd")
const BattlePass := preload("res://core/battle_pass/battle_pass.gd")

## Auswahl oder Fortschritt hat sich geändert.
signal changed

## Zuletzt gesehener Stand des Servers, dazu "equipped_changed".
const PATH := "user://kosmetik_server.json"
## Fortschritt aus der Zeit, als noch jeder Rechner selbst zählte. Nie ändern oder löschen:
## Das ist die Vorlage für die Übernahme, auch auf einem zweiten Server.
const OLD_PATH := "user://kosmetik.json"
## Erst nach dieser Pause geht eine Auswahl an den Server (Durchklicken im Menü).
const SEND_DELAY := 0.3

var _data: Dictionary = CosmeticStats.normalize(null)
var _last_phase := -1
## Auswahl geändert, der Server weiß es noch nicht.
var _equipped_changed := false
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
	CosmeticStats.collect_unlocks(_data) # die Stücke von Anfang an
	_last_phase = GameManager.phase
	_send_timer = Timer.new()
	_send_timer.one_shot = true
	_send_timer.wait_time = SEND_DELAY
	_send_timer.timeout.connect(_send)
	add_child(_send_timer)
	GameManager.state_changed.connect(_on_state_changed)


# --- Für die Oberfläche --------------------------------------------------------------

func is_unlocked(cosmetic: Cosmetic) -> bool:
	# Zum Ansehen beim Entwickeln: --unlock-all (zum Tragen auch beim Server)
	if PlayerProfiles.unlocks_everything():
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


## Battle Pass, wie ihn der Server führt: { xp, tier, coins, earned } (BattlePass.normalize)
func get_pass() -> Dictionary:
	return _data["pass"].duplicate()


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
	_equipped_changed = true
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
	else:
		_equipped_changed = false
		_save()


func _on_state_changed() -> void:
	if GameManager.phase == _last_phase:
		return
	_last_phase = GameManager.phase
	if GameManager.phase == GameManager.Phase.LOBBY and _equipped_changed:
		_send() # während der Partie Geändertes nachreichen


# --- Stand vom Server -------------------------------------------------------------------

## fresh: gerade freigeschaltete Kennungen. is_answer: Antwort auf eine Auswahl (_send).
## wants_import: Der Server möchte den alten lokalen Fortschritt haben.
func apply_server_state(state: Dictionary, fresh: Array, is_answer: bool, wants_import: bool) -> void:
	var own: Dictionary = _data["equipped"]
	var owned_before: Array = _data["unlocked"].duplicate()
	_data = CosmeticStats.normalize(state)
	if is_answer and _send_timer.is_stopped():
		_equipped_changed = false
	if _equipped_changed:
		_data["equipped"] = own # hat Vorrang, bis der Server geantwortet hat
	_save()
	changed.emit()
	if not is_answer:
		NetworkManager.log_info("Stand vom Server: %d Stücke, %d Runden" % [unlocked_count(), _data["counts"]["rounds"]])
	if wants_import:
		PlayerProfiles.send_import(_load_file(OLD_PATH) if _persistent else {})
	elif _equipped_changed and not is_answer:
		_send()
	for id: Variant in fresh:
		var cosmetic := CosmeticRegistry.get_cosmetic(str(id))
		if cosmetic == null:
			continue
		NetworkManager.log_info("Kosmetik freigeschaltet: " + cosmetic.title)
		if _toast == null:
			_toast = UnlockToast.new()
			add_child(_toast)
		_toast.show_unlock(cosmetic.title, cosmetic.unlock_text())
	for tier in BattlePass.fresh_tiers(fresh):
		_show_tier(tier, owned_before)


## Meldung „Battle Pass: Stufe 12!“ mit der Belohnung.
func _show_tier(tier: int, owned_before: Array) -> void:
	NetworkManager.log_info("Battle Pass: Stufe %d erreicht" % tier)
	if _toast == null:
		_toast = UnlockToast.new()
		add_child(_toast)
	var cosmetic := BattlePass.reward_cosmetic(tier)
	var reason := "+%d Mongo-Münzen" % BattlePass.reward_coins(tier)
	if cosmetic:
		reason = ("Hattest du schon, dafür +%d Mongo-Münzen" % BattlePass.OWNED_COINS) \
				if owned_before.has(cosmetic.id) else "Neue Kosmetik (%s)" % BattlePass.RARITIES[BattlePass.rarity(cosmetic)][0]
	var header := "Battle Pass: Bonusstufe!" if tier > BattlePass.TIERS else "Battle Pass: Stufe %d!" % tier
	_toast.show_unlock(cosmetic.title if cosmetic else "Mongo-Münzen", reason, header)


# --- Speichern ---------------------------------------------------------------------------

func _load() -> void:
	var raw := _load_file(PATH)
	if raw.is_empty():
		raw = _load_file(OLD_PATH) # noch nie mit einem Server verbunden, der selbst zählt
	_equipped_changed = raw.get("equipped_changed", false) is bool and raw.get("equipped_changed", false)
	_data = CosmeticStats.normalize(raw)


## {} wenn die Datei fehlt oder kaputt ist.
func _load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(path)) == OK and json.data is Dictionary:
		return json.data
	push_warning("Kosmetik-Datei ist beschädigt und wird übergangen: " + path)
	return {}


## Erst daneben schreiben, dann umbenennen: ein Absturz kann die Datei so nicht zerstören.
func _save() -> void:
	if not _persistent:
		return
	var temp := PATH + ".neu"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Kosmetik-Fortschritt kann nicht gespeichert werden")
		return
	var stored := _data.duplicate()
	stored["equipped_changed"] = _equipped_changed
	var ok := file.store_string(JSON.stringify(stored, "\t"))
	file.close()
	if ok:
		DirAccess.rename_absolute(temp, PATH)


## Testbots tragen zufällige Stücke von denen, die jeder hat (mit --unlock-all bei Bot und
## Server: von allen), dann sieht man sie in Testläufen.
func _dress_bot() -> void:
	for slot in Cosmetic.SLOTS:
		var choices := CosmeticRegistry.all().filter(func(c: Cosmetic) -> bool: return c.slot == slot and is_unlocked(c))
		if choices.is_empty() or randf() < 0.25:
			continue
		var cosmetic: Cosmetic = choices.pick_random()
		_equipped_changed = true
		_data["equipped"][slot] = cosmetic.id
