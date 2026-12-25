extends Node
## Rückmeldung in „Kaiju-Alarm“, auf jedem Rechner nur für den eigenen Spieler und ohne Einfluss auf die Regeln:
## Trefferkreuz und Schadensbogen, „Dein Schaden 420 · Platz 2“, Startmeldung je Rolle, Wegweiser zum nächsten
## freien Fahrzeug (bis man einmal eingestiegen ist), Sirene kurz vor dem Fall der Stadt, Ticken am Schluss und Dampf am angeschlagenen Monster.
## Alles entsteht aus dem, was der Server ohnehin schickt. Auf dem dedizierten Server ist jeder Aufruf folgenlos.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const HitMarker := preload("res://minigames/shared/hit_marker.gd")
const GameHelp := preload("res://minigames/shared/game_help.gd")
const Rules := preload("res://minigames/kaiju_alarm/kaiju_rules.gd")

## Führung für Neulinge: gemerkt, sobald man das erste Mal in einem Fahrzeug sitzt
const GUIDE_KEY := "kaiju_alarm_einsteigen"
## Der Pfeil springt erst auf ein anderes freies Fahrzeug um, wenn es so viel näher ist (m)
const GUIDE_SWITCH := 6.0
## Erst wenn die Kamera nach dem Start hinter der Figur steht (s)
const GUIDE_FROM := 0.3
const GUIDE_COLOR := Color(0.55, 1.0, 0.6)
## Fehlt nur noch so viel der Stadt bis zum Sieg des Monsters, heult die Sirene
const ALERT_REST := 0.1
## Unter diesem Anteil seiner Lebenspunkte dampft das Monster
const STEAM_BELOW := 0.3
const TICK_FROM := 10
## Höhe des Schilds über einem geparkten Fahrzeug
const GUIDE_HEIGHT := { "tank": 5.4, "jet": 4.6, "mecha": 15.2 }

var marks: CanvasLayer
var damage: DamageLine
var _game: Minigame
var _help: CanvasLayer
var guiding := false # dieser Spieler ist noch nie eingestiegen
var _guide := "" # "tank0" …: Fahrzeug, auf das der Pfeil zeigt
var _guide_node: Node3D
var _alerted := false
var _siren: AudioStreamPlayer
var _steam: CPUParticles3D


static func make(game: Minigame, help: CanvasLayer, kit: HudKit.Layer) -> Node:
	var melder: Node = new()
	melder.name = "Melder"
	melder._game = game
	melder._help = help
	game.add_child(melder)
	melder.marks = HitMarker.make(game)
	melder.guiding = game.is_participant() and game.local_id() != game._monster and GameHelp.is_new(GUIDE_KEY)
	if kit and game.is_participant() and game.local_id() != game._monster:
		melder.damage = kit.add(DamageLine.new(), HudKit.TOP, Vector2(0, 82))
	return melder


# --- Treffer und Schaden -------------------------------------------------------------------------

## Ein Schuss ist angekommen (der Schaden ist schon gezählt). from: von wo geschossen wurde.
func shot(id: int, u: int, from: Vector3, hit: bool, new_hp: float) -> void:
	if not hit:
		return
	var me := _game.local_id()
	if id == me:
		marks.hit(new_hp <= 0.0, 1.0 if u == Rules.Unit.FOOT else 1.4)
	elif me == _game._monster:
		marks.hurt(from, 0.5 if u == Rules.Unit.FOOT else 1.3)
	if damage and hit:
		damage.show_damage(_game._damage, _game._army, me)


## Die eigene Einheit hat Lebenspunkte verloren. crashed: selbst abgestürzt, nicht vom Monster getroffen.
func unit_hurt(lost: float, down: bool, crashed: bool) -> void:
	var beast: PlayerAvatar = _game._avatars.get_avatar(_game._monster)
	if crashed or beast == null:
		marks.hurt()
	else:
		marks.hurt(beast.global_position, 2.0 if down else 0.6 + lost / 40.0)


# --- Laufend ---------------------------------------------------------------------------------------

## Jedes Bild, solange gespielt wird. before/left: Restzeit vor und nach diesem Bild.
func tick(before: float, left: float) -> void:
	Sfx.countdown(before, left, self, TICK_FROM)
	if not _alerted and Rules.destruction(_game._city, _game._hp) >= Rules.DESTROY_GOAL - ALERT_REST:
		_alert()
	if _steam:
		_steam.emitting = _game._monster_hp < _game._monster_max * STEAM_BELOW
	_update_guides()


func _alert() -> void:
	_alerted = true
	_siren = Sfx.play("sirene", -9.0, 0.0, self)
	var rest := tr("Noch %d %%!") % roundi(ALERT_REST * 100.0)
	if _game.local_id() == _game._monster:
		_game._show_message(rest + "\n" + tr("Gleich gehört die Stadt dir!"), 3.0)
	else:
		_game._show_message(rest + "\n" + tr("Dann fällt die Stadt!"), 3.0)


## Schluss: nichts davon soll in das Schlussbild ragen.
func stop() -> void:
	marks.clear()
	_help.clear()
	_guide = ""
	guiding = false
	if _steam:
		_steam.emitting = false
	if is_instance_valid(_siren):
		var tween := create_tween()
		tween.tween_property(_siren, "volume_db", -50.0, 0.8)
		tween.tween_callback(_siren.queue_free)


# --- Wegweiser ---------------------------------------------------------------------------------------

