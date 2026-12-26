class_name Character
extends Node3D
## Die Spielfigur: ein Männchen aus Quadern mit Kugelaugen, in der Spielerfarbe
## und mit dem Spielernamen darüber. Wird in jedem Minispiel verwendet.
##
## Nur Optik: Bewegung und Physik macht z. B. PlayerAvatar.
## Animationen sind prozedural (Gliedmaßen werden per Code gedreht). Über
## `anim` wählt man die Animation:
##   "idle", "run", "jump", "fall", "sit", "cheer", "crouch", "crouch_walk", "aim", "draw_ready", "crawl"
## Blickrichtung ist -Z (wie bei Godot-Kameras).
##
## Benutzung:
##   var c: Character = preload("res://core/character/character.tscn").instantiate()
##   add_child(c)
##   c.setup_for_player(peer_id)
##   c.anim = "run"

const PlayerColors := preload("res://core/player_colors.gd")
const Teams := preload("res://core/teams.gd")
const CosmeticRegistry := preload("res://core/cosmetics/cosmetic_registry.gd")
const Cosmetic := preload("res://core/cosmetics/cosmetic.gd")
const EmoteRegistry := preload("res://core/emotes/emote_registry.gd")
const Emote := preload("res://core/emotes/emote.gd")
const EmoteEffect := preload("res://core/emotes/emote_effect.gd")
const CosmeticMesh := preload("res://core/cosmetics/cosmetic_mesh.gd")
const EmoteHat := preload("res://core/emotes/emote_hat.gd")
const EmoteDust := preload("res://core/emotes/emote_dust.gd")

## Aktuelle Animation.
var anim := "idle"
## Laufgeschwindigkeit 0..1 (steuert Tempo der Laufanimation).
var move_speed := 1.0
## Hält etwas mit beiden Händen vor sich (z. B. ein Gewehr): Arme nach vorn.
var holds_item := false
## Dauer eines Nahkampfschlags (strike()).
const STRIKE_TIME := 0.38

@onready var _model: Node3D = $Model
@onready var _arm_l: Node3D = $Model/ArmL
@onready var _arm_r: Node3D = $Model/ArmR
@onready var _leg_l: Node3D = $Model/LegL
@onready var _leg_r: Node3D = $Model/LegR
@onready var _name_tag: Label3D = $Model/NameTag

var _color := Color.WHITE
## Teamfarbe (transparent = kein Team): färbt Namen und Stirnband.
var _team_color := Color.TRANSPARENT
var _alpha := 1.0
## Rot-Anteil 0..1 (Treffer/Tod, set_red) und das Rot dazu
var _red := 0.0
const HURT_RED := Color(1.0, 0.08, 0.06)
## Getragene Kosmetik { Platz: Kennung } und ihr Spieler (0 = keiner).
var _cosmetics: Dictionary = {}
var _peer_id := 0
var _time := 0.0
## Fortschritt des Nahkampfschlags in Sekunden (-1 = keiner) und ob der Rumpf noch gedreht ist.
var _strike := -1.0
var _twisted := false
var _body_mat := StandardMaterial3D.new()
var _head_mat := StandardMaterial3D.new()
var _leg_mat := StandardMaterial3D.new()
## Umrisslinie (als next_pass der Figurmaterialien, bei Geistern aus)
static var _outline: ShaderMaterial


func _ready() -> void:
	if _outline == null:
		_outline = ShaderMaterial.new()
		_outline.shader = preload("res://core/character/outline.gdshader")
	for mat in [_body_mat, _head_mat, _leg_mat]:
		mat.roughness = 0.8
		# Randlicht: Kanten zur Lichtseite leuchten leicht auf, die Figur hebt sich ab
		mat.rim_enabled = true
		mat.rim = 0.35
		mat.rim_tint = 0.6
		mat.next_pass = _outline
		# Emission immer an (schwarz), damit set_glow keine neue Shader-Variante braucht
		mat.emission_enabled = true
		mat.emission = Color.BLACK
	$Model/Torso.material_override = _body_mat
	$Model/ArmL/Mesh.material_override = _body_mat
	$Model/ArmR/Mesh.material_override = _body_mat
	$Model/Head.material_override = _head_mat
	$Model/LegL/Mesh.material_override = _leg_mat
	$Model/LegR/Mesh.material_override = _leg_mat
	_apply_color()
	# Jede Figur startet an einer anderen Stelle der Animation (wirkt lebendiger).
	_time = randf() * 10.0


## Farbe, Name und (im Team-Modus) Team-Stirnband des Spielers übernehmen.
func setup_for_player(peer_id: int) -> void:
	set_color(NetworkManager.get_player_color(peer_id))
	set_display_name(NetworkManager.get_player_name(peer_id))
	var team := GameManager.get_team_of(peer_id)
	if team >= 0:
		set_team_color(Teams.team_color(team))
	_peer_id = peer_id
	set_cosmetics(NetworkManager.get_player_cosmetics(peer_id))
	if not NetworkManager.players_changed.is_connected(_on_players_changed):
		NetworkManager.players_changed.connect(_on_players_changed)
	if not NetworkManager.is_dedicated_server() and not NetworkManager.connection_watch.changed.is_connected(_show_connection):
		NetworkManager.connection_watch.changed.connect(_show_connection)
	_show_connection()
	follow_emotes(peer_id)


## Gehört zu keinem Spieler mehr: nichts mehr auf dem Kopf.
func clear_player() -> void:
	_peer_id = 0
	stop_emote()
	set_cosmetics({})


