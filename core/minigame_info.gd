class_name MinigameInfo
extends Resource
## Beschreibung eines Minispiels für die Registry (eine info.tres pro Minispiel).

const Teams := preload("res://core/teams.gd")

const MAX_DIFF := 11

enum Record { NONE, HIGHEST, FASTEST }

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
## Mehrere erlaubte Teamgrößen (z. B. 2 und 3); geht keine auf, wird solo gespielt. Leer = egal.
@export var team_sizes: PackedInt32Array = []
## Teams dürfen sich um einen Spieler unterscheiden (z. B. 5 Spieler: 3 gegen 2). Nur, wenn das
## Minispiel das selbst ausgleicht; team_size/team_sizes gelten dann nicht.
@export var uneven_teams := false
## Wie uneven_teams, aber nur im Team-Modus der Partie (feste Teams). Ohne Team-Modus wird bei 5, 7, 11 Spielern weiter
## solo gespielt. Nur, wo die Teamgröße nachweislich nichts ausmacht (docs/framework.md, „Ungleich große Teams“).
@export var uneven_team_match := false
## Solo-Minispiel mit eigener Team-Variante, die es nur im Team-Modus der Partie gibt: Dann bekommt es die festen Teams,
## egal wie groß (auch ein Team mit nur einem Spieler). Ohne Team-Modus bleibt es ein reines Solo-Minispiel.
## Kurztext dazu in assets/ladeclips/tipps.json unter „teams“.
@export var team_match_variant := false
## So viele Spieler Unterschied verträgt die Team-Variante (MAX_DIFF = beliebig, auch ein Team mit nur einem Spieler). Sind die
## festen Teams ungleicher, oder hat bei ungleichen Teams eines nur einen Spieler, spielt jeder für sich, und der Durchschnitt zählt.
@export_range(0, 11) var team_variant_diff := MAX_DIFF
## Reichen die Spieler nicht für richtige Teams (2 oder 3), bildet jeder ein eigenes Team
## (1 gegen 1 bzw. 1 gegen 1 gegen 1).
@export var single_teams := false
## Eigene Team-Namen und -Farben für dieses Minispiel (leer = Standard aus Teams).
@export var team_names: PackedStringArray = []
@export var team_colors: PackedColorArray = []
## Wird nur gewählt, wenn so viele Spieler da sind.
@export_range(1, 12) var min_players := 1
@export_range(1, 12) var max_players := 12
## Im Menü „Modi & Mutationen“ anfangs ausgeschaltet; gespielt wird es nur, wenn der Spielleiter
## es einschaltet.
@export var off_by_default := false
## Sprachen (Kennungen, z. B. "de"), für die es Inhalte gibt, die alle gemeinsam tippen, hören oder raten
## (Wörter, Vorlesestimme). Leer = braucht keine. Passt die Serversprache nicht, kommt das Minispiel nicht
## dran. Für neue Sprachen reicht ihre Datei in locale/<Kennung>/content/, hier ändert sich nichts (docs/sprachen.md).
@export var content_languages: PackedStringArray = []
@export_group("Rekord")
## Ewiger Rekord auf dem Server: keiner, höchster Wert (Punkte) oder kürzeste Zeit (Sekunden).
## Siehe docs/framework.md, „Rekorde“.
@export var record: Record = Record.NONE
## Einheit hinter Punkten, z. B. "Anschläge". Übersetzt mit dem Kontext „Einheit“.
@export var record_unit := ""
## Was außerhalb liegt, ist unmöglich und wird kein Rekord (record_max 0 = keine Grenze).
@export var record_min := 0.0
@export var record_max := 0.0
## Zusätzlich eine Bestenliste (höchster Wert oder kürzeste Zeit), z. B. „Schnellste Runde“.
@export var board: Record = Record.NONE
@export var board_title := ""
## Was besser ist, ist unmöglich und kommt nicht hinein (0 = keine Grenze).
@export var board_limit := 0.0
@export_group("")
## Absicherung: Nach so vielen Sekunden beendet das Framework das Minispiel zwangsweise.
@export var max_duration := 180.0
## Sind Emotes auch während des Spiels erlaubt? Nur, wo sie niemanden stören oder verraten
## und die Tasten T und 1 bis 8 frei sind. In Lobby und Ergebnis gehen sie immer.
@export var emotes_while_playing := false

