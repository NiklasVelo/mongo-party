extends Node
## Schlussbild: Die Kamera fährt zum Sieger, sein Name steht groß da, Konfetti und Jubel, und erst danach kommt die
## Ergebnistafel. Ohne das ruft ein Minispiel finish() auf und die Tafel verdeckt sofort alles.
##
##   const Finale := preload("res://minigames/shared/finale.gd")
##   _finale = Finale.make(self)              # in setup(), auf JEDEM Rechner (der Knoten spricht übers Netz)
##   _finale.play(make_ranking(_scores))      # nur Server, statt finish(ranking)
##   _finale.play(ranking, Loc.msg_n("mit %d Punkt", "mit %d Punkten", points), 4.0)
##
## play() schickt das Bild an alle Zuschauer und ruft nach der Zeit genau einmal game.finish(ranking) auf. Vorher
## wie bisher report_record/report_board, danach die eigene Spiellogik anhalten (is_running()).
## Die Zeit bleibt immer unter dem Zeitlimit des Frameworks: Ist es fast oder ganz abgelaufen (auch bei einem
## Aufruf aus force_finish()), wird das Bild kürzer oder entfällt, und finish() kommt rechtzeitig.
## Geht der Sieger währenddessen, bleibt die Kamera an seinem letzten Platz stehen.
##
## Wo der Sieger steht, findet es selbst (PlayerAvatar oder Character mit setup_for_player). Sonst figure_of auf
## jedem Rechner setzen: func(id: int) -> Node3D (null = keine Figur, dann bleibt die Kamera, wo sie ist).
##
## Mehrere Erste: Mitglieder eines Teams heißen „Sieger: Team Gold“, mehrere Teams oder Spieler „Gleichstand: A & B“.
## Gewinnt eine Seite gemeinsam, ohne dass das Framework Teams kennt (alle gegen einen), vorher group_name setzen.

const HudKit := preload("res://minigames/shared/hud_kit.gd")
const Fx := preload("res://minigames/shared/fx.gd")
const Teams := preload("res://core/teams.gd")
const MIN_SECONDS := 2.5
const MAX_SECONDS := 6.0
## So lange vor dem Zeitlimit des Frameworks muss finish() da sein.
const RESERVE := 0.5
const TRAVEL := 1.1
const PHASE_CHECK := 0.6 # kürzer lohnt sich kein Bild

## func(id: int) -> Node3D: Figur eines Spielers, deren -z nach vorn zeigt. Ungesetzt = selbst suchen.
var figure_of := Callable()
## Eigene Kamerafahrt des Minispiels behalten (nur Name, Konfetti und Ton).
var move_camera := true
## Name der Seite, die nur gemeinsam gewinnen kann („Die Armee“), auf jedem Rechner setzen. Mehrere Sieger ohne Team
## heißen dann so, mit „Gemeinsamer Sieg“ statt „Gleichstand“. Leer = Gleichstand. Ein einzelner Sieger behält seinen Namen.
var group_name := ""
## Andere Anzeigen des Minispiels ausblenden, solange die Kamera beim Sieger ist.
var hide_hud := true

var _game: Minigame
var _ranking: Array = []
var _left := -1.0 # nur Server: bis finish()
var _shown := false
var _time := 0.0
var _figures: Array = [] # Node3D der Sieger, können verschwinden
var _focus := Vector3.ZERO
var _from := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY
var _from_fov := 70.0
var _camera: Camera3D
var _banner: Banner
var _fx: Node3D
var _bursts := 0
var _colors: Array = []


static func make(game: Minigame) -> Node:
	var finale: Node = new()
	finale.name = "Finale" # überall gleich, sonst findet der RPC den Knoten nicht
	finale._game = game
	game.add_child(finale)
	return finale


func _ready() -> void:
	process_priority = -100 # vor den Figuren, damit der Jubel im selben Bild gilt
	if not NetworkManager.is_dedicated_server():
		_fx = Fx.of(_game)


## Nur Server: Schlussbild zeigen und danach finish(ranking). text (Nachricht aus Loc.msg) steht
## klein unter dem Namen. Ein zweiter Aufruf, während es läuft, wird ignoriert.
func play(ranking: Array, text: Variant = "", seconds := 4.0) -> void:
	if not _game.is_server() or _game.is_finished() or is_running():
		return
	_ranking = ranking.duplicate(true)
	var time := clampf(seconds, MIN_SECONDS, MAX_SECONDS)
	time = minf(time, GameManager.get_phase_time_left() - RESERVE)
	if GameManager.phase != GameManager.Phase.PLAYING or time < PHASE_CHECK or ranking.is_empty():
		_game.finish(_ranking)
		return
	_left = time
	var winners: Array = ranking[0]
	for peer in GameManager.get_viewers():
		if NetworkManager.is_peer_connected(peer):
			_rpc_show.rpc_id(peer, winners, text)
	_show(winners, text)


