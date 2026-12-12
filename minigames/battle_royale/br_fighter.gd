extends RefCounted
## Nur Server: Inventar (Messer + 5 Plätze), Munition, Feuerrate, Nachladen und Benutzen eines Spielers.
## Reine Rechnung; „now“ ist die Spieluhr in Sekunden.

const Rules := preload("res://minigames/battle_royale/br_rules.gd")

## Je Platz ein Gegenstand (siehe br_rules.gd) oder {}.
var slots: Array = []
var selected := 0
## Nachladen / Benutzen läuft bis zu dieser Zeit (-1 = gar nicht).
var reload_end := -1.0
var use_end := -1.0
## Muss dem Besitzer neu geschickt werden.
var dirty := true
var _next_fire := 0.0


func _init() -> void:
	for i in Rules.SLOTS:
		slots.append({})
	slots[Rules.KNIFE_SLOT] = Rules.make_item("knife")


func item() -> Dictionary:
	return slots[selected]


func is_using() -> bool:
	return use_end >= 0.0


## Anderen Platz nehmen. Bricht Nachladen und Benutzen ab.
func select(slot: int) -> bool:
	if slot < 0 or slot >= slots.size() or slot == selected:
		return false
	selected = slot
	cancel()
	return true


## Zwei Plätze tauschen. Was man in der Hand hat, bleibt dort (selected wandert mit), Nachladen und
## Benutzen laufen weiter. Ist die Hand leer, bleibt der Platz gewählt und bekommt den Gegenstand.
func swap(a: int, b: int) -> bool:
	if a == b or mini(a, b) < 0 or maxi(a, b) >= slots.size() or (slots[a].is_empty() and slots[b].is_empty()) \
			or Rules.KNIFE_SLOT in [a, b]: # das Messer bleibt auf seinem Platz
		return false
	selected = selected_after_swap(slots, selected, a, b)
	var moved: Dictionary = slots[a]
	slots[a] = slots[b]
	slots[b] = moved
	dirty = true
	return true


## Gewählter Platz, nachdem a und b getauscht sind (p_slots: Stand davor). Auch der Client rechnet so.
static func selected_after_swap(p_slots: Array, chosen: int, a: int, b: int) -> int:
	if (chosen != a and chosen != b) or p_slots[chosen].is_empty():
		return chosen
	return b if chosen == a else a


func cancel() -> void:
	reload_end = -1.0
	use_end = -1.0
	dirty = true


## Passt der Gegenstand ohne Tausch hinein? Sonst würde take_in den gewählten Platz tauschen.
func has_room_for(new_item: Dictionary) -> bool:
	return slots.has({}) or (not Rules.is_weapon(new_item) and slots.any(func(s: Dictionary) -> bool:
		return s.get("kind") == new_item["kind"] and s["count"] < Rules.ITEMS[new_item["kind"]]["stack"]))


## Gegenstand aufnehmen. Liefert, was dafür auf den Boden kommt (Rest oder Getauschtes) oder {}.
func take_in(new_item: Dictionary) -> Dictionary:
	var left := new_item.duplicate()
	dirty = true
	if not Rules.is_weapon(left):
		var stack: int = Rules.ITEMS[left["kind"]]["stack"]
		var before: int = left["count"]
		for slot: Dictionary in slots:
			if slot.get("kind") == left["kind"]:
				var moved := mini(stack - slot["count"], left["count"])
				slot["count"] += moved
				left["count"] -= moved
		if left["count"] <= 0:
			return {}
		# Voll: den Rest liegen lassen, statt den angebrochenen Platz zu tauschen
		if not slots.has({}) and (left["count"] < before or item().get("kind") == left["kind"]):
			return left
	var free := slots.find({})
	if item().is_empty():
		free = selected
	if free >= 0:
		slots[free] = left
		if Rules.is_knife(item()): # aus der Messerhand gleich zugreifen
			selected = free
			cancel()
		return {}
	if selected == Rules.KNIFE_SLOT: # Messer in der Hand: nichts tauschen, liegen lassen
		return left
	var old := item()
	slots[selected] = left
	cancel()
	return old


