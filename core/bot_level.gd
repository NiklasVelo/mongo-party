extends RefCounted
## Gemeinsame Stärke der Testbots (--bot): Kommandozeile --bot-staerke=leicht|mittel|schwer.
## "mittel" (Standard) entspricht dem bisherigen Verhalten; leicht und schwer verschieben
## Reaktionszeit, Trefferquote, Fehlerquote, Zielfehler und Tempo gemeinsam.
## Einbinden per: const BotLevel := preload("res://core/bot_level.gd")
## Übersicht je Minispiel: docs/bots.md

const CmdLine := preload("res://core/cmdline.gd")

enum Level { LEICHT, MITTEL, SCHWER }
const NAMES := ["leicht", "mittel", "schwer"]

## Faktoren je Stufe (leicht, mittel, schwer).
const REACTION := [1.6, 1.0, 0.6] ## Wartezeiten (größer = langsamer)
const AIM_ERROR := [2.0, 1.0, 0.4] ## Zielfehler (Winkel, Abweichung)
const SPEED := [0.7, 1.0, 1.4] ## Tempo (Tippen, Tastendrücken)
const MISS := [1.75, 1.0, 0.4] ## Fehlerquote (z. B. Tippfehler)
## Wie viel vom Rest bis 100 % bleibt bei der Trefferquote übrig (schwer: weniger Fehlschläge).
const HIT_LOSS := [1.75, 1.0, 0.3]

static var _level := -1


static func level() -> int:
	if _level < 0:
		var text := CmdLine.get_value("bot-staerke", "mittel").to_lower()
		_level = NAMES.find(text)
		if _level < 0:
			push_warning("--bot-staerke %s unbekannt (leicht|mittel|schwer), nehme mittel" % text)
			_level = Level.MITTEL
	return _level


static func level_name() -> String:
	return NAMES[level()]


## Wartezeit in Sekunden an die Stärke anpassen.
static func reaction(seconds: float) -> float:
	return seconds * REACTION[level()]


## Zielfehler (Winkel im Bogenmaß o. Ä.) an die Stärke anpassen.
static func aim_error(error: float) -> float:
	return error * AIM_ERROR[level()]


## Tempo-Faktor (Tasten pro Sekunde u. Ä.).
static func speed(base: float) -> float:
	return base * SPEED[level()]


## Fehlerquote 0..100 (Prozent) für "mittel" -> Wert für die gewählte Stärke.
static func miss_percent(medium_percent: float) -> float:
	return clampf(medium_percent * MISS[level()], 0.0, 100.0)


## Trefferquote 0..1 für "mittel" -> Wert für die gewählte Stärke.
static func hit_chance(medium_chance: float) -> float:
	return clampf(1.0 - (1.0 - medium_chance) * HIT_LOSS[level()], 0.0, 1.0)


## Würfelt mit der Trefferquote.
static func hits(medium_chance: float) -> bool:
	return randf() < hit_chance(medium_chance)