## Wer noch nie eingestiegen ist, sieht einen Pfeil zum nächsten freien Fahrzeug. Nimmt es ein anderer, zeigt er auf das
## nächste. Steht man daneben, übernimmt das grüne Schild des Fahrzeugs („E: einsteigen“).
func _update_guides() -> void:
	if not guiding:
		return
	var own: PlayerAvatar = _game._avatars.local_avatar
	var unit: int = _game._unit.get(own.player_id, Rules.Unit.FOOT) if own else Rules.Unit.DOWN
	if unit not in [Rules.Unit.FOOT, Rules.Unit.DOWN]:
		guiding = false
		GameHelp.mark_seen(GUIDE_KEY)
	var want := ""
	if guiding and unit == Rules.Unit.FOOT and _game._elapsed > GUIDE_FROM and _game._board_key == "":
		want = _nearest_free(own.global_position)
	if want != _guide:
		if _guide != "":
			_help.remove_marker(_guide_node)
			_show_sign(_guide, true)
		_guide = want
		if want != "":
			var kind := want.rstrip("0123456789")
			_guide_node = _game._parked_node(want)
			_help.add_marker(_guide_node, { "tank": "Panzer ▼", "jet": "Flugzeug ▼", "mecha": "Mecha ▼" }[kind], GUIDE_COLOR, GUIDE_HEIGHT[kind], true, 1.5) # loc
			_show_sign(want, false)
	_help.step("Lauf zum Pfeil und steig ein!" if want != "" else "") # loc


## Das nächste freie Fahrzeug ("" = keins); das bisherige behält den Pfeil, solange kein anderes deutlich näher ist.
func _nearest_free(from: Vector3) -> String:
	var spots := {}
	for list: Array in [["tank", _game._tanks, "pos"], ["jet", _game._jets, "spot"]]:
		for i in (list[1] as Array).size():
			var vehicle: Dictionary = list[1][i]
			if vehicle["ready"] and vehicle["driver"] < 0:
				spots["%s%d" % [list[0], i]] = vehicle[list[2]]
	if _game._mecha["ready"] and _game._mecha["driver"] < 0:
		spots["mecha"] = Rules.MECHA_PAD
	var best := ""
	var best_d := INF
	for key: String in spots:
		var d := from.distance_to(spots[key]) - (GUIDE_SWITCH if key == _guide else 0.0)
		if d < best_d:
			best = key
			best_d = d
	return best


## Das gewöhnliche Schild des Fahrzeugs weicht dem Wegweiser, sonst steht der Name doppelt da.
func _show_sign(key: String, on: bool) -> void:
	var sign_label: Label3D = _game._parked_labels.get(key)
	if sign_label:
		sign_label.visible = on


# --- Dampf -------------------------------------------------------------------------------------------

## Dampf aus Schultern und Rücken, hängt an der Figur des Monsters. Gleiches Material wie der Laufstaub der
## Figuren, also keine neue Shader-Variante mitten im Spiel.
func add_steam(monster: PlayerAvatar) -> void:
	if monster == null or NetworkManager.is_dedicated_server():
		return
	var p := CPUParticles3D.new()
	p.emitting = false
	p.local_coords = false
	p.amount = 40
	p.lifetime = 1.9
	p.position = Vector3(0, Rules.MONSTER_HEIGHT * 0.72, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(5.0, 2.0, 2.5)
	p.direction = Vector3.UP
	p.spread = 25.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 8.0
	p.gravity = Vector3(1.5, 1.0, 0)
	p.scale_amount_min = 0.7
	p.scale_amount_max = 1.4
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0.0)])
	fade.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	p.color_ramp = fade
	var mesh := SphereMesh.new()
	mesh.radius = 1.5
	mesh.height = 3.0
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.93, 0.95, 0.97)
	mesh.material = mat
	p.mesh = mesh
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	monster.add_child(p)
	_steam = p


# --- Eigener Schaden -----------------------------------------------------------------------------------

## „Dein Schaden 420 · Platz 2“ unter den beiden Balken; springt bei jedem eigenen Treffer kurz auf.
class DamageLine extends HudKit.Widget:
	var amount := 0
	var place := 0 # 0 = noch kein Schaden
	var _pop := 0.0

	func _init() -> void:
		super()
		size = Vector2(320, 34)

	## Platz unter allen Soldaten; gleich viel Schaden teilt sich den besseren.
	func show_damage(all: Dictionary, army: Array[int], me: int) -> void:
		var mine: float = all.get(me, 0.0)
		var now := roundi(mine)
		var better := army.filter(func(id: int) -> bool: return id != me and float(all.get(id, 0.0)) > mine).size()
		var rank := better + 1 if now > 0 else 0
		if now > amount:
			_pop = 1.0
		if now != amount or rank != place:
			amount = now
			place = rank
			touch()

	func text() -> String:
		return Loc.t("Dein Schaden %d · Platz %d") % [amount, place] if place > 0 else Loc.t("Dein Schaden %d") % amount

	func _tick(delta: float) -> bool:
		if _pop <= 0.0:
			return false
		_pop = maxf(0.0, _pop - delta * 4.0)
		return true

	func _draw() -> void:
		var gold := place == 1
		draw_style_box(HudKit.Draw.panel(PartyTheme.GOLD if gold else HudKit.PANEL_BORDER), Rect2(Vector2.ZERO, size))
		var color := (PartyTheme.GOLD if gold else Color.WHITE).lerp(Color(1.0, 0.55, 0.4), _pop * 0.8)
		HudKit.Draw.title(self, Vector2(8, 24.0 - _pop * 2.0), text(), 19, color, size.x - 16.0, HORIZONTAL_ALIGNMENT_CENTER)