func _on_players_changed() -> void:
	if NetworkManager.players.has(_peer_id):
		set_cosmetics(NetworkManager.get_player_cosmetics(_peer_id))


## Hüte, Masken, Bärte, Kleidung und Schuhe anziehen: { Platz: Kennung } (siehe docs/kosmetik.md). Unbekanntes
## wird übergangen. Nur Optik: keine Kollision, und wo die Figur unsichtbar ist (Ego-Sicht,
## Verstecken), ist es die Kosmetik auch. under_crown: Siegerehrung, Hüte weichen der Krone.
func set_cosmetics(ids: Dictionary, under_crown := false) -> void:
	var clean := CosmeticRegistry.sanitize(ids)
	for vehicle: String in Cosmetic.VEHICLE_SLOTS:
		clean.erase(vehicle) # Auto und Flugzeug gehören nicht auf den Kopf (kart.gd, biplane.gd)
	var shoes: String = clean.get(Cosmetic.FEET_SLOT, "")
	var clothes: String = clean.get(Cosmetic.BODY_SLOT, "")
	var face := CosmeticRegistry.get_cosmetic(clean.get("face", ""))
	if face and face.full_head:
		clean = { "face": face.id }
		if shoes != "":
			clean[Cosmetic.FEET_SLOT] = shoes
		if clothes != "":
			clean[Cosmetic.BODY_SLOT] = clothes
	if under_crown and clean.has("hair") and not CosmeticRegistry.get_cosmetic(clean["hair"]).with_crown:
		clean.erase("hair")
	if clean == _cosmetics or DisplayServer.get_name() == "headless":
		return
	var shoes_changed: bool = shoes != _cosmetics.get(Cosmetic.FEET_SLOT, "")
	var clothes_changed: bool = clothes != _cosmetics.get(Cosmetic.BODY_SLOT, "")
	_cosmetics = clean
	var on_head := clean.duplicate()
	on_head.erase(Cosmetic.FEET_SLOT)
	on_head.erase(Cosmetic.BODY_SLOT)
	var head: Node3D = $Model/Head
	var old := head.get_node_or_null("Cosmetics")
	if old:
		head.remove_child(old)
		old.queue_free()
	if not on_head.is_empty():
		head.add_child(CosmeticMesh.make_node(on_head))
	if shoes_changed:
		_put_on_shoes(CosmeticRegistry.get_cosmetic(shoes))
	if clothes_changed:
		_put_on_clothes(clothes)
	_fit_headband()
	if _alpha < 1.0:
		set_ghost(_alpha)


## Beinlänge (m) aus character.tscn: vom Hüftgelenk bis zum Boden.
const LEG_LENGTH := 0.65
## Gekürzte Beine je Absatzhöhe (alle Figuren teilen sie).
static var _leg_meshes: Dictionary = {}


## Schuhe an beide Beine (null = barfuß). Mit Absatz werden die Beine kürzer, die Figur bleibt
## gleich groß. Die Schuhe hängen am Bein-Mesh, fliegen also bei burst() mit.
func _put_on_shoes(shoes: Cosmetic) -> void:
	var lift := shoes.lift if shoes else 0.0
	var length := LEG_LENGTH - lift
	if not _leg_meshes.has(lift):
		var box := BoxMesh.new()
		box.size = Vector3(0.24, length, 0.26)
		_leg_meshes[lift] = box
	for side: int in [-1, 1]:
		var leg: MeshInstance3D = get_node("Model/LegL/Mesh" if side < 0 else "Model/LegR/Mesh")
		leg.mesh = _leg_meshes[lift]
		leg.position.y = -length / 2.0
		var old := leg.get_node_or_null("Shoes")
		if old:
			leg.remove_child(old)
			old.queue_free()
		if shoes:
			var node := CosmeticMesh.make_node({ shoes.slot: shoes.id }, Color.WHITE, side < 0)
			node.name = "Shoes"
			# Ursprung der Schuhe ist der Boden unter dem Bein
			node.position = Vector3(0.0, -length / 2.0 - lift, 0.0)
			leg.add_child(node)


## Kleidung an den Rumpf ("" = keine). Ursprung ist die Rumpfmitte; sie fliegt bei burst() mit dem Rumpf mit.
## Ärmel (falls die Kleidung welche hat) hängen an den Arm-Meshes, Ursprung ist das Schultergelenk.
func _put_on_clothes(id: String) -> void:
	var torso: Node3D = $Model/Torso
	var old := torso.get_node_or_null("Clothes")
	if old:
		torso.remove_child(old)
		old.queue_free()
	if id != "":
		var node := CosmeticMesh.make_node({ Cosmetic.BODY_SLOT: id })
		node.name = "Clothes"
		torso.add_child(node)
	for side: int in [-1, 1]:
		var arm: MeshInstance3D = get_node("Model/ArmL/Mesh" if side < 0 else "Model/ArmR/Mesh")
		var old_sleeve := arm.get_node_or_null("Sleeves")
		if old_sleeve:
			arm.remove_child(old_sleeve)
			old_sleeve.queue_free()
		var sleeve := CosmeticMesh.make_sleeve(id, side < 0) if id != "" else null
		if sleeve:
			sleeve.position = -arm.position
			arm.add_child(sleeve)


