extends RefCounted
## Alles, was Leben hat und getroffen werden kann (in Etappe 1: die Champions der Spieler).
## Läuft auf dem Server als Wahrheit und auf den Clients als Anzeige.
## Später kommen Vasallen, Türme und Kerne hinzu; sie nutzen dieselbe Klasse.

var id := 0
var team := 0
var def = null # ChampionDef; null, bis die Champions verteilt sind
var hp := 0.0
var max_hp := 1.0
var alive := false
## Hat die Runde verlassen (bleibt in der Wertung, spielt nicht mehr mit).
var left := false
var kills := 0
var deaths := 0
## Restzeit der Verlangsamung und ihr Tempo-Faktor (Anzeige und eigenes Tempo).
var slow_left := 0.0
var slow_factor := 1.0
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


func _init(p_id: int, p_team: int) -> void:
	id = p_id
	team = p_team


func assign(champion) -> void:
	def = champion
	max_hp = champion.max_health * hp_scale
	hp = max_hp
	alive = true


func tick_client(delta: float) -> void:
	for i in cd_left.size():
		cd_left[i] = maxf(0.0, cd_left[i] - delta)
	slow_left = maxf(0.0, slow_left - delta)


## Tempo-Faktor für PlayerAvatar.speed_factor.
func speed_factor() -> float:
	if def == null:
		return 1.0
	return def.move_speed * (slow_factor if slow_left > 0.0 else 1.0)
