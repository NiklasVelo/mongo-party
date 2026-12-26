class_name DeathAnimation
extends Node3D
## Gemeinsame Todesanimation für Spielfiguren zu Fuß (erschossen, getroffen, erschlagen):
## Die Figur wird sofort rot, kippt zur Seite um, bleibt ein paar Sekunden liegen und versinkt
## dann im Boden. Dazu ein kurzes „Uff“ (Sfx „todesklang“), an der Stelle für alle hörbar.
##
## Benutzung (auf jedem Rechner dort, wo das Minispiel den Tod schon anzeigt):
##   DeathAnimation.play(avatar.character, respawns)          # oder
##   DeathAnimation.play_avatar(avatar, respawns, schuetzen_position)
##
## Die Leiche ist eine Kopie der Figur (nur Optik, keine Kollision, kein Netz): Das Minispiel
## blendet die echte Figur wie bisher aus, teleportiert sie zum Wiedereinstieg oder macht sie
## zum Geist, die Leiche bleibt davon unberührt liegen. Nicht für Abstürze, Wasser, Lava und
## Fahrzeuge (dort passt Umfallen nicht). Liste der Minispiele: docs/minigames.md, „Todesanimation“.
## Auf dem dedizierten Server passiert nichts.

## Wie lange die Leiche liegt (s), bevor sie versinkt: mit Wiedereinstieg kurz, sonst länger.
const LIE_RESPAWN := 2.5
const LIE_OUT := 6.0
## Umkippen (s) und Versinken (s)
const TIP_TIME := 0.45
const SINK_TIME := 0.6
## So lange bleibt sie ganz rot (s), danach blasst das Rot in TINT_FADE Sekunden ab.
const TINT_HOLD := 0.7
const TINT_FADE := 0.5
const RED := Character.HURT_RED
## Die Figur liegt auf dem Arm: so weit (m) hebt sie sich beim Umkippen an.
const LIFT := 0.4

## Seite, zu der sie kippt: +1 nach rechts, -1 nach links (vom Blick der Figur aus).
var side := 1.0
## Liegezeit (s)
var lie_time := LIE_RESPAWN

var _pivot := Node3D.new()
var _model: Node3D
## [Material, Grundfarbe, Grund-Emission, Emission an?]
var _tinted: Array = []
var _red := 0.0
var _tween: Tween


## Leiche für eine Figur an ihrer jetzigen Stelle. respawns: Kommt der Spieler wieder ins Spiel
## (Leiche liegt dann kürzer)? from: woher der tödliche Treffer kam (die Figur kippt davon weg);
## ohne from kippt sie zu einer beliebigen Seite. sound: „Uff“ abspielen.
## Gibt die Leiche zurück (null auf dem dedizierten Server, ohne Figur oder bei unsichtbarer
## Figur; der Ton spielt dann trotzdem). Danach blendet der Aufrufer die echte Figur aus.
static func play(figure: Character, respawns := false, from := Vector3.INF,
		sound := true) -> DeathAnimation:
	if figure == null or not figure.is_inside_tree() or NetworkManager.is_dedicated_server():
		return null
	var pos := figure.global_position
	if sound:
		Sfx.play_at("todesklang", pos + Vector3.UP, 0.0, 14.0, 0.08)
	if not figure.is_visible_in_tree():
		return null # z. B. die eigene Figur in der Ego-Sicht oder im Fahrzeug
	var corpse := DeathAnimation.new()
	corpse.name = "Leiche"
	corpse.lie_time = LIE_RESPAWN if respawns else LIE_OUT
	var yaw := figure.global_basis.orthonormalized().get_euler().y
	var right := Vector3.RIGHT.rotated(Vector3.UP, yaw)
	if from.is_finite() and Vector2(from.x - pos.x, from.z - pos.z).length() > 0.01:
		# Vom Schützen weg: Liegt er rechts, kippt die Figur nach links
		corpse.side = -1.0 if right.dot(from - pos) > 0.0 else 1.0
	else:
		corpse.side = 1.0 if figure.get_instance_id() % 2 == 0 else -1.0
	corpse._model = _copy_model(figure)
	if corpse._model == null:
		corpse.free()
		return null
	_holder(figure).add_child(corpse)
	# Nur Blickrichtung und Größe der Figur übernehmen (eine Schräglage legt sie nicht mit ab)
	corpse.global_transform = Transform3D(
			Basis(Vector3.UP, yaw).scaled(figure.global_basis.get_scale()), pos)
	return corpse