## Gewählten Gegenstand ablegen.
func drop_selected() -> Dictionary:
	var old := item()
	if Rules.is_knife(old):
		return {}
	if not old.is_empty():
		slots[selected] = {}
		cancel()
	return old


## Alles ablegen (ausgeschieden). Das Messer bleibt nie liegen.
func drop_all() -> Array:
	var all := slots.filter(func(s: Dictionary) -> bool: return not s.is_empty() and not Rules.is_knife(s))
	for i in slots.size():
		if not Rules.is_knife(slots[i]):
			slots[i] = {}
	cancel()
	return all


## Schuss abgeben, wenn Waffe, Munition und Feuerrate es erlauben.
func try_fire(now: float) -> bool:
	if not Rules.is_weapon(item()) or is_using() or reload_end >= 0.0:
		return false
	if item()["ammo"] <= 0:
		start_reload(now)
		return false
	if not _rate_ok(now, Rules.WEAPONS[item()["kind"]]["cooldown"]):
		return false
	item()["ammo"] -= 1
	dirty = true
	if item()["ammo"] <= 0:
		start_reload(now)
	return true


## Messerstich, wenn das Messer in der Hand ist und die Pause um ist.
func try_stab(now: float) -> bool:
	if not Rules.is_knife(item()) or is_using() or not _rate_ok(now, Rules.KNIFE["cooldown"]):
		return false
	return true


func try_throw(now: float) -> bool:
	if item().get("kind") != "grenade" or is_using() or not _rate_ok(now, Rules.GRENADE_COOLDOWN):
		return false
	_consume()
	return true


func start_reload(now: float) -> bool:
	if not Rules.is_weapon(item()) or reload_end >= 0.0 or is_using():
		return false
	var weapon: Dictionary = Rules.WEAPONS[item()["kind"]]
	if item()["ammo"] >= weapon["mag"] or item()["reserve"] == 0:
		return false
	reload_end = now + weapon["reload"]
	dirty = true
	return true


## Heilung oder Schild benutzen, wenn es etwas bringt.
func start_use(now: float, health: float, shield: float) -> bool:
	if is_using():
		return false
	match item().get("kind"):
		"bandage", "medkit":
			if health >= Rules.MAX_HEALTH:
				return false
		"shield":
			if shield >= Rules.MAX_SHIELD:
				return false
		_:
			return false
	use_end = now + Rules.ITEMS[item()["kind"]]["use"]
	dirty = true
	return true


## Nachladen abschließen. Liefert die Art des gerade fertig benutzten Gegenstands oder "".
func tick(now: float) -> String:
	if reload_end >= 0.0 and now >= reload_end:
		reload_end = -1.0
		dirty = true
		var it := item()
		var need: int = Rules.WEAPONS[it["kind"]]["mag"] - it["ammo"]
		if it["reserve"] >= 0:
			need = mini(need, it["reserve"])
			it["reserve"] -= need
		it["ammo"] += need
	if use_end >= 0.0 and now >= use_end:
		use_end = -1.0
		var kind: String = item()["kind"]
		_consume()
		return kind
	return ""


## Wirkung eines benutzten Gegenstands: neue Werte als [Leben, Schild].
static func apply_use(kind: String, health: float, shield: float) -> Array:
	match kind:
		"bandage":
			health = minf(Rules.MAX_HEALTH, health + Rules.BANDAGE_HEALTH)
		"medkit":
			health = Rules.MAX_HEALTH
		"shield":
			shield = minf(Rules.MAX_SHIELD, shield + Rules.SHIELD_POTION)
	return [health, shield]


func _consume() -> void:
	item()["count"] -= 1
	if item()["count"] <= 0:
		slots[selected] = {}
	dirty = true


## Auf Dauer nie schneller als cooldown; ein einzelner Schuss darf etwas zu früh ankommen.
func _rate_ok(now: float, cooldown: float) -> bool:
	if now < _next_fire - Rules.TIME_GRACE:
		return false
	_next_fire = maxf(_next_fire, now) + cooldown
	return true
