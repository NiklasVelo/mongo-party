extends Node
## Kosmetik des lokalen Spielers (Autoload "CosmeticProgress"): zeigt den Stand an, den der
## Konto-Dienst führt (Account), und speichert dort die getragenen Stücke.
##
## Auf dem Rechner liegt je Konto nur der zuletzt gesehene Stand als Cache (schneller Start).
## Testbots (Gäste) bekommen ihren Startstand vom Server (PlayerProfiles).

const CmdLine := preload("res://core/cmdline.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const CosmeticStats := preload("res://core/cosmetics/cosmetic_stats.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const Unlockable := preload("res://core/unlockable.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const UnlockToast := preload("res://ui/unlock_toast.gd")
const BattlePassBanner := preload("res://ui/battle_pass_banner.gd")
const BattlePass := preload("res://core/battle_pass/battle_pass.gd")

## Auswahl oder Fortschritt hat sich geändert.
signal changed

## Erst nach dieser Pause geht eine Auswahl an den Server (Durchklicken im Menü).
const SEND_DELAY := 0.3

var _data: Dictionary = CosmeticStats.normalize(null)
var _last_phase := -1
## Auswahl geändert, der Server weiß es noch nicht.
var _equipped_changed := false
## Emote-Rad geändert, der Konto-Dienst weiß es noch nicht.
var _wheel_changed := false
## Battle Pass: bis zu dieser Stufe hat der Spieler die Belohnungen im Fenster abgeholt (-1: noch
## nie einen Stand gesehen). Vergeben hat sie der Server schon; das Abholen ist nur die Feier dazu
## und liegt deshalb auf diesem Rechner.
var _pass_claimed := -1
## EP, bis zu denen die Leiste im Fenster schon gewachsen ist (-1: noch nie gezeigt)
var _pass_bar_xp := -1
## Stufen, deren Stück man schon hatte (dafür gab es Münzen)
var _pass_owned: Array[int] = []
var _send_timer: Timer
var _toast: UnlockToast
var _banner: BattlePassBanner
## Testbots und der dedizierte Server speichern nichts.
var _persistent := true


func _ready() -> void:
	if CmdLine.has_flag("server"):
		return
	_persistent = not CmdLine.has_flag("bot")
	if not _persistent:
		_dress_bot()
	CosmeticStats.collect_unlocks(_data) # die Stücke von Anfang an
	_last_phase = GameManager.phase
	_send_timer = Timer.new()
	_send_timer.one_shot = true
	_send_timer.wait_time = SEND_DELAY
	_send_timer.timeout.connect(_send)
	add_child(_send_timer)
	GameManager.state_changed.connect(_on_state_changed)
	_setup_account.call_deferred() # Account ist ein späterer Autoload


# --- Konto -------------------------------------------------------------------------------
# Der Konto-Dienst führt den Fortschritt. Das Menü liest ihn über /v1/me (Account.refresh),
# Anziehen geht über /v1/me/equipped, auch ohne Server. Ein verbundener Server holt sich danach das
# Getragene selbst beim Dienst. Der Cache auf dem Rechner liegt je Konto.

func _setup_account() -> void:
	if not _persistent:
		return
	Account.progress_changed.connect(_on_account_progress)
	Account.logged_in.connect(_on_account_switch)
	Account.logged_out.connect(_on_account_switch)
	_on_account_switch()


## Anderes Konto (oder keines): dessen Cache laden.
func _on_account_switch() -> void:
	_data = CosmeticStats.normalize(null)
	_pass_claimed = -1
	_pass_bar_xp = -1
	_pass_owned.clear()
	_equipped_changed = false
	_wheel_changed = false
	if Account.account_key() != "" and Account.is_logged_in():
		_load()
	CosmeticStats.collect_unlocks(_data)
	changed.emit()
	if not Account.progress.is_empty():
		_on_account_progress(Account.progress)


func _on_account_progress(data: Dictionary) -> void:
	apply_server_state(data, [], false)


# --- Für die Oberfläche --------------------------------------------------------------

## Für Kosmetik und Emotes.
func is_unlocked(cosmetic: Unlockable) -> bool:
	# Zum Ansehen beim Entwickeln: --unlock-all (zum Tragen auch beim Server)
	if PlayerProfiles.unlocks_everything():
		return true
	if is_unclaimed(cosmetic):
		return false
	return CosmeticStats.is_unlocked(cosmetic, _data)


## Fortschritt [erreicht, nötig]
func get_progress(cosmetic: Unlockable) -> Array[int]:
	return CosmeticStats.progress(cosmetic, _data)


func unlocked_count() -> int:
	var count := 0
	for cosmetic in CosmeticRegistry.all():
		count += 1 if is_unlocked(cosmetic) else 0
	return count


## Battle Pass, wie ihn der Server führt: { xp, tier, coins, earned } (BattlePass.normalize)
func get_pass() -> Dictionary:
	return _data["pass"].duplicate()


## Erreichte Stufen, deren Belohnung noch im Battle-Pass-Fenster wartet.
func unclaimed_tiers() -> Array[int]:
	var tiers: Array[int] = []
	if _pass_claimed >= 0:
		tiers.assign(range(_pass_claimed + 1, int(_data["pass"]["tier"]) + 1))
	return tiers


## Liegt das Stück noch zum Abholen im Battle Pass? (Was man schon trägt oder hatte, nicht.)
func is_unclaimed(cosmetic: Unlockable) -> bool:
	var tier := BattlePass.tier_of(cosmetic.id)
	return tier > 0 and unclaimed_tiers().has(tier) and not _pass_owned.has(tier) \
			and (cosmetic.is_emote() or _data["equipped"].get(cosmetic.slot) != cosmetic.id)


## Münzen, die es auf dieser Stufe gab (auch der Ersatz für ein schon vorhandenes Stück).
func tier_coins(tier: int) -> int:
	return BattlePass.reward_coins(tier) + (BattlePass.OWNED_COINS if _pass_owned.has(tier) else 0)


## Mongo-Münzen ohne die noch nicht abgeholten.
func get_claimed_coins() -> int:
	var coins: int = _data["pass"]["coins"]
	for tier in unclaimed_tiers():
		coins -= tier_coins(tier)
	return maxi(coins, 0)


## Belohnungen bis zu dieser Stufe abgeholt.
func claim_tier(tier: int) -> void:
	var before := _pass_claimed
	_pass_claimed = maxi(_pass_claimed, mini(tier, _data["pass"]["tier"]))
	_pass_owned.assign(_pass_owned.filter(func(t: int) -> bool: return t > _pass_claimed))
	_save()
	changed.emit()
	# Ein Emote kommt beim Abholen auf den ersten freien Platz eines selbst belegten Rads
	for claimed in range(before + 1, _pass_claimed + 1):
		var item := BattlePass.reward_cosmetic(claimed)
		if item and item.is_emote() and has_own_wheel():
			add_to_wheel(item.id)


func get_pass_bar_xp() -> int:
	return _pass_bar_xp


func set_pass_bar_xp(xp: int) -> void:
	if xp != _pass_bar_xp:
		_pass_bar_xp = xp
		_save()


## Neuen Stand einordnen, bevor er angezeigt wird.
func _note_tiers(new_tiers: Array[int], owned_before: Array) -> void:
	var tier: int = _data["pass"]["tier"]
	if _pass_claimed < 0:
		_pass_claimed = maxi(tier - new_tiers.size(), 0) # neuer Rechner: Altes nicht noch einmal feiern
	elif not new_tiers.is_empty():
		_pass_claimed = mini(_pass_claimed, int(new_tiers.min()) - 1) # anderer Server mit kleinerem Stand
	for new_tier in new_tiers:
		var cosmetic := BattlePass.reward_cosmetic(new_tier)
		if cosmetic and owned_before.has(cosmetic.id) and not _pass_owned.has(new_tier):
			_pass_owned.append(new_tier)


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


# --- Emote-Rad ---------------------------------------------------------------------------
# Die Belegung liegt im Konto (/v1/me/emotes). Ohne eigene Belegung liegen alle freigeschalteten
# Emotes nach order auf dem Rad (CosmeticStats.wheel).

## Das Rad: CosmeticStats.WHEEL_SLOTS Plätze, je die Kennung eines freigeschalteten Emotes oder "".
func get_emote_wheel() -> Array[String]:
	var wheel := CosmeticStats.wheel(_data, PlayerProfiles.unlocks_everything())
	for i in wheel.size(): # noch nicht im Battle Pass abgeholt: Platz bleibt so lange leer
		if wheel[i] != "" and not is_unlocked(EmoteRegistry.get_emote(wheel[i])):
			wheel[i] = ""
	return wheel


## Das Rad, wie es im Spiel gilt: Trägt man ein Stück mit eigenem Emote (EmoteRegistry.worn_emote, z. B. das
## Gesicht „Ludwig van Beethoven“), liegt das auf Platz 1. Die gespeicherte Belegung (get_emote_wheel) bleibt,
## wie sie ist: Nach dem Ablegen ist das eigene Emote wieder da.
func get_active_wheel() -> Array[String]:
	var result := get_emote_wheel()
	var worn := EmoteRegistry.worn_emote(get_equipped())
	if worn:
		result[0] = worn.id
	return result


## Hat der Spieler das Rad selbst belegt (sonst von selbst nach order)?
func has_own_wheel() -> bool:
	return not _data["emote_wheel"].is_empty()


## Rad neu belegen (Kennung oder "" je Platz); [] = wieder von selbst. Gesperrtes fällt weg.
func set_emote_wheel(wheel: Array) -> void:
	var clean: Array[String] = []
	for id: Variant in wheel.slice(0, CosmeticStats.WHEEL_SLOTS):
		var emote := EmoteRegistry.get_emote(str(id)) if id is String else null
		clean.append(id if emote and is_unlocked(emote) else "")
	var normal := CosmeticStats.normalize_wheel(clean)
	if normal == _data["emote_wheel"]:
		return
	_data["emote_wheel"] = normal
	_wheel_changed = true
	_save()
	changed.emit()
	_send_wheel()


## Emote auf den ersten freien Platz legen (z. B. nach dem Kauf). false: Rad voll oder gesperrt.
func add_to_wheel(id: String) -> bool:
	var wheel := get_emote_wheel()
	if wheel.has(id):
		return true
	var free := wheel.find("")
	var emote := EmoteRegistry.get_emote(id)
	if free < 0 or emote == null or not is_unlocked(emote):
		return false
	wheel[free] = id
	set_emote_wheel(wheel)
	return true


## Mit Konto beim Dienst speichern, danach den Server nachfragen lassen (er prüft jedes Emote).
func _send_wheel() -> void:
	if not _persistent or not Account.is_logged_in():
		_wheel_changed = false
		return
	var wanted: Array = _data["emote_wheel"].duplicate()
	var r: Dictionary = await Account.set_emote_wheel(wanted)
	if not r.ok:
		NetworkManager.log_info("Emote-Rad nicht gespeichert: " + String(r.message))
		return # bleibt markiert, nächster Versuch beim nächsten Stand vom Dienst
	if _data["emote_wheel"] != wanted:
		return # inzwischen schon wieder geändert, der nächste Aufruf läuft
	_wheel_changed = false
	_data["emote_wheel"] = CosmeticStats.normalize_wheel(r.data.get("emote_wheel", wanted))
	_save()
	changed.emit()
	NetworkManager.request_unlock_refresh()


# --- Server informieren ---------------------------------------------------------------

func _send() -> void:
	if _persistent:
		_send_account()
		return
	if not NetworkManager.has_joined():
		return
	var wanted := get_equipped()
	if NetworkManager.get_player_cosmetics(NetworkManager.local_id()) != wanted:
		NetworkManager.request_set_cosmetics(wanted)
	else:
		_equipped_changed = false
		_save()


## Mit Konto: erst beim Dienst speichern, dann den Server bitten, es von dort zu holen.
func _send_account() -> void:
	if not Account.is_logged_in():
		return
	var wanted := get_equipped()
	var r: Dictionary = await Account.set_equipped(wanted)
	if not r.ok:
		NetworkManager.log_info("Kosmetik nicht gespeichert: " + String(r.message))
		return # bleibt markiert, nächster Versuch beim nächsten Anziehen oder in der Lobby
	if not _send_timer.is_stopped() or get_equipped() != wanted:
		return # inzwischen schon wieder umgezogen, der nächste Aufruf kommt
	_equipped_changed = false
	_data["equipped"] = r.data.get("equipped", wanted)
	_save()
	changed.emit()
	if NetworkManager.has_joined() and NetworkManager.get_player_cosmetics(NetworkManager.local_id()) != _data["equipped"]:
		NetworkManager.request_set_cosmetics(_data["equipped"])


func _on_state_changed() -> void:
	if GameManager.phase == _last_phase:
		return
	_last_phase = GameManager.phase
	if GameManager.phase == GameManager.Phase.LOBBY and _equipped_changed:
		_send() # während der Partie Geändertes nachreichen


# --- Stand vom Server -------------------------------------------------------------------

## fresh: gerade freigeschaltete Kennungen. is_answer: Antwort auf eine Auswahl (_send).
func apply_server_state(state: Dictionary, fresh: Array, is_answer: bool) -> void:
	var own: Dictionary = _data["equipped"]
	var own_wheel: Array[String] = _data["emote_wheel"]
	var owned_before: Array = _data["unlocked"].duplicate()
	var xp_before: int = _data["pass"]["xp"]
	var known := _pass_claimed >= 0
	_data = CosmeticStats.normalize(state)
	if is_answer and _send_timer.is_stopped():
		_equipped_changed = false
	if _equipped_changed:
		_data["equipped"] = own # hat Vorrang, bis der Server geantwortet hat
	if _wheel_changed:
		_data["emote_wheel"] = own_wheel # ebenso, bis der Dienst das Rad gespeichert hat
	_note_tiers(BattlePass.fresh_tiers(fresh), owned_before)
	_save()
	changed.emit()
	if not is_answer:
		NetworkManager.log_info("Stand vom Server: %d Stücke, %d Runden" % [unlocked_count(), _data["counts"]["rounds"]])
	if _equipped_changed and not is_answer:
		_send()
	if _wheel_changed and not is_answer:
		_send_wheel()
	for id: Variant in fresh:
		var item := CosmeticStats.find_item(str(id))
		if item == null:
			continue
		NetworkManager.log_info(("Emote freigeschaltet: " if item.is_emote() else "Kosmetik freigeschaltet: ") + item.title)
		if _toast == null:
			_toast = UnlockToast.new()
			add_child(_toast)
		_toast.show_unlock(tr("Emote: %s") % tr(item.title) if item.is_emote() else item.title, item.unlock_text())
	for tier in BattlePass.fresh_tiers(fresh):
		NetworkManager.log_info("Battle Pass: Stufe %d erreicht" % tier)
	if not is_answer and known:
		_show_gain(xp_before, _data["pass"]["xp"], not BattlePass.fresh_tiers(fresh).is_empty())


## Nach Runde oder Partie: Hinweis mit wachsender Leiste. Nicht beim Beitreten, da kommt nur der
## Stand von woanders nach.
func _show_gain(before: int, after: int, new_tier: bool) -> void:
	if after <= before or (GameManager.is_in_lobby() and not new_tier):
		return
	if _banner == null:
		_banner = BattlePassBanner.new()
		add_child(_banner)
	_banner.show_gain(before, after)


# --- Speichern ---------------------------------------------------------------------------

## Cache je Konto (Dateiname mit der Spieler-ID; Altstände mit Kontonummer zieht Account um).
func _path() -> String:
	return Account.COSMETIC_CACHE % Account.account_key().validate_filename()


func _load() -> void:
	var raw := _load_file(_path())
	_equipped_changed = raw.get("equipped_changed", false) is bool and raw.get("equipped_changed", false)
	_wheel_changed = raw.get("wheel_changed", false) is bool and raw.get("wheel_changed", false)
	_data = CosmeticStats.normalize(raw)
	_pass_claimed = _stored_int(raw.get("pass_claimed"))
	_pass_bar_xp = _stored_int(raw.get("pass_bar_xp"))
	if raw.get("pass_owned") is Array:
		for tier: Variant in raw["pass_owned"]:
			_pass_owned.append(_stored_int(tier))


func _stored_int(value: Variant) -> int:
	return int(clampf(float(value), -1.0, BattlePass.MAX_XP)) \
			if (value is float or value is int) and is_finite(float(value)) else -1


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
	if not _persistent or Account.account_key() == "":
		return
	var temp := _path() + ".neu"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		push_warning("Kosmetik-Fortschritt kann nicht gespeichert werden")
		return
	var stored := _data.duplicate()
	stored["equipped_changed"] = _equipped_changed
	stored["wheel_changed"] = _wheel_changed
	stored["pass_claimed"] = _pass_claimed
	stored["pass_bar_xp"] = _pass_bar_xp
	stored["pass_owned"] = _pass_owned
	var ok := file.store_string(JSON.stringify(stored, "\t"))
	file.close()
	if ok:
		DirAccess.rename_absolute(temp, _path())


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