## Das Team-Stirnband liegt über den Haaren, damit man das Team immer erkennt.
func _fit_headband() -> void:
	var band: Node3D = get_node_or_null("Model/Head/Headband")
	if band:
		var face := CosmeticRegistry.get_cosmetic(_cosmetics.get("face", ""))
		var wide := _cosmetics.has("hair") or (face != null and face.full_head)
		band.scale = Vector3(1.24, 1.0, 1.32) if wide else Vector3.ONE


## Stirnband und Name in Teamfarbe (transparente Farbe = kein Team).
func set_team_color(color: Color) -> void:
	_team_color = color
	if is_node_ready():
		_apply_color()
	var band: MeshInstance3D = get_node_or_null("Model/Head/Headband")
	if band == null:
		band = MeshInstance3D.new()
		band.name = "Headband"
		var mesh := BoxMesh.new()
		mesh.size = Vector3(0.56, 0.1, 0.52)
		band.mesh = mesh
		band.position.y = 0.17
		band.material_override = StandardMaterial3D.new()
		$Model/Head.add_child(band)
	band.visible = color.a > 0.0
	(band.material_override as StandardMaterial3D).albedo_color = color
	_fit_headband()


## Leuchten, z. B. für einen brennenden Spieler. energy 0 = aus.
func set_glow(color: Color, energy: float) -> void:
	for mat: StandardMaterial3D in [_body_mat, _head_mat, _leg_mat]:
		mat.emission = color if energy > 0.0 else Color.BLACK
		mat.emission_energy_multiplier = energy


## Halbtransparent darstellen (z. B. andere Spieler im Jump and Run). 1.0 = normal.
func set_ghost(alpha: float) -> void:
	_alpha = alpha
	var ghost := alpha < 1.0
	for node in $Model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.has_meta(CosmeticMesh.OUTLINE_META):
			mesh.visible = not ghost # wie die Umrisslinie der Figur
			continue
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if ghost \
				else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		var mat := mesh.material_override as StandardMaterial3D
		if mat == null:
			# Augen und Pupillen: eigenes Material, damit andere Figuren normal bleiben
			mat = (mesh.get_surface_override_material(0) as StandardMaterial3D).duplicate()
			mesh.material_override = mat
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if ghost else BaseMaterial3D.TRANSPARENCY_DISABLED
		mat.albedo_color.a = alpha
	for mat in [_body_mat, _head_mat, _leg_mat]:
		mat.next_pass = null if ghost else _outline
	$Model/NameTag.modulate.a = 0.4 + 0.6 * alpha
	if is_node_ready():
		_apply_color()


func set_color(color: Color) -> void:
	_color = color
	if is_node_ready():
		_apply_color()


## Text über dem Kopf (z. B. Name, optional mit Team in einer zweiten Zeile).
func set_display_name(text: String) -> void:
	$Model/NameTag.text = text


## Name auch durch Wände sichtbar? (Standard: ja. In Versteck-Spielen für Gegner aus.)
func set_name_through_walls(value: bool) -> void:
	$Model/NameTag.no_depth_test = value


func set_name_visible(value: bool) -> void:
	$Model/NameTag.visible = value


## Symbol für eine schlechte Verbindung über dem Namen. Es hängt am Namensschild: Wo der Name nicht zu sehen ist (er verriete
## ein Versteck), ist es auch das Symbol nicht.
func _show_connection() -> void:
	var bad := _peer_id != 0 and NetworkManager.connection_watch.is_bad(_peer_id)
	var tag: Label3D = $Model/NameTag
	var icon: Sprite3D = tag.get_node_or_null("Connection")
	if icon == null:
		if not bad:
			return
		icon = Sprite3D.new()
		icon.name = "Connection"
		icon.texture = ConnectionIcon.texture()
		icon.pixel_size = tag.pixel_size
		icon.offset.y = 64.0
		icon.billboard = tag.billboard
		icon.fixed_size = tag.fixed_size
		icon.render_priority = tag.render_priority
		icon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		tag.add_child(icon)
	icon.no_depth_test = tag.no_depth_test
	icon.visible = bad


## Rot färben (Treffer, Tod; siehe DeathAnimation.flash_red). 0 = normal, 1 = fast ganz rot.
## Ändert nur Farbwerte, keine Material-Features.
func set_red(amount: float) -> void:
	_red = clampf(amount, 0.0, 1.0)
	if is_node_ready():
		_apply_color()


func _apply_color() -> void:
	var red := HURT_RED
	_body_mat.albedo_color = Color(_color.lerp(red, 0.75 * _red), _alpha)
	_head_mat.albedo_color = Color(_color.lightened(0.25).lerp(red, 0.75 * _red), _alpha)
	_leg_mat.albedo_color = Color(_color.darkened(0.35).lerp(red, 0.75 * _red), _alpha)
	_name_tag.modulate = Color(_team_color if _team_color.a > 0.0 else _color.lightened(0.5), 0.4 + 0.6 * _alpha)


## Körperteile, in die burst() die Figur zerlegt (Pupillen und Stirnband bleiben dran).
const BURST_PARTS: Array[String] = ["Model/Torso", "Model/Head", "Model/ArmL/Mesh", "Model/ArmR/Mesh",
	"Model/LegL/Mesh", "Model/LegR/Mesh", "Model/Head/EyeL", "Model/Head/EyeR"]
## Höhe der Figur (m)
const HEIGHT := 1.87