## Nur kurz rot aufleuchten lassen (für Figuren, die das Minispiel selbst umfallen lässt, z. B. im
## Duell oder beim Wegschleudern). sound: „Uff“ an der Stelle der Figur.
static func flash_red(figure: Character, sound := true, hold := TINT_HOLD) -> void:
	if figure == null or not figure.is_inside_tree() or NetworkManager.is_dedicated_server():
		return
	if sound:
		Sfx.play_at("todesklang", figure.global_position + Vector3.UP, 0.0, 14.0, 0.08)
	figure.set_red(1.0)
	var tween := figure.create_tween()
	tween.tween_interval(hold)
	tween.tween_method(figure.set_red, 1.0, 0.0, TINT_FADE)


## Wie play(), für eine PlayerAvatar-Figur.
static func play_avatar(avatar: PlayerAvatar, respawns := false, from := Vector3.INF,
		sound := true) -> DeathAnimation:
	if avatar == null or not is_instance_valid(avatar):
		return null
	return play(avatar.character, respawns, from, sound)


## Kopie des sichtbaren Modells ohne Skripte, Namen, Emote-Rufe und Partikel.
static func _copy_model(figure: Character) -> Node3D:
	var model: Node3D = figure.get_node_or_null("Model")
	if model == null:
		return null
	var copy: Node3D = model.duplicate(0)
	copy.visible = true
	for node in copy.find_children("*", "", true, false):
		if not is_instance_valid(node):
			continue # hing an einem eben entfernten (Symbol am Namen)
		if node is Label3D or node is CPUParticles3D or node is GPUParticles3D \
				or node is AudioStreamPlayer3D or node is Light3D:
			node.get_parent().remove_child(node)
			node.free()
	return copy


## Wohin die Leiche gehängt wird: ins Minispiel (bleibt liegen, auch wenn die Figur gelöscht
## wird), sonst neben die Figur.
static func _holder(figure: Character) -> Node:
	var node: Node = figure.get_parent()
	while node != null:
		if node is Minigame:
			return node
		node = node.get_parent()
	var parent := figure.get_parent()
	if parent is PlayerAvatar and parent.get_parent() != null:
		return parent.get_parent()
	return parent


func _ready() -> void:
	add_child(_pivot)
	_pivot.add_child(_model)
	_tint_materials()
	_set_red(1.0)
	# Alles ab dem Tod gerechnet: Umkippen, Rot abblassen, nach der Liegezeit versinken
	_tween = create_tween().set_parallel(true)
	# Umkippen: beschleunigt wie ein fallender Körper, um die Seite der Füße
	_tween.tween_method(_tip, 0.0, 1.0, TIP_TIME).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_method(_set_red, 1.0, 0.0, TINT_FADE).set_delay(TINT_HOLD)
	_tween.tween_property(_pivot, "position:y", LIFT - 0.6, SINK_TIME).from(LIFT).set_delay(lie_time) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_property(_pivot, "scale", Vector3.ONE * 0.4, SINK_TIME).set_delay(lie_time)
	_tween.chain().tween_callback(queue_free)


## Fortschritt des Umkippens 0..1
func _tip(p: float) -> void:
	_pivot.rotation.z = -side * p * PI / 2.0
	_pivot.position.y = LIFT * sin(p * PI / 2.0)


## Alle Materialien der Kopie einzeln (die Figur selbst bleibt, wie sie ist). Nur Werte ändern,
## keine Material-Features: keine neue Shader-Variante (AGENTS.md).
func _tint_materials() -> void:
	var copies := {}
	for node in _model.find_children("*", "MeshInstance3D", true, false):
		var mesh := node as MeshInstance3D
		if mesh.material_override:
			mesh.material_override = _tinted_copy(mesh.material_override, copies)
			continue
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var mat := mesh.get_active_material(i)
			if mat:
				mesh.set_surface_override_material(i, _tinted_copy(mat, copies))


func _tinted_copy(mat: Material, copies: Dictionary) -> Material:
	if not mat is BaseMaterial3D:
		return mat
	if not copies.has(mat):
		var copy := mat.duplicate() as BaseMaterial3D
		copies[mat] = copy
		_tinted.append([copy, copy.albedo_color, copy.emission, copy.emission_enabled])
	return copies[mat]


## Rot-Anteil 0..1
func _set_red(f: float) -> void:
	_red = f
	for entry: Array in _tinted:
		var mat: BaseMaterial3D = entry[0]
		var base: Color = entry[1]
		var red := Color(RED, base.a)
		mat.albedo_color = base.lerp(red, 0.75 * f)
		if entry[3]:
			mat.emission = (entry[2] as Color).lerp(RED * 0.5, f)


## Für Tests: aktueller Rot-Anteil und Kippwinkel (Grad, 90 = liegt).
func red_amount() -> float:
	return _red


func tilt_degrees() -> float:
	return absf(rad_to_deg(_pivot.rotation.z))
