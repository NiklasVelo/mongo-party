class_name MinigameInfo
extends Resource
## Beschreibung eines Minispiels für die Registry (eine info.tres pro Minispiel).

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
## Kann alle gegen alle gespielt werden?
@export var supports_solo := true
## Kann in zwei Teams gespielt werden? Können beide, wird vor der Runde ausgelost
## (Teams erst ab 4 Spielern).
@export var supports_teams := false
## Wird nur gewählt, wenn so viele Spieler da sind.
@export_range(1, 8) var min_players := 1
@export_range(1, 8) var max_players := 8
## Absicherung: Nach so vielen Sekunden beendet das Framework das Minispiel zwangsweise.
@export var max_duration := 180.0