## Sprengt die Figur auseinander: Jedes Teil fliegt einzeln 5 bis 10 Figurenhöhen hoch, fällt
## mit Physik zurück und verschwindet nach lifetime Sekunden. Nur Optik (auf jedem Rechner
## anders, stößt keine Spieler an). Die Figur selbst muss der Aufrufer ausblenden.
func burst(parent: Node3D, lifetime := 15.0) -> void:
	stop_emote() # ein abgenommener Kopf flöge sonst von der Hand los
	var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
	for path in BURST_PARTS:
		var part: MeshInstance3D = get_node(path)
		var body := RigidBody3D.new()
		body.collision_layer = 0
		body.collision_mask = 1 # nur das Level
		# Ohne Luftwiderstand, sonst stimmt die Flughöhe nicht
		body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
		body.linear_damp = 0.0
		var copy: MeshInstance3D = part.duplicate()
		copy.transform = Transform3D.IDENTITY
		for eye in ["EyeL", "EyeR"]: # fliegen einzeln
			if copy.has_node(eye):
				copy.get_node(eye).free()
		body.add_child(copy)
		var col := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = part.mesh.get_aabb().size
		col.shape = box
		body.add_child(col)
		parent.add_child(body)
		body.global_transform = part.global_transform.orthonormalized()
		# Wurfhöhe h braucht die Startgeschwindigkeit sqrt(2 * g * h)
		var up := sqrt(2.0 * gravity * HEIGHT * randf_range(5.0, 10.0))
		var side := Vector2.from_angle(randf() * TAU) * randf_range(1.5, 4.5)
		body.linear_velocity = Vector3(side.x, up, side.y)
		body.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 14.0
		var tween := body.create_tween()
		tween.tween_interval(lifetime - 0.5)
		tween.tween_property(copy, "scale", Vector3.ONE * 0.01, 0.5)
		tween.tween_callback(body.queue_free)


# --- Emotes ---------------------------------------------------------------------

## Bei diesen Animationen bewegt ein Emote den ganzen Körper, bei allen anderen (Laufen,
## Sitzen, Fallen ...) nur Kopf und Arme.
const EMOTE_FULL_BODY: Array[String] = ["idle", "cheer"]

var _emote: Emote = null
var _emote_time := 0.0
## Körper, Kopf und Name stehen noch anders als ohne Emote.
var _emote_pose := false
var _emote_label: Label3D
## Rufe an den Händen (hängen als Kinder an den Armen, folgen also jedem Bild der Animation)
var _emote_hand_labels: Array[Label3D] = []
var _emote_effect: CPUParticles3D
## Seit so vielen Sekunden bewegt das Emote den ganzen Körper (fließende Emotes blenden erst ein, danach
## folgt die Figur ihnen genau, sonst rutschten Hände und Füße am Boden)
var _emote_full_time := 0.0
## Steht noch so da, wie es nur Turn-Emotes tun: versetzt (shift), Arme/Beine verschoben (reach), Hut platt
var _emote_acrobatic := false
var _hat: EmoteHat
const EMOTE_BLEND_IN := 0.2
## Aus einer Turn-Haltung (kopfüber, liegend, im Sprung) ins nächste Emote: langsamer einblenden, sonst springt die Figur
const EMOTE_BLEND_FAR := 0.4
var _emote_blend := EMOTE_BLEND_IN
## Ruf und Name bei Emotes: Abstand über der Kopfoberkante (m), mindestens aber _tag_rest(). TAG_MIN_GAP gilt sofort,
## auch wenn der Kopf schneller steigt, als das Schild weich folgt.
const TAG_GAP := 0.25
const TAG_MIN_GAP := 0.18
## So viel tiefer steht das Modell im Sitzen
const SIT_HEIGHT := -0.5
const HEAD_HALF := Vector3(0.26, 0.25, 0.24)
const BODY_MIDDLE := Vector3(0, 0.95, 0)
## Wo Ruf und Name gerade stehen (Figur-Koordinaten)
var _tag_at := Vector3.ZERO
## Nächster Eintrag aus Emote.sounds und die Töne, die davon noch laufen
var _next_sound := 0
var _emote_sounds: Array[AudioStreamPlayer3D] = []
## Arm-Mesh ab dem Schultergelenk (character.tscn)
const ARM_MESH_Y := -0.27
@onready var _head: Node3D = $Model/Head
@onready var _head_home: Vector3 = _head.position
@onready var _tag_home: Vector3 = _name_tag.position


## Emotes dieses Spielers mitmachen (setup_for_player tut das von selbst).
func follow_emotes(peer_id: int) -> void:
	_peer_id = peer_id
	if not NetworkManager.emote_played.is_connected(_on_emote_played):
		NetworkManager.emote_played.connect(_on_emote_played)
	# Endlos-Emote, das schon läuft (Figur neu aufgebaut oder Platz gewechselt)
	var running := NetworkManager.get_endless_emote(peer_id)
	if running != "" and (_emote == null or _emote.id != running):
		play_emote(EmoteRegistry.get_emote(running))
	elif running == "" and _emote and _emote.is_endless():
		stop_emote()


## emote_id "" = Endlos-Emote abgebrochen (play_emote(null) hört auf).
func _on_emote_played(id: int, emote_id: String) -> void:
	if id == _peer_id:
		play_emote(EmoteRegistry.get_emote(emote_id))


