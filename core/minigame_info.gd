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
## Höchstens so viele Teams (z. B. 2 für "Rot gegen Blau").
@export_range(2, 4) var max_teams := 4
## Feste Teamgröße (z. B. 2 = nur 2er-Teams). 0 = jede gleichmäßige Aufteilung.
@export_range(0, 4) var team_size := 0
## Eigene Team-Namen und -Farben für dieses Minispiel (leer = Standard aus Teams).
@export var team_names: PackedStringArray = []
@export var team_colors: PackedColorArray = []
## Wird nur gewählt, wenn so viele Spieler da sind.
@export_range(1, 8) var min_players := 1
@export_range(1, 8) var max_players := 8
## Absicherung: Nach so vielen Sekunden beendet das Framework das Minispiel zwangsweise.
@export var max_duration := 180.0
## Sind Emotes auch während des Spiels erlaubt? Nur, wo sie niemanden stören oder verraten
## und die Tasten T und 1 bis 8 frei sind. In Lobby und Ergebnis gehen sie immer.
@export var emotes_while_playing := false

