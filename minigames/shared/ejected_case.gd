extends Node3D
## Ausgeworfene Hülse (oder ganze Patrone): fliegt in hohem Bogen nach rechts, dreht sich,
## klimpert beim Aufkommen, springt einmal und bleibt kurz liegen. Ohne Physik-Engine.

const Kar98k := preload("res://minigames/shared/kar98k.gd")
const GRAVITY := 9.8
const LIFETIME := 4.0

var velocity := Vector3.ZERO
var spin := Vector3.ZERO
var ground_y := 0.0
var _bounces := 0
var _age := 0.0


## spent: leere Hülse (sonst ganze Patrone). Erst velocity und ground_y setzen, dann einhängen.
func _init(spent := true) -> void:
	top_level = true # Position = Weltposition
	add_child(Kar98k.make_cartridge(spent))
	spin = Vector3(randf_range(-25.0, -15.0), randf_range(-8.0, 8.0), randf_range(-6.0, 6.0))


func _process(delta: float) -> void:
	_age += delta
	if _age > LIFETIME:
		queue_free()
		return
	if _bounces >= 2:
		return
	velocity.y -= GRAVITY * delta
	position += velocity * delta
	rotation += spin * delta
	if position.y <= ground_y + 0.006 and velocity.y < 0.0:
		position.y = ground_y + 0.006
		if _bounces == 0:
			Sfx.play_at("huelse", global_position, -12.0, 9.0, 0.08)
		_bounces += 1
		velocity = Vector3(velocity.x * 0.35, -velocity.y * 0.3, velocity.z * 0.35)
		spin *= 0.3
		if _bounces >= 2:
			rotation = Vector3(0, rotation.y, 0) # liegt flach am Boden
