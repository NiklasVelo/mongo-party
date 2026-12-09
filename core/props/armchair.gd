class_name Armchair
extends Node3D
## Sessel aus Quadern: Gestell (Füße, Sockel, Rücken- und Armlehnen) und Polster.
## Vorderseite zeigt nach -Z (wie bei Character). Eine Figur mit anim = "sit"
## sitzt richtig, wenn sie an SIT_OFFSET (relativ zum Sessel) steht.

## Position einer sitzenden Character-Figur relativ zum Sessel.
const SIT_OFFSET := Vector3(0, 0.42, -0.08)

var _frame_mat := StandardMaterial3D.new()
var _leg_mat := StandardMaterial3D.new()
var _cushion_mat := StandardMaterial3D.new()


func _ready() -> void:
	for mat in [_frame_mat, _leg_mat, _cushion_mat]:
		mat.roughness = 0.9
	for part in ["Base", "Back", "ArmL", "ArmR"]:
		(get_node(part) as MeshInstance3D).material_override = _frame_mat
	for part in ["LegFL", "LegFR", "LegBL", "LegBR"]:
		(get_node(part) as MeshInstance3D).material_override = _leg_mat
	for part in ["Seat", "BackCushion", "ArmPadL", "ArmPadR"]:
		(get_node(part) as MeshInstance3D).material_override = _cushion_mat
	set_colors(Color(0.3, 0.3, 0.38), Color(0.75, 0.75, 0.8))


## Gestell- und Polsterfarbe setzen.
func set_colors(frame: Color, cushion: Color) -> void:
	_frame_mat.albedo_color = frame
	_leg_mat.albedo_color = frame.darkened(0.5)
	_cushion_mat.albedo_color = cushion
