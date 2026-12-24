extends RefCounted
## Beschreibung eines Champions. Neue Champions: eine Datei in champions/ nach dem Muster von
## zunder.gd anlegen und in champions.gd eintragen.

const AbilityDef := preload("res://minigames/liga_der_mongos/moba/ability_def.gd")

## Alle Champions laufen um diesen Faktor langsamer als eine normale Spielfigur: Auf der kleinen
## Karte wirkte volles Tempo hektisch, und Angriffe und Fähigkeiten waren kaum zu verfolgen.
const SPEED_SCALE := 0.7

var id := ""
var display_name := ""
var role := ""
var description := ""
var color := Color.WHITE
var max_health := 500.0
## Schaden wird mit 100 / (100 + Rüstung) verrechnet.
var armor := 0.0
## Laufgeschwindigkeit als Faktor auf PlayerAvatar.SPEED (gilt noch mal SPEED_SCALE, siehe speed()).
var move_speed := 1.0
var attack_damage := 30.0
var attack_range := 6.0
var attack_interval := 0.9
## Genau vier Fähigkeiten (Q, W, E, R).
var abilities: Array[AbilityDef] = []


## Tatsächlicher Tempo-Faktor auf PlayerAvatar.SPEED (ohne Verlangsamung und Tempo-Schub).
func speed() -> float:
	return move_speed * SPEED_SCALE


## Meldet Fehler in der Beschreibung (leere Liste = in Ordnung).
func problems() -> Array[String]: # noloc
	var result: Array[String] = []
	if id == "" or display_name == "" or role == "":
		result.append("%s: Kennung, Name oder Rolle fehlt" % id)
	if max_health <= 0.0 or attack_damage <= 0.0 or attack_range <= 0.0 or attack_interval <= 0.0 or move_speed <= 0.0:
		result.append("%s: Grundwerte müssen größer als 0 sein" % id)
	if abilities.size() != 4:
		result.append("%s: %d statt 4 Fähigkeiten" % [id, abilities.size()])
	for ability in abilities:
		if ability.name == "" or ability.cooldown <= 0.0 or (ability.range <= 0.0 and ability.targeting != AbilityDef.Targeting.SELF):
			result.append("%s: Fähigkeit „%s“ unvollständig" % [id, ability.name])
		if ability.targeting == AbilityDef.Targeting.GROUND and ability.radius <= 0.0:
			result.append("%s: Fähigkeit „%s“ ohne Radius" % [id, ability.name])
		if not (ability.hits_enemies() or ability.helps_allies() or ability.has_self_buff() or ability.is_jump()):
			result.append("%s: Fähigkeit „%s“ bewirkt nichts" % [id, ability.name])
		if ability.targeting == AbilityDef.Targeting.UNIT and ability.target_allies != (ability.helps_allies() and not ability.hits_enemies()):
			result.append("%s: Einheiten-Fähigkeit „%s“: Ziel und Wirkung passen nicht zusammen" % [id, ability.name])
		if ability.is_jump() and ability.range > 12.0:
			result.append("%s: Sprung „%s“ zu weit" % [id, ability.name])
	return result