## Nur Server: sofort beenden, falls das Schlussbild läuft. Gibt true zurück, wenn es lief; so darf es in
## force_finish() ganz vorn stehen: if _finale.finish_now(): return
func finish_now() -> bool:
	if not is_running():
		return false
	_left = -1.0
	_game.finish(_ranking)
	return true


## Nur Server: Läuft das Schlussbild gerade, finish() kommt also noch?
func is_running() -> bool:
	return _left >= 0.0


## Auf jedem Rechner: Ist das Schlussbild zu sehen?
func is_shown() -> bool:
	return _shown


## Kamera des Schlussbilds (null = keine eigene) und die Stellen, die es verdeckt: für Minispiele, die Namen selbst platzieren.
func view_camera() -> Camera3D:
	return _camera


func taken() -> Array[Rect2]:
	var places: Array[Rect2] = []
	if _banner and _banner.is_visible_in_tree():
		places.assign(_banner.taken())
	return places


@rpc("authority", "call_remote", "reliable")
func _rpc_show(winners: Array, text: Variant) -> void:
	_show(winners, text)


func _show(winners: Array, text: Variant) -> void:
	if _shown:
		return
	_shown = true
	if NetworkManager.is_dedicated_server():
		return
	_figures = winners.map(_find_figure).filter(func(node: Variant) -> bool: return node != null)
	var tied := _winner_teams(winners)
	var team := tied[0] if tied.size() == 1 else -1
	var color := Teams.team_color(team) if team >= 0 else NetworkManager.get_player_color(winners[0])
	_colors = [color, color.lightened(0.45), PartyTheme.GOLD, Color.WHITE]
	if tied.size() > 1: # Konfetti in den Farben aller Ersten
		_colors = tied.map(func(index: int) -> Color: return Teams.team_color(index)) + [PartyTheme.GOLD, Color.WHITE]
	_banner = Banner.new()
	_banner.big = _winner_text(winners, tied)
	_banner.small = tr("Sieger") if winners.size() == 1 or team >= 0 else tr("Gleichstand")
	if _is_group_win(winners, tied):
		_banner.small = tr("Gemeinsamer Sieg")
	_banner.note = Loc.render(text)
	_banner.color = color.lightened(0.2) if winners.size() == 1 or team >= 0 else PartyTheme.GOLD
	var layer := CanvasLayer.new()
	layer.layer = 6 # über HUD, Hilfen und „Du schaust zu“, unter den Bildschirmen (10)
	add_child(layer)
	layer.add_child(_banner)
	if move_camera and not _figures.is_empty():
		_start_camera()
		if hide_hud:
			for other: CanvasLayer in _game.find_children("*", "CanvasLayer", true, false):
				if other != layer:
					other.hide()
	Sfx.play("jubel", -5.0, 0.03, self)


## Teams der Sieger in fester Reihenfolge, jedes einmal. Leer ohne Teams.
func _winner_teams(winners: Array) -> Array[int]:
	var result: Array[int] = []
	if _game.is_team_mode():
		for id: int in winners:
			var team := _game.get_team_of(id)
			if team >= 0 and not result.has(team):
				result.append(team)
	result.sort()
	return result


func _is_group_win(winners: Array, tied: Array[int]) -> bool:
	return group_name != "" and winners.size() > 1 and tied.is_empty()


func _winner_text(winners: Array, tied: Array[int]) -> String:
	if not tied.is_empty():
		return _joined(tied.map(func(team: int) -> String: return tr(Teams.team_name(team))))
	if _is_group_win(winners, tied):
		return tr(group_name)
	if winners.size() > 3:
		return tr("%d Sieger") % winners.size()
	return _joined(winners.map(func(id: int) -> String: return _game.get_player_name(id)))


static func _joined(names: Array) -> String:
	return names[0] if names.size() == 1 else "%s & %s" % [", ".join(names.slice(0, -1)), names[-1]]


func _find_figure(id: int) -> Node3D:
	if figure_of.is_valid():
		return figure_of.call(id)
	for avatar: PlayerAvatar in _game.find_children("*", "PlayerAvatar", true, false):
		if avatar.character and avatar.character._peer_id == id:
			avatar.hide_model = false # in der Ego-Sicht ist die eigene Figur versteckt
			return avatar.character if avatar.global_position.y > -50.0 else null
	for character: Character in _game.find_children("*", "Character", true, false):
		if character._peer_id == id and character.is_visible_in_tree():
			return character
	return null


