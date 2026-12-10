extends Node3D
## Einfaches Scharfschützengewehr aus Quadern, Mündung zeigt nach -Z. Für die Figur in der
## Welt und (verkleinert) als Ansicht vor der Ego-Kamera.

const GunWoodShader := preload("res://minigames/scharfschuetzen/gun_wood.gdshader")
const PARTS: Array = [ # [Größe, Position, Holz?]
	[Vector3(0.08, 0.13, 0.32), Vector3(0, -0.03, 0.2), true],     # Kolben
	[Vector3(0.07, 0.09, 0.34), Vector3(0, 0, -0.12), false],      # Gehäuse
	[Vector3(0.07, 0.08, 0.3), Vector3(0, -0.012, -0.4), true],    # Vorderschaft
	[Vector3(0.035, 0.035, 0.6), Vector3(0, 0.01, -0.7), false],   # Lauf
	[Vector3(0.06, 0.06, 0.3), Vector3(0, 0.1, -0.12), false],     # Zielfernrohr
	[Vector3(0.03, 0.06, 0.05), Vector3(0, -0.07, -0.06), false],  # Abzug
]


func _init() -> void:
	var wood := ShaderMaterial.new()
	wood.shader = GunWoodShader
	wood.set_shader_parameter("albedo", Color(0.42, 0.26, 0.14))
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.16, 0.16, 0.18)
	metal.metallic = 0.75
	metal.roughness = 0.38
	for part: Array in PARTS:
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		mesh.mesh = box
		mesh.position = part[1]
		mesh.material_override = wood if part[2] else metal
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mesh)
