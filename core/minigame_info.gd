class_name MinigameInfo
extends Resource
## Beschreibung eines Minispiels für die Registry (eine info.tres pro Minispiel).

enum Mode { FREE_FOR_ALL, TEAMS }

## Eindeutige ID, z. B. "plattform_fallen".
@export var id := ""
## Anzeigename im Intro-Screen.
@export var title := ""
## Kurze Erklärung im Intro-Screen.
@export_multiline var description := ""
## Steuerung, wird im Intro-Screen angezeigt.
@export_multiline var controls := ""
## Szene des Minispiels; ihr Wurzelknoten muss von Minigame erben.
@export_file("*.tscn") var scene_path := ""
## Alle gegen alle oder Team gegen Team.
@export var mode: Mode = Mode.FREE_FOR_ALL
## Anzahl Teams (nur im Team-Modus).
@export_range(2, 4) var team_count := 2
## Wird nur gewählt, wenn so viele Spieler da sind.
@export_range(1, 8) var min_players := 1
@export_range(1, 8) var max_players := 8
## Absicherung: Nach so vielen Sekunden beendet das Framework das Minispiel zwangsweise.
@export var max_duration := 180.0


func mode_text() -> String:
	return "Team gegen Team" if mode == Mode.TEAMS else "Alle gegen alle"