## Mutationen: seltene Abwandlungen (docs/framework.md, „Mutationen“). Höchstens eine pro Runde.
@export var mutations: Array[MutationInfo] = []


## Lässt es sich mit dieser Serversprache spielen?
func has_content_in(language: String) -> bool:
	return content_languages.is_empty() or content_languages.has(language) \
			or LanguageContent.available(language, id)


func get_mutation(mutation_id: String) -> MutationInfo:
	for mutation in mutations:
		if mutation.id == mutation_id:
			return mutation
	return null


## Bild für das Menü des Spielleiters: assets/modi/<id>.webp, für eine Mutation
## assets/modi/<id>-<Kennung>.webp (docs/framework.md, „Bilder im Menü“), beides zuerst aus dem Ordner der
## eigenen Sprache (assets/modi/en/…). Gibt es keins: null.
func get_preview(mutation_id := "") -> Texture2D:
	var path := Languages.localized("res://assets/modi/%s.webp" % (id if mutation_id == "" else id + "-" + mutation_id))
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


## Mögliche Team-Anzahlen für so viele Spieler (leer = keine Teams möglich): nur gleich große
## Teams (außer bei uneven_teams), höchstens max_teams, passend zu team_size/team_sizes.
func team_counts_for(player_count: int) -> Array[int]:
	return _team_counts(player_count, uneven_teams)


func _team_counts(player_count: int, uneven: bool) -> Array[int]:
	var counts: Array[int] = []
	if supports_teams:
		counts.assign(Teams.team_counts(player_count, uneven).filter(func(c: int) -> bool:
			return c <= max_teams and (team_size <= 0 or c * team_size == player_count) \
					and (team_sizes.is_empty() or team_sizes.has(player_count / c))))
		if single_teams and player_count >= 2 and player_count < 2 * Teams.MIN_TEAM_SIZE and player_count <= max_teams:
			counts.assign([player_count])
	return counts


## Team-Modus der Partie: Geht das Minispiel mit genau diesen festen Teams (Mitgliederzahl je Team)? Reine Solo-Minispiele
## gehen immer: mit team_match_variant als Teamspiel (has_team_match_teams), sonst zählt der Durchschnitt. Alle anderen nur als echtes Teamspiel, nach
## denselben Regeln wie team_counts_for: gleich große Teams, mit uneven_teams oder uneven_team_match höchstens ein Spieler Unterschied.
func fits_teams(sizes: Array[int]) -> bool:
	if sizes.size() < 2:
		return false
	if not supports_teams:
		return true
	var total := 0
	for size in sizes:
		total += size
	return sizes.max() - sizes.min() <= 1 and _team_counts(total, uneven_teams or uneven_team_match).has(sizes.size())


## Wird es im Team-Modus der Partie mit genau diesen festen Teams als Teamspiel gespielt? (sonst jeder für sich, und der
## Durchschnitt zählt) sizes: Mitgliederzahl je Team.
func has_team_match_teams(sizes: Array[int]) -> bool:
	if supports_teams or not team_match_variant or sizes.is_empty():
		return supports_teams
	var diff: int = sizes.max() - sizes.min()
	return team_variant_diff >= MAX_DIFF or diff == 0 or diff <= team_variant_diff and sizes.min() >= Teams.MIN_TEAM_SIZE


## Team-Anzahlen, mit denen Tests und Prüfbilder es zeigen: wie team_counts_for, dazu die Team-Variante des Team-Modus.
func shown_team_counts(player_count: int) -> Array[int]:
	return Teams.valid_team_counts(player_count) if team_match_variant else team_counts_for(player_count)


## Reines Team-Minispiel (nicht solo spielbar), dessen Teams sich mit dieser Spielerzahl nicht
## gleichmäßig füllen lassen. Solche Minispiele werden bei der Auswahl übersprungen.
func is_team_blocked(player_count: int) -> bool:
	return not supports_solo and team_counts_for(player_count).is_empty()
