extends RefCounted
## Alles, was Leben hat und getroffen werden kann: die Champions der Spieler, Vasallen, Türme
## und Kerne. Läuft auf dem Server als Wahrheit und auf den Clients als Anzeige.
## Champions haben positive IDs (Spieler-ID), alle anderen negative (Bauwerke -1 bis -4,
## Vasallen ab -100 abwärts), damit sich beide nie überschneiden.

const StateBuffer := preload("res://core/state_buffer.gd")

enum Kind { CHAMPION, MINION, TOWER, CORE }

## Ein Champion ist so breit (für Treffer, Kreis gegen Kreis).
const CHAMPION_RADIUS := 0.6

var id := 0
var team := 0
var kind := Kind.CHAMPION
var def = null # ChampionDef; null bei Nicht-Champions und bis die Champions verteilt sind
var hp := 0.0
var max_hp := 1.0
var alive := false
## Hat die Runde verlassen (bleibt in der Wertung, spielt nicht mehr mit).
var left := false
var kills := 0
var deaths := 0
## Treffer-Radius (Kreis in der XZ-Ebene) und Rüstung (Schaden × 100 / (100 + Rüstung)).
var radius := CHAMPION_RADIUS
var armor := 0.0
## Restzeit der Verlangsamung und ihr Tempo-Faktor (Anzeige und eigenes Tempo).
var slow_left := 0.0
var slow_factor := 1.0
## Statuseffekte (Restzeiten in Sekunden; Server und Clients zählen mit). Betäubt: kein Laufen,
## Angriff, Zauber. Festgehalten: kein Laufen. Schild nimmt Schaden zuerst auf.
var stun_left := 0.0
var root_left := 0.0
var haste_left := 0.0
var haste_factor := 1.0
var shield := 0.0
var shield_left := 0.0
## Nur Server: Zeitpunkte (Zeit der Arena) für Angriffstempo, Lebensraub, Heilung über Zeit.
var attack_speed_until := 0.0
var attack_speed_factor := 1.0
var lifesteal_until := 0.0
var lifesteal := 0.0
var hot_pulses := 0
var hot_per_second := 0.0
var hot_next := 0.0
## Nur Server: Zeitpunkt bis zu dem Betäubung/Festhalten gilt (für die Prüfung von Wünschen).
var stun_until := 0.0
var root_until := 0.0
var haste_until := 0.0
var shield_until := 0.0
## Anzeige: Restzeit und Gesamtzeit der Abklingzeit je Fähigkeit.
var cd_left: Array[float] = [0.0, 0.0, 0.0, 0.0]
var cd_total: Array[float] = [1.0, 1.0, 1.0, 1.0]
## Nur Server: Zeitpunkte (Zeit der Arena).
var cd_ready: Array[float] = [0.0, 0.0, 0.0, 0.0]
var attack_ready := 0.0
var respawn_at := 0.0
var slow_until := 0.0
## Ausgleich für das kleinere Team bei ungerader Spielerzahl (1.2 = 20 % mehr Leben).
var hp_scale := 1.0

## Stufe und Erfahrung (nur Champions). Die Stufe steigert Leben und Schaden.
var level := 1
var xp := 0.0
## Schadensfaktor (1 + Stufenbonus), gilt für Angriffe und Fähigkeiten.
var damage_scale := 1.0

## Nicht-Champions: Ort (Server: Wahrheit, Client: zuletzt gemeldet), Blickrichtung, Werte.
var pos := Vector3.ZERO
var yaw := 0.0
var attack_damage := 0.0
var attack_range := 0.0
var attack_interval := 1.0
## Meter pro Sekunde (nur Vasallen).
var move_speed := 0.0
## Vasall: Index des nächsten Wegpunktes der Bahn (Server).
var lane_index := 0
## Client: Glättung und Anzeige eines Vasallen.
var buffer: StateBuffer = null
var node: Node3D = null
var hit_flash := 0.0


func _init(p_id: int, p_team: int, p_kind := Kind.CHAMPION) -> void:
	id = p_id
	team = p_team
	kind = p_kind


