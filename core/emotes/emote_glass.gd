extends Node3D
## Das leere Shotglas des Emotes „Demon Shot“ nach dem Trinken: fliegt aus der Hand zur Seite, springt einmal auf,
## bleibt kurz liegen und schrumpft weg. Nur Optik, keine Kollision, keine Spielwirkung; jeder Rechner wirft es selbst
## (das Emote kommt schon übers Netz). Hängt wie der Haufen (emote_heap.gd) am nächsten Vorfahren der Figur, der kein
## Körper ist: läuft also nicht mit und verschwindet mit Minispiel bzw. Lobby. Lebt nur
## rund zwei Sekunden, braucht deshalb keine Obergrenze.

const EmoteHeap := preload("res://core/emotes/emote_heap.gd")
const EmoteButt := preload("res://core/emotes/emote_butt.gd")

const GRAVITY := 9.8
## Höchstens so lange in der Luft (fällt es z. B. in einen Abgrund, verschwindet es danach).
const MAX_FLIGHT := 2.0
## Der eine Hüpfer: So viel Tempo bleibt nach oben und nach vorn
const BOUNCE_UP := 0.4
const BOUNCE_ON := 0.45
## Liegt so lange (s), dann schrumpft es weg
const LIE_TIME := 0.5
const FADE_TIME := 0.2
## Drehung im Flug (Bogenmaß je s) um die Querachse der Wurfrichtung
const SPIN := 13.0

var velocity := Vector3.ZERO
var ground_y := 0.0
var landed := false
var _radius := 0.0
var _bounced := false
var _flight := 0.0
var _age := 0.0
var _spin := SPIN
var _lying := Quaternion.IDENTITY


## Nimmt glass aus der Hand und wirft es mit start_velocity (Welt) weg. radius: halbe Dicke, so hoch liegt es.
static func toss(figure: Node3D, glass: Node3D, start_velocity: Vector3, radius: float) -> Node3D:
	var parent := EmoteHeap._home(figure)
	if parent == null:
		glass.queue_free()
		return null
	var from := Transform3D(glass.global_basis.orthonormalized(), glass.global_position)
	var flying: Node3D = (load("res://core/emotes/emote_glass.gd") as GDScript).new()
	flying.name = "GeworfenesGlas"
	flying.velocity = start_velocity
	flying.ground_y = EmoteButt.find_ground(figure, from.origin, start_velocity)
	flying._radius = radius
	parent.add_child(flying)
	flying.global_transform = from
	glass.get_parent().remove_child(glass)
	flying.add_child(glass)
	glass.transform = Transform3D.IDENTITY
	return flying


func _process(delta: float) -> void:
	if landed:
		_lie(delta)
		return
	_flight += delta
	velocity.y -= GRAVITY * delta
	var across := Vector3(velocity.z, 0, -velocity.x)
	if across.length() > 0.01:
		global_rotate(across.normalized(), _spin * delta)
	global_position += velocity * delta
	if global_position.y <= ground_y + _radius and velocity.y < 0.0:
		global_position.y = ground_y + _radius
		if _bounced:
			_land()
		else:
			_bounced = true
			velocity = Vector3(velocity.x * BOUNCE_ON, -velocity.y * BOUNCE_UP, velocity.z * BOUNCE_ON)
			_spin *= 0.6
	elif _flight > MAX_FLIGHT:
		queue_free()


## Liegt auf der Seite: die Achse auf dem kürzesten Weg in die Waagerechte
func _land() -> void:
	landed = true
	var axis := global_basis.y.normalized()
	var flat := Vector3(axis.x, 0, axis.z)
	flat = flat.normalized() if flat.length() > 0.05 else Vector3.RIGHT
	_lying = Quaternion(axis, flat) * global_basis.get_rotation_quaternion()


func _lie(delta: float) -> void:
	_age += delta
	quaternion = quaternion.slerp((get_parent() as Node3D).global_basis.get_rotation_quaternion().inverse() * _lying
			if get_parent() is Node3D else _lying, 1.0 - exp(-25.0 * delta))
	if _age > LIE_TIME:
		var left := 1.0 - (_age - LIE_TIME) / FADE_TIME # Größe statt Transparenz: keine neue Shader-Variante
		scale = Vector3.ONE * maxf(0.01, left)
		if left <= 0.0:
			queue_free()