## Emote abspielen. Nur Optik: Position, Kollision und Steuerung ändern sich nicht.
func play_emote(emote: Emote) -> void:
	var far := _emote_acrobatic and (_model.transform.basis.y.y < 0.7 or _model.position.length() > 0.3)
	_emote_blend = EMOTE_BLEND_FAR if far else EMOTE_BLEND_IN
	stop_emote()
	if emote == null or not is_inside_tree():
		return
	_emote = emote
	_emote_time = 0.0
	_emote_full_time = 0.0
	_next_sound = 0
	if not _emote_pose:
		_tag_at = _tag_rest()
	_emote_pose = true
	if emote.text != "":
		# Wie das Namensschild (gleiche Shader-Variante), eine Zeile darüber
		_emote_label = _name_tag.duplicate()
		_emote_label.auto_translate_mode = AUTO_TRANSLATE_MODE_INHERIT # anders als der Name
		_emote_label.text = emote.text
		_emote_label.visible = true
		_emote_label.modulate = Color(1.0, 0.9, 0.35)
		# Ohne Namensschild (Siegerthron) an dessen Platz, sonst läge der Ruf dort in der Anzeige
		_emote_label.offset = Vector2(0, 62 if _name_tag.visible else 0)
		add_child(_emote_label)
		_emote_label.position = _tag_at
	_add_hand_label(_arm_l, emote.hand_text_l)
	_add_hand_label(_arm_r, emote.hand_text_r)
	if emote.effect != "":
		_emote_effect = EmoteEffect.make(emote.effect)
		add_child(_emote_effect)


## Ruf über der Hand: Kind des Arms, knapp hinter dem Handende (Arm 0,6 m lang), dreht mit dem Arm mit.
func _add_hand_label(arm: Node3D, text: String) -> void:
	if text == "":
		return
	var label: Label3D = _name_tag.duplicate()
	label.auto_translate_mode = AUTO_TRANSLATE_MODE_INHERIT # anders als der Name darüber
	label.text = text
	label.visible = true
	label.modulate = Color(1.0, 0.9, 0.35)
	label.offset = Vector2.ZERO
	arm.add_child(label)
	label.position = Vector3(0, -0.8, 0)
	_emote_hand_labels.append(label)


func stop_emote() -> void:
	if _emote == null:
		return
	if _emote.takes_head_off(): # sofort wieder auf den Hals, nicht erst hinfliegen
		_head.position = _head_home
		_head.rotation = Vector3.ZERO
	_emote = null
	# Nach Drehungen um mehr als 180 Grad nicht den ganzen Weg zurückdrehen
	for part: Node3D in [_model, _head, _arm_l, _arm_r, _leg_l, _leg_r]:
		for axis in 3:
			part.rotation[axis] = wrapf(part.rotation[axis], -PI, PI)
	if _emote_label:
		_emote_label.queue_free()
		_emote_label = null
	for label in _emote_hand_labels:
		label.queue_free()
	_emote_hand_labels.clear()
	for player: Variant in _emote_sounds: # ohne Typ: fertige Töne sind schon freigegeben
		if is_instance_valid(player):
			player.stop()
			player.queue_free()
	_emote_sounds.clear()
	if _emote_effect:
		_emote_effect.fade_out()
		_emote_effect = null


## Den Kopf nimmt nur ab, wer ruhig steht oder sitzt und die Hände frei hat. Läuft, fällt oder schlägt die Figur
## oder wird sie getroffen, sitzt er sofort wieder.
func _may_take_head_off() -> bool:
	return (anim in EMOTE_FULL_BODY or anim == "sit") and not holds_item and _strike < 0.0 and _red <= 0.0


func is_emoting() -> bool:
	return _emote != null


## Nur für Vorschaubilder (ui/cosmetic_thumbs.gd): Haltung des Emotes nach time Sekunden, sofort und ohne
## Ruf und Effekte. Danach den Knoten anhalten (process_mode), sonst läuft das Emote weiter.
func hold_emote_pose(emote: Emote, time: float) -> void:
	stop_emote()
	if emote == null:
		return
	_emote = emote
	_emote_pose = true
	_tag_at = _tag_home
	_next_sound = emote.sounds.size()
	_emote_full_time = 0.0
	_emote_time = clampf(time, 0.0, emote.duration - 0.01) - 1.0
	_process(1.0) # zählt 1 s dazu, die Überblendung ist damit fertig


## Töne des Emotes (Feld "sounds"), sobald ihr Zeitpunkt erreicht ist, in jeder Haltung.
func _play_emote_sounds() -> void:
	while _next_sound < _emote.sounds.size() and _emote_time >= _emote.sounds[_next_sound][0]:
		var entry: Array = _emote.sounds[_next_sound]
		_next_sound += 1
		var sfx: Variant = load("res://core/sfx.gd")
		if not is_visible_in_tree() or not sfx.SOUNDS.has(entry[1]):
			continue
		var player: AudioStreamPlayer3D = sfx.play_on(entry[1], self, entry[2], 5.0)
		if player:
			player.pitch_scale = entry[3]
			_emote_sounds.append(player)


## Platz des Namens ohne Emote (Figur-Koordinaten): im Sitzen mit der Figur tiefer.
func _tag_rest() -> Vector3:
	return _tag_home + Vector3(0.0, SIT_HEIGHT if anim == "sit" else 0.0, 0.0)