func is_champion() -> bool:
	return kind == Kind.CHAMPION


func is_structure() -> bool:
	return kind == Kind.TOWER or kind == Kind.CORE


## Vasall (Nahkämpfer). scale wächst im Lauf der Runde (stärkere Wellen).
static func make_minion(p_id: int, p_team: int, at: Vector3, scale := 1.0) -> RefCounted:
	var unit = (load("res://minigames/liga_der_mongos/moba/moba_unit.gd") as GDScript).new(p_id, p_team, Kind.MINION)
	unit.radius = 0.5
	unit.max_hp = 170.0 * scale
	unit.hp = unit.max_hp
	unit.attack_damage = 15.0 * scale
	unit.attack_range = 1.3
	unit.attack_interval = 1.0
	unit.move_speed = 3.4
	unit.pos = at
	unit.alive = true
	unit.buffer = StateBuffer.new()
	return unit


static func make_tower(p_id: int, p_team: int, at: Vector3, structure_scale := 1.0) -> RefCounted:
	var unit = (load("res://minigames/liga_der_mongos/moba/moba_unit.gd") as GDScript).new(p_id, p_team, Kind.TOWER)
	unit.radius = 1.4
	unit.max_hp = 800.0 * structure_scale
	unit.hp = unit.max_hp
	unit.armor = 25.0
	unit.attack_damage = 80.0
	unit.attack_range = 9.0
	unit.attack_interval = 1.1
	unit.pos = at
	unit.alive = true
	return unit


static func make_core(p_id: int, p_team: int, at: Vector3, structure_scale := 1.0) -> RefCounted:
	var unit = (load("res://minigames/liga_der_mongos/moba/moba_unit.gd") as GDScript).new(p_id, p_team, Kind.CORE)
	unit.radius = 2.0
	unit.max_hp = 1200.0 * structure_scale
	unit.hp = unit.max_hp
	unit.armor = 10.0
	unit.pos = at
	unit.alive = true
	return unit


func assign(champion) -> void:
	def = champion
	max_hp = champion.max_health * hp_scale
	hp = max_hp
	armor = champion.armor
	alive = true
	level = 1
	xp = 0.0
	damage_scale = 1.0


## Neue Stufe: mehr Leben (die Differenz wird sofort geheilt) und mehr Schaden.
func apply_level(new_level: int, bonus_hp: float, new_damage_scale: float) -> void:
	level = new_level
	damage_scale = new_damage_scale
	if def == null:
		return
	var new_max: float = def.max_health * hp_scale * (1.0 + bonus_hp)
	if alive:
		hp += maxf(0.0, new_max - max_hp)
	max_hp = new_max


func tick_client(delta: float) -> void:
	for i in cd_left.size():
		cd_left[i] = maxf(0.0, cd_left[i] - delta)
	slow_left = maxf(0.0, slow_left - delta)
	stun_left = maxf(0.0, stun_left - delta)
	root_left = maxf(0.0, root_left - delta)
	haste_left = maxf(0.0, haste_left - delta)
	shield_left = maxf(0.0, shield_left - delta)
	if shield_left <= 0.0:
		shield = 0.0
	hit_flash = maxf(0.0, hit_flash - delta)


## Tempo-Faktor für PlayerAvatar.speed_factor.
func speed_factor() -> float:
	if def == null:
		return 1.0
	return def.move_speed * (slow_factor if slow_left > 0.0 else 1.0) * (haste_factor if haste_left > 0.0 else 1.0)


func is_stunned() -> bool:
	return stun_left > 0.0


func is_rooted() -> bool:
	return root_left > 0.0 or stun_left > 0.0


## Alle Statuseffekte weg (Tod, Wiederbelebung).
func clear_status() -> void:
	slow_left = 0.0
	stun_left = 0.0
	root_left = 0.0
	haste_left = 0.0
	shield = 0.0
	shield_left = 0.0
	slow_until = 0.0
	stun_until = 0.0
	root_until = 0.0
	haste_until = 0.0
	shield_until = 0.0
	attack_speed_until = 0.0
	lifesteal_until = 0.0
	hot_pulses = 0