# --- Kamera -----------------------------------------------------------------------------------------

func _start_camera() -> void:
	var old := get_viewport().get_camera_3d()
	_focus = _middle()
	var spread := 0.0
	for node: Node3D in _figures:
		spread = maxf(spread, node.global_position.distance_to(_focus))
	if spread > 6.0: # weit verstreute Sieger: nur der erste
		_figures = [_figures[0]]
		_focus = _middle()
		spread = 0.0
	var forward := -(_figures[0] as Node3D).global_basis.z
	forward = Vector3(forward.x, 0, forward.z).normalized() if Vector2(forward.x, forward.z).length() > 0.1 else Vector3.BACK
	_to = _free_view(forward, 4.0 + spread * 1.5)
	_camera = Camera3D.new()
	add_child(_camera)
	_camera.top_level = true
	_from = _to
	if old:
		_camera.near = old.near
		_camera.far = old.far
		_camera.environment = old.environment
		_camera.attributes = old.attributes
		if old.projection == Camera3D.PROJECTION_PERSPECTIVE:
			_from = old.global_transform.orthonormalized()
			_from_fov = old.fov
	_camera.global_transform = _from
	_camera.fov = _from_fov
	_camera.make_current()


func _middle() -> Vector3:
	var sum := Vector3.ZERO
	for node: Node3D in _figures:
		sum += node.global_position
	return sum / _figures.size()


## Blick von vorn auf den Sieger. Steht dort eine Wand oder ein Mitspieler, von der Seite, zur Not näher heran.
func _free_view(forward: Vector3, distance: float) -> Transform3D:
	var head := _focus + Vector3.UP * 1.2
	var others: Array[Vector3] = []
	for character: Character in _game.find_children("*", "Character", true, false):
		if character.is_visible_in_tree() and not _figures.has(character) and character.global_position.distance_to(_focus) < distance + 2.0:
			others.append(character.global_position + Vector3.UP * 1.2)
	var space := _game.get_world_3d().direct_space_state if _game.is_inside_tree() else null
	var best := Transform3D.IDENTITY
	var best_score := -INF
	for turn: float in [0.25, -0.25, 0.0, 0.6, -0.6, 1.0, -1.0, 1.6, -1.6, 2.3, -2.3, PI]:
		var way := forward.rotated(Vector3.UP, turn) * distance + Vector3.UP * 0.5
		var free := 1.0
		if space:
			var query := PhysicsRayQueryParameters3D.create(head, head + way * 1.1)
			query.collision_mask = 1 # nur Level, keine Spieler
			var wall := space.intersect_ray(query)
			if not wall.is_empty():
				free = clampf(head.distance_to(wall["position"]) / (way.length() * 1.1) - 0.08, 0.25, 1.0)
		var score := free
		for other in others: # steht vor dem Sieger im Bild (Bildwinkel gut 40 Grad zu jeder Seite)
			var there := other - (head + way * free)
			if there.length() < way.length() * free * 0.95:
				score -= maxf(0.0, 0.8 - there.angle_to(-way))
		if score > best_score + 0.05:
			best_score = score
			best = Transform3D(Basis.IDENTITY, head + way * free).looking_at(head - Vector3.UP * 0.2)
		if score >= 1.0:
			break
	return best


func _process(delta: float) -> void:
	if _left >= 0.0:
		_left -= delta
		if _left < 0.0:
			_left = -1.0
			_game.finish(_ranking) # zählt nur einmal, auch wenn force_finish() schneller war
	if not _shown or _banner == null:
		return
	_time += delta
	if GameManager.phase == GameManager.Phase.ROUND_RESULTS: # die Tafel nennt den Sieger selbst
		_banner.hide()
	for i in range(_figures.size() - 1, -1, -1):
		var node: Variant = _figures[i] # ungetypt: Der Sieger darf mitten im Bild gehen
		if not is_instance_valid(node):
			_figures.remove_at(i)
			continue
		var avatar := (node as Node).get_parent() as PlayerAvatar
		if avatar:
			avatar.forced_anim = "cheer"
		if node is Character:
			node.anim = "cheer"
	if _camera:
		if not _figures.is_empty():
			var now := _middle()
			if now.distance_to(_focus) < 8.0: # läuft, fällt oder hüpft er noch, geht die Kamera mit
				_to.origin += now - _focus
				_focus = now
		var t := smoothstep(0.0, 1.0, minf(_time / TRAVEL, 1.0))
		var drift := Transform3D(Basis(Vector3.UP, sin(_time * 0.35) * 0.08), Vector3.ZERO)
		var orbit := Transform3D(Basis.IDENTITY, _focus) * drift * Transform3D(Basis.IDENTITY, -_focus) * _to
		_camera.global_transform = _from.interpolate_with(orbit, t)
		_camera.fov = lerpf(_from_fov, 52.0, t)
	# Konfetti: erst links und rechts vom Sieger, dann noch einmal
	if _fx and not _figures.is_empty() and _bursts < 4 and _time > [0.45, 0.6, 1.7, 2.0][_bursts]:
		var side := _to.basis.x * (1.5 if _bursts % 2 == 0 else -1.5)
		_fx.confetti(_focus + side + Vector3.UP * 0.2, _colors, 40, 0.8)
		_bursts += 1