## Ruf und Name über den Kopf, nie tiefer als ohne Emote, bei liegender Figur über die Körpermitte.
func _move_tag(delta: float) -> void:
	var head := _model.transform * _head.transform
	var top := head.origin.y + absf(head.basis.x.y) * HEAD_HALF.x + absf(head.basis.y.y) * HEAD_HALF.y \
			+ absf(head.basis.z.y) * HEAD_HALF.z
	var goal := _tag_rest()
	goal.y = maxf(goal.y, top + TAG_GAP)
	var middle := _model.transform * BODY_MIDDLE
	var lying := 1.0 - smoothstep(0.3, 0.75, absf(_model.transform.basis.y.y))
	goal.x = lerpf(goal.x, middle.x, lying)
	goal.z = lerpf(goal.z, middle.z, lying)
	_tag_at = _tag_at.lerp(goal, 1.0 - exp(-14.0 * delta))
	_tag_at.y = maxf(_tag_at.y, top + TAG_MIN_GAP)
	_name_tag.position = _model.transform.affine_inverse() * _tag_at
	if _emote_label:
		_emote_label.position = _tag_at


## Werte des Emotes für ein Körperteil: Arme und Beine [vor, seitlich nach außen].
func _emote_limb(joint: String, side: float) -> Vector2:
	var v := _emote.sample(joint, _emote_time)
	return Vector2(deg_to_rad(v.x), deg_to_rad(v.y) * side)


## Kopf und Körper [nach vorn, nach links drehen, nach links neigen] als Drehung.
func _emote_turn(joint: String) -> Vector3:
	var v := _emote.sample(joint, _emote_time)
	return Vector3(deg_to_rad(-v.x), deg_to_rad(v.y), deg_to_rad(v.z))


