extends Node3D
## Mutation „Energiekern“ von Lasertag: Über dem Podest in der Mitte erscheint ein Kern, der jeden Treffer verdoppelt.
## Den Knoten gibt es nur mit der Mutation, ohne sie bleibt Lasertag genau wie es ist.
##
## Der Server allein entscheidet, wann der Kern da ist und wer ihn hat, und schickt jede Änderung an alle.
## Die anderen Rechner zeigen das nur an.

## So lange nach dem Start erscheint der erste Kern.
const FIRST := 30.0
## So lange nach dem Einsammeln erscheint der nächste.
const AGAIN := 25.0
## So lange wirkt er.
const DURATION := 5.0
## Leben, die ein Treffer des Trägers nimmt.
const POWER := 2
const PODIUM_HALF := 2.1 # samt Kante, wer daneben steht, ist weiter weg
const PODIUM_FEET := 1.2 # so hoch müssen die Füße mindestens sein
const CORE_Y := 4.5
const COLOR := Color(1.0, 0.8, 0.15)
## Wege der Bots: Fuß der Rampen (z) und Zellmitte neben dem Podest (x)
const RAMP_FOOT := 5.3
const BESIDE := 3.0

## Schwebt der Kern gerade über dem Podest?
var up := false
## Peer-ID des Trägers oder -1
var holder := -1

var _game: Minigame # lasertag.gd
var _left := 0.0 # Restzeit des Trägers (bei Clients nur für die Anzeige)
var _wait := FIRST # nur Server: bis der nächste Kern erscheint
var _display: Node3D
var _badge: Node3D # Kern über dem Kopf des Trägers

# Nur Testbots: Das Wegenetz kennt die Kisten und Säulen in den Zellen nicht, daran bleiben sie sonst hängen
var _bot_ticks := 0
var _bot_from := Vector3.INF # wo er vor einer Drittelsekunde war
var _detour := 0 # so viele Ticks noch zur Seite
var _detour_turn := PI / 2.0
var _tries := 0 # Umwege vor demselben Wegpunkt
var _bot_target := Vector3.INF


static func make(game: Minigame) -> Node3D:
	var core: Node3D = new()
	core.name = "Energiekern" # überall gleich, sonst findet der RPC den Knoten nicht
	core._game = game
	game.add_child(core)
	return core


func _ready() -> void:
	if NetworkManager.is_dedicated_server():
		return
	_display = Node3D.new()
	_display.visible = false
	add_child(_display)
	_display.add_child(_orb(0.42, Vector3(0, CORE_Y, 0)))
	var column := CylinderMesh.new()
	column.top_radius = 0.7
	column.bottom_radius = 0.7
	column.height = CORE_Y - 0.3
	column.cap_top = false
	column.cap_bottom = false
	var beam := _mesh(column, 0.07)
	beam.position.y = 1.5 + column.height / 2.0
	_display.add_child(beam)


# --- Regeln (Server) -------------------------------------------------------------------

## Leben, die ein Treffer dieses Spielers nimmt.
func power_of(id: int) -> int:
	return POWER if id == holder else 1


func _physics_process(delta: float) -> void:
	if not _game.is_playing():
		return
	_left = maxf(0.0, _left - delta)
	if not _game.is_server():
		return
	if holder >= 0 and (_left <= 0.0 or not _game.is_alive(holder)):
		_send(up, -1)
	if up:
		var there: Array = _game.players.filter(func(id: int) -> bool:
			return _game.is_alive(id) and on_podium(_game._position_of(id)))
		if not there.is_empty(): # gleichzeitig oben: Los statt Reihenfolge der Spielerliste
			_wait = AGAIN
			_send(false, there.pick_random())
		return
	_wait -= delta
	if _wait <= 0.0:
		_send(true, holder)


static func on_podium(pos: Vector3) -> bool:
	return absf(pos.x) <= PODIUM_HALF and absf(pos.z) <= PODIUM_HALF and pos.y >= PODIUM_FEET


func _send(p_up: bool, p_holder: int) -> void:
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			_rpc_state.rpc_id(peer, p_up, p_holder)
	_apply(p_up, p_holder)


@rpc("authority", "call_remote", "reliable")
func _rpc_state(p_up: bool, p_holder: int) -> void:
	_apply(p_up, p_holder)


