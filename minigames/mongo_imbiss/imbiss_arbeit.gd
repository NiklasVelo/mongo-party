extends Node3D
## Die Figur hinter der Theke bei der Arbeit (nur Bild): Für jedes Gericht dreht sie sich zu Grill, Pommes oder Limo, greift
## zu und reicht es dem vordersten Kunden hinüber; Ratten schlägt sie vom Tresen. Hängt an der Bude (imbiss_stand.gd).
## Was gerade gereicht wird, liest jeder Rechner aus dem Stand der Schlangen (mongo_imbiss.gd, _show_work).

const Stand := preload("res://minigames/mongo_imbiss/imbiss_stand.gd")
const Rules := preload("res://minigames/mongo_imbiss/imbiss_rules.gd")

## Greifen, dann hinüberreichen (s). Kürzer als zwei schnelle Klicks auseinanderliegen.
const GRAB := 0.13
const HAND := 0.24
## Wo die Gerichte auf dem Tresen liegen (wie in imbiss_stand.gd), nach Rules.Item
const PLACES: Array[Vector3] = [Vector3(-0.62, 1.28, 0.3), Vector3(0.7, 1.12, 0.48), Vector3(0.5, 1.12, 0.2)]
const CUSTOMER := Vector3(0, 0.95, 1.2)
const FRONT := PI # Figur blickt nach -Z, die Kunden stehen bei +Z

var _character: Character
var _age := -1.0 # -1: nichts zu tun
var _item := 0
var _dish: Node3D


func build(character: Character) -> void:
	_character = character


## Ein Gericht ausgeben. Kommt das nächste, bevor dieses drüben ist, geht es sofort damit weiter.
func serve(item: int) -> void:
	if _character == null:
		return
	_drop_dish()
	_item = clampi(item, 0, PLACES.size() - 1)
	_age = 0.0
	_dish = Stand.make_item(_item)
	_dish.position = PLACES[_item]
	add_child(_dish)


## Eine Ratte vom Tresen schlagen.
func swat() -> void:
	if _character:
		_character.strike()


func is_busy() -> bool:
	return _age >= 0.0


## Aufhören (Feierabend, oder die Ratten sind da).
func rest() -> void:
	_drop_dish()
	_age = -1.0
	if _character:
		_character.holds_item = false
		_character.rotation.y = FRONT


func _process(delta: float) -> void:
	if _age < 0.0 or not is_instance_valid(_character):
		return
	_age += delta
	if _age >= GRAB + HAND:
		rest()
		return
	var spot := PLACES[_item]
	var way := spot - _character.position
	var turned := atan2(-way.x, -way.z)
	if _age < GRAB:
		_character.rotation.y = lerp_angle(_character.rotation.y, turned, 1.0 - exp(-40.0 * delta))
		return
	var t := smoothstep(0.0, 1.0, (_age - GRAB) / HAND)
	_character.holds_item = true # beide Arme nach vorn
	_character.rotation.y = lerp_angle(turned, FRONT, t)
	_dish.position = spot.lerp(CUSTOMER, t) + Vector3.UP * sin(t * PI) * 0.3


func _drop_dish() -> void:
	if _dish:
		_dish.queue_free()
		_dish = null
