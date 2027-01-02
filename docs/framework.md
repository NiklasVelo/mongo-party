# Framework

Lobby, Rundenablauf, Rekorde, Mutationen, Grafik, Spielfigur, Einstellungen, Netz-Sync und alles, was alle Minispiele gemeinsam nutzen. Die Minispiele selbst: [minigames.md](minigames.md).

## Lobby-Regeln

- Der zuerst verbundene Spieler ist **Spielleiter**. Wenn er geht, übernimmt der Nächste.
- Nur der Spielleiter stellt die Rundenzahl ein (Standard 10) und startet das Spiel.
  Starten geht erst, wenn **alle** bereit sind. Ein einzelner Spieler reicht.
- Unter **„Modi & Mutationen“** schaltet der Spielleiter einzelne Minispiele und Mutationen an
  und aus und stellt ein, wie oft eine Mutation kommt (oben „Alle Chancen“ setzt alle Mutationen
  auf einmal auf einen Wert, „–“ = unterschiedlich); die anderen können zusehen. Mindestens
  ein Modus bleibt an. Anfangs sind alle an (außer mit `off_by_default`, das nutzt zurzeit keiner). Passt keiner zur Spielerzahl, lässt sich
  die Partie nicht starten (gehen erst während der Partie Spieler, endet sie mit der
  Siegerehrung). Die Einstellungen bleiben auf dem Server, bis er neu startet.