# --- Anzeige (alle Rechner) --------------------------------------------------------------

func _apply(p_up: bool, p_holder: int) -> void:
	var appeared := p_up and not up
	var taken := p_holder >= 0 and p_holder != holder
	up = p_up
	holder = p_holder
	if taken:
		_left = DURATION
	if NetworkManager.is_dedicated_server():
		return
	_display.visible = up
	if is_instance_valid(_badge):
		_badge.queue_free()
	_badge = null
	if appeared:
		Sfx.play("item_da", -8.0)
		_game._add_feed("Energiekern auf dem Podest in der Mitte!")
	if holder < 0:
		return
	var avatar: PlayerAvatar = _game._avatars.get_avatar(holder)
	if avatar and holder != _game.local_id(): # die eigene Figur sieht man nicht, dafür steht es in der Anzeige
		_badge = _orb(0.2, Vector3(0, 2.45, 0))
		avatar.add_child(_badge)
	if taken:
		Sfx.play("item", -8.0)
		_game._add_feed("%s hat den Energiekern!" % _game.get_player_name(holder))


## Rundenende: nichts mehr anzeigen.
func stop() -> void:
	_apply(false, -1)


## Hinweis für den lokalen Spieler, leer = keiner.
func hint() -> String:
	if holder != _game.local_id() or _left <= 0.0:
		return ""
	return "Energiekern: Jeder Treffer nimmt %d Leben (%d)" % [POWER, ceili(_left)]


func _orb(radius: float, at: Vector3) -> MeshInstance3D:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 16
	sphere.rings = 8
	var orb := _mesh(sphere, 1.0)
	orb.position = at
	return orb


## Dasselbe Leuchtmaterial wie die Laserstrahlen, also keine neue Shader-Variante mitten im Spiel.
func _mesh(mesh: Mesh, alpha: float) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var material: StandardMaterial3D = _game._glow_material(COLOR)
	material.albedo_color.a = alpha
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


# --- Wege der Testbots -------------------------------------------------------------------

## Laufrichtung zum Kern, bei jedem Physikschritt aufrufen. Kommt der Bot nicht voran, geht er ein Stück zur
## Seite, abwechselnd links und rechts und jedes Mal weiter (aus einem Mauerwinkel muss er erst zurück).
func bot_way(from: Vector3, map: RefCounted) -> Vector3:
	var target := waypoint(from, map)
	if target != _bot_target:
		_bot_target = target
		_tries = 0
	_bot_ticks += 1
	if _bot_ticks >= 20:
		if _detour <= 0 and from.distance_to(_bot_from) < 0.6:
			_detour = mini(25 + _tries * 15, 85)
			_detour_turn = -signf(_detour_turn) * minf(PI / 2.0 + _tries * 0.2, 2.4)
			_tries += 1
		_bot_ticks = 0
		_bot_from = from
	if _detour > 0:
		_detour -= 1
		return (target - from).rotated(Vector3.UP, _detour_turn)
	return target - from


## Nächster Punkt auf dem Weg zum Kern. Das Wegenetz der Karte endet neben dem Podest, von dort geht es
## außen herum zum Fuß der näheren Rampe und hinauf.
func waypoint(from: Vector3, map: RefCounted) -> Vector3:
	var side := 1.0 if from.z >= 0.0 else -1.0
	var beside := BESIDE if from.x >= 0.0 else -BESIDE
	if absf(from.x) < 0.9 and absf(from.z) < RAMP_FOOT + 0.3:
		return Vector3(0, 0, side * 1.5)
	if map._is_center(map.cell_of(from)):
		if absf(from.z) > RAMP_FOOT - 0.4:
			return Vector3(0, 0, side * RAMP_FOOT)
		return Vector3(beside, 0, side * RAMP_FOOT)
	return map.next_waypoint(from, Vector3(beside, 0, side * BESIDE))


## Steht der Bot noch oben, führt der Weg erst über die Rampe hinunter (an den Seiten ist eine Brüstung).
func leaving(from: Vector3) -> bool:
	return on_podium(from)


func way_down(from: Vector3) -> Vector3:
	return Vector3(0, 0, RAMP_FOOT if from.z >= 0.0 else -RAMP_FOOT)