## Name des Siegers groß im unteren Drittel, dahinter ein Band in seiner Farbe. Ohne Figur kommt das Konfetti von hier.
class Banner extends Control:
	const Draw := HudKit.Draw
	const BAR := 54.0 # Kinobalken
	var big := ""
	var small := ""
	var note := ""
	var color := Color.WHITE
	var _age := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		PartyTheme.burst(self, Vector2(get_viewport_rect().size.x / 2.0, get_viewport_rect().size.y * 0.76),
				Vector2(300, 30), color)

	func _process(delta: float) -> void:
		_age += delta
		queue_redraw()

	## Balken oben und Band mit dem Namen, so groß wie am Ende.
	func taken() -> Array[Rect2]:
		return [Rect2(0, 0, size.x, BAR), _band()]

	func _band() -> Rect2:
		return Rect2(0, size.y * 0.76 - 66.0, size.x, 150.0 if note != "" else 122.0)

	func _draw() -> void:
		var screen := size
		var slide := 1.0 - pow(1.0 - minf(_age / 0.45, 1.0), 3.0)
		var bar := BAR * slide
		draw_rect(Rect2(0, 0, screen.x, bar), Color(PartyTheme.INK, 0.9))
		draw_rect(Rect2(0, screen.y - bar, screen.x, bar), Color(PartyTheme.INK, 0.9))
		var middle := Vector2(screen.x / 2.0, screen.y * 0.76)
		var band := _band()
		# Band läuft zu den Seiten aus
		var fill := Color(0.11, 0.06, 0.19, 0.86 * slide)
		var clear := Color(fill, 0.0)
		var reach := screen.x * 0.42 * slide
		for side: float in [-1.0, 1.0]:
			var out := middle.x + side * reach
			draw_polygon(PackedVector2Array([Vector2(middle.x, band.position.y), Vector2(out, band.position.y),
					Vector2(out, band.end.y), Vector2(middle.x, band.end.y)]), PackedColorArray([fill, clear, clear, fill]))
			for y: float in [band.position.y, band.end.y - 3.0]:
				draw_polygon(PackedVector2Array([Vector2(middle.x, y), Vector2(out, y), Vector2(out, y + 3.0), Vector2(middle.x, y + 3.0)]),
						PackedColorArray([color, Color(color, 0.0), Color(color, 0.0), color]))
		Draw.title(self, Vector2(0, middle.y - 34.0), small.to_upper(), 24, Color(PartyTheme.GOLD, slide), screen.x, HORIZONTAL_ALIGNMENT_CENTER)
		if note != "":
			Draw.title(self, Vector2(100, middle.y + 66.0), note, 24, Color(PartyTheme.SOFT, slide), screen.x - 200.0, HORIZONTAL_ALIGNMENT_CENTER)
		# Der Name federt herein und wird kleiner gesetzt, wenn er sonst nicht passt
		var name_size := 64
		var wide := PartyTheme.TitleFont.get_string_size(big, HORIZONTAL_ALIGNMENT_LEFT, -1, name_size).x
		name_size = int(minf(1.0, (screen.x - 160.0) / maxf(wide, 1.0)) * name_size)
		var t := clampf((_age - 0.12) / 0.5, 0.0, 1.0)
		var pop := 1.0 + pow(1.0 - t, 2.0) * 0.9 * cos(t * 7.0)
		draw_set_transform(Vector2(middle.x, middle.y + 24.0), 0.0, Vector2.ONE * pop)
		Draw.title(self, Vector2(-screen.x / 2.0, 0), big, name_size, Color(color, minf(t * 4.0, 1.0)), screen.x, HORIZONTAL_ALIGNMENT_CENTER)
		draw_set_transform(Vector2.ZERO)
