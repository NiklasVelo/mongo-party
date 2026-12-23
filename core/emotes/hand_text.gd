extends Label3D
## Zahl an einer Hand (Emote-Felder hand_l und hand_r): je höher die Hand, desto größer. Das Skript steckt am
## Namensschild der Figur (character.tscn), weil Character die Zahlen davon kopiert. Es wirkt nur an einem Arm, am
## Namensschild selbst und an anderen Kopien tut es nichts.

const SMALL := 1.0
const BIG := 1.9


func _ready() -> void:
	set_process(is_hand_text())


func _process(_delta: float) -> void:
	scale = Vector3.ONE * size_at(get_parent())


func is_hand_text() -> bool:
	return get_parent() != null and str(get_parent().name) in ["ArmL", "ArmR"]


## Größe der Zahl zur Haltung des Arms: hängt er oder zeigt er schräg nach unten SMALL, schräg nach oben BIG.
static func size_at(arm: Node3D) -> float:
	return lerpf(SMALL, BIG, smoothstep(-0.55, 0.45, -arm.transform.basis.y.normalized().y))