func _process(delta: float) -> void:
	_time += delta
	if _emote and _emote.takes_head_off() and not _may_take_head_off():
		stop_emote()
	if _emote:
		_emote_time += delta
		if anim in EMOTE_FULL_BODY and delta < EMOTE_BLEND_IN: # nicht bei hold_emote_pose
			for thud: Array in _emote.thuds:
				if _emote_time >= thud[0] and _emote_time - delta < thud[0]:
					EmoteDust.thud(self, thud[1], Vector3(-thud[3], 0.0, -thud[2]))
		_play_emote_sounds()
		if _emote_time >= _emote.duration:
			if not _emote.is_endless():
				_emote_sounds.clear() # zu Ende, nicht abgebrochen: Töne ausklingen lassen
				stop_emote()
			elif _emote_label: # der Ruf steht nur im ersten Durchgang da
				_emote_label.queue_free()
				_emote_label = null
	var t := _time
	# Zielwinkel: x = vor/zurück schwingen, z = seitlich abspreizen
	var arm_l := Vector2.ZERO
	var arm_r := Vector2.ZERO
	var leg_l := 0.0
	var leg_r := 0.0
	var model_y := 0.0
	var lean := 0.0

	match anim:
		"run":
			var speed := 8.0 + 6.0 * clampf(move_speed, 0.0, 1.0)
			var s := sin(t * speed)
			leg_l = s * 0.8
			leg_r = -s * 0.8
			arm_l.x = -s * 0.7
			arm_r.x = s * 0.7
			model_y = absf(cos(t * speed)) * 0.08
			lean = -0.12
		"jump":
			arm_l = Vector2(2.6, -0.3)
			arm_r = Vector2(2.6, 0.3)
			leg_l = 0.5
			leg_r = -0.2
		"fall":
			var f := sin(t * 18.0) * 0.5
			arm_l = Vector2(2.4 + f, -0.6)
			arm_r = Vector2(2.4 - f, 0.6)
			leg_l = f
			leg_r = -f
		"sit":
			leg_l = 1.5
			leg_r = 1.5
			arm_l.x = 0.4 + sin(t * 2.0) * 0.05
			arm_r.x = 0.4 + sin(t * 2.0 + 1.0) * 0.05
			model_y = SIT_HEIGHT
		"crouch":
			# Ausfallschritt: Hüfte 0,27 m hoch, Beine (0,65 m) schräg bis zum Boden
			leg_l = 1.14
			leg_r = -1.14
			model_y = -0.38
			lean = -0.2
		"crouch_walk":
			var c := sin(t * 9.0)
			leg_l = 1.14 + c * 0.2
			leg_r = -1.14 + c * 0.2
			model_y = -0.38 + absf(c) * 0.03
			lean = -0.25
		"aim":
			# Rechter Arm gerade nach vorn (Revolver), linker locker
			arm_r = Vector2(1.57, 0.0)
			arm_l = Vector2(sin(t * 2.0) * 0.05, -0.15)
		"draw_ready":
			# Hand über dem Holster, angespannt
			arm_r = Vector2(0.15, 0.35)
			arm_l = Vector2(0.05, -0.25)
			model_y = sin(t * 1.5) * 0.01
		"crawl":
			# Bäuchlings am Boden, die Arme ziehen abwechselnd (kippt um die Füße nach vorn)
			var p := sin(t * 5.0)
			arm_l = Vector2(2.5 + p * 0.45, -0.3)
			arm_r = Vector2(2.5 - p * 0.45, 0.3)
			leg_l = -p * 0.25
			leg_r = p * 0.25
			model_y = 0.22
			lean = -1.35
		"cheer":
			var w := sin(t * 10.0) * 0.35
			arm_l = Vector2(2.9, -0.4 + w)
			arm_r = Vector2(2.9, 0.4 - w)
			model_y = absf(sin(t * 7.0)) * 0.25
		_: # idle
			arm_l = Vector2(sin(t * 2.0) * 0.05, -0.08)
			arm_r = Vector2(-sin(t * 2.0) * 0.05, 0.08)
			model_y = sin(t * 2.0) * 0.015

	var leg_side_l := 0.0
	var leg_side_r := 0.0
	var body_turn := Vector2.ZERO # drehen, neigen
	var head_turn := Vector3.ZERO
	var shift := Vector3.ZERO
	var reach_arms := Vector3.ZERO # links, rechts
	var reach_legs := Vector3.ZERO
	var hat_flat := 0.0
	var head_shift := Vector3.ZERO
	var acrobatic := false
	if _emote:
		head_turn = _emote_turn("head")
		if anim in EMOTE_FULL_BODY:
			var l := _emote_limb("leg_l", -1.0)
			var r := _emote_limb("leg_r", 1.0)
			leg_l = l.x
			leg_side_l = l.y
			leg_r = r.x
			leg_side_r = r.y
			var body := _emote_turn("body")
			lean = body.x
			body_turn = Vector2(body.y, body.z)
			model_y = _emote.sample("height", _emote_time).x
			arm_l = _emote_limb("arm_l", -1.0)
			arm_r = _emote_limb("arm_r", 1.0)
			_emote_full_time += delta
			if _emote.flow:
				acrobatic = true
				_emote_acrobatic = true
				shift = _emote.sample("shift", _emote_time)
				reach_arms = _emote.sample("reach_arms", _emote_time)
				reach_legs = _emote.sample("reach_legs", _emote_time)
				hat_flat = _emote.sample("hat_flat", _emote_time).x
		else:
			if _emote.has_joint("arm_l"):
				arm_l = _emote_limb("arm_l", -1.0)
			if _emote.has_joint("arm_r"):
				arm_r = _emote_limb("arm_r", 1.0)
			if _emote.takes_head_off(): # im Sitzen: Die Hände müssen genau am Kopf bleiben
				_emote_full_time += delta
				acrobatic = true
				_emote_acrobatic = true
				reach_arms = _emote.sample("reach_arms", _emote_time)
			else:
				_emote_full_time = 0.0
		if _emote.takes_head_off():
			var off := _emote.sample("head_shift", _emote_time)
			head_shift = Vector3(-off.y, off.z, -off.x)

	if holds_item and anim != "cheer" and anim != "fall":
		arm_r = Vector2(1.45, 0.05)
		arm_l = Vector2(1.35, 0.45)

	var twist := 0.0
	var k_arm := 1.0 - exp(-15.0 * delta)
	if _strike >= 0.0:
		_strike += delta
		var pose := strike_pose(_strike / STRIKE_TIME)
		arm_r = pose[0]
		twist = pose[1]
		lean += pose[2]
		k_arm = 1.0 - exp(-45.0 * delta) # schnell, damit der Schlag knallt
		if _strike >= STRIKE_TIME:
			_strike = -1.0
	# Weich zum Ziel überblenden (Emotes schneller und über volle Drehungen hinweg)
	var k := 1.0 - exp(-(30.0 if _emote else 15.0) * delta)
	if _strike >= 0.0 or _emote:
		k_arm = maxf(k_arm, k)
	else:
		k_arm = k
	var from_far := acrobatic and _emote_blend > EMOTE_BLEND_IN and _emote_full_time <= _emote_blend
	if acrobatic and _emote_full_time > _emote_blend:
		k = 1.0
		k_arm = 1.0
	elif from_far or (_emote_acrobatic and not acrobatic):
		k = 1.0 - exp(-15.0 * delta) # mitten im Turnen abgebrochen: auch mit neuem Emote nicht ruckartig zurück
	_arm_l.rotation.x = _blend(_arm_l.rotation.x, arm_l.x, k)
	_arm_l.rotation.z = _blend(_arm_l.rotation.z, arm_l.y, k)
	_arm_r.rotation.x = _blend(_arm_r.rotation.x, arm_r.x, k_arm)
	_arm_r.rotation.z = _blend(_arm_r.rotation.z, arm_r.y, k_arm)
	_leg_l.rotation.x = _blend(_leg_l.rotation.x, leg_l, k)
	_leg_r.rotation.x = _blend(_leg_r.rotation.x, leg_r, k)
	_model.position.y = lerpf(_model.position.y, model_y, k)
	_model.rotation.x = _blend(_model.rotation.x, lean, k)
	if not _emote_pose and (_strike >= 0.0 or _twisted):
		_model.rotation.y = lerpf(_model.rotation.y, twist, 1.0 - exp(-30.0 * delta))
		_twisted = _strike >= 0.0 or absf(_model.rotation.y) > 0.002
		if not _twisted:
			_model.rotation.y = 0.0
	if _emote_acrobatic:
		_pose_acrobatic(shift, reach_arms, reach_legs, hat_flat, k, acrobatic)
	if _emote_pose:
		_leg_l.rotation.z = _blend(_leg_l.rotation.z, leg_side_l, k)
		_leg_r.rotation.z = _blend(_leg_r.rotation.z, leg_side_r, k)
		_model.rotation.y = _blend(_model.rotation.y, body_turn.x, k)
		_model.rotation.z = _blend(_model.rotation.z, body_turn.y, k)
		_head.rotation = Vector3(_blend(_head.rotation.x, head_turn.x, k),
				_blend(_head.rotation.y, head_turn.y, k), _blend(_head.rotation.z, head_turn.z, k))
		_head.position = _head_home + head_shift
		if from_far or (_emote_acrobatic and not acrobatic):
			# Mitten im Turnen abgebrochen: Auf dem Weg zurück in den Stand nicht durch den Boden
			_model.position.y += maxf(0.0, -_lowest_point())
		elif _emote == null and anim in EMOTE_FULL_BODY:
			# Andere abgebrochen (Klavier im Sitzen): ebenso, bis auf das bisschen, das der ruhige Stand selbst einsinkt
			_model.position.y += maxf(0.0, -_lowest_point() - 0.02)
		# Der Name bleibt oben, auch wenn die Figur kopfsteht
		_move_tag(delta)
		if _emote == null and _head.rotation.length() < 0.01 \
				and absf(_model.rotation.y) + absf(_model.rotation.z) < 0.01 and not _emote_acrobatic \
				and _tag_at.distance_to(_tag_rest()) < 0.01:
			_end_emote_pose()


