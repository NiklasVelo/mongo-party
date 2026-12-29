class_name CharacterPreview
extends NativeViewport
## Große, mit der Maus drehbare Figur (Shop, Etappe 7b). Zeigt Getragenes plus ein Anprobe-Stück;
## Autos im Kart, Flugzeuge im Flieger, Kamera je Platz passend.

const CharacterScene := preload("res://core/character/character.tscn")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const Kart := preload("res://minigames/kartrennen/kart.gd")
const Biplane := preload("res://minigames/flieger/biplane.gd")
const PlayerColors := preload("res://core/player_colors.gd")
const PreviewFraming := preload("res://ui/preview_framing.gd")
const MenuPad := preload("res://ui/menu_pad.gd")
const PLANE_SCALE := 0.42

var character: Character
var _kart: Kart
var _plane: Biplane
var _turntable: Node3D
var _camera: Camera3D
var _time := 0.0
var _turned := false
var _slot := "hair"


func _init() -> void:
	super()
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	tooltip_text = "Ziehen zum Drehen"


func _ready() -> void:
	super()
	gui_input.connect(_on_input)
	resized.connect(_frame_camera)
	viewport.own_world_3d = true
	viewport.transparent_bg = true
	var stage := Node3D.new()
	viewport.add_child(stage)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.58, 0.7)
	var world_env := WorldEnvironment.new()
	world_env.environment = env
	stage.add_child(world_env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, PI - 0.5, 0)
	sun.light_energy = 1.15
	stage.add_child(sun)
	# runder Sockel
	var base := MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = 0.9
	disc.bottom_radius = 0.95
	disc.height = 0.12
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.22, 0.5)
	disc.material = mat
	base.mesh = disc
	base.position.y = -0.06
	stage.add_child(base)
	var color := PlayerColors.get_color(PreferredColor.current())
	_turntable = Node3D.new()
	stage.add_child(_turntable)
	character = CharacterScene.instantiate()
	_turntable.add_child(character)
	character.set_name_visible(false)
	character.set_color(color)
	_kart = Kart.new()
	_kart.build(0, color)
	_turntable.add_child(_kart)
	_kart.character.set_name_visible(false)
	_kart.character.set_color(color)
	_plane = Biplane.new()
	_turntable.add_child(_plane)
	_plane.build(0, color)
	_plane.set_hitboxes(false)
	_plane.character.set_name_visible(false)
	_plane.character.set_color(color)
	_plane.scale = Vector3.ONE * PLANE_SCALE
	_plane.position.y = 1.2 * PLANE_SCALE
	_camera = Camera3D.new()
	_camera.fov = 38.0
	_camera.current = true
	stage.add_child(_camera)
	show_outfit(CosmeticProgress.get_equipped(), "hair")


## outfit: { Platz: Kennung } wie getragen; slot bestimmt Kart/Flieger/Kamera.
func show_outfit(outfit: Dictionary, slot: String) -> void:
	character.set_cosmetics(outfit)
	_kart.set_cosmetics(outfit)
	_kart.character.set_cosmetics(outfit)
	_plane.set_cosmetics(outfit)
	_plane.character.set_cosmetics(outfit)
	var driving := slot == Cosmetic.KART_SLOT
	var flying := slot == Cosmetic.PLANE_SLOT
	character.visible = not driving and not flying
	_kart.visible = driving
	_plane.visible = flying
	_slot = slot
	_frame_camera()


## Kamera so weit weg, dass Figur (bzw. Kart/Flieger) samt Sockel ganz zu sehen ist.
func _frame_camera() -> void:
	if _camera == null:
		return
	var aspect := size.x / maxf(size.y, 1.0)
	if _slot == Cosmetic.KART_SLOT or _slot == Cosmetic.PLANE_SLOT:
		PreviewFraming.frame(_camera, PreviewFraming.VEHICLE, -0.3, aspect)
	elif _slot == Cosmetic.FEET_SLOT:
		PreviewFraming.frame(_camera, PreviewFraming.FEET, -0.28, aspect)
	else:
		PreviewFraming.frame(_camera, PreviewFraming.FIGURE, -0.06, aspect)


func _process(delta: float) -> void:
	if _turntable == null:
		return
	var turn := MenuPad.turn()
	if turn != 0.0:
		_turned = true
		_turntable.rotation.y += turn * delta
	if not _turned:
		_time += delta
		_turntable.rotation.y = sin(_time * 0.7) * 0.6
	if _plane.visible:
		_plane.spin_propeller(delta, 0.3)


func _on_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		_turned = true
		_turntable.rotation.y += event.relative.x * 0.012