- **Team-Modus** (Spielleiter): feste Teams für die ganze Partie, siehe [Team-Modus](#team-modus).
- **Serversprache** (Spielleiter, nur zwischen den Partien): Sprache der Wörter, die alle gemeinsam tippen, hören und raten.
  Die Auswahl erscheint erst ab der zweiten fertigen Sprache ([sprachen.md](sprachen.md#eigene-sprache-und-serversprache)).
- Hauptmenü und Lobby sind ein Bildschirm mit Reiterleiste (`ui/hub_bar.gd`): **Spielen/Lobby · Spind ·
  Shop · Battle Pass** (Shop nur mit Konto). In der Lobby stehen alle Spieler als große Figuren vorn
  (`PartyBackground.show_lineup`, bis 6 eine Reihe, ab 7 zwei versetzte Reihen), mit Krone (Spielleiter)
  und Häkchen (bereit) am Namen.
- Die Farbe wählt jeder im **Spind** (Wunschfarbe, `core/preferred_color.gd`, in `user://settings.cfg`).
  Beim Beitreten bekommt man sie, wenn sie frei ist, sonst eine zufällige freie Farbe.
- Doppelte Namen bekommen automatisch eine Nummer angehängt („Anna 2“).
- Maximal 12 Spieler (`MAX_PLAYERS` in `core/network_manager.gd`; mehr gibt die Farbpalette nicht her).
  Wer danach kommt, wird mit einer Meldung abgewiesen.
- Wer während einer Partie beitritt, schaut zu und spielt ab der nächsten Runde mit.
- Verlässt jemand die Partie, bleiben seine Punkte im Endstand (als „getrennt“).
  Verbindet er sich mit **demselben Namen** neu, spielt er mit seinen alten Punkten weiter.

## Runden-Framework

Eine Partie besteht aus N Runden. Jede Runde ist ein Minispiel, das der Server zufällig aus
der Registry wählt. Er nimmt nur Minispiele, die zur Spielerzahl passen. Innerhalb einer
Partie kommt erst jedes passende Minispiel einmal dran, bevor sich eines wiederholt, und das
letzte kommt nie direkt noch einmal, falls es Alternativen gibt. Ablauf pro Runde:

```
[Finale-Ansage] -> [Abstimmung] -> [Auslosung] -> [Mutation] -> Intro (7–9 s) -> Countdown 3-2-1 -> Minispiel -> Ergebnis (4 s) -> Zwischenstand (5 s)
```

Startbildschirm, Lobby, Ladescreen und Zwischenstand zeigen eine lebendige 3D-Partybühne
(`ui/party_background.gd`, eigener SubViewport): Figuren jubeln, hüpfen und laufen, ein
Doppeldecker fliegt eine Acht, Ballons schwanken, Konfetti rieselt, die Plattformen wogen,
die Kamera schwebt und die Bühnenlichter wechseln die Farbe. Unsichtbar wird nicht gerendert.

Nach der letzten Runde entfällt der Zwischenstand: Auf das Ergebnis folgen die Spezialpreise und die
Siegerehrung, von dort öffnet der Leiter eine neue Lobby.

**Solo oder Team:** Jedes Minispiel legt in seiner `info.tres` fest, ob es solo
(`supports_solo`) und/oder im Team (`supports_teams`) spielbar ist.
Damit kein Team im Nachteil ist, gibt es Teams nur, wenn alle **exakt gleich groß** sind
(2 bis 4 Teams mit je mindestens 2 Spielern):

| Spieler | mögliche Teams |
|---|---|
| 4 | 2 × 2 |
| 6 | 2 × 3 oder 3 × 2 |
| 8 | 2 × 4 oder 4 × 2 |
| 9 | 3 × 3 |
| 10 | 2 × 5 |
| 12 | 2 × 6, 3 × 4 oder 4 × 3 |
| 1–3, 5, 7, 11 | nur solo |

Ausnahme: Ein Minispiel mit `uneven_teams = true` in der `info.tres` gleicht selbst aus und bekommt
auch Teams, die sich um einen Spieler unterscheiden (z. B. 5 Spieler: 3 gegen 2, 11 Spieler: 4/4/3;
jedes Team mindestens 2, `Teams.team_counts`). Mit `single_teams = true` bildet bei 2 oder 3 Spielern
jeder ein eigenes Team (bisher nur „Flugzeuge abschießen“).

Kann ein Minispiel beides, lost der Server vor der Runde aus: erst Solo oder Team (50:50),
dann eine der möglichen Aufteilungen. Die Spieler werden zufällig verteilt. Die Auslosung
ist animiert: Ein Schriftzug springt zwischen SOLO und TEAMS hin und her und bleibt
stehen. Bei Teams erscheinen danach die Namen nacheinander in den Team-Spalten.
Die Teams heißen „Team Gold“, „Team Türkis“, „Team Violett“ und „Team Limette“
(`core/teams.gd`). Im Spiel tragen die Figuren ein Stirnband in Teamfarbe, und ihr Name
ist in der Teamfarbe eingefärbt.
**Die letzte Runde ist immer solo** (außer im [Team-Modus](#team-modus)), auch in kurzen Partien ohne Finale-Ansage: So kann jeder für sich noch aufholen.
Zur Wahl und zur Abstimmung stehen dann nur Minispiele mit `supports_solo`, und die Auslosung Solo/Team entfällt. Sind
für die Spielerzahl nur reine Team-Minispiele eingeschaltet, geht es normal im Team weiter (`GameManager._wants_solo`).
Zum Testen: `--mode team` und `--minigame ID` haben Vorrang. Prüfen: `tools/letzte_runde_test.tscn`.

Die Zeiten stehen in `PHASE_DURATIONS` in `core/game_manager.gd`.

**Punkte** vergibt das Framework zentral (`PLACE_POINTS` in `core/game_manager.gd`):
1. Platz 10, 2. Platz 7, 3. Platz 5, dann 3, 2, 1, danach 0.
Ab 9 Teilnehmern bekommen zehn Plätze Punkte (`CROWD_PLACE_POINTS`): 15, 12, 10, 8, 6, 5, 4, 3, 2, 1.
Bei Gleichstand bekommen alle Beteiligten denselben Platz, der nächste Platz folgt direkt
(1., 2., 2., 3.). Im Team-Modus bekommt jedes Teammitglied die Punkte seines Teams.
Wer während einer Runde die Verbindung verliert, wird in dieser Runde nicht gewertet, außer das Ergebnis stand schon fest
(„Siegerbild vor der Ergebnistafel“).

**Netzwerk:** Der Server ist die einzige Instanz, die den Spielzustand ändert. Er schickt bei
jeder Änderung den kompletten Zustand an alle. Jede Instanz lädt das aktuelle Minispiel
unter `Main/World/Minigame`, also unter demselben Pfad auf allen Rechnern. Dadurch
funktionieren RPCs innerhalb der Minispiel-Szene. Auch der dedizierte Server lädt das
Minispiel, ohne Bild, und simuliert es.

### Team-Modus

Schalter „Team-Modus“ in der Lobby (`GameManager.team_match`). An: Die Teams aus der Lobby bleiben die ganze Partie gleich, und die
Punkte zählen fürs Team. Aus: alles wie oben beschrieben. Regeln ohne Autoloads: `core/team_match.gd`.

**Lobby** (`lobby/team_panel.gd`, rechts): Der Spielleiter wählt 2 bis 4 Teams. Jeder klickt sein Team selbst an, der Spielleiter kann über
die Namen andere verschieben und „Zufällig verteilen“. Der Server prüft jede Anfrage (`_server_set_team`: nur in der Lobby, sich selbst oder
als Spielleiter, nur vorhandene Teams). Starten geht erst, wenn jeder ein Team hat, mindestens zwei Teams besetzt sind und ein
eingeschalteter Modus passt (`GameManager.start_block()`), sonst steht der Grund unten in der Lobby. Bots gehen ins kleinste Team.

**Welche Minispiele kommen dran?** (`MinigameInfo.fits_teams`)

| Minispiel | im Team-Modus |
|---|---|
| kann Teams (`supports_teams`) | immer als Teamspiel mit den festen Teams, nie solo. Passt Anzahl oder Größe nicht, wird es übersprungen: verlangt sind gleich große Teams (mit `uneven_teams` höchstens ein Spieler Unterschied) mit mindestens 2 Spielern, dazu `max_teams`, `team_size`, `team_sizes`, `single_teams` |
| Solo mit Team-Variante (`team_match_variant`: Woolblock, Jump and Run, Heiße Kartoffel, Brückenbauer, Showdown, Ritterturnier, Mongo Fighters, Leck im U-Boot, U-Boot im Dunkeln, Sniper vs Runner, Verstecken) | als Teamspiel mit den festen Teams, egal wie groß, auch ein Team mit nur einem Spieler. Mit `team_variant_diff` nur bis zu diesem Unterschied (Leck im U-Boot und Verstecken: 1, U-Boot im Dunkeln und Sniper vs Runner: 0), sonst jeder für sich und der Durchschnitt zählt. Ohne Team-Modus bleibt es ein reines Solo-Minispiel |
| kann keine Teams | immer (wenn die Spielerzahl passt): jeder für sich, das Team zählt im Durchschnitt |

**Ungleich große Teams:** `uneven_teams` gilt in jeder Partie und verlangt, dass das Minispiel selbst ausgleicht. `uneven_team_match`
erlaubt einen Spieler Unterschied nur im Team-Modus (mindestens 2 je Team), ohne Team-Modus bleibt es bei 5, 7 und 11 Spielern beim
Solo. Das haben nur Klavier-Hero und Wissensabfrage: Beide werten den Durchschnitt je Kopf, und niemand kann andere behindern. Nicht
freischalten, wo Punkte addiert werden, wo das letzte Team gewinnt oder wo man gegeneinander kämpft: Dort hilft jeder Kopf mehr (beim
Minigolf schadet er, weil die wenigsten Schläge gewinnen). Rocket Mongos und Liga der Mongos stärken das kleinere Team zwar, aber nicht
gleichmäßig genug und bleiben deshalb gesperrt. Gemessen am 29.12.2026 mit Bots, die Seiten im Wechsel, freigeschaltet würde bei 40 bis 60 %:

| Siege des kleineren Teams | 3 gegen 2 | 4 gegen 3 | Messreihe |
|---|---|---|---|
| Rocket Mongos | 19 von 60 (32 %) | 44 von 60 (73 %) | `tools/rocket_messreihe.tscn` |
| Liga der Mongos | 0 von 32 | 2 von 32 | `tools/liga_messreihe.tscn` |

**Eigene Team-Variante:** `team_match_variant = true` in der `info.tres`, Kurztext für den Ladescreen in `assets/ladeclips/tipps.json`
unter „teams“. Im Minispiel gilt dann `is_team_mode()`; die Wertung muss mit jeder Teamgröße zurechtkommen (`make_team_ranking`). Ist
großer Unterschied unfair, begrenzt ihn `team_variant_diff`; außerhalb davon läuft die Runde solo wie bisher.

Es gibt keine Auslosung (`TEAM_DRAW` entfällt), und die letzte Runde ist nicht zwingend solo. Leere Teams zählen nicht mit: `teams` enthält nur die
besetzten, `round_slots` sagt, welches feste Team dahintersteht. Namen und Farben im Minispiel sind die des festen Teams, außer das Minispiel
hat eigene (`team_names`, z. B. „Team Orange“); dann nennt der Ladescreen beide. Für feste Teams in Anzeigen
`Teams.fixed_name(i)`/`fixed_color(i)` nehmen, nicht `team_name(i)`. Innerhalb der Teams wechselt die Reihenfolge jede Runde, damit Rollen wechseln.

**Wertung** (`TeamMatch.score_round`): Jede Runde gibt jedem Team einmal 10/7/5/3 Punkte nach Platz, egal wie viele Mitglieder es hat, im Finale
doppelt. Gleichstand teilt den Platz, der nächste folgt direkt.

- Team-Minispiel und Team-Variante: Es zählt der Platz, den das Minispiel dem Team gibt.
- Solo-Minispiel ohne Team-Variante: Jeder bekommt die gewohnten Einzelpunkte für seinen Platz (ab 9 Spielern die lange Liste). Der **Durchschnitt je Kopf**
  reiht die Teams. Beispiel: Plätze 1 und 5 (10 + 2, Schnitt 6) schlagen die Plätze 2, 3 und 4 (7 + 5 + 3, Schnitt 5).
- Wer die Verbindung verloren hat, zählt im Durchschnitt nicht mit. Ist niemand aus einem Team mehr da, bekommt es nichts.

`team_results` und `team_standings` sind Rundenwertung und Gesamtstand der Teams (Zeilen `ui/team_row.gd`; auch Siegerehrung, Finale-Ansage
und Wartebildschirm zeigen Teams). Rekorde, Münzen, Battle Pass und Erfolge bleiben je Spieler (`base` in `round_results`); eine gewonnene
Partie zählt für jeden aus dem Siegerteam, weil `total` in `standings` dann der Stand seines Teams ist. Spezialpreise, die vom eigenen Rang
erzählen (`Awards.RANK_AWARDS`), gibt es nicht.

**Kommen und gehen:** Wer mit demselben Namen zurückkommt, ist wieder in seinem Team. Neue kommen ins kleinste Team, das beim Start besetzt war.
Ändert sich dadurch die Größe, fallen Minispiele weg oder kommen dazu. Hat nur noch ein Team Spieler, endet die Partie nach der Runde mit der Siegerehrung.

Zum Testen: `--team-match N`. Prüfen: `tools/team_modus_test.tscn`, Team-Varianten und ungleiche Teams: `tools/team_varianten_test.tscn` und `tools/team_varianten_neu_test.tscn`, `tools/mongo_fighters_team_test.tscn`, Bilder: `tools/ui_schau.tscn -- --teams 4 [--ungleich] --spieler 8`.

### Siegerbild vor der Ergebnistafel

Zeigt ein Minispiel am Ende selbst den Sieger (Jubel, Name, Konfetti), ruft es statt `finish(ranking)` die Funktion
`finish_after(ranking)` auf. Die Ergebnistafel kommt dann erst nach 3 s (`Minigame.WINNER_TIME`, zweites Argument für andere Zeiten).

- Die Rangliste steht ab dem Aufruf fest. Weitere Aufrufe zählen nicht, `report_record` und `report_board` gehören davor.
- Wer während des Siegerbilds geht, behält Platz, Punkte und Rekord. Endet das Zeitlimit oder sind alle weg, kommt das Ergebnis sofort
  und gilt als regulär; ist nur noch eine Partei da, bricht das Framework nicht ab.
- `force_finish()` muss trotzdem sofort liefern: nach dem eigenen Ende dort `finish_now()` aufrufen.
- `max_duration` muss die 3 s mit abdecken, sonst wird das Bild kürzer. `on_player_left()` kommt auch währenddessen und darf das Bild
  nicht überschreiben (`is_ending()`).
- Baut man das Schlussbild mit `minigames/shared/finale.gd`, braucht man das nicht.

Test für alle, die es nutzen: `godot --headless --path . res://tools/siegerbild_test.tscn`.

### Finale, Abstimmung, Spezialpreise, Daumen

- **Finale:** Ab 3 Runden ist die letzte das Finale: eigene Ansage (`ui/finale_splash.gd`, Phase `FINALE`, 5,5 s) und
  doppelte Punkte (`FINALE_FACTOR`). Battle Pass und Erfolge bekommen die einfachen Punkte (`base` im Rundenergebnis).
  Gespielt wird immer solo (siehe „Solo oder Team“), die Ansage sagt „Jeder gegen jeden!“.
- **Abstimmung:** Vor jeder Runde mit 50 % Chance (`VOTE_CHANCE`) stehen drei zufällige Minispiele zur Wahl (Phase
  `VOTE`, `ui/vote_screen.gd`), nach denselben Regeln wie die Zufallswahl. 10 s Zeit, umentscheiden geht; haben alle
  gewählt, wird sofort ausgelost. Passen keine drei Minispiele zur Spielerzahl (vor der letzten Runde: keine drei
  solo spielbaren), gibt es keine Abstimmung. Zum Testen:
  `--vote an` / `--vote aus`.
- **Auslosung der Abstimmung** (`core/vote_draw.gd`): Jede Stimme ist ein Los, auch die der Bots. Bei 2:1 gewinnt das eine
  Minispiel also mit 2/3, das andere mit 1/3; ohne Stimme gewinnt keines, und hat niemand gewählt, haben alle die gleiche
  Chance. Die Karten zeigen die Chancen live. Nur der Server lost (`GameManager._finish_vote`), danach stehen Stimmen und
  Gewinner fest. Ein Lichtrahmen läuft über die Karten mit Stimmen und rastet auf dem Gewinner ein (`VOTE_DRAW_TIME`),
  dann hat der seinen Auftritt (`VOTE_WINNER_TIME`), zusammen 4 s; kann nur eine Karte gewinnen, entfällt das Licht. Der
  Weg folgt aus `vote` (`VoteDraw.path`), die Uhr ist die Restzeit der Phase: So zeigen alle dasselbe, auch wer
  mittendrin beitritt. Vor dem Einrasten darf nichts den Gewinner verraten. Prüfen: `tools/abstimmung_test.tscn`,
  `tools/abstimmung_lauf.sh` (Netz), Bilder mit `tools/ui_schau.tscn -- --nur abstimmung` (mit `--fixed-fps 30`).
- **Spezialpreise:** bis zu fünf nach der letzten Runde (Phase `AWARDS`, `ui/awards_screen.gd`), Regeln und Texte in
  `core/awards.gd`. Erst ab 3 gespielten Runden, höchstens einer je Spieler, keiner für den Gesamtsieger, der Letzte bekommt
  immer einen. Sie geben keine Punkte. Neuer Preis: `TITLES`, `_score`, `_text` und ein Symbol in `ui/award_icon.gd`.
  Wer gerade im Scheinwerferlicht steht, darf Emotes machen (`GameManager.is_on_award_stage`), sonst niemand.
- **Gesichter:** Abstimmung, Ranglisten, Warten, Team-Auslosung und Kopfreihe (`HudKit`) zeigen das Gesicht jedes Spielers mit Hut,
  Maske und Bart (`ui/face_thumbs.gd`). Der Ausschnitt richtet sich nach dem Umriss, wie ihn die Kamera sieht; der Kopf ist
  immer ganz drauf, sehr lange oder breite Haare blenden am Rand aus. Prüfen: `tools/gesichter_test.tscn`, Bilder aller
  Kosmetiks: `tools/kosmetik_schau.tscn -- --bilder ORDNER`.
- **Ergebnis und Zwischenstand** (`ui/results_board.gd`, Zeilen `ui/rank_row.gd`): Milchglas über dem Bild, der Sieger kommt zuletzt.
  Im Zwischenstand stehen erst die alten Plätze, dann zählen die Punkte hoch und die Zeilen tauschen die Plätze.
- **Warten** (`ui/waiting_screen.gd`): Wer mitten in einer Runde beitritt, sieht seine Figur auf der Bühne (Klick = Sprung), den Clip des
  laufenden Minispiels, den Zwischenstand und Tipps.
- **Daumen:** Bei Ergebnis, Zwischenstand und Siegerehrung bewertet jeder Teilnehmer das Minispiel (`ui/rating_bar.gd`).
- **Statistik:** Offizielle Server melden Stimmen und Daumen nur als Summe je Minispiel (`/v1/server/votes`,
  `/v1/server/ratings`), mit zufälligem Schlüssel ohne Bezug zur Runde. Bots ohne Konto zählen nicht. Zu sehen im
  Admin-Portal unter „Mongo Konten“ (`account_service/src/mongo_konten/mood.py`).
- **Auslosung Solo/Team:** Solange gelost wird, darf nichts das Ergebnis verraten: Die Team-Überschriften erscheinen erst
  danach, und ihr Platz bleibt auch bei Solo frei (`ui/team_draw.gd`).

## Rekorde

Der Server merkt sich je Minispiel den besten Wert aller Zeiten mit Name und Datum. Der
Ladescreen zeigt ihn vor der Runde, das Ergebnis meldet groß, wenn er gebrochen wurde.

Mit Konten ([`plan-konten.md`](plan-konten.md), Etappe 6) liegen Rekorde und Bestenlisten
im Konto-Dienst statt in `rekorde.json`: Der Server lädt sie beim ersten Bedarf (`GET /v1/records`), rechnet
für die sofortige Anzeige lokal und meldet als offizieller Server über die Warteschlange
(`POST /v1/server/records`); der Dienst entscheidet endgültig. Einträge hängen an der Spieler-ID des Kontos, angezeigt
wird der aktuelle Name (gelöschte Konten: „gelöschter Spieler“). Der Dienst merkt sich zu jedem Eintrag auch den
meldenden Server und dessen Spielversion (`game_version`; bei älteren Einträgen unbekannt). Inoffizielle Server zeigen Rekorde nur an;
Server der Serverliste führen stattdessen ihre eigene Liste ([`serverliste.md`](serverliste.md), „Eigene Rekordliste“).
Dieselben Meldungen und die Siege ergeben die zentrale **Gesamtrangliste** über alle Minispiele ([`gesamtrangliste.md`](gesamtrangliste.md)).

| Minispiel | Rekord | getrennt nach |
|---|---|---|
| Jump and Run | kürzeste Zeit | Strecke |
| Kartrennen | kürzeste Zeit | – |
| Seifenkistenrennen | kürzeste Zeit | Strecke (die Heuwiese ohne Zusatz, wie vor den neuen Strecken) |
| Showdown | schnellster Treffer nach „ZIEH!“ | – |
| Tasten-Duell | meiste Anschläge | – |
| Fast Typers | schnellster Text in Anschlägen pro Minute, nur wer fertig wird | – |
| Lampenfieber | längste richtig geklickte Reihenfolge | – |
| Malerei-Arena | meiste Felder | Besetzung (z. B. 4 Spieler, 2 Teams zu 3) |
| Lasertag | meiste Punkte | Besetzung |
| Klavier-Hero | meiste Punkte eines Spielers (auch im Team, nie der Durchschnitt) | Stück |
| Kaiju-Alarm | meister Schaden eines Soldaten am Monster | Besetzung |
| Mongo-Panzer | meiste Abschüsse eines Spielers in einer Partie (nur eindeutige Bestwerte) | Besetzung |
| Piratenschiffe | meiste Kanonentreffer eines Spielers in einer Partie (nur eindeutige Bestwerte; seit dem Umbau 2258 größere Schiffe, 3 Minuten) | Besetzung bzw. Schiffszahl |
| Brückenbauer | meistes gespartes Geld, wenn alle fünf Fahrzeuge drüben sind (je Karte) | – |
| Mongo-Imbiss | meiste Taler in der Kasse eines Spielers | „1 Minute“ (seit dem Umbau) |
| Mongo-Küche | meiste servierte Gerichte einer Küche (Team bzw. Spieler) | Besetzung |

Kartrennen hat dazu eine **Bestenliste** der schnellsten Runden (je Strecke): zehn Plätze, jeder Name einmal.
Ladescreen und Ergebnis zeigen die ersten fünf (im Ergebnis ab fünf Spielern drei).

- Datei: `user://rekorde.json` auf dem Server, mit `tools/server_update.sh` eingerichtet also
  `/var/lib/mongo-party/.local/share/godot/app_userdata/Mongo Party/rekorde.json` (der Pfad
  steht auch im Server-Log). Sie übersteht Neustart und Update. Fehlt sie oder ist sie kaputt
  (dann bleibt sie als `rekorde.json.kaputt` liegen), fängt der Server neu an.
- Spelling Bee hat keinen Rekord: Wer alle Runden übersteht, hat das Höchstmaß schon erreicht.
- Kein Rekord: Gleichstand, vom Framework abgebrochene Runden, wer vor dem Ergebnis geht,
  und unmögliche Werte (`record_min`, `record_max`).
- Ändert sich eine Strecke oder Regel so, dass alte Werte nicht mehr vergleichbar sind, den
  Eintrag bei gestopptem Server aus der Datei löschen.
- Code: `core/highscores.gd`. Tests: `godot --headless --path . res://tools/highscore_test.tscn`
  und `tools/highscore_lauf.sh AUSGABEORDNER` (Server und zwei Bots).

**Ein Minispiel anmelden:** in der `info.tres`

```
record = 1                  # 1 = höchster Wert, 2 = kürzeste Zeit in Sekunden
record_unit = "Treffer"     # nur bei 1
```

und im Skript, auf dem Server vor `finish()`:

```gdscript
report_record([id], wert)   # oder ein ganzes Team: report_record(teams[i], wert)
```

Eine Bestenliste geht genauso, mit oder ohne Rekord: in der `info.tres`

```
board = 2                           # wie record: 1 = höchster Wert, 2 = kürzeste Zeit
board_title = "Schnellste Runde"
board_limit = 18.0                  # bessere Werte sind unmöglich
```

und im Skript `report_board(id, wert)`, auch mehrmals je Spieler: Der beste Wert zählt.

Runden mit Mutation haben von selbst einen eigenen Rekord.

Nur bei Werten, die sonst nicht vergleichbar sind: `record_variant()` überschreiben, z. B. den
Namen der Strecke, `lineup()` (Besetzung) oder die Sprache der Texte (Fast Typers: `en`, Deutsch bleibt leer) zurückgeben. Der Wert muss vom Server kommen,
nie ungeprüft aus einem Client-RPC.

## Mutationen

Eine Mutation ist eine seltene Abwandlung eines Minispiels. Vor jeder Runde würfelt der Server,
ob eine kommt (höchstens eine). Dann sehen alle zuerst die Ansage „MUTATION“ mit Name und
Erklärung (4,5 s, `ui/mutation_splash.gd`, Sound `mutation`), danach Intro und Countdown wie
immer. Menü, Würfeln, Ansage und Übertragung macht das Framework.

Einem Minispiel eine Mutation geben:

1. **In seiner `info.tres` anmelden** (Beispiel: `minigames/tasten_duell/info.tres`):

   ```
   [ext_resource type="Script" path="res://core/mutation_info.gd" id="2_mutation"]

   [sub_resource type="Resource" id="ZuPferd"]
   script = ExtResource("2_mutation")
   id = "zu_pferd"
   title = "Zu Pferd"
   description = "Was anders ist, in 1 bis 2 Sätzen."
   chance = 20

   [resource]
   ...
   mutations = Array[ExtResource("2_mutation")]([SubResource("ZuPferd")])
   ```

   `chance` ist die Wahrscheinlichkeit in Prozent, die der Spielleiter ändern kann. Optional:
   `controls` (andere Steuerung im Ladescreen), `replaces_description = true` (die Beschreibung
   des Minispiels gilt gar nicht mehr) und `min_players`, `server_languages` (nur in diesen Serversprachen, [sprachen.md](sprachen.md#minispiele-mit-sprachinhalt)). Mehrere Mutationen: mehrere
   `sub_resource` in der Liste, mit Komma getrennt. `load_steps` oben darf fehlen.
2. **Im Skript des Minispiels abfragen**, ab `setup()` und auf allen Rechnern gleich:

   ```gdscript
   if has_mutation("zu_pferd"):
   ```
3. **Testen:** Server mit `--minigame showdown --mutation zu_pferd` starten.

**Bilder im Menü:** `assets/modi/<id>.webp`, für eine Mutation `assets/modi/<id>-<Kennung>.webp`
(16:9, 640×360, um die 30 KB). Das Menü findet sie über die Kennung, einzutragen ist nichts; ohne
Bild zeigt die Karte eine bunte Kachel mit den Anfangsbuchstaben. Der Text daneben ist die
`description` aus der `info.tres`. Am besten ohne lesbaren Text; geht das nicht, je Sprache eine Fassung in
`assets/modi/en/` ([sprachen.md](sprachen.md#bilder-und-filme)). So entsteht ein neues Bild:

1. `tools/modus_bild.sh /tmp/bild 8300 mein_spiel 5 120` spielt den Modus mit fünf Bots und
   speichert zwölfmal Rohbilder: `hud_*.png` (wie im Spiel), `frei_*.png` (ohne
   Anzeigen). Als sechste Angabe geht eine eigene Kamera, siehe Kopf des Skripts.
2. Ansehen und eines nehmen, an dem man den Modus sofort erkennt, dann verkleinern:
   `magick frei_003.png -resize 640x360 -quality 90 assets/modi/mein_spiel.webp`
3. `godot --headless --path . --import`, danach Bild **und** `.import`-Datei committen (darin
   `compress/mode=1`, sonst liegt das Bild unkomprimiert groß im Spiel).

Auf einem Rechner ohne Grafikkarte und Bildschirm (Debian 12) vorher
`tools/software_grafik.sh /tmp/grafik` aufrufen und `GL=/tmp/grafik/gl.sh` vor Schritt 1 setzen.

Test: `godot --headless --path . res://tools/mutation_test.tscn`. Die Regeln des Menüs stehen in
`core/mode_settings.gd`, das Menü selbst in `ui/mode_menu.gd`.

Die Karten ordnet `ui/card_grid.gd` an: Ein Modus mit Mutationen bekommt genau die doppelte Höhe
(zwei normale Karten plus Abstand), daneben stehen zwei normale untereinander. Ab fünf Mutationen steht deren Bild klein in der Kopfzeile, damit die Karte nicht zu hoch wird. Das ergibt sich aus
der `info.tres`; braucht eine Karte mehr Platz, werden alle Felder höher.

**Tasten-Duell „Zufallstasten“ (30 %):** Statt der Leertaste gilt immer die angezeigte Taste
(W, A, S, D oder Leertaste), für alle dieselbe Folge. Wer sich verdrückt, ist 1,5 s gesperrt und
bekommt danach die nächste Taste. Der Server prüft Taste und Sperre.

**Tasten-Duell „Jede Taste“ (15 %):** Jeder neue Tastendruck zählt, egal welche Taste (nicht
Esc, kein Echo beim Gedrückthalten). Der Weg zum Server ist derselbe wie im Normalfall
(`_rpc_press`, mit dem Autoklicker-Schutz, hier bis 25 pro Sekunde, siehe [minigames.md](minigames.md#tasten-duell)); die Säule wächst wie sonst. Bots drücken
wie im Normalfall. Eigener Rekord wie bei jeder Mutation.

**Tasten-Duell „Linksklick“ (10 %):** Die ganze Runde zählt nur die Aktion `primary`
(Linksklick) statt der Leertaste; die Leertaste und andere Tasten zählen nicht. Abgefragt in
`_unhandled_input` (Bedienfelder des Spiels lassen die Maus durch, im offenen Menü zählt nichts),
ein Doppelklick ist ein Druck. Der Weg zum Server, die Ratengrenze und die Bots sind dieselben wie im
Normalfall. Idee von bscjannis (Discord).

**Weitere, je 20 %:**

| Minispiel | Mutation | Was anders ist | Wo |
|---|---|---|---|
| Heiße Kartoffel | „Doppelt heiß“ (`doppelt_heiss`) | zwei Kartoffeln; die zweite nur ab 4 Lebenden, niemand trägt zwei | `_spuds` |
| Bodenlava | „Blackout“ (`blackout`) | Sonne und Himmel aus, nur die Lava leuchtet | `_lights_out` |
| Lasertag | „Ein Treffer“ (`ein_treffer`) | ein Leben statt drei | `_max_lives` |
| Lasertag | „Energiekern“ (`energiekern`) | Kern auf dem Podest, 5 s lang zählt jeder Treffer doppelt | `energiekern.gd` |
| Rocket Mongos | „Flummi“ (`flummi`) | kleiner Ball, prallt fast ohne Verlust ab | `ball_physics.gd`, `make_bouncy` |
| Malerei-Arena | „Regen“ (`regen`) | 2 Wolken (ab 9 Spielern 3) waschen Farbe weg | `rain_clouds.gd` |
| Woolblock | „Falsche Farbe“ (`falsche_farbe`) | Farbwort in anderer Schriftfarbe, es gilt das Wort | `_shown_color` |
| Mongo-Panzer | „Querschläger“ (`querschlaeger`) | 5 statt 2 Abpraller | `panzer_rules.gd`, `WILD_BOUNCES` |
| Kissenschlacht | „Orkan“ (`orkan`) | Dauerwind, dreht etwa alle 6 s | `STORM_…`, `_storm_push` |
| Stichfest | „Springflut“, „Ebbe“, „Drehwind“, „Kartenberg“, „Langfinger“ (je 10 %) | eigene Reihe von Durchgängen, Trumpfwechsel, wandernde Karte ([minigames.md](minigames.md#stichfest)) | `MUTATION_PLANS` |

**Tasten-Duell „Marathon“ (20 %):** Die Runde dauert 90 s statt 20 s (`MARATHON_DURATION`).
Dafür steht `max_duration` auf 110 s und `record_max` auf 1800; der Rekord ist ohnehin eigen.

## Grafik

- Renderer: **Forward+** (Vulkan/D3D12). Ohne passende Grafikkarte fällt Godot automatisch
  auf OpenGL (Compatibility) zurück, dann fehlen nur einige Effekte. Der dedizierte Server
  läuft headless und braucht keine Grafik.
- `core/visual_style.gd` gibt jedem WorldEnvironment automatisch dieselbe Bildstimmung:
  Filmic-Tonemapping, mehr Sättigung und Kontrast, Umgebungsverdeckung (SSAO), Leuchten
  für sehr helle Flächen und halb so dichten Nebel. Abschalten pro Szene mit der Meta
  `keep_style` am WorldEnvironment.
- Die Figuren haben ein Randlicht und eine dünne dunkle Umrisslinie
  (`core/character/outline.gdshader`), außer im Geister-Modus.
- Gemeinsame Shader in `core/shaders/`: `lava.gdshader` (treibende Krustenschollen,
  glühende Risse, pulsierend, ohne Texturen) für die Lavafestung und später Bodenlava.
- `surface.gdshader` + `core/surface_material.gd` (`SurfaceMaterial.make(Farbe, Art)`):
  Gras, Erde, Stein, Holz, Putz und Laub mit Farbvariation, selbst erzeugter Normal Map aus
  3D-Rauschen (keine UVs nötig) und Fake-AO knapp über dem Boden. Genutzt in Verstecken,
  Scharfschützen und im Flieger-Gelände.
  Laub (Baumkronen, Hecken, Schilf) wiegt sich im Wind (Vertex-Shader, `wind`).
- `core/surface_detail.gd` (`SurfaceDetail`): Jedes einfarbige, glatte `StandardMaterial3D` bekommt automatisch eine
  leicht raue Normal Map und kaum sichtbare Flecken (dreiseitig, ohne UVs; `VisualStyle` ruft es für jedes neue Mesh
  auf). Glatt bleiben Figuren und Kosmetik, Leuchtendes, Durchsichtiges, Poliertes (`roughness` unter 0,45), Teile unter
  0,4 m und Materialien mit der Meta `glatt`. In Grafikqualität „Niedrig“ ist es aus.
- `ui/party_theme.gd` (`PartyTheme`): gemeinsames Aussehen aller Fenster, Knöpfe und Felder (dunkles Violett, Gold), dazu Leuchtrahmen
  (`glow`), Milchglas (`make_glass`), Titelschrift (`title`) und Funken (`burst`). Knöpfe federn von selbst. Neue Bildschirme
  sollen das benutzen statt eigener grauer Kästen. Prüfbilder: `tools/ui_schau.tscn`.
- `sky.gdshader`: Himmel mit ziehenden Comic-Wolken und Sonnenscheibe. VisualStyle ersetzt
  jeden ProceduralSky automatisch und übernimmt dessen Farben; bei dunklen Himmeln (Lava)
  werden die Wolken rauchig.
- Juice: Staubwölkchen beim Rennen und Landen (`PlayerAvatar._update_dust`), Kamerawackeln
  und Sichtfeld-Stoß bei Rückstoß (`ThirdPersonCamera.kick`, `ThirdPersonCamera.current`).
- Leuchten: Leuchtspuren (Scharfschützen, Flieger) und Mündungsblitz mit kurzem Licht sind
  heller als 1 und glühen dadurch im Glow; erreichte Checkpoint-Fahnen leuchten grün.
- Shader-Vorwärmung (`core/shader_warmup.gd`): Beim Start werden winzige Meshes mit allen
  Effekt-Material-Varianten angelegt, damit Godot die Shader beim Laden kompiliert und nicht
  mitten im Spiel (unter Windows/Direct3D 12 sonst sichtbares Einfrieren). Leuchten von
  Figuren (`Character.set_glow`) und Checkpoint-Fahnen ändern nur Werte, keine Features.

## Die Spielfigur

Jeder Spieler hat eine Figur aus Quadern mit Kugelaugen, in seiner Farbe und mit seinem
Namen darüber. **Jedes Minispiel benutzt diese Figur**, egal ob sie läuft, auf einem Turm
sitzt oder nur jubelt. Bausteine in `core/character/`:

| Baustein            | Wofür                                                                  |
|---------------------|------------------------------------------------------------------------|
| `Character`         | Nur die Optik: `setup_for_player(id)` setzt Farbe, Namen und im Team-Modus Stirnband und Namensfarbe, `anim` wählt die Animation (`idle`, `run`, `jump`, `fall`, `sit`, `cheer`). Die Animationen sind prozedural, ohne Animationsdateien. |
| `PlayerAvatar`      | Figur mit Physik zum Laufen und Springen (WASD, Leertaste). Die eigene Figur rechnet selbst, fremde Figuren gleiten zur empfangenen Position. |
| `AvatarSync`        | Erzeugt alle `PlayerAvatar`s und überträgt die Bewegungen (20×/s). In die Szene hängen und `spawn(players, positionen, blickrichtungen)` aufrufen. |
| `ThirdPersonCamera` | Folgt einer Figur, Drehung mit der Maus, Klick fängt die Maus.         |

Beispiele: In Plattform-Fallen laufen die Figuren mit `AvatarSync` herum. In der
Wissensabfrage sitzen sie als reine `Character` in Sesseln (`core/props/armchair.tscn`,
`Armchair.SIT_OFFSET` sagt, wo die Figur hin muss), im Tasten-Duell auf ihren Säulen.

## Kosmetik

Hüte, Haare, Masken, Bärte, Kleidung und Schuhe für die Spielfigur, auszusuchen im Hauptmenü und in der Lobby
(sechs Plätze: Haare/Hut, Gesicht, Bart, Schuhe, das Auto fürs Kartrennen und das Flugzeug für Flieger; High Heels kürzen die Beine um den Absatz). Die meisten schaltet man durch Erfolge frei, z. B. ein
bestimmtes Minispiel gewinnen oder dreimal Letzter werden.
Im Fenster steht oben farbig, was man hat (Angezogenes mit Rahmen und Häkchen), darunter
grau mit Schloss, Bedingung und Fortschritt, was noch fehlt. In der Lobby stehen alle Mitspieler mit
ihrer Kosmetik groß nebeneinander auf der Bühne (`PartyBackground.show_lineup`).
Test des Fensters: `godot --headless --path . res://tools/kosmetik_menue_test.tscn`.

Erfolge, Freischaltungen und Battle Pass liegen im **Konto** jedes Spielers (zentraler Konto-Dienst,
[`docs/plan-konten.md`](plan-konten.md)). Wie das funktioniert und wie der Admin hilft:
[`docs/kosmetik.md`](kosmetik.md#konto-und-fortschritt).

Ein neues Stück ist eine JSON-Datei in `assets/kosmetik/`. Anleitung, auch für Ideen ohne
Programmieren: [`docs/kosmetik.md`](kosmetik.md). Prüfen: `tools/kosmetik_pruefen.py`,
Tests: `godot --headless --path . --script tools/kosmetik_test.gd`, für die Autos auch
`tools/kart_test.tscn` und `tools/kart_abgleich_lauf.sh` (Server und zwei Clients), für die Flugzeuge
`tools/flieger_kosmetik_test.tscn` und `tools/flieger_abgleich_lauf.sh`.

## Emotes

**T** halten öffnet das Emote-Rad (mit der Maus zeigen, T loslassen), **1 bis 8** lösen ein Emote direkt aus (Winken, Tanzen, Jubeln, Lachen,
Weinen, Helikopter, Umfallen, Kopfstand; Six Seven auf der zweiten Seite des Rads). Alle sehen es an der Figur: in der Lobby, beim
Rundenergebnis, in der Siegerehrung und in Minispielen mit `emotes_while_playing` in der `info.tres`.

Ein neues Emote ist eine JSON-Datei in `assets/emotes/`. Anleitung, auch für Ideen ohne
Programmieren: [`docs/emotes.md`](emotes.md). Prüfen: `tools/emotes_pruefen.py`,
Tests: `godot --headless --path . --script tools/emote_test.gd`.

## Einstellungen

- Knopf „Einstellungen“ im Hauptmenü, in der Lobby (auch ESC) und im Spiel im Pausenmenü (ESC).
- Sprache: „Sprache / Language“, wirkt sofort, Abschnitt `general` ([sprachen.md](sprachen.md)).
- Grafik: Vollbild (auch F11), VSync, Qualität Hoch / Mittel (ohne SSAO) / Niedrig (ohne
  SSAO und Leuchten, 3D-Auflösung 75 %). Audio: Gesamtlautstärke (Bus „Master“; das Spiel
  hat bisher keine Sounds). Gespeichert in den Abschnitten `graphics` und `audio`,
  angewendet beim Start (`Settings.apply_all`). `--open-settings` öffnet das Fenster sofort
  (nur zum Testen).
- Mausempfindlichkeit getrennt
  für Lauf-Spiele (Third-Person), Ego-Sicht (Scharfschützen), Flugspiel und Autospiel
  (Umschauen), je Faktor 0,2–3,0. Gespeichert in `user://settings.cfg`, Abschnitt `mouse`.
- Steuerung: „Automatisch“ (Standard), „Maus und Tastatur“, „Controller“ (Abschnitt `input`, `Settings.input_device`),
  wirkt sofort. Regeln unten in „Menüs mit dem Controller“.
- Code: `core/settings.gd` (`Settings.mouse("flight")` usw.), Fenster `ui/settings_panel.gd`.
  Neue Minispiele mit Maussteuerung multiplizieren ihre Empfindlichkeit mit dem passenden Faktor.

### Plattform

Was von der Plattform abhängt, auf der das Spiel läuft, fragt das Spiel nur über `Platform`
(`core/platform/platform.gd`): Vorgabe für die Sprache (`language()`), Gerätehinweis (`device_name()`), Name und
Anmeldung bei der Plattform (`player_name()`, `can_login()`, `await login_proof()`). Ohne Plattform antwortet
`PlatformBackend` mit dem, was das System liefert, und ohne Anmeldung; das ist heute immer so.

- Eine Plattform ist ein Skript, das `PlatformBackend` erbt und nur ihren Teil überschreibt. Eingetragen wird es in
  `Platform.BACKENDS` unter dem Merkmal ihres Export-Presets. Fehlt es, läuft das Spiel ohne Plattform weiter.
- Im übrigen Code steht nie der Name einer Plattform, und jedes Fenster muss ohne Plattform funktionieren.
- Test: `godot --headless --path . --script tools/plattform_test.gd`.

### Tastenbelegung

- Im Einstellungsfenster „Tastenbelegung …“: je Aktion zwei Belegungen (Taste oder Maustaste,
  nicht das Mausrad drehen). Klick auf eine Belegung, dann neue Taste drücken; Esc bricht ab,
  Entf löscht. „Auf Standard zurücksetzen“ stellt alles wie in `project.godot` her.
- Doppelbelegung: Hat eine andere Aktion die Taste schon, tauschen beide (die andere bekommt
  die bisherige Taste, sonst ist sie dort frei); das Fenster sagt es. Nicht belegte Aktionen
  stehen rot da. Die beiden Zuschauen-Tasten dürfen sich Tasten mit dem Spiel teilen (man
  spielt ja nicht mehr mit), aber nicht miteinander.
- Fest und nicht belegbar: Esc, F11, Tab, 1 bis 8. Ebenfalls fest: die Tasten von Klavier-Hero,
  Fast Typers und Spelling Bee (Tippspiele) und Klicks auf Knöpfe, Lampen oder die Zeichenfläche.
- Aktionen (InputMap): `move_forward/back/left/right`, `jump`, `crouch`, `dash` (Shift: Sprint,
  Dash, Rempeln), `primary` (Linksklick: schießen, werfen, antippen), `aim` (Rechtsklick),
  `interact` (E), `reload` (R), `drop` (G), `drum` (Q, Tung Tung Tung Sahur), `whistle` (F), `melee` (F, Mongo Royale; teilt sich F mit `whistle`, `Keybinds.NEVER_TOGETHER`), `map` (M, Mongo Royale), `look_back` (Mausrad drücken),
  `emote_menu`, `spectate_prev/next`.
- Gespeichert in einer eigenen Datei `user://tastenbelegung.cfg` (nur Abweichungen vom
  Standard), geladen beim Start (`Keybinds.load_saved()` in `main.gd`).
- Code: `core/keybinds.gd` (`Keybinds`), Fenster `ui/keybind_panel.gd`.
  Test: `godot --headless --path . res://tools/tastenbelegung_test.tscn`.
- **Für neue Minispiele:** Tasten nie fest abfragen (`KEY_E`, `MOUSE_BUTTON_LEFT` …), sondern
  über die Aktion (`event.is_action_pressed("interact")`, `Input.is_action_pressed("aim")`).
  Neue Aktionen in `project.godot` und in `Keybinds.ACTIONS` eintragen. Tastenhinweise
  (HUD und `controls` in `info.tres`) mit Platzhaltern schreiben: `{jump}` wird zur Belegung
  („Leertaste“), `{move}` zu „WASD“, `{move_forward.1}` nur zur ersten Belegung. Im HUD per
  `Keybinds.fill("{reload}: nachladen")`, `controls` füllt der Ladescreen selbst.

### Menüs mit dem Controller

`ui/menu_pad.gd` (Knoten in `core/main.gd`) macht alle Menüs mit dem Controller bedienbar: A bestätigt, B geht
zurück, Steuerkreuz und linker Stick bewegen den Fokus (gehalten wiederholt es sich), LB/RB wechseln den Reiter, Start wirkt wie Esc
(Pausenmenü, Einstellungen in der Lobby). Godot belegt `ui_accept`/`ui_cancel` am Controller nicht selbst; der Knoten
trägt A und B nur ein, solange ein Menü bedient werden kann. Im Minispiel haben sie allein ihre Spielfunktion.

- Neuer Bildschirm: `MenuPad.page(self)`, neues Fenster darüber: `MenuPad.window(self)`, beides mit einem zweiten
  Argument, wenn B etwas anderes tun soll als Esc. Solange ein Fenster sichtbar ist, bleibt der Fokus darin, nach dem
  Schließen liegt er wieder, wo er war.
- `MenuPad.first(knopf)`: Hier liegt der Fokus beim Öffnen (ohne: das erste Element, oder was das Fenster selbst wählt).
- Statt `focus_mode = FOCUS_NONE`: `MenuPad.reach(knopf)`. Maus und Tastatur geben ihm weiter keinen Fokus, der
  Controller schon. Eigene Karten ohne `Button` reagieren in `_gui_input` zusätzlich auf `ui_accept`.
- Liegt ein Knopf in einem anderen oder weit weg, braucht er `focus_neighbor_…`, sonst findet ihn das Steuerkreuz nicht. Ebenso Karten
  verschiedener Größe: Godot nimmt das nächstgelegene Element, oft das falsche. Der Shop setzt mit dem Controller alle vier Wege selbst
  (`_link_cards`), am Rand auf die Karte selbst, dann bleibt der Fokus dort stehen.
- Blättern: `MenuPad.switcher(seite, wechsel)` ruft `wechsel.call(-1 | 1)` bei LB/RB (Reiter der Leiste, `hub_bar.gd`), mit `true` als drittem Wert
  bei LT/RT (Bereiche im Spind). Unter einem offenen Fenster wirkt es nicht. Eine Seite mit `first_focus()` bekommt den Fokus gleich beim Öffnen.
- Hinweise auf Knöpfe: `PadGlyph.hint(&"a", "Kaufen")` (`ui/pad_glyph.gd`), nur mit dem Controller zu sehen, am PlayStation-Controller
  (`MenuPad.sony`) mit Kreuz, Kreis, L1 … In den Minispielen übersetzt `PadPlay.SONY` die Namen (Quadrat, L2 …): Hinweise deshalb immer mit Platzhalter (`{interact}`), nie „X“. Wer sonst etwas umstellen muss, kommt in die Gruppe `MenuPad.DEVICE` und bekommt `pad_changed()`.
- Im Shop ist mit dem Controller jede Karte ein einziger Halt: Hinsteuern probiert an, A kauft nach einer Rückfrage oder zieht an, der rechte Stick
  dreht die Figur. Maus und Tastatur: Klick probiert an, der Knopf in der Karte kauft.
- Minispiele fragen Controller-Knöpfe über `MenuPad.is_down(MenuPad.pad(), JOY_BUTTON_A)` ab, nicht über `Input`: Was
  noch vom Bedienen eines Menüs gedrückt ist, zählt dort erst nach dem Loslassen.
- Welches Gerät gilt, entscheidet allein `MenuPad` (Einstellung „Steuerung“): `MenuPad.pad()` ist -1, solange der
  Controller nicht dran ist, dann zählen nur Maus und Tastatur. „Automatisch“: das zuletzt benutzte Gerät; ein nur
  angeschlossener oder driftender Controller schaltet nie um (Sticks und Trigger zählen ab halbem Ausschlag und nur, wenn sie vorher in Ruhe waren). „Maus und Tastatur“:
  Controller werden überall übergangen. „Controller“: bleibt trotz Mausbewegung an, bis geklickt oder getippt wird. Maus
  und Tastatur gehen in jeder Stellung weiter, auch in Minispielen mit Controller-Steuerung.
- Wer Controller-Ereignisse selbst in `_input` auswertet, fragt vorher `MenuPad.skips(event)`.
- Im Spiel selbst geht der Controller in den unter „Controller im Minispiel“ genannten Modi, sonst noch nicht.
- Tippen (Name, Adresse, Anmeldung, Chat) und neue Tasten belegen geht nur mit der Tastatur; aus einem Textfeld kommt man mit
  dem Steuerkreuz oder B immer wieder heraus.
- Tests: `tools/menue_controller_test.tscn` (jedes Menü: alles erreichbar, überall ein Weg zurück) und
  `tools/controller_spiel_test.tscn` (nichts löst doppelt aus). Ein neues Menü dort eintragen.

### Controller im Minispiel

`minigames/shared/pad_play.gd` macht aus Knöpfen und Sticks dieselben Aktionen wie Tastatur und Maus. Das Minispiel fragt weiter nur
seine Aktionen ab (`Input.is_action_pressed("interact")`, `event.is_action_pressed("primary")`):

```gdscript
const PadPlay := preload("res://minigames/shared/pad_play.gd")
PadPlay.make(self)      # in setup(), vor der Anzeige; Kennung in PadPlay.MODES eintragen (für den Ladescreen)
```

- Belegung: linker Stick laufen, rechter Stick umschauen und zielen, A springen, X benutzen, Y nachladen (`reload`) oder trommeln (`drum`), RT `primary`, LT `aim`, LB `dash`,
  B ducken, LB/RB zuschauen. Fest, nicht im Einstellungsfenster. Mongo Fighters liest den Controller selbst und meldet nur seine Namen.
- Eigene Belegung für einen Modus: Eintrag in `PadPlay.BINDINGS` (Fahren: Stick lenkt, RT/LT statt Stick hoch/runter) und eigene Namen in `MODES`.
  Wer eine Richtung statt einer Mausbewegung braucht (Billard), liest `PadPlay.stick_of(MenuPad.pad(), JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)`.
- `Keybinds.fill`/`label` nennen dann von selbst den Knopf („X: Kanone bedienen“), sobald der Controller gilt, und wieder die Taste nach dem
  ersten Tastendruck. Statt „Maus zielen“ schreibt man `{look} zielen`. Texte, die nur einmal gesetzt werden, beim Signal `changed` neu füllen.
  `GameHelp` und die Anzeigen aus `HudKit` tun das selbst: `PadPlay` ruft beim Wechsel `refill_keys()` an allem unter dem Minispiel auf.
- Stimmt ein ganzer Satz nur für die Maus („Klick eine Karte an“), kommt er mit seiner Fassung für den Controller in `PadPlay.TEXTS`; `PadPlay.text("…")`
  wählt aus, erst danach übersetzen und füllen. `GameHelp`, Ladescreen und `controls` tun das selbst: ihnen den deutschen Text geben, nicht `tr(…)`.
- View (PlayStation: Share/Create, `PadPlay.EMOTE_BUTTON`) öffnet überall das Emote-Rad und bleibt deshalb in jedem Modus frei. Solange es offen ist
  (`MenuPad.wheel_open`), bekommt das Minispiel nichts vom Controller.
- Fehlt ein Modus in `PadPlay.MODES`, sagt der Ladescreen dem, der gerade den Controller benutzt: „Braucht Maus und Tastatur“.
- Öffnet ein Modus mitten im Spiel ein eigenes Fenster, das die Knöpfe selbst liest (Inventar in Mongo Royale), setzt er so lange
  `window_open` am Knoten aus `PadPlay.make`: Dann löst kein Knopf und kein Trigger eine Aktion aus.
- Der rechte Stick kommt als `InputEventMouseMotion` an, also mit gefangener Maus wie eine Maus, samt deren Empfindlichkeit.
- Klickt man Knöpfe (Stichfest, Mongo-Imbiss, Mongo-Taktik, Mongo Date …), gehören sie als `MenuPad.window` angemeldet (`PadPlay.offer(anzeige, an)`); es darf nur sichtbar sein, solange es etwas zu wählen gibt.
- Eingebaut in Showdown, Woolblock, Leck im U-Boot, Heiße Kartoffel, Stichfest, Mongo-Küche, Piratenschiffe, Kaiju-Alarm, Sniper vs Runner,
  Tung Tung Tung Sahur, Mongo-Imbiss, Mongo-Taktik, Jump and Run, Kissenschlacht, Rocket Mongos, Schwerkraft-Billard, Mongo-Mechs, Brückenbauer (eigener Zeiger), Seifenkistenrennen, Mongo Royale, Plattform-Fallen, Sand Run, Bodenlava, Sumo-Ring, Malerei-Arena, Ritterturnier, U-Boot im Dunkeln, Flugzeuge abschießen, Chaos-Minigolf, Mongo Date, Mongo-Börse, Pferderennen, Wissensabfrage, Lasertag, Scharfschützen, Verstecken, Kartrennen, Flieger, Mongo-Panzer, Schleuder-Mongos, Lampenfieber, Tasten-Duell, Klavier-Hero (liest jeden Druck selbst), Pointen-Battle und Kritzel-Raten (Bildschirmtastatur), Liga der Mongos (Sticks: `moba_pad.gd`). Ohne bleiben Spelling Bee und Fast Typers. In einem neuen Modus
  genügen die Zeile und der Eintrag, wenn er alles über Aktionen abfragt; vorher am Controller ausprobieren.
- Muss man tippen, kommt die Bildschirmtastatur `minigames/shared/pad_typing.gd` dazu: `PadTyping.make(feld)` platzieren und `open(true)`
  statt `grab_focus()` rufen; dazu `PadPlay.make(self, false)` und die Namen `PadPlay.TYPING`.
- Test: `tools/probe_pad_test.tscn`.

## Umschauen mit gefangener Maus

Minispiele lesen die Maus in `_unhandled_input` (`InputEventMouseMotion`, nur bei `MOUSE_MODE_CAPTURED`). In der Bildmitte
darf dabei kein Bedienfeld mit `MOUSE_FILTER_STOP` liegen, sonst verschluckt es die Bewegung.

Unter Windows kommt die Bewegung der gefangenen Maus nur über „Raw Input“. Der bleibt in Godot 4.7.2 auf einzelnen Rechnern
aus (godot#126574, oft nach einem Fensterwechsel; über Fernzugriff godot#95501): Laufen und Klicken gehen, der Blick steht.
`core/mouse_guard.gd` (Knoten in `core/main.gd`) merkt, dass sich der Zeiger bewegt, ohne dass Ereignisse kommen, und schickt
die Bewegung selbst, für alle Minispiele. Kommt wieder eine echte, hört er auf. Er schreibt Zeilen mit `[Eingabe]` ins
Protokoll (`user://logs/godot.log`): Mausmodus, Fokus, Steuerung, Zahl und Typ der Controller, Empfindlichkeit, und ob
Bewegung ankommt. Mit Godot ab 4.8 lässt sich der Fehler auch an der Wurzel abstellen
(`input_devices/compatibility/windows/disable_raw_event_bulk_processing`).

Test: `tools/maus_umschauen_test.tscn` (Wächter und jedes Minispiel mit gefangener Maus).

## Hilfen im Spiel

Damit man einen Modus beim ersten Spielen sofort versteht (Konzept: `docs/konzept-verstaendlichkeit.md`,
Variante A), gibt es eine eigene Schicht `minigames/shared/game_help.gd`. Sie liegt über dem HUD eines
Minispiels, ändert keine Regeln, schickt nichts übers Netz und gehört nicht zum Kern. Eingebaut in
Mongo-Küche, Stichfest, Piratenschiffe, Mongo-Imbiss, Mongo-Börse, Ritterturnier und Brückenbauer, als Führung für Neulinge
auch in Kaiju-Alarm, Sniper vs Runner, Tung Tung Tung Sahur, Mongo-Taktik, Kissenschlacht, Rocket Mongos, Schwerkraft-Billard, Mongo-Mechs und (nur das Tastenbild)
Seifenkistenrennen.

```gdscript
const GameHelp := preload("res://minigames/shared/game_help.gd")
_help = GameHelp.make(self, "mein_spiel")          # in setup()
_help.intro("Ziel in einem Satz", "Team Gold", farbe, ["Schritt 1", "Schritt 2", "Schritt 3"])  # in start()
```

| Baustein | Aufruf | Was man sieht |
|---|---|---|
| Startmeldung | `intro(ziel, team, farbe, schritte)` | Ziel groß in der Mitte, darunter Team bzw. Rolle in deren Farbe, 4,5 s. **In `start()` aufrufen**, in `setup()` läuft sie hinter dem Ladescreen ab. Höhe `intro_center` (nur für sie: `goal_center`), mit `goal_plate` steht sie auf einer dunklen Tafel, damit keine Namen aus der Welt durchscheinen; `end_goal()` nimmt sie vorzeitig weg. |
| Erklärung beim ersten Mal | (in `intro`) | Hat der Spieler den Modus auf diesem Rechner noch nie gespielt, wird daraus eine Karte „So geht's“ mit bis zu drei Schritten (12 s, Klick oder Taste schließt). Gemerkt in `user://hilfen.cfg`. Ohne Schritte (z. B. für Zuschauer) nie. |
| Hinweiszeile | `step(text)` | Eine kurze Zeile unten (`step_bottom`), der nächste Schritt passend zur Lage; `""` blendet sie aus. Wartet, solange die Karte offen ist. |
| Erklären, wenn es zuschlägt | `explain_once(key, text)` | Mitteilung oben in der Mitte, einmal pro Runde je `key`, weitere warten. Läge sie auf der Karte oder der Startmeldung, wartet sie, bis der Platz frei ist (`tools/hinweistexte_test.tscn`). |
| Wegweiser | `add_marker(ziel, text, farbe)` | Schild über einem `Node3D` (durch Wände sichtbar, in jeder Entfernung gleich groß; dieselbe Material-Variante wie die Namen über den Figuren), am Bildschirmrand ein Pfeil, wenn das Ziel außer Sicht ist. Verschwindet mit dem Ziel. |
| Rückmeldung | `float_text(knoten, "+5 T", farbe)` | Text steigt über dem Knoten auf und verblasst. |
| Zeiger | `point_at(knopf, text, von)`, `point(stelle, text, von, entlang)`, `point_off()` | Hüpfender Pfeil auf ein Bedienelement oder eine Stelle im Bild (Bildschirmkoordinaten), mit `von` dazu eine Punktelinie dorthin („zieh das hierhin“), mit `entlang` liegt der Pfeil in Richtung der Linie („da lang“). Darf jedes Bild aufgerufen werden. |

**Führung für Neulinge** in der echten Runde (statt einer Probe, [probephase-modi.md](probephase-modi.md), Paket 3 und 4): Ein Schritt, den dieser Spieler
noch nie getan hat, wird gezeigt, bis er getan ist, und danach nie wieder:

```gdscript
_new_here = own != null and not own.bot and GameHelp.is_new("mein_spiel_schritt")   # in setup(), nur für Teilnehmer
# laufend: _new_here -> Wegweiser, step() oder point_at(); beim Zuschauen und nach dem Ende nichts
GameHelp.mark_seen("mein_spiel_schritt"); _new_here = false                          # sobald er getan ist
```

Sie kostet keine Rundenzeit, schickt nichts übers Netz und darf nichts verraten, was der Spieler sonst nicht wüsste. Zeigt sie dasselbe wie die
Karte beim ersten Mal, entfällt die Karte (Mongo-Imbiss). Test: `tools/wegweiser_test.tscn`, Prüfbilder: `tools/modus_schau.tscn` mit `--probe`.

- Alle Texte gehen durch `Keybinds.fill`, also mit Platzhaltern schreiben (`{primary}`).
- `elapsed` zählt die Sekunden seit `intro()`; damit zeigen die Spiele Hinweise nur in den ersten
  Sekunden. `clear()` räumt am Spielende alles weg.
- Mutationen: Texte, die eine Mutation betrifft, fragen sie selbst ab (Imbiss: Rattenplage).
- Auf dem dedizierten Server baut die Schicht nichts auf, alle Aufrufe sind folgenlos. Ohne Bildschirm
  (Tests, `--headless`) merkt sie sich Gesehenes nur im Speicher, damit ein Testlauf auf dem eigenen
  Rechner keine Erklärungen „verbraucht“; Testbots (`--bot`) kennen jeden Modus.
- Test: `godot --headless --path . res://tools/hilfen_test.tscn`.

## Probephase

Wo ein früher Fehler das Aus bedeutet, hilft kein Text: Dort darf man vor der echten Runde einmal ausprobieren. Der Baustein
`minigames/shared/practice.gd` klärt, ob geprobt wird, hält auf allen Rechnern die Zeit und zeigt überall dasselbe Bild
(Absperrband rundum, Schild „PROBE · zählt nicht“ mit Restzeit, am Ende „Jetzt gilt's!“). Was man probt, baut jedes Minispiel
selbst. Eingebaut in Showdown, Mongo Fighters, Woolblock, Leck im U-Boot, Spelling Bee, Heiße Kartoffel,
Stichfest, Mongo-Küche und Piratenschiffe; das Ritterturnier hat seinen eigenen
Probe-Ritt. Welcher Modus was braucht: [probephase-modi.md](probephase-modi.md).

```gdscript
const Practice := preload("res://minigames/shared/practice.gd")
_practice = Practice.make(self, "mein_spiel")       # in setup(), auf jedem Rechner
_practice.began.connect(_on_practice_began)         # aufbauen
_practice.ended.connect(_on_practice_ended)         # abräumen; der Server beginnt hier die echte Runde
if _practice.wanted():                              # Server, in start() oder später
	_practice.begin(15.0, true)                     # true: endet früher, wenn alle done() gemeldet haben
```

- **Wann:** nur, wenn mindestens ein Teilnehmer den Modus noch nicht kennt (`GameHelp.is_new`, je Rechner gemerkt; sein Rechner
  meldet es beim Aufbau). Kennen ihn alle, vergeht keine Zeit. Testbots kennen alles, mit `--probe` gilt jeder als neu.
- **Regeln:** kurz (höchstens gut 20 s), alle tun etwas, nichts zählt. Der Baustein legt die Dauer auf das Zeitlimit der Runde
  drauf (`GameManager.extend_play_time`), die Runde selbst wird also nicht kürzer. In `ended` alles auf den Stand vor dem Start setzen.
- **Zwei Arten:** Übt jeder für sich (Showdown, Fighters, Stichfest, Küche), rechnet nur der eigene Rechner und der Server erfährt nichts. Üben alle
  zusammen (Woolblock, U-Boot, Spelling Bee, Kartoffel, Piratenschiffe), läuft ein Durchgang mit den echten Regeln, aber ohne Ausscheiden.
- **Rückmeldung:** `verdict(true, "Getroffen!")` zeigt einen großen Haken, `verdict(false, …)` ein Kreuz. Höchstens ein kurzer Satz.
- **Abgänge:** Auf Gegangene wartet niemand; bleibt nur eine Partei übrig, endet die Probe. Endet das ganze Spiel (`force_finish`,
  Sieg durch Weggang), vorher `_practice.stop(false)` rufen, dann kommt `ended(false)` und kein „Jetzt gilt's!“.
- **Schild:** steht unten rechts, `sign_bottom` hebt es über eine Anzeige.
- Prüfbilder: `tools/modus_schau.tscn -- --modus ID --probe --ohne-bot --lagen …`. Tests: `tools/probe_test.tscn`, neue Modi dort in
  `MODES` und `_snapshot` eintragen; am Controller `tools/probe_pad_test.tscn`; übers Netz `tools/probe_lauf.sh AUSGABEORDNER`.

## Gemeinsame Bausteine

Fertige Teile in `minigames/shared/` für jedes Minispiel, im Aussehen von `PartyTheme`. Alle sind reine Optik, brauchen keine
Downloads, laufen mit 1 bis 12 Spielern bei 1280×720 wie bei 1920×1080 (die Oberfläche rechnet immer in 1280×720, breitere
Fenster sind breiter) und sind auf dem dedizierten Server folgenlos: Man darf sie dort ohne Abfrage aufrufen.
Startmeldung, Hinweise und Wegweiser liefert weiter `game_help.gd` (oben, „Hilfen im Spiel“).

| Datei | Inhalt |
|---|---|
| `hud_kit.gd` | Rangliste, Kopfreihe, Abklingzeit, Balken, Uhr, Zeichenhilfen und Symbole |
| `hit_marker.gd` | Trefferkreuz mit Ton, Bogen zur Richtung des eigenen Schadens |
| `finale.gd` | Schlussbild vor der Ergebnistafel, ruft `finish()` |
| `fx.gd` | Splitter, Staub, Konfetti, Lichtring aus einem festen Vorrat |
| `low_poly.gd` | Landschaft als ein Mesh: Bäume, Busch, Fels, Haus, Zaun, Laterne |
| `crowd.gd` | Publikum als ein Zeichenaufruf |
| `show_stage.gd` | Theaterbühne mit Samt, Dielen, Lichtkegeln, Verfolger |

Alle zusammen auf Bildern: `tools/bausteine_schau.tscn -- --bilder ORDNER`. Test: `tools/shared_bausteine_test.tscn`.

### Anzeigen: `hud_kit.gd`

```gdscript
const HudKit := preload("res://minigames/shared/hud_kit.gd")
var hud := HudKit.make(self)                                             # in setup()
_board = hud.add(HudKit.Board.new(), HudKit.TOP_RIGHT)
_clock = hud.add(HudKit.Clock.new("Runde 1 von 3"), HudKit.TOP_LEFT)
_dash = hud.add(HudKit.Ring.new(&"bolt", &"primary"), HudKit.BOTTOM_RIGHT)
_life = hud.add(HudKit.Bar.new("Leben", HudKit.GREEN, &"heart"), HudKit.BOTTOM_LEFT, Vector2(0, -40))
_heads = hud.add(HudKit.Heads.new(), HudKit.TOP)

_board.show_scores(self, _scores)            # { Spieler-ID: Zahl }, sortiert selbst, mit Teamsummen
_heads.show_players(self, _out_ids)          # wer raus ist, bekommt ein Kreuz
_clock.set_time(_time_left)
_dash.set_cooldown(2.0, 2.0)                 # läuft von selbst ab
_life.set_value(_hp, 100)
```

| Teil | Wichtig |
|---|---|
| `Board` | Zeilen gleiten beim Überholen, Zahlen laufen weich. Die eigene Zeile ist immer da: Mit `max_rows = 6` rückt sie als letzte ins Bild. `show_scores(self, werte, false)`: der kleinste Wert gewinnt. Vierter Wert `extra`: `{ id: { "out": true, "marks": [[&"heart", HudKit.RED], Color.GRAY], "value": "Ziel!" } }`. `format = func(v): return "%d m" % v` für Einheiten. Wer weg ist, wird blass mit „weg“. Ganz eigene Zeilen: `set_rows()`. |
| `Heads` | nach Teams gruppiert, Gesichter mit Hut, höchstens 620 Pixel breit |
| `Ring` | `set_charges(n)` für Ladungen, `set_enabled(false)` = gesperrt; die Taste kommt aus der Belegung des Spielers |
| `Bar` | ein Verlust bleibt kurz hell stehen und läuft nach, unter `warn_below` (25 %) rot; `segments` teilt in Kästchen |
| `Clock` | die letzten zehn Sekunden rot und pulsierend; den Ton dazu macht `Sfx.countdown` |

- Alle `set_…` dürfen jedes Bild gerufen werden, neu gezeichnet wird nur bei Änderung oder Bewegung.
- Plätze: `TOP_LEFT`, `TOP`, `TOP_RIGHT`, `LEFT`, `CENTER`, `RIGHT`, `BOTTOM_LEFT`, `BOTTOM`, `BOTTOM_RIGHT`; der dritte Wert von
  `add` schiebt von dort weg, so stehen mehrere Ringe nebeneinander.
- **Oben links steht immer die Rundenanzeige** („Runde 2 / 8 – Titel: Mutation“, `ui/round_overlay.tscn`), je nach Titel bis
  x = 502. `TOP_LEFT` beginnt deshalb erst bei `HudKit.BELOW_ROUND` (y = 52), und reicht eine breite Leiste bei `TOP` an die
  Rundenanzeige, rückt die ganze Mitte darunter. Anzeigen ohne `add` setzt man selbst auf `BELOW_ROUND`; Schilder oben in der
  Mitte kommen dazu in die Gruppe `HudKit.TOP_GROUP`, dann bleibt „Du schaust zu“ darunter. `tools/rundenanzeige_test.tscn`
  prüft jedes Minispiel in sechs Bildschirmformaten; zeichnet ein Control nur auf einem Teil seiner Fläche, nennt es ihn mit
  `hud_rects()`.
- Symbole (`HudKit.SYMBOLS`): `dot`, `heart`, `star`, `shield`, `bolt`, `cross`, `check`, `crown`, `bomb`, `drop`, `arrow`. Statt eines Namens
  geht überall auch eine `Texture2D` oder eine Funktion `func(node, at, radius, color)`, die selbst zeichnet.
- Eigene Anzeige: von `HudKit.Widget` erben, `size` setzen, in `_draw()` mit `HudKit.Draw.panel()`, `title()`, `text()`, `flat()` und
  `symbol()` zeichnen, nach Änderungen `touch()`; bewegt sich etwas, gibt `_tick(delta)` `true` zurück.

### Treffer: `hit_marker.gd`

```gdscript
_marks = preload("res://minigames/shared/hit_marker.gd").make(self)      # in setup()
_marks.hit()                                # eigener Treffer; hit(true) = ausgeschaltet
_marks.hurt(schuetze.global_position)       # eigener Schaden von dort; hurt() = von überall
```

Nur beim Betroffenen aufrufen, wenn der Server den Treffer meldet. Der Bogen dreht sich mit der Kamera. Andere Töne: `hit_sound`,
`kill_sound` (`""` = stumm).

### Schlussbild: `finale.gd`

```gdscript
_finale = preload("res://minigames/shared/finale.gd").make(self)         # in setup(), auf JEDEM Rechner
_finale.play(make_ranking(_scores), Loc.msg_n("mit %d Punkt", "mit %d Punkten", n), 4.0) # nur Server, statt finish(ranking)
```

- Die Kamera fährt zum Sieger, er jubelt, sein Name steht groß da, Konfetti fliegt. Nach der Zeit (2,5 bis 6 s) ruft der Baustein genau
  einmal `finish(ranking)` auf. `play()` schickt das Bild selbst an alle Zuschauer, das Minispiel braucht dafür keinen eigenen RPC.
- Vorher `report_record` und `report_board` rufen, nachher die eigene Logik anhalten (`_finale.is_running()` auf dem Server,
  `is_shown()` überall).
- **Zeitlimit:** Das Bild wird gekürzt, wenn `max_duration` naht, und entfällt, wenn es abgelaufen ist. `play()` darf deshalb auch in
  `force_finish()` stehen. `if _finale.finish_now(): return` ganz vorn dort beendet ein laufendes Bild mit der richtigen Rangliste.
- Die Figur des Siegers findet es selbst. Sitzt er in einem Fahrzeug, auf jedem Rechner `_finale.figure_of = func(id): return _karts[id]`
  setzen (Vorderseite −z). `null` heißt: keine Figur, die Kamera bleibt stehen. `move_camera = false` behält eine eigene Kamerafahrt.
- **Mehrere Erste:** Ein Team steht als „Sieger“ da, mehrere Teams oder Spieler als „Gleichstand“ mit allen Namen (ab vier Spielern ohne Team
  nur „4 Sieger“). Gewinnt eine Seite immer gemeinsam, ohne dass es Teams gibt (alle gegen einen), nach `make()` auf jedem Rechner
  `_finale.group_name = "Die Armee"` setzen: Dann steht dort „Gemeinsamer Sieg: Die Armee“.
- Geht der Sieger mitten im Bild, bleibt die Kamera an seinem Platz; gewertet wird er dann wie immer nicht.

### Effekte: `fx.gd`

```gdscript
_fx = preload("res://minigames/shared/fx.gd").of(self)                   # in setup()
_fx.splinters(stelle, Color.SADDLE_BROWN)       # auch: Zahl, Wucht
_fx.dust(stelle, 1.5)                           # Größe, Farbe
_fx.ring(stelle, Color.GOLD, 2.5)               # Radius, Flächennormale
_fx.confetti(stelle, [farbe, Color.WHITE])      # ohne Farben bunt
```

Höchstens zwölf Effekte laufen zugleich, danach verdrängt der neue den ältesten. Die Knoten entstehen beim Laden, im Spiel wird nichts angelegt.

### Landschaft: `low_poly.gd`

```gdscript
var poly := preload("res://minigames/shared/low_poly.gd").new(7)         # Saat
for i in 40:
	poly.pine(Vector3(poly.rng.randf_range(-30, 30), 0, -20), 4.0)
poly.house(Vector3(6, 0, -8), Vector3(4, 2.4, 5), Color.WHEAT, Color.FIREBRICK, 0.4)
poly.fence(Vector3(-5, 0, 2), Vector3(5, 0, 2))
poly.commit(self)                               # erst jetzt entsteht ein Knoten
```

Fertig: `pine`, `tree`, `bush`, `rock`, `house`, `fence`, `lamp`. Grundformen: `block`, `box`, `cone`, `quad`, `tri` (letzter Wert `glow` = leuchtet).
Ohne Kollision. Große Karten auf mehrere Baukästen (z. B. je Viertel) verteilen, damit nur Sichtbares gezeichnet wird.

### Publikum: `crowd.gd`

```gdscript
_crowd = preload("res://minigames/shared/crowd.gd").new()
add_child(_crowd)
_crowd.add_rows(Vector3(-8, 0, -10), Vector3(8, 0, -10), 4, Vector3(0, 0.5, -1), team_farbe, 0.9, Color.GRAY)
_crowd.set_mood(0.4)                            # 0 = still, 1 = tobt
_crowd.cheer(2.0, 0)                            # Jubel, hier nur Block 0; ohne Werte alle
```

`add_rows`: vorderste Reihe von/bis, Zahl der Reihen, Versatz je Reihe (nach hinten und oben, die Leute schauen entgegen), Farbe (durchsichtig =
bunt), Anteil besetzter Plätze, Farbe der Stufen (durchsichtig = keine). Jeder Aufruf ist ein Block, höchstens acht. Einzelne: `add_person`.

### Bühne: `show_stage.gd`

```gdscript
_stage = preload("res://minigames/shared/show_stage.gd").new()
add_child(_stage)
_stage.build(Vector3(22, 9, 9), Color(0.1, 0.12, 0.4))   # Breite, Höhe, Tiefe; Samt, Dielen, Zahl der Lichtkegel
_stage.set_mood(Color.INDIAN_RED)               # Lichtfarbe, wechselt weich
_stage.spot(figur.global_position)              # Verfolger, darf jedes Bild folgen; spot_off()
_stage.blink()                                  # alle Lichter blitzen
```

Ursprung in der Mitte des Bühnenbodens, das Publikum sitzt bei +z. Ohne Kollision.

### Prüfbilder eines Minispiels: `tools/modus_schau.tscn`

Baut eine Runde ohne Server auf, lässt sie in festen Zeitschritten laufen und speichert Bilder samt Bogen zum schnellen Ansehen:

```bash
godot --path . --fixed-fps 30 res://tools/modus_schau.tscn -- --modus malerei --spieler 12 --zeiten 2,10,30 --bilder ORDNER
```

- Weitere Schalter: `--karte K` (wie `--map`, eine Zahl ist zugleich die Saat), `--saat N`, `--groesse 1920x1080`, `--teams N`, `--mutation ID`,
  `--zuschauen`, `--ohne-anzeigen`, `--ohne-bot` (dann erscheint auch die Karte „So geht's“).
- Die eigene Figur spielt der Bot, die Mitspieler stehen still: Ihre Eingaben kämen übers Netz. Für besondere Momente (Finale, voller
  Endstand) `tools/schau/<id>.gd` mit `static func lage(game: Minigame, name: String)` anlegen und mit `--lagen finale,endstand` aufrufen;
  die Funktion läuft nach `start()` und darf den Zustand des Minispiels setzen.
- Ohne Grafikkarte: `tools/software_grafik.sh ORDNER 83`, dann `. ORDNER/gl.sh` und den Aufruf wie oben (rund eine Minute je Lauf).

## Zuschauen

- Wer ausgeschieden ist und jemandem folgt, sieht oben „Du schaust zu: <Name>“ in dessen
  Farbe. Minispiele rufen dazu in jedem Frame `Minigame.show_spectating(id)` auf
  (`core/spectate_banner.gd`, blendet sich ohne Auffrischung selbst aus). Eingebaut in
  Bodenlava, Flieger, Heiße Kartoffel, Plattform-Fallen, Sand Run, Scharfschützen, Sumo-Ring,
  Tung Tung Tung Sahur, Mongo Fighters (dem Kämpfer mit mehr Leben in der gezeigten Arena) und
  Kartrennen (dort folgt man dem Führenden).

## Figuren-Synchronisation (AvatarSync)

- Jeder Zustand (Position, Blickrichtung, Animation) trägt die Simulationszeit des Absenders.
  Der Server leitet alle Zwischenstände weiter (nicht nur den letzten), die Empfänger puffern
  sie und spielen fremde Figuren leicht verzögert (mind. 0,1 s, mehr bei unregelmäßigen
  Paketen) zwischen zwei Zuständen ab (`PlayerAvatar._play_snapshots`).
- Grund: Ist das Fenster eines Spielers im Hintergrund, bremst Windows es aus, und seine
  Pakete kommen in Schüben. Ohne Puffer ruckelte seine Figur bei allen anderen.
- Den Zeitstempel liefert `core/send_clock.gd` (`SendClock`): die Summe der Physikschritte, weil sie genau zur Bewegung passt.
  Hakt das Spiel des Absenders länger als 0,13 s, verwirft Godot die übrigen Schritte; `SendClock` trägt diese Zeit nach drei
  Bildern nach, aber nur nach einem Bild mit allen erlaubten Schritten: Bloß verspätete Bilder sind kein Verlust (Task 3787).
  Ohne das galten danach alle seine Zustände als zu alt, und seine Figur sprang bei den anderen rund 30 s lang (Task 2820).
  Eigene Netz-Zustände mit Schrittsumme als Stempel (Mongo Fighters, Piratenschiffe) nutzen dieselbe Klasse, nie eine eigene
  `_clock += delta`. Fahrzeuge und Flieger stempeln direkt mit der Uhrzeit. Test: `tools/uhrversatz_test.tscn`.
- Fahrzeuge (Kart, Seifenkiste) nutzen dafür `StateBuffer` (`core/state_buffer.gd`): Zustand
  mit Absender-Uhr, geschätzter Uhrversatz, Abspielen 0,12 s verzögert, kurz extrapolieren.
- In den Minispielen mit Netz-Sync (nächster Abschnitt) ersetzt standardmäßig `RemoteMotion`
  diesen Puffer beim Abspielen; „Aus“ im Menü des Spielleiters ist der Weg zurück.

### Netz-Sync: Vorhersage fremder Spieler (Tickets 1997 und 2099)

In einigen Minispielen werden fremde Spieler gegen den Ping vorhergesagt (`core/remote_motion.gd`,
`RemoteMotion`). Standard je Minispiel (`RemoteMotion.DEFAULT_MODES`, mit Niklas und Josh getestet):

| Standard | Minispiele |
|---|---|
| Extrapolation (Vorausrechnen) | Heiße Kartoffel, Flieger, Sumo-Ring, Mongo-Panzer, Kissenschlacht, Kartrennen, Seifenkistenrennen, Rocket Mongos, Piratenschiffe |
| Hybrid | Lasertag, Mongo Royale, Liga der Mongos, Scharfschützen, Mongo-Mechs, Mongo Fighters |
| aus (bisheriger Puffer) | alle anderen |

- **Nur die Darstellung:** Vorhergesagt wird, wo fremde Spieler *gezeigt* werden. Sofort treffende Schüsse prüft der Server
  an genau dieser gezeigten Stelle ([Lag und faire Treffer](#lag-und-faire-treffer)), alles andere wie bisher. Sumo-Ring, Mongo-Panzer, Lasertag, Mongo Royale, Liga der Mongos, Scharfschützen und Mongo-Mechs binden die
  Vorhersage mit `AvatarSync.use_remote_motion(id)` an (Mongo Fighters nutzt `RemoteMotion` direkt), und zwar nur auf Clients: Auf dem Server
  (auch im Host-Modus) behalten die Figuren den alten Puffer, weil dort Treffer an ihnen geprüft
  werden. Der Flieger rechnet auf dem Server weiter mit den gemeldeten Zuständen (`_net`); die
  Zustände tragen dafür die Uhr des Piloten. Die Heiße Kartoffel verhält sich wie im Testbau
  (ihr Server misst an der gezeigten Figur, „Rohwerte“ siehe unten).
- **Schalter:** Der Spielleiter drückt im Spiel ESC → **„Netz-Sync“** (nur für ihn sichtbar). Je
  Minispiel: Vorhersage an/aus, Modus, Verzögerung, Horizont, Glättung, „Messwerte und Geister“,
  bei der Heißen Kartoffel zusätzlich „Server misst: Rohwerte“. Das Fenster zeigt den Standard des
  Minispiels, „Standard“ stellt ihn wieder her, ohne „An“ ist es wie früher ohne Vorhersage. Jede
  Änderung geht über den Server an alle (`GameManager.request_set_net_sync`), gilt sofort, auch
  mitten in der Runde, und steht im Zustand für Nachzügler. Neue Lobby = wieder Standard.
- **Modi:**
  - *Interpolation*: um „Verzögerung“ (Vorschlag 120 ms) zwischen zwei Zuständen, rät nie.
  - *Extrapolation*: immer vom neuesten Zustand mit Tempo und Drehrate vorausrechnen (bis
    „Horizont“); Verzögerung unter 0 rechnet zusätzlich in die Zukunft.
  - *Hybrid*: kleiner Puffer (50 ms), reicht er nicht, wird bis „Horizont“ vorausgerechnet.
  - Versetzt ein neues Paket das Gezeigte, wird der Ruck mit „Glättung“ (1/s) abgebaut statt
    gesprungen; ab 6–10 m (Respawn, beim Flieger 40 m) wird gesprungen.
- **Seifenkiste an Schanzen:** Geradeaus vorausgerechnet schoss die Kiste über ihre Flugbahn hinaus
  und sackte hinter der Kante ab (bis ~0,4 m, sichtbares Ruckeln). Beim Vorausrechnen rechnet sie
  ihre Höhe deshalb selbst (`_remote_height`): am Boden auf der Fahrbahn, über die Kante mit
  Absprung, in der Luft als Bogen (Zustand trägt Steigtempo und „in der Luft“). Im Test an einer
  echten Schanze: höchstens 0,08 m Abweichung (aus: 0,12 m).
- **Messwerte** (Schalter „Messwerte und Geister“, `core/remote_motion_debug.gd`): oben links je
  fremdem Spieler *Alter* (Snapshot Age: wie alt der neueste Zustand ist, ohne die kleinste
  Laufzeit), *Rückstand* (wie weit das Gezeigte hinter „jetzt“ liegt) und *Fehler* (Prediction
  Error: wie weit neue Pakete das Gezeigte versetzt haben, Ø und max). Ein gelber Pfosten zeigt
  den neuesten empfangenen Zustand. Alle 5 s stehen die Werte auch im Log („Netz-Sync …“).
  Bei der Heißen Kartoffel beziehen sich die Werte im Modus „Aus“ auf einen Vergleichspuffer
  (0,12 s), nicht auf den eigenen Puffer der Spielfigur.
- **Heiße Kartoffel, „Server misst: Rohwerte“:** Der Server prüft Berührungen mit der neuesten
  gemeldeten Position (`AvatarSync.get_raw_position`) statt mit der bei ihm angezeigten Figur.
- Server-Argumente: `--net-sync aus|interpolation|extrapolation|hybrid|standard` (alle Minispiele
  mit Vorhersage), `--net-sync-debug`, `--potato-raw`. Für Bots: `--net-sync-cycle` lässt den
  Bot-Spielleiter während der Runde alle 6 s den Modus weiterschalten.
- Neues Minispiel mit Vorhersage: in `DEFAULT_MODES`, `GAMES` und `GAME_NAMES` eintragen und die
  fremden Spieler über `RemoteMotion` abspielen (Lauf-Spiele: `use_remote_motion` nach `spawn()`).
- Tests: `godot --headless --path . res://tools/net_sync_test.tscn` (Standards, Regeln, „Aus“ =
  alter Puffer, Wirkung der Modi an einem simulierten Paketstrom, Schanze, Flieger, Verteilung,
  Menü, Spielfigur, nur auf Clients) und über das Netz
  `tools/net_sync_lauf.sh AUSGABE PORT MINISPIEL BOTS SEKUNDEN MODUS`.

### Lag und faire Treffer

Wer hängt, soll daraus keinen Vorteil haben, und wer auf ihn schießt, keinen Nachteil. Drei Bausteine:

**1. Schüsse zählen dort, wo der Schütze die Figur sieht** (`core/lag_fair.gd`, `AvatarSync.use_rewind(id)`)
- Der Client schickt mit dem Schuss `_avatars.view_claims(origin, dir)`: je Gegner nahe der Schussbahn die Absenderzeit und Stelle, die er
  gerade zeigt. Der Server führt je Spieler 1,5 s Verlauf dessen, was die Clients zu sehen bekommen (dieselbe `RemoteMotion` samt
  Vorausrechnung und Glättung), und prüft den Strahl mit `_avatars.cast_shot(…)` gegen Kapseln an diesen Stellen. Karte und Wände wie bisher.
- Der Server glaubt den Angaben nicht:

  | Grenze | Wert |
  |---|---|
  | so weit wird zurückgerechnet | Ping des Schützen + 0,12 s, höchstens 0,3 s (`SLACK`, `MAX_REWIND`); ältere Angaben werden darauf gekürzt |
  | Bild älter als 0,6 s (`TOO_OLD`) | der Schuss trifft diese Figur nicht |
  | Zeit in der Zukunft, Unsinn, keine Angabe | verworfen, der Server rechnet mit dem gemessenen Ping (auch höchstens 0,3 s) |
  | Abweichung der gezeigten Stelle vom Verlauf | höchstens 0,5 m (`TOLERANCE`) |

- Hängt der Schütze selbst, sieht er ein Standbild; sein Bild passt dann nicht zum Verlauf und zählt nicht. Der Host sieht die
  Figuren so, wie der Server sie hat, für ihn ändert sich nichts.

**2. Kein Vorteil durch Sprünge** (`core/move_guard.gd`, `AvatarSync.limit_movement(tempo, extra)`)
- Jeder sammelt Weg an (erlaubtes Tempo × 1,25, höchstens für 1 s, dazu `extra` für Schübe), jede Meldung verbraucht ihn. Steigen bis
  12 m/s, fallen bis 45 m/s. Aussetzer bis etwa 1,2 s in vollem Lauf und Pakete in Schüben bleiben folgenlos. Wer länger weg war und weiter
  gelaufen ist, steht wieder an seiner letzten gültigen Stelle; stehen geblieben zu sein ist nie ein Problem.
- Sprünge, die der Server auslöst (Neueinstieg, neuer Durchgang), vorher mit `_avatars.allow_jump(id, ziel)` anmelden, **vor** der Nachricht
  an die Clients.

**3. Symbol für schlechte Verbindung** (`core/connection_watch.gd`, `ui/connection_hint.gd`)
- Während einer Runde schickt jeder Client viermal je Sekunde einen Takt. Schlecht heißt: 0,8 s nichts gehört, mehr als ein Viertel der
  Takte in 3 s verloren oder Ping über 250 ms. Das Symbol bleibt, bis es 3 s lang wieder gut war.
- Zu sehen ist es auf der Rundenanzeige oben links (für einen selbst, bei anderen mit Namen) und über dem Namen der Figur. Es hängt am Namensschild:
  Wo ein Minispiel den Namen verbirgt, weil er ein Versteck verriete, ist auch kein Symbol.

| Minispiel | Schüsse nach Sicht | Sprungprüfung |
|---|---|---|
| Scharfschützen, Lasertag | ja | ja |
| Mongo Royale | ja, für alle sofort treffenden Waffen; Rakete, Granate und Messer an der letzten gemeldeten Stelle | eigene (`_check_report`) |
| Sniper vs Runner | ja | eigene (`_check_movement`) |
| Mongo-Panzer, Mongo-Mechs | nein: Geschosse fliegen sichtbar, man kann ausweichen; geprüft wird die letzte gemeldete Stelle | ja |
| Liga der Mongos | nein: Klick auf ein Ziel, kein Zielen | eigene (`moba_avatar_sync.gd`) |
| Flieger, Verstecken | nicht nötig: Der Client des Schützen bzw. Suchers meldet, wen er getroffen hat | nein |
| Kissenschlacht | nicht nötig: Der Getroffene meldet das Kissen selbst | nein (Rückstöße) |
| Showdown, Flugzeuge abschießen, Piratenschiffe | nicht nötig: Ziele stehen still oder laufen nach der Serveruhr | nein |
| Kaiju-Alarm | nein: Das Monster ist so groß, dass 0,3 s kaum zählen | nein (Jets, Einsteigen) |

- Neues Minispiel mit sofort treffenden Schüssen: nach `spawn()` `use_rewind(id)` und `limit_movement(…)` aufrufen, `view_claims` mitschicken,
  mit `cast_shot` prüfen. Vorlage: `lasertag.gd`.
- Tests: `tools/lag_fair_test.tscn` (simuliertes Netz, gefälschte Angaben, echte Spiele, Sprünge, Symbol; Gegenproben mit `-- --ohne …`) und
  über das echte Netz mit einer schlechten Leitung `tools/lag_fair_lauf.sh` (`tools/lag_proxy.py` hält Pakete auf und verliert sie).

## Ladescreen zwischen den Minispielen

- Die Intro-Phase ist zugleich der Ladescreen: Partyhintergrund, Titel, ein Clip aus einer echten
  Runde mit Kurztext und Steuerung daneben (siehe „Lade-Clips“), Teams und ein Ladebalken. Dahinter wird das Minispiel aufgebaut. Sie dauert 7 s, damit Clip und Text
  zu lesen sind; wer dann noch lädt, auf den wartet der Server höchstens bis 9 s (`INTRO_MAX`). Jeder Client
  meldet per `_rpc_loaded`, dass sein Minispiel steht. Wer auch nach 9 s nicht fertig ist,
  steigt verspätet ein.
- Clients laden die Szene im Hauptthread, zwei Frames nachdem der Ladescreen steht (das Bild steht dabei
  kurz). **Nicht** `ResourceLoader.load_threaded_request`: Das bleibt in Godot 4.7.2 ab und zu für immer
  stehen, wenn es Skripte lädt, die noch nicht im Cache liegen (unter Last etwa jeder fünfte Ladevorgang,
  mit und ohne Sub-Threads), und ein `load()` derselben Szene wartet dann ewig mit. Der Client hing im
  Ladescreen und flog aus der Runde (Task 2573). Solange er lädt, ist `multiplayer_poll` aus:
  Nachrichten des Servers an das noch fehlende Minispiel werden von ENet gepuffert und
  danach in der richtigen Reihenfolge verarbeitet. Der Server lädt sofort.
- Wer lädt, antwortet nicht, und ENet trennt einen stummen Rechner je nach gemessener Laufzeit schon nach 5 s (spätestens nach 30 s). Von Intro-Beginn bis 10 s nach `_rpc_loaded` wartet der
  Server deshalb bis zu 60 s auf ihn (`NetworkManager.set_patient`, `LOAD_TIMEOUT_MSEC`), danach gilt wieder der Standard.
  Umgekehrt warten die Clients im Intro so lange auf den Server; damit sie rechtzeitig davon erfahren, schickt er es vor seinem
  eigenen Laden los (`NetworkManager.flush`). Test:
  `tools/langes_laden_lauf.sh`.

### Lade-Clips

Im Ladescreen läuft links ein kurzer Clip aus einer echten Bot-Runde in Schleife (ohne Ton), rechts
stehen ein, zwei sehr kurze Sätze mit farbig markierten Kernpunkten und darunter klein die Steuerung.
Code: `ui/loading_clip.gd` (von `ui/round_overlay.gd` im Intro eingebaut), nur Oberfläche, nichts am
Netz oder Rundenablauf.

| Was | Wo |
|---|---|
| Clips | `assets/ladeclips/<id>.ogv`, mit Mutation `<id>-<Kennung>.ogv` (Theora, 960×540, bei detailreichen Kulissen 768×432 oder 640×360, 12 Bilder/s, 4 s, höchstens 600 KB) |
| Clips in anderer Sprache | `assets/ladeclips/en/<id>.ogv`, nur wo man den Text braucht ([sprachen.md](sprachen.md#bilder-und-filme)) |
| Kurztexte | `assets/ladeclips/tipps.json`: `modi` je Minispiel-ID, `teams` je Minispiel-ID für Runden in Teams (nur Team-Varianten), `mutationen` je `id/Kennung` |
| Aufnehmen | `tools/lade_clips.sh` (Liste mit Bots und Startzeit je Clip steht im Skript) |
| Test | `tools/ladeclips_test.tscn` (läuft im Standardlauf von `tools/tests.sh`) |

- **Auszeichnung** in den Kurztexten: `*Ziel*` gold, `~Gefahr~` rot, `{aktion}` setzt wie
  `Keybinds.fill` die Taste ein (hellblau), also gilt die Tastenbelegung des Spielers. Höchstens zwei
  Sätze, 140 Zeichen, mindestens ein `*…*`. Fehlt ein Text, steht dort die `description` aus `info.tres`.
- **Mutation:** Gibt es `<id>-<Kennung>.ogv`, läuft dieser Clip, sonst der des Minispiels. Dazu immer ein
  grüner Satz „Mutation „Titel“: …“ aus `tipps.json` (sonst deren `description`). Ersetzt die Mutation die
  Regeln (`replaces_description`), steht nur ihr Satz da.
- **Fallback:** Ohne Clip zeigt der Ladescreen das Menübild (`assets/modi/…webp`, „Bilder im Menü“).
- Passt der Ladescreen (viele Teams, Rekord, Bestenliste) nicht auf 720 Pixel Höhe, werden Text und Clip (bis
  auf die Hälfte) kleiner; lange Steuerungstexte bekommen eine breitere Spalte.
- Mit der **Hilfe im Spiel** (Startmeldung, „Hilfen im Spiel“) abgestimmt: Wo ein Modus eine Startmeldung
  hat, steht ihr Ziel wörtlich im Kurztext (prüft der Test). Der Ladescreen sagt das Ziel vorab, die
  Startmeldung wiederholt es im Spiel, die Karte beim ersten Mal erklärt die Schritte.

**Neu aufnehmen** (z. B. nach einer großen Änderung am Aussehen eines Modus):

```bash
tools/software_grafik.sh /tmp/sg 49          # nur ohne Grafikkarte (Server), einmal
GL=/tmp/sg/gl.sh tools/lade_clips.sh sumo_ring flieger/flak   # ohne Angabe: alle (~1,5 min je Clip)
```

Ablauf: `tools/lade_clip.tscn` startet das echte Spiel als Host mit Bot (Fenster 960×540, `AUFLOESUNG`;
Renderer „mobile“, in Software-Grafik etwa dreimal so schnell wie Forward+, dort rund 8 Bilder/s) und dazu Bots ohne Fenster. Ab
START Sekunden nach „Los!“ speichert der Host jedes Bild mit Zeitpunkt; vorher zeichnet er nichts, damit
die Runde in Echtzeit läuft. Danach macht `tools/lade_clip_film.tscn` in einem Wegwerf-Projekt im
Movie-Maker-Modus (`--write-movie x.ogv --fixed-fps 12`) daraus einen Film mit gleichmäßiger Zeit;
Qualität (`QUALITAET`, Standard 0.3) und Länge (`DAUER`) stehen in dessen `project.godot`, weil der
Movie-Maker sie vor dem ersten Skript liest. Ein Clip größer als 600 KB lässt den Test scheitern.

### Vorschauvideos vom Server

Besser aufgelöste Videos (1280×720, 30 Bilder/s, ~2 MB je 6 s) stecken nicht im Release, sondern liegen auf
dem Spielserver. Der Ladescreen nimmt sie, sobald sie im Cache sind; vorher, offline oder bei einem Server
ohne Videos läuft alles wie oben (Clip aus dem Spiel, sonst Menübild). Server-Seite, Veröffentlichen und
Rendern: [`docs/release.md`](release.md#vorschauvideos-vom-server).

| Was | Wo |
|---|---|
| Laden, prüfen, Cache | `core/preview_videos.gd` (Autoload `PreviewVideos`), Cache `user://vorschau/` |
| Reihenfolge im Ladescreen | `LoadingClip.clip_path`: Video der Mutation vom Server, Clip der Mutation im Spiel, Video des Minispiels vom Server, Clip im Spiel, Menübild; bei jedem Namen zuerst die [Fassung der eigenen Sprache](sprachen.md#bilder-und-filme) (`<Name>_en`, dann `en/<Name>.ogv`) |
| Test | `tools/vorschau_test.tscn` (Spiel), `tools/vorschau_server_test.py` (Dienst, Veröffentlichen, Umschalter) |

- **Wann:** Tritt man einem Server bei (`NetworkManager.joined`, nur als Client mit Bild, nicht headless und
  nicht als Host), fragt `PreviewVideos` `http://<Serveradresse>:<Spielport>/vorschau/vorschau.json` ab
  (TCP auf derselben Nummer wie das Spiel über UDP). Keine feste Adresse im Spiel.
- **Prüfung:** Das Manifest ist mit dem Release-Schlüssel signiert (derselbe wie für Spiel-Releases,
  öffentlicher Teil in `preview_videos.gd` und `tools/server_update.sh`), erlaubt nur Namen wie `sumo_ring`
  oder `flieger-flak`, Größen bis 64 MB und SHA-256 in Hex. Jedes Video wird nach `<Name>.<Hash>.ogv.part`
  geladen, Größe und SHA-256 geprüft und erst dann umbenannt; Falsches wird gelöscht. Über reines HTTP kann
  so niemand unterwegs etwas unterschieben.
- **Nicht blockierend:** Downloads in eigenen Threads (`HTTPRequest.use_threads`), Hash stückweise (1 MB je
  Bild), und während einer laufenden Runde (`Phase.PLAYING`) beginnt kein neuer Download. Der Ladescreen
  fragt nur `path_for(name)`: Was nicht fertig ist, gibt es nicht.
- **Cache:** Das letzte gültige Manifest liegt mit im Cache; beim Start gilt jedes Video daraus, dessen Datei
  mit richtiger Größe da ist. Der Hash steckt im Dateinamen, damit eine neue Fassung nie eine Datei
  überschreibt, die gerade läuft. Nach einem Abgleich wird alles gelöscht, was das Manifest nicht nennt.

## Sound

Effekte spielt `core/sfx.gd` ab (`Sfx.play`, `Sfx.play_at`, `Sfx.attach_loop`), die Dateien und
ihre Quellen liegen in `assets/sounds/`. Es gibt die Kanäle „Musik“ und „Effekte“
(`default_bus_layout.tres`) mit Reglern in den Einstellungen. Zum Anhören im Spiel:
`tools/sound_test.sh MINISPIEL_ID [ANZAHL_BOTS]`.

Auf dem dedizierten Server geben alle `Sfx`-Funktionen `null` zurück, auf Clients ohne Fenster
(`--headless`: Bots, Trainings- und Testläufe) die Einmal-Geräusche (`play`, `play_at`, `play_on`):
Dort hört sie niemand, und Godot 4.7.2 stürzt im Mix-Thread ab (Signal 11 oder 6, vorher
„propagate_notification() on /root“), wenn sich bei vielen gleichzeitig laufenden Tönen die
Lautstärken ändern (jeder `AudioStreamPlayer3D` in jedem Physik-Tick). Aufrufer prüfen das
Ergebnis also immer auf `null`. Szenen-Tests laufen im Host-Modus und hören weiter alles.

Dauergeräusche (`attach_loop`, `loop`) und Musik laufen auch dort weiter, und mit Fenster ohnehin alles. Dafür schützt
`core/audio_guard.gd` (Autoload `AudioGuard`) vor demselben Godot-Fehler (godot#124217): Es wartet einmal je Bild, bis der
Ton-Thread mit dem angefangenen Stück fertig ist, damit Godot ihm keine Ton-Einstellungen unter den Händen löscht.
Aufgefallen ist das an den Motoren in Rocket Mongos (drei Schleifen je Kart). Steht im Protokoll
„propagate_notification() on /root“ direkt vor „crashed with signal“, ist der Absturz nicht im Hauptthread passiert; die
Meldung selbst kommt nur vom Absturz-Melder. Prüft `tools/audio_guard_test.tscn`.

**Jeden `VideoStreamPlayer` vor `add_child` mit `guard_video(player)` aus `core/audio_guard.gd` anmelden** (so der Clip im Ladescreen):
Godot löscht ihn sonst, während der Ton-Thread noch in seiner Funktion steckt, auch wenn er stumm ist. Das war ein seltener
Absturz beim Schließen des Ladescreens, gegen den das Warten je Bild nicht hilft.

Hintergrundmusik für ein Minispiel: `MinigameMusic.play(self, MinigameMusic.RACE)` in `start()`
(`minigames/shared/minigame_music.gd`, Bus „Musik“). `RACE` läuft in Kartrennen und
Seifenkistenrennen (Schleife), `JUMP` in Jump and Run, Bodenlava und Sand Run (ohne Schleife), `SUBMARINE` in Leck im U-Boot (Schleife, `-8.9` dB: lauter abgemischt und auf Wunsch 40 % leiser). `SUMO` im Sumo-Ring
(startet in jedem Durchgang neu, vorher blendet `MinigameMusic.fade_out` die alte Musik aus und es ist kurz still; sie wiederholt sich mit 10 s Pause über den Parameter `repeat_pause`), `SHOWDOWN` in Showdown (läuft über alle Duelle durch, ebenfalls mit 10 s Pause), `LASERTAG` in Lasertag (bewusst gut 10 dB leiser als die anderen, 10 s Pause). `SUMO` und `SHOWDOWN` sind zurzeit abgeschaltet (`MinigameMusic.DISABLED`). `TOURNAMENT` (Ritterturnier), `PIRATES` (Piratenschiffe) und `SPACE` (Schwerkraft-Billard) laufen mit 5 s Pause; sie sind **KI-generiert** und sollen später durch menschengemachte Musik ersetzt werden. KI-Songs heißen immer `ki_*.mp3` (`ls assets/musik/ki_*`). Neue Songs nach
`assets/musik/`, Herkunft in `assets/musik/QUELLE.txt`; ob ein Song wiederholt wird, steht im `.import` (`loop`).

Gewinnt jemand ein Minispiel, hören alle beim Rundenergebnis `sieg` (`ui/round_overlay.gd`, gilt
von selbst für jedes Minispiel). Bei völligem Gleichstand oder ohne Wertung bleibt es still. Die
Siegerehrung am Ende der Partie hat ihren eigenen Klang (`jubel`, in `ui/victory_screen.gd`).

## Einleitung und Siegerehrung

- Beim Start läuft eine Einleitung: 4 s Logo mit „Claude + Josh präsentieren“, danach
  Kamerafahrt über die Scharfschützen-Karte mit herumlaufenden Figuren. Nach 4 s erscheint
  der Titel „Mongo Party“ (Schrift: Luckiest Guy, Apache-Lizenz, `assets/fonts/`; im Code immer `assets/fonts/title_font.tres` laden, die Variante setzt die Großbuchstaben senkrecht mittig).
  Dazu läuft sofort die Musik `assets/musik/intro.mp3`; genau bei 14,5 s, ihrem Höhepunkt,
  erscheint das Hauptmenü (`MENU_AT` in `ui/splash_screen.gd`). Die Musik gibt den Takt vor.
  Vorher blendet die Kamerafahrt ohne Schwarzbild in den Menü-Hintergrund über.
  Sie lässt sich nicht überspringen; nur `--no-intro` lässt sie für Tests weg.
- Am Ende einer Partie sitzt der Sieger mit Krone auf einem Thron, sein Name steht darüber.
  Bei Gleichstand gibt es mehrere Throne. Die anderen stehen jubelnd links und rechts daneben, gestaffelt (jede
  Reihe weiter außen und weiter hinten), damit alle zu sehen sind. Sie erscheinen
  unten mit Platz und Punkten.
- Nach 5 s kann der Spielleiter „Neue Lobby öffnen“ drücken. Alle kommen zurück in die
  Lobby und sind wieder „nicht bereit“. Mit `--quick` geht es nach 7 s automatisch zurück.