## Was nur fließende Turn-Emotes bewegen (docs/emotes.md, „Turnen“): Figur versetzen, Arme und Beine aus dem
## Rumpf heraus oder hinein (statt Knie und Ellenbogen), Hut plattdrücken.
func _pose_acrobatic(shift: Vector3, reach_arms: Vector3, reach_legs: Vector3, hat_flat: float, k: float,
		active: bool) -> void:
	if _hat == null and hat_flat > 0.0:
		_hat = EmoteHat.make(_head.get_node_or_null("Cosmetics"))
	if _hat:
		_hat.amount = lerpf(_hat.amount, hat_flat, k)
		var lift := _hat.lift() if active else 0.0
		_model.position.y += lift
		reach_arms += Vector3(lift, lift, 0.0)
	_model.position.x = lerpf(_model.position.x, -shift.y, k)
	_model.position.z = lerpf(_model.position.z, -shift.x, k)
	var rest := absf(_model.position.x) + absf(_model.position.z) + (_hat.amount if _hat else 0.0)
	var i := 0
	for limb: Array in [[_arm_l, reach_arms.x], [_arm_r, reach_arms.y], [_leg_l, reach_legs.x], [_leg_r, reach_legs.y]]:
		var mesh: MeshInstance3D = limb[0].get_node("Mesh")
		# Beine sind je nach Schuhen verschieden lang (_put_on_shoes)
		var home := ARM_MESH_Y if i < 2 else -(mesh.mesh as BoxMesh).size.y / 2.0
		mesh.position.y = lerpf(mesh.position.y, home - float(limb[1]), k)
		rest += absf(mesh.position.y - home)
		if not active and rest < 0.02:
			mesh.position.y = home
		i += 1
	if active or rest >= 0.02:
		return
	_model.position.x = 0.0
	_model.position.z = 0.0
	if _hat:
		_hat.restore()
		_hat = null
	_emote_acrobatic = false


## Tiefster Punkt von Kopf, Rumpf, Armen und Beinen über dem Boden der Figur (m), mit Absätzen, sonst ohne Kosmetik.
func _lowest_point() -> float:
	var lowest := INF
	for path: String in ["Torso", "Head", "ArmL/Mesh", "ArmR/Mesh", "LegL/Mesh", "LegR/Mesh"]:
		var part: MeshInstance3D = _model.get_node(path)
		var to_figure := part.transform if part.get_parent() == _model \
				else (part.get_parent() as Node3D).transform * part.transform
		to_figure = _model.transform * to_figure
		var half := part.mesh.get_aabb().size / 2.0
		if path.begins_with("Leg"): # mit Absätzen ist das Bein kürzer, der Schuh steht darunter
			var heel := LEG_LENGTH / 2.0 - half.y
			to_figure = to_figure.translated_local(Vector3(0.0, -heel, 0.0))
			half.y += heel
		var b := to_figure.basis
		lowest = minf(lowest, to_figure.origin.y - absf(b.x.y) * half.x - absf(b.y.y) * half.y - absf(b.z.y) * half.z)
	return lowest


## Nahkampfschlag mit dem rechten Arm: ausholen über die Schulter, diagonal quer vor dem Körper
## nach unten links durchziehen, zurück. Der Rumpf dreht mit. Ein neuer Schlag beginnt von vorn.
func strike() -> void:
	_strike = 0.0


func is_striking() -> bool:
	return _strike >= 0.0


## Pose des Schlags zum Zeitpunkt p (0..1): [Arm rechts (x, z), Rumpfdrehung, Vorneigung]
static func strike_pose(p: float) -> Array:
	var wind := [Vector2(2.95, 0.55), -0.45, 0.0]   # ausgeholt über die Schulter, Rumpf nach rechts
	var hit := [Vector2(0.95, -0.75), 0.55, -0.18]  # durchgezogen, Rumpf nach links, vorgebeugt
	var back := [Vector2(0.35, 0.12), 0.0, 0.0]
	if p < 0.28:
		return wind
	if p < 0.55:
		var f := smoothstep(0.28, 0.55, p)
		return [wind[0].lerp(hit[0], f), lerpf(wind[1], hit[1], f), lerpf(wind[2], hit[2], f)]
	return hit if p < 0.7 else back


func _blend(from: float, to: float, weight: float) -> float:
	return lerp_angle(from, to, weight) if _emote else lerpf(from, to, weight)


func _end_emote_pose() -> void:
	_emote_pose = false
	_leg_l.rotation.z = 0.0
	_leg_r.rotation.z = 0.0
	_model.rotation.y = 0.0
	_model.rotation.z = 0.0
	_head.rotation = Vector3.ZERO
	_name_tag.position = _tag_home
