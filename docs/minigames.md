# Minispiele

Alle Minispiele mit Regeln und technischen Details (Steuerung, Netz, Bots, Rekorde). Übersicht und Entwicklerregeln: [README](../README.md); Framework: [framework.md](framework.md).

- [Bodenlava](#bodenlava)
- [Brückenbauer](#brückenbauer)
- [Chaos-Minigolf](#chaos-minigolf)
- [Fast Typers](#fast-typers)
- [Flieger](#flieger)
- [Flugzeuge abschießen](#flugzeuge-abschießen)
- [Heiße Kartoffel](#heiße-kartoffel)
- [Jump and Run](#jump-and-run)
- [Kaiju-Alarm](#kaiju-alarm)
- [Kartrennen](#kartrennen)
- [Kissenschlacht](#kissenschlacht)
- [Klavier-Hero](#klavier-hero)
- [Kritzel-Raten](#kritzel-raten)
- [Lampenfieber](#lampenfieber)
- [Lasertag](#lasertag)
- [Leck im U-Boot](#leck-im-u-boot)
- [Liga der Mongos](#liga-der-mongos)
- [Malerei-Arena](#malerei-arena)
- [Mongo Date](#mongo-date)
- [Mongo Fighters](#mongo-fighters)
- [Mongo Royale](#mongo-royale)
- [Mongo-Börse](#mongo-börse)
- [Mongo-Imbiss](#mongo-imbiss)
- [Mongo-Küche](#mongo-küche)
- [Mongo-Mechs](#mongo-mechs)
- [Mongo-Panzer](#mongo-panzer)
- [Mongo-Taktik](#mongo-taktik)
- [Pferderennen](#pferderennen)
- [Piratenschiffe](#piratenschiffe)
- [Plattform-Fallen](#plattform-fallen)
- [Pointen-Battle](#pointen-battle)
- [Ritterturnier](#ritterturnier)
- [Rocket Mongos](#rocket-mongos)
- [Sand Run](#sand-run)
- [Scharfschützen](#scharfschützen)
- [Schleuder-Mongos](#schleuder-mongos)
- [Schwerkraft-Billard](#schwerkraft-billard)
- [Seifenkistenrennen](#seifenkistenrennen)
- [Showdown](#showdown)
- [Sniper vs Runner](#sniper-vs-runner)
- [Spelling Bee](#spelling-bee)
- [Stichfest](#stichfest)
- [Sumo-Ring](#sumo-ring)
- [Tasten-Duell](#tasten-duell)
- [Tung Tung Tung Sahur](#tung-tung-tung-sahur)
- [U-Boot im Dunkeln](#u-boot-im-dunkeln)
- [Verstecken](#verstecken)
- [Wissensabfrage](#wissensabfrage)
- [Woolblock](#woolblock)

Für alle Minispiele: [Todesanimation](#todesanimation)

## Todesanimation

Wer zu Fuß erschossen, getroffen oder erschlagen wird, färbt sich sofort rot, kippt zur Seite um
(vom Schützen weg, falls bekannt) und bleibt ein paar Sekunden liegen: 2,5 s, wenn er wieder ins
Spiel kommt, sonst 6 s. Danach versinkt die Leiche im Boden. Dazu ein kurzes „Uff“
(`todesklang`), an der Stelle für alle hörbar (Sfx.play_at, Reichweite 14 m).

Code: `core/character/death_animation.gd` (`DeathAnimation`). Das Minispiel ruft dort, wo es den
Tod auf jedem Rechner schon anzeigt (dieselben RPCs wie bisher, kein neuer Netzverkehr),
`DeathAnimation.play_avatar(avatar, respawns, schuetzen_position)` auf und blendet die echte Figur
danach aus (`play_avatar` gibt bei Erfolg die Leiche zurück). Die Leiche ist eine Kopie des Modells
ohne Namen, Skripte und Kollision; sie hängt im Minispiel, nicht an der Figur, und bleibt deshalb
liegen, während die Figur schon zum Wiedereinstieg teleportiert wird. Rot wird nur über Farbwerte
der kopierten Materialien (keine neuen Material-Features, keine neue Shader-Variante). Ist die
Figur unsichtbar (eigene Figur in der Ego-Sicht, im Fahrzeug), gibt es nur den Ton. Fallen Figuren
im Minispiel schon von selbst um, macht `DeathAnimation.flash_red(figur)` sie nur kurz rot, mit
Ton (`Character.set_red`). Auf dem dedizierten Server passiert nichts. Test:
`tools/todesanimation_test.tscn`.

| Minispiel | Was |
|---|---|
| Mongo Royale | Leiche (raus), auch beim Tod in der Zone |
| Lasertag | Leiche, kurz (Wiedereinstieg nach 1,5 s) |
| Scharfschützen, Sniper vs Runner | Leiche (raus bis zur nächsten Runde) |
| Kaiju-Alarm | Leiche nur zu Fuß erwischt (Wiedereinstieg in der Basis); Fahrzeuge wie bisher |
| Liga der Mongos | Leiche des Champions (Wiedereinstieg) |
| Showdown | Verlierer kippt wie bisher nach hinten, jetzt rot und mit Ton (`flash_red`) |
| Tung Tung Tung Sahur | Weggeschleuderte Figur kurz rot und mit Ton (`flash_red`), Flug wie bisher |

Bewusst ohne: Abstürze, Wasser und Lava (Plattform-Fallen, Sand Run, Woolblock, Sumo-Ring, Kissenschlacht,
Bodenlava, Leck im U-Boot, Mongo-Küche), alle Fahrzeug-Modi (Flieger, Mongo-Panzer, Mongo-Mechs,
Piratenschiffe, U-Boot im Dunkeln, Kart, Seifenkiste, Rocket Mongos, Schwerkraft-Billard, Ritterturnier),
Heiße Kartoffel (die Figur zerplatzt in der Explosion), Mongo Fighters (eigenes K.-o. im
Kampfspiel) und alle Spiele ohne Tod.

## Tasten-Duell

Drück die Sprungtaste (Leertaste) so oft du kannst, die höchste Säule gewinnt (20 s). Die Figuren
stehen auf ihren Säulen. Das einfachste Minispiel und deshalb die **Vorlage** für neue Spiele
(`minigames/tasten_duell/`, siehe [entwicklung.md](entwicklung.md#ein-neues-minispiel-hinzufügen)).
Mutationen: [framework.md](framework.md#mutationen).

**Schutz gegen Autoklicker** (nur Server, `minigames/tasten_duell/press_guard.gd`, Test
`tools/tasten_duell_autoklicker_test.gd`), gilt für Leertaste, „Linksklick“ und „Jede Taste“:

- **Controller:** A statt Leertaste, „Linksklick“ zählt X, „Zufallstasten“ Steuerkreuz und A, „Jede Taste“ jeden Knopf außer Start und View. Jeder Druck zählt einzeln (`_press_pad`), der Schutz gegen Autoklicker gilt genauso.
- *Ratendeckel*: höchstens 16 gezählte Drücke pro Sekunde (bei „Jede Taste“ 25), als Eimer, der
  1,5 s Drücke fasst und sich mit der Zeit füllt. Kurze Spurts und vom Netz gebündelt zugestellte
  Drücke nach einem Lag zählen also, auf Dauer nicht mehr als die Grenze. Der alte Schnitt-Deckel
  (`MAX_PRESS_RATE`) bleibt zusätzlich.
- *Maschinentakt*: Der Client schickt mit jedem Druck seine Uhrzeit und Bilddauer. Liegen die
  letzten 100 Drücke so genau auf einem festen Takt, dass sie nur um ein Bild plus 5 ms davon
  abweichen, zählt der Druck nicht. Menschen schwanken weit mehr (Begründung und Simulation im
  Kopf von `press_guard.gd`). Unter ~57 fps ist das Bildraster zu grob: dann nur der Ratendeckel.
- Wer abgewiesen wird, sieht im HUD kurz „Zu schnell – Autoklicker?“ bzw. „Zu gleichmäßig –
  Autoklicker?“; der Server schickt den Hinweis höchstens alle 1,5 s und berichtigt dabei den
  eigenen Zähler. Bei „Zufallstasten“ hilft ein Klicker ohnehin nicht (falsche Taste sperrt).
- **Aussehen:** Türme aus leuchtenden Tastenkappen (`turm.gdshader`), sie wachsen weich zum letzten Stand. Der Hintergrund
  (`hoehe.gdshader`) wechselt mit der Höhe von der Abendstadt über Wolken und Polarlicht ins All; Marken alle 5 m
  (`duell_kulisse.gd`).
- **Schluss:** Die Kamera fährt zum Sieger, sein Name und seine Zahl der Drücke stehen 3 s da (`finale.gd`), dann kommt die Ergebnistafel.

## Plattform-Fallen

- Drei Schichten aus Plattformen übereinander (blau, grün, lila) über einem Abgrund.
  Wer durch ein Loch fällt, landet auf der nächsten Schicht.
- Die Größe jeder Schicht wächst mit der Spielerzahl: 6×6 bei 1–2 Spielern, dann eine
  Reihe mehr je Spieler bis 12×12 bei 8 Spielern, danach 18 Felder je Spieler (15×15 bei 12).
  Die Größe folgt aus der Spielerliste, die alle Rechner gleich kennen. Startplätze liegen im
  Kreis eine Reihe vom Rand entfernt, ein einzelner Spieler auf einer der mittleren Plattformen
  (Test `tools/plattform_fallen_feld_test.tscn`).
- Betretene Plattformen werden orange, wackeln 1 s und fallen dann.
  Auch Dauerspringen schützt nicht: Der Server wertet neben „steht/läuft“ den tiefsten Punkt
  jedes Sprungs als Landung (die Animation kommt nur alle 0,05 s und zeigt dann fast immer
  „Sprung“). Über eine Plattform hinwegspringen löst sie weiter nicht aus
  (Test `tools/plattform_fallen_springen_test.tscn`).
- Ab 45 s fallen zusätzlich zufällige Plattformen, auf 12×12 anfangs alle 1,5 s, am Ende alle
  0,4 s; auf kleineren Feldern seltener, auf größeren öfter (nach Fläche), sodass in jeder Größe
  derselbe Anteil wegfällt.
- Wer unter die unterste Schicht fällt, ist raus und schaut zu: Er folgt einem anderen
  Spieler, Q/E wechselt.
- Der Letzte gewinnt. Nach 90 s teilen sich alle Überlebenden Platz 1.
  Wer zur selben Zeit ausscheidet, bekommt denselben Platz.
- Team-Modus: Das Team, von dem zuletzt noch jemand steht, gewinnt.
- 2 Durchgänge: Pro Durchgang gibt es einen Punkt für jeden, der vor einem ausgeschieden
  ist; die Summe entscheidet. Dazwischen werden alle Plattformen zurückgesetzt und alle
  kehren an ihren Startplatz zurück (kurze Pause, dann geht es weiter).
- Alle Werte stehen als Konstanten oben in `minigames/plattform_fallen/plattform_fallen.gd`.

Der Server entscheidet, wer auf welcher Plattform steht und wer gefallen ist. Die
Bewegung der eigenen Figur berechnet der eigene Rechner (client-autoritativ).

- **Aussehen:** Uhrwerk am Himmel (`himmelswerk.gd`): Strudel in der Tiefe, schwebende Inseln, Zahnräder, Splitter beim Absturz.
  Platten in `platte.gdshader`: oben Emaille mit Messing, Mitte Gartenstein mit Moos, unten Kristall; `heat` = ausgelöst.

## Sand Run

Der Sand bricht direkt hinter den Läufern weg (Kennung `sand_run`, `minigames/sand_run/`). Idee von Niklas vom
24.12.2026. Bei Plattform-Fallen steht man auf einer Platte, bis sie wackelt, und wechselt dann; hier gibt es kein
Stehen: Man rennt die ganze Runde und entscheidet mit jeder Kurve, wo man sich und den anderen den Weg abschneidet.

- **Spieler:** 1 bis 12, solo und im Team (es gewinnt das Team, von dem zuletzt noch jemand läuft). Ein Durchgang, kein
  Zeitdruck: Der Letzte gewinnt, spätestens nach 150 s ist Schluss (kommt nicht vor, der Sand ist vorher weg).
- **Feld** (`sand_field.gd`, reine Rechnung): drei runde Ebenen, 7 m übereinander, aus Feldern von 1,2 m. Durchmesser der
  obersten `√(78 × Spieler + 130)` Felder (2 Spieler 17, 4: 21, 8: 27, 12: 33). Jede Ebene ragt ringsum 2,5 Felder über
  die darüber hinaus: Wer oben über den Rand rennt und bremst, landet auf der nächsten. Startplätze liegen auf einem Kreis,
  alle gleich weit von Mitte und Rand.
- **Sand:** Ein betretenes Feld sackt sofort ab und bricht nach 0,25 s weg (`SINK_TIME`, bis 25.12.2026 0,4 s); wer rennt
  (6,5 m/s), ist dann im nächsten oder übernächsten Feld. Nachgemessen mit echter Laufphysik (30 Versuche je Zahl, eigener
  Rechner ohne Ping): Geradeaus in jede Richtung, Schlangenlinien, Kurven bis 90°, Loslaufen aus dem Stand und nach dem Sturz
  auf die nächste Ebene halten immer. Feld für Feld gehen und dazwischen 0,1 s stehen bricht binnen 2,3 s in 97 % ein (mit
  0,4 s nur in 10 %). Bei 0,22 s misslingt schon jeder zehnte Neustart nach einem Sturz (0,15 s Reaktionszeit). Nur das Feld unter der Mitte der Figur zählt, ein Läufer zieht also eine Spur von einem Feld.
  Steht die Mitte über einem Loch, zählen die Felder, auf deren Kante die Figur noch steht. Die erste Sekunde nach „Los!“
  hält der Sand.
- **Springen** reicht aus dem Lauf über zwei fehlende Felder (`JUMP_FACTOR` 0,85) und lädt danach 3 s nach (Ring unten
  rechts). Dauerspringen bringt deshalb nichts: höchstens ein Fünftel der Zeit in der Luft. Man hört es auch: `sprung_bereit`
  (zwei helle Töne nach oben), sobald er geladen ist, `sprung_gesperrt` (dumpfer Ton), wenn man währenddessen die Sprungtaste
  drückt, höchstens alle 0,4 s und nicht in den ersten 0,6 s nach dem Absprung. Beides nur beim Spieler selbst, solange er
  läuft, nie für Bots, Mitspieler oder Zuschauer.
- **Raus** ist, wer im Treibsand unter der letzten Ebene ankommt. Im selben Augenblick versunken = gleicher Platz. Danach schaut
  man zu (`spectate_prev`/`spectate_next`). Dem Sieger gibt der Server den Sand unter den Füßen zurück (`rescue`), damit er beim
  Jubeln nicht einbricht; das Schlussbild macht `minigames/shared/finale.gd`.
- **Netz:** Nur der Server entscheidet über den Sand. Er wertet jede gemeldete Position einmal aus, und zwar die ganze Strecke
  seit der vorigen (`AvatarSync.get_report`): Auch bei verlorenen Paketen fehlt kein Feld der Spur. Alle 0,05 s schickt er
  zuverlässig und geordnet, welche Felder absacken und welche weg sind (`_rpc_sand`). Kein Client nimmt etwas vorweg, auch
  nicht unter den eigenen Füßen: Mit hohem Ping kommt dieselbe Reihenfolge nur später an.
- **Anzeigen:** Uhr und Köpfe oben, links die Karte aller drei Ebenen mit Löchern und Spielern (`sand_hud.gd`).
- **Aussehen:** versunkener Tempel in der Wüste (`wuestentempel.gd`): Säulen mit Ringen in den Farben der Ebenen, Katzenstatuen,
  rieselnder Sand (`sandfall.gdshader`), unten der Treibsandtrichter (`treibsand.gdshader`). Alle Felder einer Ebene sind ein
  MultiMesh; Absacken, Zittern und Zerfallen in Klumpen rechnet `sand.gdshader` aus der Uhr (`sand_view.gd`). Die Kollision
  liegt ohne Knoten im PhysicsServer3D.
- **Rekord:** am längsten durchgehalten, je Besetzung (die Feldgröße hängt daran).
- **Bots:** siehe [bots.md](bots.md). Messreihe ohne Netz: `tools/sand_run_messreihe.tscn` (Dauer, Rest an Sand, Startplätze).
- **Gemessen mit Bots** (mittel, 24.12.2026, 19 bis 99 Runden je Zahl; Mitte der Rundendauer, in Klammern kürzeste und
  längste): 1 Spieler 69 s (41–95), 2: 49 s (33–70), 4: 47 s (36–56), 8: 43 s (34–51), 12: 43 s (36–65). Der Erste ist bei 4
  Spielern nach 37 s raus, bei 12 nach 26 s. Das war noch mit 0,4 s; mit 0,25 s (25.12.2026, 8 bis 10 Runden je Zahl) fast
  dasselbe: 1 Spieler 66 s (43–90), 4: 43 s (36–49), 8: 40 s (32–44), 12: 44 s (36–50), der Erste ist bei 4 nach 35 s, bei
  12 nach 26 s raus. Das Feld blieb deshalb gleich groß. Kein Startplatz ist bevorzugt (99 Runden zu zwölft: 4 bis 14 Siege je Platz, mit
  Zufall allein genauso zu erwarten, Chi-Quadrat 9,2 bei 11 Freiheitsgraden).
- Tests: `tools/sand_run_test.tscn` (Feld, Regeln, verspätete Meldungen, Laufen und Springen mit echter Physik, nötiges Tempo, Töne, Ende in allen
  Fällen, Bot-Runden), über das Netz `tools/sand_run_lauf.sh AUSGABEORDNER [PORT [BOTS]]` (am Ende überall Feld für Feld
  derselbe Sand).

## Wissensabfrage

- **Controller:** Steuerkreuz und A; der Regler der Schätzfrage geht gedrückt fein, gehalten immer schneller (`_on_slider_input`).
- Alle sitzen in Sesseln im Kreis, Teams nebeneinander. Die Kamera schaut von hinter dem
  eigenen Sessel über die Mitte auf die anderen.
- **Aussehen:** rundes Fernsehstudio (`studio.gd`) mit Publikum im Achteck und Leuchtboden (`leuchtboden.gdshader`). Der äußere
  Lichtring ist die Restzeit, bei der Auflösung läuft eine grüne oder rote Welle durch den Boden (aus eigener Sicht).
  Die Ränge liegen auf der Lichtebene 2, damit das Studiolicht sie nicht trifft und die Texte davor lesbar bleiben.
- Auswahlfragen mit 4 Antworten (15 s) und Schätzfragen mit Schieberegler (20 s).
  Jede dritte Frage ist eine Schätzfrage, leichte Fragen kommen eher zuerst.
  Eine Antwort ist endgültig, sobald man klickt bzw. „Antwort einloggen“ drückt.
- Bei der Auflösung leuchten die Lampen auf den Sesseln grün oder rot, über jedem Spieler
  steht seine Antwort, wer richtig lag, jubelt.
- **Solo** (max. 15 Fragen): Jeder hat 3 Leben (Herzen über den Köpfen, die eigenen oben
  rechts). Wer falsch oder gar nicht antwortet, verliert ein Leben. Ohne Leben ist man
  raus, und der Sessel versinkt im Boden. Liegen alle falsch, verliert niemand ein Leben.
  Bei Schätzfragen verliert nur, wer am weitesten daneben liegt. Wer allein spielt,
  verliert ein Leben, wenn die Schätzung mehr als 10 % der Reglerbreite daneben liegt.
  Es gewinnt der Letzte. Nach der letzten Frage gewinnt, wer die meisten Leben hat.
- **Team** (8 Fragen, 2–4 Teams): Auswahlfrage = Anteil richtiger Antworten im Team × 100 Punkte,
  Schätzfrage = durchschnittliche Genauigkeit × 100 (0 Punkte ab 25 % der Reglerbreite
  daneben). Die letzte Frage zählt doppelt. Durchschnitte statt Summen, damit ein
  kleineres Team keinen Nachteil hat.
- Fragen: `assets/fragen/wissensabfrage.json`. Format und eine Vorlage zum Erzeugen mit
  einer KI stehen in `assets/fragen/README.md`. Prüfen: `python3 tools/fragen_pruefen.py`.
  Gestellte Fragen wiederholen sich erst, wenn alle einmal dran waren (solange der Server läuft).
- **Sprache:** Jeder liest Fragen und Antworten in seiner eigenen Sprache (alle 412 auch auf Englisch, `locale/en/content/wissensabfrage.json`).
  Über das Netz gehen nur Kennung und Reihenfolge der Antworten, den Text setzt jeder Rechner selbst ein (`QuestionBank.localized`).
  Netztest mit einem deutschen und einem englischen Client: `tools/wissensabfrage_lauf.sh`.

## Lampenfieber

- **Controller:** Steuerkreuz oder Stick wählt die Lampe (unsichtbare Knöpfe darüber, `_build_pads`), A drückt sie. Zeit und Regeln sind dieselben.
- Jeder sieht nur seine eigene Wand mit 4×4 Lampen, die eigene Figur steht daneben.
- Eine Reihenfolge blinkt auf (für alle dieselbe), danach klickt man sie nach.
  Stufe 1: 2 Lampen, Stufe 2: 3 Lampen usw. Mit jeder Stufe blinkt es etwas schneller.
- Feedback: Lampen unter der Maus werden heller und größer (Hand-Cursor), ein Klick drückt
  die Lampe ein. Richtig = grün. Falsch = rot, die richtige Lampe leuchtet grün auf und
  die Wand wackelt. Nicht klickbare Lampen reagieren nicht auf die Maus.
- Wer sich vertut oder zu langsam ist (4 s + 1 s pro Lampe), fliegt raus. Vertun sich
  alle Übrigen in derselben Stufe, ist das Spiel vorbei und sie teilen sich Platz 1.
- Rechts steht eine Spielerliste: wer noch drin ist, wie weit jeder in der aktuellen Stufe
  ist und wer in welcher Stufe rausgeflogen ist.
- Platzierung: Wer später rausfliegt, ist besser. In derselben Stufe zählt, wie viele
  Lampen man noch richtig hatte. Der Letzte gewinnt. Nur solo.
- Mutation **„Kleines Feld“** (20 %, `SMALL`): nur 2×2 Lampen, dafür doppelt so groß (füllen dieselbe
  Wand). Die Reihenfolge wächst wie sonst. Kein Rekord (der gilt für das 4×4-Feld).
- **Aussehen** (`theater.gd`): Theater mit Samtvorhang, Dielenbühne, Lichterrahmen, Scheinwerfern und Publikum. Die Scheinwerfer
  zeigen die Lage: warm = zusehen, blau = du bist dran, grün = richtig, rot = falsch.
- **Schluss:** Der Siegertext steht 3 s über der Bühne (`finish_after`), dann kommt die Ergebnistafel.

## Jump and Run

- Pro Runde wird eine von drei Strecken zufällig gewählt: **Wolkenpfad**, **Lavafestung**,
  **Dschungeltempel** (`minigames/jump_and_run/courses.gd`). Alle laufen gleichzeitig; die
  anderen sieht man halbtransparent und ohne Kollision. Der Dschungeltempel liegt über
  Wasser mit dem Wellen-Shader des Fliegers.
- Bausteine (`course_builder.gd`): Trittsteine, Zickzack-Säulen, seitlich fahrende
  Plattformen, Aufzüge, schmale Stege mit Drehbalken, Kreisel-Plattformen, bröckelnde
  Platten, Treppen, sehr kleine Säulen (`tiny`, 0,75 m Standfläche) und Plattformen, die
  waagerecht um eine begehbare Mittelsäule kreisen (`orbit`). Zwischen zwei Abschnitten
  liegt ein Checkpoint (Fahne wird grün). Jede Strecke hat 9–10 Abschnitte.
- Wer runterfällt, startet am letzten Checkpoint. Drehbalken stoßen einen weg.
- Tempo und Sprung sind um 20 % erhöht (Sprung ca. 1,9 m hoch, ca. 6 m weit). Allgemein
  gibt es jetzt etwas Spielraum beim Springen: kurz nach der Kante und kurz vor der Landung.
- Zeitlimit 140 s. Wertung: wer im Ziel ist nach Zeit, alle anderen nach Fortschritt.
  Ab zwei Teilnehmern endet die Runde, sobald mindestens einer im Ziel ist und höchstens
  einer noch läuft (auch weil jemand gegangen ist); der Übrige ist Letzter („Rennen vorbei!“).
  Zu zweit endet sie also mit dem ersten Zieleinlauf. Ist noch niemand im Ziel, läuft sie weiter.
  Sind alle im Ziel, nur noch einer unterwegs oder die Zeit um, fliegen alle außer dem Sieger in
  die Luft; der Sieger jubelt noch 2 s.
  Rechts oben steht die Live-Rangliste.
- **Aussehen:** `kulisse.gd` baut je Strecke eine Umgebung (Wolkenreich mit Inseln, Ballons und Regenbogen; Festung über der
  Lava mit Vulkan; versunkener Dschungeltempel mit Pyramide). Neben der Strecke bleibt ein Streifen von 15 m frei, damit
  nichts wie eine Plattform aussieht. Platten in `platte.gdshader`: heller Rand = Standfläche, blaues Lauflicht = fährt,
  Risse und roter Rand = bröckelt. Rangliste und Uhr aus `hud_kit.gd`.
- **Im Team-Modus** zählt der Durchschnitt der Plätze jedes Teams, der kleinste gewinnt; gleicher Durchschnitt = geteilter Platz. So
  ist die Teamgröße egal (Einer auf Platz 2 schlägt drei auf 1, 3 und 4). Gleich weite Läufer teilen sich die Mitte ihrer Plätze. Wer die
  Verbindung verliert, zählt nicht mit, die anderen rücken auf. Die Rangliste zeigt je Team den Schnitt („Ø 2,5“), am Ende jubelt das ganze
  Team. Rekorde bleiben je Spieler. Test: `tools/team_varianten_test.tscn`.
- Für Tests: `--course 0/1/2` erzwingt eine Strecke (auf Server und Clients angeben).

## Flieger

- **Controller:** rechter Stick lenkt, linker Stick hoch/runter Gas und links/rechts rollen, RT MG, Y nachladen, RB zurückschauen, nach dem Absturz LB/RB wechseln (`PadPlay.BINDINGS`).
- Luftkampf mit Doppeldeckern (1. Weltkrieg) in der Ego-Perspektive. Im Cockpit sieht man
  Tacho, Höhenmesser, die zwei MGs und den drehenden Propeller (Shader
  `minigames/flieger/propeller.gdshader`).
- Steuerung mit Maus-Zielen: Die Maus bewegt einen grünen Zielpunkt, das Flugzeug dreht
  von selbst dorthin. W/S Gas geben/bremsen, A/D rollen, Linksklick MG, R nachladen.
  Mausrad gedrückt halten: nach hinten schauen.
- 50 Schuss, Nachladen 5 s. Schaden pro Treffer: Flügel 3, Rumpf/Leitwerk 4, Motor 9,
  Pilot 14 (von 100). Ab 60 % Schaden graue, ab 30 % schwarze Rauchfahne.
- Boden, Wasser, Bäume und Zusammenstöße mit anderen Flugzeugen = Absturz. Wer den
  Abgestürzten in den letzten 10 s getroffen hat, bekommt den Abschuss.
- Grenze: Außerhalb von 620 m um die Mitte oder über 380 m Höhe erscheint „Kehr um!“,
  nach 3 s bringt ein Autopilot das Flugzeug zurück. Am Rand liegt ein Bergring.
- 2 Durchgänge (ab 5 Spielern 1) à max. 150 s. Abgeschossene stürzen steil ab (höchstens 12 s). Solo: 2 Punkte pro Abschuss, 3 für den letzten Überlebenden
  (bei Zeitablauf 1 für jeden Überlebenden). Team (nur Rot gegen Blau): Platzpunkte wie
  bei den Scharfschützen. Startplätze: jeder bzw. jedes Team auf einer anderen Seite.
- Drei Wahrzeichen als Deckung (`minigames/flieger/landmarks.gd`): Burg auf Felssockel,
  Eisenbahnviadukt mit Zug über den Fluss (Lücken zwischen den Pfeilern ca. 42 m breit und
  60 m hoch, man kann durchfliegen) und eine Gruppe Felsnadeln. Kugeln bleiben daran hängen,
  Anfliegen = Absturz.
- Leben am Boden (`landschaft.gd`, nur Bild): neun Dörfer mit Straßen, Ackerfurchen, Schafe, Boote, Wasserfälle und
  Schmuck an Burg und Viadukt. Freistehendes hat keine Kollision und bleibt deshalb unter 9 m. Punkte auf dem
  gezeichneten Boden liefert `_ground`, denn `Terrain.height` weicht zwischen den Rasterpunkten davon ab.
- Wasser: `minigames/flieger/water.gdshader` – Sinuswellen heben die unterteilte Fläche,
  facettierte Normalen, hellere Wellenkämme und Himmelsglanz bei flachem Blickwinkel.
- Namen anderer Spieler erscheinen nur, wenn das Flugzeug weit weg ist (> 180 m).
- Geschosse sind echte Projektile (320 m/s plus Flugzeugtempo, leichter Fall): auf Distanz
  muss man vorhalten. Abgeschossene Flugzeuge trudeln unsteuerbar bis zum Boden, der Pilot
  bleibt im Cockpit; erst der Aufprall lässt das Wrack explodieren und verschwinden.
- Treffer erkennt der Schütze auf seinem Bildschirm; der Server prüft Rate, Entfernung
  und Team und rechnet den Schaden.
- Für Tests: `--chase-cam` zeigt das eigene Flugzeug von außen.
- Flugzeug-Kosmetik (Platz `plane`, `assets/kosmetik/flieger_*.json`, Anleitung in
  [`docs/kosmetik.md`](kosmetik.md#flugzeuge-für-flieger)): Statt des Doppeldeckers fliegt man
  z. B. einen Eindecker, Dreidecker, Vierdecker, den turmhohen Zwölfdecker, ein Wasserflugzeug, einen Düsen-Look, einen Papierflieger oder eine Bastelkiste, in der eigenen bzw.
  Teamfarbe. Nur Optik: Trefferzonen, MGs, Pilot und Cockpit bleiben gleich (`biplane.gd`,
  `set_cosmetics`). Tests: `tools/flieger_kosmetik_test.tscn`, `tools/flieger_abgleich_lauf.sh`.
- Neu im Framework: `MinigameInfo.max_teams`, `team_names`, `team_colors`
  (z. B. „Team Rot“/„Team Blau“ nur für dieses Minispiel).
- Cockpit: Instrumentenbrett mit Holzmaserung, Messingringe und Glasscheiben vor den
  Instrumenten, leuchtende Zeigerspitzen, Nieten und ein kleiner Kompass.
- Mutation **„Flak“** (20 %, `minigames/flieger/flak.gd`): drei 8,8-cm-Flakgeschütze am Boden
  (Kreuzlafette, Schild, langes Rohr, Sandsackring) schießen alle 3 bis 4,5 s auf ein zufälliges
  Flugzeug in 650 m Umkreis, ab 6 s nach dem Start. Der Server zielt mit Vorhalt auf den aktuellen
  Kurs und stellt den Zünder auf die Flugzeit (Granate 210 m/s): Die Granate platzt dort, wo das
  Flugzeug geradeaus wäre, gestreut um 7 m + 0,3 × Tempo und in der Höhe (kann auch darunter
  platzen). Wer langsam und geradeaus fliegt, wird erwischt; Kurven und Tempo helfen. Schaden
  höchstens 21 direkt an der Wolke, bis 24 m weniger (Störfeuer), für alle Teams. Alle sehen das
  Rohr schwenken, Mündungsfeuer, Rückstoß, und die Sprengwolke: Blitz, dann schwarze Wolke, die
  im Wind zerfasert. Wer daran stirbt oder kurz danach abstürzt, steht im Verlauf als „Von der
  Flak abgeschossen“. Test: Server mit `--minigame flieger --mutation flak`.

## Sumo-Ring

- Alle stehen auf einer runden, rutschigen Eisscholle im Polarmeer und rempeln sich ins
  Wasser. Wer reinfällt, ist für den Durchgang raus. Solo und Team.
- Fremde Figuren werden standardmäßig vorausgerechnet (Netz-Sync, Extrapolation, siehe „Netz-Sync“);
  Rempler und Rauswurf entscheidet weiter der Server.
- Rempeln: Linksklick oder Shift (Controller RT oder LB) = kurzer Sprint (Abklingzeit 1,5 s). Wer dabei berührt
  wird, fliegt weg. Ohne Sprint schiebt man sich nur leicht.
- Die Scholle besteht aus einem festen Kern und Ringen aus Randstücken (mehr Ringe bei
  mehr Spielern). Ab 8 s brechen Stücke ab, immer vom äußersten Ring; vorher blinken sie
  1,5 s rot. Spätestens 12 s vor Schluss ist nur noch der Kern übrig.
- 3 Durchgänge (ab 4 Spielern 2) à max. 75 s, Punkte nach Platz wie bei den Scharfschützen.
- Netzwerk: Der Rempelnde erkennt den Treffer und meldet ihn; der Server prüft (Sprint
  gerade gestartet, Abstand plausibel) und schickt den Stoß an alle. Die getroffene Figur
  stößt sich selbst weg, weil Bewegung client-autoritativ ist.
- **Aussehen:** Polarnacht (`polarnacht.gd`) mit Nordlicht (`nordlicht.gdshader`), Eisbergen, Iglus, Laternenbojen, Wal und
  Pinguinen auf Schollen, die bei jedem Rauswurf hüpfen (`pinguin.gdshader`, ein MultiMesh). Alles mindestens 5 m vom
  Rand weg. Uhr, Punkte und Rempler-Anzeige aus `hud_kit.gd`.
- Eis-Shader `minigames/sumo_ring/ice.gdshader`: Vertex-Farben, feine Voronoi-Risslinien,
  Glanz und heller Rand; `tint` färbt ein Stück (rotes Blinken vor dem Abbrechen).
- **Mutation „Schneebälle“ (20 %):** Schneebälle fallen vom Himmel, im Lauf des Durchgangs immer
  mehr (`SNOW_RATE…` in `sumo_ring.gd`). 1,4 s vorher erscheint am Boden ein Schatten mit
  violettem Rand: Das ist genau die Trefferfläche. Wer beim Einschlag darin steht, fliegt rund 4 m
  weg, in der Mitte weiter als am Rand, und ist danach 0,8 s geschützt. Die Hälfte zielt in die
  Nähe eines Spielers, der Rest fällt irgendwohin; steht der Sieger fest, fällt nichts mehr.
  - Der Server wirft (`_rpc_snowball`), alle zeigen denselben Ball (`snowballs.gd`). Den Treffer
    meldet wie beim Rempeln, wer ihn auf seinem Rechner sieht, hier der Getroffene; der Server
    prüft (Ball, Zeitpunkt, Abstand) und verteilt den Stoß. „Zu früh“ und der Schutz gelten nur, wenn auch die
    Wanduhr das sagt: Hängt der Server, geht `_fight_time` nach (Godot verwirft alles über 0,13 s).
  - Tests: `godot --headless --path . res://tools/sumo_schnee_test.tscn`, über das Netz
    `tools/sumo_schnee_lauf.sh AUSGABEORDNER`.
- Neu in `PlayerAvatar`: `accel_factor` (< 1 = rutschig). Der Wasser-Shader des Fliegers
  hat jetzt `wave_scale` für kleinere Szenen.

## Kissenschlacht

- Alle stehen auf einem riesigen Bett im Traumhimmel und hauen sich mit Kissen herunter. Wer aus dem Bett
  fällt, ist für den Durchgang raus. Solo und Team, 2 bis 12 Spieler (das Bett wächst mit; im Code heißt es noch `roof`).
- **Aussehen:** `traumbett.gd` mit Steppdecke (`steppdecke.gdshader`, rot-weißer Saum = Kante), Wolkenmeer, Mobile und Schafen,
  die über einen Zaun springen. Hindernisse sind Kissenstapel und Teddys in den Maßen ihrer Kollision.
- Linksklick: Hieb mit dem Kissen vor sich (2,3 m, Abklingzeit 0,6 s, trifft alle Gegner im Bogen).
  Rechtsklick: Kissen in Blickrichtung werfen (fliegt 18 m/s mit leichtem Absinken, Abklingzeit
  1,8 s). Kissenstapel und Teddys auf dem Bett halten Kissen auf und geben Deckung.
- Damit Leute sicher hinausfliegen:
  - **Zerzaust (Prozent wie in Prügelspielen):** Jeder Hieb +12 %, jedes Kissen +8 %. Der Stoß wächst
    mit den Prozenten (weiter und höher): aus der Mitte bei 0 % rund 2,5 m, bei 60 % fast bis
    zum Rand, ab gut 100 % aus dem Bett. Danach rutscht man kurz (wenig Halt). Wie zerzaust man ist, zeigt ein
    Ring unter jeder Figur (stufenlos grün, gelb, rot; ganz rot ab 150 %, dann fliegt man beim nächsten
    Treffer weit), auch unter der eigenen; neu in jedem Durchgang.
  - **Windböen:** ab 18 s im Durchgang, angekündigt (1,5 s, Pfeil oben in Blickrichtung der Kamera),
    dann 2,2 s Schub aus einer zufälligen Richtung. Später häufiger (alle 11 s bis alle 6 s) und
    stärker (2,4 bis 4,2 m/s, rund 4 m Versatz, wenn man nicht dagegenläuft).
- Wer zuletzt getroffen hat (bis 5 s vorher), bekommt den Sturz zugeschrieben.
- 3 Durchgänge (ab 4 Spielern 2) à max. 80 s, Punkte nach Platz wie im Sumo-Ring.
- Netzwerk wie im Sumo-Ring: Den Hieb erkennt der Schlagende und meldet ihn (`_rpc_swat`), ein Kissen
  der Getroffene (`_rpc_pillow_hit`). Der Server prüft (Abklingzeit, Abstand, Flugbahn, Team), rechnet
  Prozente und Stoß aus und schickt den Treffer an alle; die getroffene Figur stößt sich selbst weg.
  Ein Wurf geht über den Server (`_rpc_throw`), alle rechnen dieselbe Flugbahn
  (`Pillows.position_at` in `pillows.gd`); der Werfer sieht sein Kissen sofort. Fremde Figuren
  werden vorausgerechnet (Netz-Sync, Extrapolation). Den Wind schiebt jeder für die eigene Figur.
- Bots laufen auf den nächsten Gegner zu, hauen aus der Nähe, werfen mit Vorhalt aus 4 bis 14 m,
  meiden den Rand und stemmen sich gegen den Wind.
- Tests: `godot --headless --path . res://tools/kissenschlacht_test.tscn`, über das Netz
  `tools/kissenschlacht_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.
- **Führung für Neulinge:** Wird der eigene Ring das erste Mal gelb (ab 50 % Zerzaust), pulsiert er, und ein Satz erklärt die Farbe. Wer sie zwei
  Sekunden vor Augen hatte, sieht sie nie wieder. Prüfbild: `tools/schau/kissenschlacht.gd`.

## Verstecken

- **Controller:** X verwandelt, Y pfeift, RT tippt an, rechter Stick schaut um, LB/RB wechselt beim Zuschauen.
- Prop Hunt auf einer von drei Karten, je 78,4 x 78,4 m (`Maps.HALF_SIZE`; `minigames/verstecken/`, Karten in `maps.gd`).
  Welche drankommt, entscheidet pro Runde der Zufall: `Maps.pick(GameManager.round_seed)`, den
  Zufallswert lost der Server beim Rundenstart aus und schickt ihn an alle Clients (auch an später
  Verbundene). Jeder Rechner baut daraus dieselbe Karte mit fester Saat, die Layouts sind überall
  gleich. Erzwingen: `--map hof|wald|stadt` (Server und alle Clients). Die Karte steht in der
  ersten Ansage und im Log.
  - **Bauernhof** (`hof`, Zaun 1,2 m): drei Scheunen, Wohnhaus, zwei Schuppen, drei Ställe, Hühnerstall,
    Geräteschuppen, Werkstatt, zwei Silos, 21 Bäume und 330 Objekte aus 14 Arten (Kiste, Fass,
    Heuballen, Kürbis, Sack, Eimer, Busch, Milchkanne, Holzstapel, Gießkanne, Reifen, Rundballen,
    Kohlkopf, Hundehütte; `props.gd`).
  - **Wald** (`wald`, Wildzaun 1,4 m): Lichtung in der Mitte, Waldwege, 78 Laub- und Nadelbäume
    (Tanne mit Krone als Hüllbox), Försterhütte, zwei Holzschuppen, zwei Hochsitze, Teich, acht Felsbrocken,
    sechs umgestürzte Stämme und 285 Objekte (Baumstumpf, Felsen, Pilz, Farn, Laubhaufen, Busch,
    Holzstapel). Grünlicher Nebel.
  - **Stadt** (`stadt`, Backsteinmauer 2,5 m): Kreuzung mit Zebrastreifen in der Mitte, 17
    Häuser mit Fensterreihen (Hochhaus 16 m, zwei Kioske), Park mit Brunnen und Bäumen, parkende Autos,
    zwei Parkplätze, Baustelle und 270 Objekte (Mülltonne, Hydrant, Briefkasten, Parkbank,
    Verkehrshütchen, Litfaßsäule, Blumenkübel, Müllcontainer, Kiste, Fass, Sack, Busch, Reifen).
    Auch in die Autos kann man sich verwandeln.
- **Kartengröße:** Boden, Zaun, Wand, Verteilung und Umland folgen `Maps.HALF_SIZE`, die Häuser und Bäume stehen auf
  festen Plätzen. Wer die Größe ändert, verteilt auch sie neu und passt die Reichweite der Pfiffe an
  (`_play_whistle`). `scatter` legt jedes dritte Objekt in den äußeren Streifen (ab `INNER_HALF`), sonst bliebe der
  Rand leer. `tools/verstecken_messen.tscn` zählt Objekte, Zeichenaufrufe und Dreiecke, lässt Bots in einem Prozess
  suchen (`--spieler 4,12 --saaten 12`, mit `--suchzeit` auch bei anderer Suchzeit) und rechnet mit `--bilder ORDNER`
  ohne Grafikkarte Bilder von oben.
- Hinter dem Zaun geht die Welt weiter (`umland.gd`, nur Bild, ohne Kollision, einige Meter Abstand zum
  Zaun): Felder und Hügel, dichter Wald mit Bergen, Häuserzeilen mit Kränen. Auf den Karten selbst steht keine
  Deko, die kein Objekt ist: Sie sähe sonst aus wie ein Versteck.
- `Props.build_visual` baut je Objektart ein einziges Mesh und merkt es sich. Bei Häusern fallen dabei alle
  Flächen im Inneren der Wände weg (`_without_inside`), denn wer als Haus getarnt ist, schaut mit der Kamera von
  innen hindurch. Dachräume höchstens 1 m hoch lassen, sonst kann man sich auf dem Haus darin verstecken.
- Anzeigen: Uhr mit Phase, Kopfreihe (durchgestrichen = sucht oder gefunden), Punktetafel (Lupe = sucht).
- Rund um jede Karte steht knapp außerhalb von Zaun bzw. Mauer eine unsichtbare Wand
  (`Maps.build_boundary`, vier `StaticBody3D` ohne Mesh, 40 m hoch, Ecken überlappen), damit
  niemand über den Rand springt oder fliegt; nichts auf den Karten ist höher als 25 m.
  Tests: `godot --headless --path . res://tools/verstecken_wand_test.tscn` (Wand je Karte) und
  `res://tools/verstecken_karten_test.tscn` (Startplätze für 12, Objekte innerhalb, Figuren am Rand
  laufen/springen/fallen/fliegen nach außen und bleiben drin, zufällige Auswahl und gleiches Layout; Fläche, Objektdichte am Rand,
  jede freie Stelle vom Start aus erreichbar).
- Ab 4 Spielern, solo, im Team-Modus in Teams (siehe unten). Pro Durchgang sucht genau 1 Spieler, der Sucher wechselt
  reihum (3 Durchgänge, niemand sucht doppelt).
- Ablauf: 3 s Vorbereitung, 20 s Verstecken (Sucher sehen nur Schwarz), 90 s Suchen, 7 s Auflösung.
- **Auflösung** (`aufloesung.gd`): Die Kamera fliegt über die Karte, an jedem Versteck steht ein Schild: wer, als was, nach wie vielen
  Sekunden gefunden oder gar nicht. Die Angaben sammelt der Server (`_note_find`, die gemeldete Stelle im Augenblick des Funds) und
  schickt sie mit dem Ende des Durchgangs, sie sind also überall gleich. `place_tags` hält die Schilder auseinander.
- Versteckte schauen ein Objekt an und drücken E: Sie verwandeln sich in diese Objektart
  (beliebig oft). Auch in einen der Bäume (Stamm und Krone sind fest) oder in den Hühnerstall, das
  kleinste Haus (`Props.HUT`, steht als Objekt auf dem Hof; als Haus rückt die Kamera weiter weg,
  höchstens 20 m). Auch alle großen Hindernisse gehen: Gebäude, Häuser, Silo, Hochsitz,
  Felsbrocken, Baumstämme und Brunnen. Die Karte baut sie mit `big()` (`maps.gd`) und meldet sie
  als weitere Arten an (`Props.add_extra`, Nummern ab `KINDS.size()`, Zugriff über `Props.info`).
  Verwandelt laufen sie etwas langsamer.
- Sucher (rotes Stirnband) tippen mit Linksklick aus der Nähe (3,2 m) an. Treffer auf einen
  Versteckten = gefunden, er sucht ab dann mit. Ein echtes Objekt antippen = 2 s Pause.
- Alle 20 s pfeift jeder Versteckte (hörbar aus seiner Richtung, dazu ein kleines
  Wölkchen) und bekommt dafür +1. 5 s vorher kündigt es ihm (nur ihm) ein Balken über der Hinweiszeile an, die letzten 3 s ticken.
- Sucher hören Pfiffe lauter, weiter und mit stärkerer Trennung zwischen links und rechts.
- Mit F pfeifen Versteckte in der Suchphase selbst, höchstens alle 10 s: +1, aber viel lauter und
  mit gut sichtbarem Rauch (22 Partikel).
- Punkte: bis zum Ende versteckt +4, je Pfiff +1, gefunden +1 je angefangene 30 s Suchzeit, jeder Fund +2.
- **Im Team-Modus** suchen die Teams reihum: In jedem Durchgang sucht ein Team, alle anderen verstecken sich. Zwei Teams spielen
  vier Durchgänge, drei Teams drei, vier Teams vier, jedes sucht also gleich oft. Bei vier Durchgängen dauert die Suche 65 statt 90 s.
  Wer gefunden wird, ist bis zum nächsten Durchgang raus und schaut den eigenen Leuten zu.
  - Gewertet wird nur das Verstecken: je Kopf bis zu 10 Punkte für den Anteil der Suchzeit, den man unentdeckt blieb (`TEAM_POINTS`), plus 1 je
    eigenem Pfiff (der automatische bringt hier nichts). Fürs Team zählt der Durchschnitt je Kopf über alle Durchgänge als Versteckte.
  - Höchstens ein Spieler Unterschied (`team_variant_diff = 1`), sonst spielt jeder für sich, und der Durchschnitt zählt. Jedes Team stellt nur so viele
    auf, wie das kleinste hat (`_line_up`), im größeren setzt reihum einer aus: Es suchen also immer gleich viele gleich viele.
    Gemessen mit Bots, die kein Versteck kennen (`tools/verstecken_messreihe.tscn`): Bei 3 gegen 2 gewann das kleinere Team 31 von 60 Partien, bei
    4 gegen 3 12 von 30. Spielen im größeren Team alle mit (`--variante alle`), sind es bei 3 gegen 2 nur 8 von 30.
  - Wer aussetzt oder gefunden ist, sieht nie fremde Versteckte, und das suchende Team sieht beim Verstecken nur Schwarz, auch wer aussetzt.
- Testbots schummeln: Sucher-Bots wissen, wo die Versteckten sind. Versteckte Bots verwandeln sich in etwas, das um sie herum steht.

## Malerei-Arena

- Arena aus 30 x 30 Feldern (1 m; ab 9 Spielern 36 x 36) mit fünf Blöcken (`minigames/malerei/`). Wer am Boden
  läuft, färbt die Felder unter sich (Radius 0,85 m) in seiner Farbe, im Team-Modus in der
  Teamfarbe. Wer in der Luft ist, malt nicht.
- Linksklick: Farbbombe 2,8 m vor sich, färbt einen Kreis (Radius 2,6 m) und schubst
  Gegner weg. Abklingzeit 3 s. Fällt sie hinter die Bande, zählt der Teil des Kreises auf dem Feld.
- 38 s, dann gewinnt die größte Fläche. Rechts oben steht die Live-Wertung in Prozent.
- Der Server bestimmt aus den synchronisierten Positionen, wer welches Feld färbt, und
  schickt Änderungen gebündelt alle 0,1 s. Der Boden ist eine Textur mit einem Pixel je Feld und
  Shader (`floor.gdshader`). Er lässt die Farbränder nass auslaufen, höchstens ein Viertel Feld weit; gezählt wird je Feld.
- **Aussehen:** Farbenfabrik (`farbenfabrik.gd`) mit blubbernden Tanks und Farbfällen über einem marmorierten See. Bande und
  Hindernisse sind im Spiel unsichtbare Kollision (`_wall`), die Kulisse zeichnet sie in denselben Maßen (`crate`). Nur an der
  Bande reicht die Kollision höher (`BORDER_HEIGHT`), damit niemand hinausspringt.

- Item: Alle 3–5,5 s erscheint ein schwebender Farbeimer mit Lichtsäule auf einem freien
  Feld (höchstens einer gleichzeitig). Wer ihn einsammelt, bekommt eine Extra-Farbbombe
  (Vorrat bis 3), die auch während der Abklingzeit geworfen werden kann.
- Test: `tools/malerei_test.tscn` (Bombe an der Bande, Vorrat, Rekordgrenze, Sprung gegen die Bande).

## Kartrennen

- **Controller:** RT Gas, LT Bremse und rückwärts, linker Stick lenkt, A driftet, X hupt, RB zurückschauen, rechter Stick umschauen; im Ziel wechselt LB/RB den Fahrer (`PadPlay.BINDINGS`).
- Drei Rundkurse (`minigames/kartrennen/track.gd`, `LAYOUTS`), jede Runde zufällig einer: Der
  Index ist `Track.pick(GameManager.round_seed)`, die Rundensaat kennen Server und alle Clients,
  also fahren alle dieselbe Strecke. Zum Testen erzwingt `--course 0/1/2` eine (auf Server und
  Clients angeben). Der Name steht zu Beginn groß im Bild und bei Zuschauern oben.
  - **Wiesenring** (0): 23 Kontrollpunkte, ca. 760 m, enge Kehren und Schikanen, Wiese, 110 Bäume.
  - **Wüstencanyon** (1): 22 Kontrollpunkte, ca. 855 m, lange Gerade, weite Bögen; Sand, Dünen,
    Kakteen, Felsbrocken, Tafelberge am Horizont, Sandstein-Begrenzung, orange Randsteine.
  - **Schneepass** (2): 18 Kontrollpunkte, ca. 735 m, fließende Kurven mit Haarnadel; Schnee,
    verschneite Tannen, Schneemänner, Berge mit Schneekappe, Schneewall, blaue Randsteine.
- **Aussehen:** `kart_kulisse.gd` baut Haupttribünen und Boxengasse am Start, zwei Fußgängerbrücken (7 m frei), Banden, Kurventafeln, Zelte und je Strecke
  eigene Schauplätze (See, Bauernhof / Tankstelle, Goldgräberstadt / Skischanze, Eisbahn). Es erbt Bausteine von `renn_kulisse.gd` (Seifenkistenrennen).
  `plan()` reserviert die Plätze vor `Track.build` (`Track.reserved`), damit dort keine Bäume stehen. Nur Bild, alles hinter `LIMIT`.
- Jede Strecke ist eine geschlossene Catmull-Rom-Kurve, flach, alle 2 m ein Stützpunkt
  (Mittellinie). Getrennte Streckenteile liegen mindestens 31 m auseinander (2 · Begrenzung + 6 m),
  sonst fände die Suche nach dem nächsten Stützpunkt den falschen Teil. Daraus entstehen Asphalt,
  Randsteine, Mittellinie, die Begrenzung (6 m neben der Fahrbahn), das Start/Ziel-Tor,
  4 leuchtende Boost-Felder (Pfeile in Fahrtrichtung, prüft `tools/boost_richtung_test.tscn`) und die Deko (feste Saat je Strecke, nie innerhalb der Begrenzung).
  Himmel und Dunst passen sich an (die Umgebung der Szene wird dafür kopiert).
- Niemand fällt hinaus: Die Begrenzung ist durchgehend und unsichtbar fest (jedes Kart wird
  innerhalb von `Track.LIMIT` gehalten), Hüpfer nach Remplern sind gedeckelt (`HOP_MAX`, ca. 1,8 m).
  **Sicherheitsnetz:** Ist ein Kart trotzdem verloren (`Track.is_lost`: weiter als `LOST_DISTANCE`
  von der Mittellinie, unter `LOST_DEPTH` oder ungültige Position), setzt es sich still an den
  letzten Kontrollpunkt zurück (letzter Stützpunkt, an dem es auf der Fahrbahn war; Anzeige
  „Zurück auf die Strecke“). Der Server prüft die gemeldeten Positionen ebenso und schickt dem
  Fahrer dann den Befehl dazu (höchstens einmal pro Sekunde, Log „Kartrennen: … zurückgesetzt“).
- Rekord und Bestenliste gelten je Strecke; der Wiesenring behält die bisherigen (ohne Zusatz).
- Test der Strecken (Form, Auswahl, Startaufstellung für 12, Bot-Runden, wildes Fahren gegen die
  Wände, Sicherheitsnetz): `godot --headless --path . res://tools/kart_strecken_test.tscn`.
- Kart (`kart.gd`): Go-Kart in Spielerfarbe mit sitzender Figur, drehenden und lenkenden
  Rädern, Driftfunken (gelb, blau = Boost bereit) und Boost-Flamme. Andere Autos (Badewanne, Traktor, Rennpferd,
  Hai …) sind Kosmetik, reine Optik (`docs/kosmetik.md`, „Autos fürs Kartrennen“).
- Fahren ist client-autoritativ wie im Flieger: Jeder rechnet sein Kart selbst (Arcade-Physik
  ohne Physik-Engine: Tempo, Lenkung, Haftung) und schickt 30-mal pro Sekunde seinen Zustand
  mit Zeitstempel. Fremde Karts werden standardmäßig vorausgerechnet (`RemoteMotion`, siehe
  „Netz-Sync“); mit „Aus“ spielt sie `StateBuffer` (`core/state_buffer.gd`) 0,12 s verzögert
  gleichmäßig zwischen zwei Zuständen ab (kein Zittern bei unregelmäßigen Paketen).
  Neben der Fahrbahn höchstens halbes Tempo; an der Begrenzung prallt man ab.
- Rempler: Wer andere rammt, schubst sie spürbar weg. Der Server rechnet aus den gemeldeten
  Zuständen (Position und Tempo als Vektor) mit der Rammphysik (`minigames/shared/ram_physics.gd`,
  siehe „Rocket Mongos“), wer wen gerammt hat, und schickt jedem Fahrer seine Tempoänderung: nach
  vorn/hinten aufs Tempo (Auffahren schiebt an, aber nie über das normale Höchsttempo; frontal bremst),
  zur Seite als Rutschen, das sich langsam abbaut, nach oben als kleiner Hüpfer. Wer im Ziel ist, fährt außer Konkurrenz. Der
  Server schreibt am Ende „Kartrennen: Rempler N“ ins Log.
- Berührung: Liegen zwei Karts aneinander, verliert jeder, dessen Kart das andere berührt, einmal 20 % Tempo (`BUMP_COST`), egal wie lange
  es dauert und wie schnell der Rechner ist. Die nächste zählt erst, wenn sie eine halbe Sekunde auseinander waren (`BUMP_APART`).
  Auseinandergeschoben wird nur zur Seite und nach hinten. Test: `tools/kart_rennablauf_test.tscn`.
- Driften: Leertaste beim Lenken ab ca. 45 km/h. Das Heck rutscht nach außen, ohne Lenken fährt
  man einen weiteren Bogen als normal (Radius ca. 20 m statt 13 m). Einlenken macht ihn eng
  (ca. 12 m), Gegenlenken weit bis geradeaus. Im Drift 5 % weniger Höchsttempo. Beim Loslassen
  nach 0,7 s gibt es 0,8 s Boost, nach 1,6 s (blaue Funken) 1,9 s Boost; wer gegenlenkt, lädt
  langsamer oder gar nicht. Boost-Felder 1,4 s. Alle Werte stehen als `DRIFT_…` oben in
  `kartrennen.gd`; was sie bewirken, misst `godot --headless --path . res://tools/kart_test.tscn`.
- Windschatten: bis 14 m hinter einem anderen Kart (schmaler Kegel in Fahrtrichtung) steigt
  das Höchsttempo um 12 %; nach 1,2 s im Windschatten gibt es 0,9 s Boost.
- Aufholbonus (Gummiband): Wer hinter dem Führenden liegt, bekommt mehr Höchsttempo und
  Beschleunigung, je nach Rückstand in Metern Fahrstrecke: unter 20 m nichts, dann sanft steigend
  bis +15 % ab 200 m (ca. 8 s). Der Führende wird nie gebremst, wer im Ziel ist, bekommt nichts.
  Der Rückstand kommt aus dem Fortschritt, den der Server an alle schickt; jeder rechnet damit sein
  eigenes Kart (`comeback_bonus` in `kartrennen.gd`, Werte `COMEBACK_…` oben, abschalten mit
  `COMEBACK_ENABLED`). Unten rechts steht „Aufholbonus +N %“. Der Server rechnet ebenso mit: Ab
  2 % Bonus zählt die laufende Runde nicht für „Schnellste Runde“ und das Rennen nicht für den
  Rekord (sonst ließe sich der Rekord mit Bonus holen). Test: `tools/kart_test.tscn`.
- Der Server bestimmt Fortschritt und Runden aus den gemeldeten Positionen (nächster
  Stützpunkt, nur in der Nähe des letzten gesucht). 3 Runden; nach dem ersten Zieleinlauf
  haben die anderen noch 30 s (Anzeige oben), insgesamt höchstens 210 s. Danach zählt kein
  Zieleinlauf mehr.
- **Startampel** (`startampel.gd`): am Tor über der Linie und groß oben im Bild. Im Countdown des Frameworks geht je Sekunde ein rotes
  Licht an (mit Ton), mit `start()` werden alle grün, im selben Bild, das das Gas freigibt. Reine Anzeige: Vorher rollt kein Kart,
  einen Startboost gibt es nicht, und die Rennzeit beginnt wie immer mit `start()`.
- **Im Ziel:** 2,5 s nach der eigenen Zieldurchfahrt folgt die Kamera dem Führenden der noch Fahrenden, mit Q/E (`spectate_prev/next`)
  einem anderen. Von selbst wechselt sie erst, wenn ein anderer 12 m vorn liegt. Zuschauer sehen dasselbe von Anfang an.
- **Schlussbild** (`finish_after` und `shared/finale.gd`, 4 s): Alle stehen hinter der Ziellinie, der Sieger oder das Siegerteam vorn
  (`siegerplatz.gd`), dazu die Siegerzeit. 210 s + 4 s passen in `max_duration` (250 s).
- Test für Ampel, Zuschauen, Schlussbild und Bots: `godot --headless --path . res://tools/kart_rennablauf_test.tscn`.
- Schnellste Runde: Der Server misst jede Runde von Ziellinie zu Ziellinie (`lap_timer.gd`). Es
  zählt nur, wer alle acht Abschnitte der Reihe nach und innerhalb der Begrenzung durchfährt. Die
  erste Runde beginnt an der Linie, nicht am Startplatz. Eigene Zeiten und der Rundenrekord stehen
  oben, die Bestenliste im Ladescreen und im Ergebnis (siehe „Rekorde“).
- Mausrad gedrückt halten: Kamera schaut nach hinten (springt sofort um).
- E: Hupe, die alle hören. Ohne Abklingzeit; jedes Hupen fängt neu an.
- Wertung: Zieleinlauf, danach nach Fortschritt. Team: Platzpunkte der Mitglieder summiert.
- HUD: Runde, Zeit, Platz, Tempo, Rangliste und Minikarte. Bots fahren der Mittellinie nach und driften je nach Stärke
  (`BOT_DRIFT_…`): leicht nie, mittel in engen Kurven bis zum kleinen Boost, schwer in allen lohnenden bis zum großen. Rundenzeiten und
  Hänger misst `tools/kartrennen_messreihe.tscn`.
- Mutation **„Verdrehte Steuerung“** (20 %, `MIXED_UP`): nur eine Runde, dafür sind Gas/Bremse und
  links/rechts vertauscht (nur beim Menschen, Bots fahren normal). Rekord und Bestenliste
  „Schnellste Runde“ zählen dann nicht. Test: Server mit `--minigame kartrennen --mutation verdreht`.

## Bodenlava

- Ziel: im Vulkankrater (`minigames/bodenlava/`) vor der steigenden Lava davonklettern. Wer sie berührt, ist raus; wer als Letzter klettert,
  gewinnt. **Einen Gipfel gibt es nicht:** Der Krater hat 150 Ebenen (158 m); selbst ein Bot ganz ohne Bedenkzeit kommt in 100 s höchstens auf 125 m.
- **Krater** (`krater_plan.gd`, reine Rechnung): Er folgt aus `GameManager.round_seed`, ist also in jeder Runde anders und überall gleich.
  Von jedem Block erreicht man mindestens einen der nächsten Ebene, bei rund drei von vieren gibt es einen zweiten Weg. Bis Ebene 55 wird es schwerer:
  Lücken von höchstens 2,0 auf 2,8 m (der Sprung trägt aus dem Lauf 3,5 m, auch auf den höchsten Block), Blöcke rund ein Fünftel kleiner, bewegte und
  bröckelnde von 10 auf gut 30 %. Gebaut wird laufend: Blöcke entstehen bis 20 m über dem Höchsten, verschluckte verschwinden.
- **Startplätze** (`start_places` im Bauplan): gleichmäßig im Kreis auf dem Kraterboden, möglichst 9 m von der Mitte und nie unter einem Block der
  Ebenen 1 und 2. Ist eine Richtung von 5 bis 15 m ganz zugebaut, rückt der Spieler auf den nächsten freien Platz daneben.
- **Lava** (`lavafluss.gd`, rechnet nur der Server, fünfmal je Sekunde gemeldet): 12 s Vorsprung, dann folgt sie dem Feld: anfangs seiner Mitte, bis 60 s immer mehr dem Höchsten. Mindesttempo 0,2 bis 0,5 m/s,
  Höchsttempo 0,35 bis 0,95 m/s (ab 60 s); ein mittlerer Bot klettert mit etwa 0,9 m/s. Klettert das ganze Feld langsam, bleibt auch die Lava langsam.
- **Kein Block trägt lange:** Wer 3 s auf demselben festen Block bleibt (auch hüpfend), bricht nach 1 s Wackeln mit Glutrissen ein. Bröckelnde brechen
  0,7 s nach dem Betreten. Nach 4 s ist der Block wieder da. Gezählt wird je Spieler, viele Eilige nacheinander schaden nicht.
- **Beeinflussen:** Schubsen wie bisher (hineinlaufen, höchstens alle 0,7 s je Opfer). **Stampfen** (`{primary}`, alle 6 s): Der Block unter einem
  bricht nach 1 s ab, und sein Brocken fliegt 0,9 s lang auf den nächsten Gegner darunter (bis 11 m). Ein roter Ring zeigt den Einschlag;
  wer dann noch darin steht, wird weggestoßen. Mitspieler im Team trifft nichts davon.
- **Geysir:** Liegt der Letzte mindestens 4,5 m hinter dem Höchsten und nah an der Lava, bricht nach 2,8 s Warnung ein Geysir auf einem Block in seiner Nähe
  aus. Wer dann darauf steht, fliegt bis zu 8,5 m nach oben auf einen festen Block, nie über den Höchsten hinaus. Pause 7 s.
- **Ausbruch** nach 80 s: Die Lava steigt nur noch mit Höchsttempo. Nach 100 s ist Schluss, dann gewinnt der Höchste (Oberseite des letzten
  Blocks, Sprünge zählen nicht; gleiche Höhe = Gleichstand). Schlussbild über `finale.gd`. Allein endet die Runde in der Lava oder nach 100 s.
  Im Team zählt das Mitglied, das am weitesten kommt.
- **Netz:** Bewegte Blöcke laufen auf jedem Rechner nach derselben Uhr ab „Los!“. Brechende Blöcke, Stampfen, Brocken, Geysir, Stöße und Ausscheiden
  schickt der Server; ein Client meldet nur Stupser und Stampfen. Den Geysirflug führt die eigene Figur aus.
- **Aussehen** (`krater.gd`, nur Bild, von Josh): unten Basalt mit Glutadern und Lavafällen (`lavafall.gdshader`), ab 14 m Kristallgrotte, ab 34 m
  begrünter Rand mit Säulenresten, ab 70 m freier Himmel. Blockarten sind in jeder Stufe gleich zu erkennen: fest = heller Rand, bewegt = blaue Runen
  und Pfeile, bröckelnd = Schollen mit Glutrissen.
- HUD: Uhr (erst Vorsprung, dann Restzeit), Köpfe aller Spieler, Stampfen mit Abklingzeit, Höhenmesser links (`lava_hud.gd`) mit Stufen, Lava, allen
  Spielern und dem eigenen Abstand zur Lava; sein Ausschnitt wandert mit der Lava. Unten steht, was gerade am dringendsten ist.
- **Bots** (`kletter_bot.gd`): siehe [bots.md](bots.md). Messreihe ohne Netz: `tools/bodenlava_messreihe.tscn`, Test: `tools/bodenlava_test.tscn`,
  Prüfbilder: `tools/schau/bodenlava.gd`.
- **Gemessen** (je 6 Bot-Runden, 25.12.2026), mittlere Dauer bei 1 / 2 / 4 / 8 / 12 Spielern: mittlere Bots 88 / 57 / 91 / 99 / 100 s, langsamere
  (0,7–1,7 s Bedenkzeit je Block) 94 / 63 / 83 / 84 / 85 s. Vorsprung des Höchsten vor der Lava im Mittel 20 bzw. 9 m. Zu zweit kann ein früher
  Sturz die Runde schon nach gut 20 s beenden.

## Heiße Kartoffel

- Solo, ab 5 Spielern, im Team-Modus in Teams (`minigames/hot_potato/`). Runder Sandplatz (Radius 18 m) mit Zaun
  (unsichtbar erhöht, damit niemand hinausspringt), Lagerfeuer in der Mitte, Baumstämme,
  drei Zelte, Holzstapel, Felsgruppen und Kistenstapel.
- **Aussehen:** Erntefest in der Dämmerung (`erntefest.gd`): Kartoffeläcker, Hof mit Windmühle, Lichterketten. Die Hindernisse baut
  weiter `hot_potato.gd` (nur Kollision), `dress()` kleidet sie ein. Kartoffel in `glut.gdshader` (Risse glühen mit der Hitze),
  Glutring unter dem Träger (`spur.gdshader`), Glut am Bildrand, solange man sie selbst hat (`gefahr.gdshader`).
- Sprint mit Shift kostet Ausdauer (Leiste unten; leer → erst ab 30 % wieder sprinten).
  Der Träger ist 20 % schneller. Weitergeben ab 2 m Abstand, Zündschnur 13–21 s.
- Der Träger brennt (Flammen-Partikel) und blinkt orange (`Character.set_glow`), je heißer
  die Kartoffel, desto heller.
- Ein zufälliger Spieler bekommt eine glühende Kartoffel über den Kopf und ist 12 % schneller.
  Berührt er jemanden (1,35 m), wandert sie weiter; direkt zurückgeben ist 2 s gesperrt.
- Die Lunte (9–16 s, mit weniger Spielern kürzer) kennt nur der Server. Die Kartoffel
  glüht und blinkt mit steigender Hitze immer schneller (Hitze wird 5-mal pro Sekunde
  gesendet). Wer sie beim Platzen hält, ist raus und schaut zu (Q/E). Nach 3 s Pause gibt
  es eine neue Kartoffel, bis nur noch einer übrig ist. Wertung nach Ausscheide-Reihenfolge.
- Solange mehr als 8 mitspielen, brennt die Lunte 40 % kürzer und die Pause dauert 2 s, damit die
  Ersten nicht zu lange zuschauen.
- Bots: mit Kartoffel zum Nächsten rennen, sonst vom Träger weg (und nicht in den Zaun).
- **Im Team-Modus** nehmen nur Gegner die Kartoffel (`same_team`), und das letzte Team mit einem Spieler gewinnt. Gewertet wird, wann der Letzte
  eines Teams ausscheidet. Unter jeder Figur liegt ein Ring in der Teamfarbe, oben steht je Team, wie viele noch da sind. Eine
  neue Kartoffel bekommt weiter jeder mit gleicher Wahrscheinlichkeit. „Doppelt heiß“: Die zweite gibt es nur, solange jeder mindestens
  zwei Gegner hat, sonst fände ein Träger keinen Abnehmer. Test: `tools/team_varianten_test.tscn`.
- **Probe für Neulinge** (`minigames/shared/practice.gd`, 18 s): zwei Wellen Übungskartoffeln mit 7 s Lunte, je für die Hälfte der
  Spieler, zuerst für Neulinge, dann für alle, die noch keine hatten. Weitergeben wie sonst, ein Pfeil zeigt auf den Nächsten ohne
  Kartoffel. Am Ende verpuffen sie, niemand scheidet aus. Danach stehen alle am Startplatz, mit voller Ausdauer.

## Showdown

- Western-Duelle im K.-o.-Turnier (`minigames/showdown/`), solo, im Team-Modus Team gegen Team, 2–12 Spieler. Die
  Paarungen lost der Server; bei ungerader Zahl gibt es ein Freilos (steht in der Ansage des nächsten Duells). Ein zweites bekommt nur, wer
  keinen Mitspieler mit weniger Freilosen in der Runde hat (`minigames/shared/tournament_bye.gd`,
  Test `tools/freilos_test.tscn`). Der Turnierbaum steht rechts oben.
- Zwei stehen sich auf der Hauptstraße einer Westernstadt gegenüber (14 m), alle anderen
  sitzen auf der Holztribüne; ihre Kamera schaut von hinter der Tribüne auf das Duell.
- **Probe für Neulinge** (`minigames/shared/practice.gd`, höchstens 16 s): Vor dem ersten Duell steht jeder für sich an einer
  Schießbude (`schiessbude.gd`): 1,5 bis 3 s warten, „ZIEH!“, ziehen, den Holzcowboy treffen, gleiche Trefferzone wie im Duell. Zu
  früh gezogen gibt ein rotes Kreuz. Haben alle zweimal getroffen, geht es sofort los. Auch bei „Zu Pferd“ wird zu Fuß geübt.
- **Aussehen** (`westernstadt.gd`): Hauptstraße im Abendlicht mit 14 Holzhäusern, Kirche am einen und Bahnhof am anderen Ende, Tafelbergen,
  Steppenläufern, Geiern und Zuschauern auf den Veranden. Bei „ZIEH!“ schwingt die Kirchenglocke. In der Schusslinie steht nichts. Das Turnierblatt
  (`minigames/shared/turnier_blatt.gd`) teilt sich der Modus mit dem Ritterturnier.
- Ablauf: Ansage (3 s), „Bereit …“ für zufällig 3–10 s, dann „ZIEH!“. Erst ziehen
  (Leertaste oder Rechtsklick, 0,25 s), dann zielen und schießen (Linksklick). Wer vor
  dem Signal zieht, verliert (Fehlstart). Vor dem Ziehen ist der Blick leicht verdreht
  (für beide gleich), man muss also erst auf den Gegner zielen. Trifft 7 s lang niemand,
  wird das Duell wiederholt, höchstens fünfmal, und nur einmal, wenn keiner von beiden zieht (`_nobody_hit`):
  Dann gewinnt, wer als Einziger gezogen hat, sonst entscheidet das Los. Ab 9 Spielern geht es schneller: Ansage 2 s, Warten 3–7 s.
- Der Server prüft Schüsse als Strahl gegen die Körperbox des Gegners. Duellanten sehen
  in Ego-Sicht ihren Revolver; die anderen sehen Figuren mit Hut, Holster und Revolver.
- Wertung: wer weiter kommt, ist besser; Verlierer derselben Turnierrunde teilen sich den
  Platz. Bots reagieren nach 0,3–0,7 s und zielen mit kleinem Fehler.
- **Im Team-Modus** kein Turnier, sondern Duelle Team gegen Team (`minigames/shared/team_duels.gd`, ebenso im Ritterturnier): Aus jedem Team tritt
  reihum einer an, jedes gewonnene Duell ist ein Punkt fürs Team, die meisten Punkte gewinnen.
  - Jede Paarung von Teams kommt gleich oft dran, also hat jedes Team gleich viele Duelle, egal wie groß es ist. Bei ungleichen Teams (jede Größe
    erlaubt, auch ein Einzelner) sind die Leute des kleineren nur öfter dran. Ein Größenvorteil entsteht so nicht, deshalb ohne Messung erlaubt.
  - Zahl der Duelle: so viele, dass jeder mindestens einmal dran ist, bei zwei Teams ungerade (2 gegen 2: 3, 6 gegen 6: 7), höchstens 12. Ist bei zwei
    Teams alles entschieden und war jeder dran, ist Schluss. Teilen sich genau zwei Teams den ersten Platz, gibt es ein Stechen.
  - Wer im eigenen Duell geht, verliert es. Hat ein Team niemanden mehr, bekommen die anderen ihre Punkte kampflos.
  - Das Blatt oben zeigt die Punkte der Teams und das laufende Duell. Am Ende steht das ganze Siegerteam vorn.
- Neue Figuren-Animationen dafür: `"aim"` (Arm nach vorn) und `"draw_ready"`.
- **Mutation „Zu Pferd“ (20 %):** Beide reiten von selbst auf einem Kreis (Radius 4,8 m, 7,4 s je
  Umlauf, Richtung zufällig) einander gegenüber, mal schneller, mal langsamer, immer spiegelgleich:
  Der Gegner wandert dadurch bis zu 15° im Blickfeld hin und her, für beide gleich. Die Kamera
  schwenkt mit dem Pferd, die Maus dreht relativ dazu. Schießzeit 10 s; trifft niemand, reiten sie in
  der Wiederholung langsamer. Treffer aufs Pferd zählen nicht.
  - `ride.gd` ist die Bahn als Funktion der Serverzeit, `minigames/shared/server_clock.gd` schätzt diese auf den
    Clients. Ein Schuss nennt die Serverzeit, die der Schütze gerade sah; der Server prüft die
    Körperbox zu genau diesem Zeitpunkt (höchstens 0,6 s zurück). Der Ping ändert also nichts am
    Zielen. Wer zuerst trifft, entscheidet wie zu Fuß die Ankunft beim Server.
  - `horse.gd` ist das Pferd (Quader, nur Optik). Test: `godot --headless --path . res://tools/showdown_test.tscn`.

## Seifenkistenrennen

- Bergab-Rennen ohne Motor (`minigames/seifenkiste/`), solo oder Team, 1–12 Spieler.
  Strecken (`track.gd`, `LAYOUTS`): offene Catmull-Rom-Kurven, je ca. 1,1 km, Gefälle um 12–13 %
  (Start steil, am Ende Auslauf bergauf), in einem Tal (Gelände-Höhenfeld aus Code), 5–7
  Sprungschanzen über die volle Breite. Feste Daten, also überall gleich.
  - **Heuwiese** (die erste Strecke): Gras, Strohballen als Bande, Nadelbäume.
  - **Schneehang**: Schnee, Schneeblöcke als Bande, Schneemänner und Eisblöcke als Hindernisse,
    verschneite Tannen, Schneefall um die Kamera, kühler Himmel.
  - **Waldweg**: dichter Mischwald bis an die Strecke, Baumstämme als Bande, Baumstümpfe und
    Felsbrocken.
  - **Wüstencanyon**: Sand, Sandsteinquader als Bande, Kakteen und Felsbrocken, hohe Canyonhänge
    und Tafelberge.
  Welche drankommt, folgt aus `GameManager.round_seed` (`Track.pick`): Der Server würfelt die
  Saat und schickt sie mit dem Rundenzustand an alle, also fährt jeder dieselbe Strecke.
  Zum Testen: `--course 0..3`. Optik je Thema in `THEMES` (Farben, Hindernisnamen, Himmel,
  Nebel, Hanghöhe); Neue Strecke = Eintrag in `LAYOUTS` (Stützpunkte, die ersten ~70 m gerade).
- **Aussehen:** `renn_kulisse.gd` stellt Zuschauer, Wimpel und Kurventafeln an die Bande, vier Bögen über die Strecke (nie im Sprungbereich einer Schanze),
  Tribünen ans Ziel und je Thema sechs Schauplätze daneben (Bauernhof, Skidorf, Baumhäuser, Goldgräberstadt). Nur Bild, alles außerhalb der Bande,
  weit Entferntes wird ausgeblendet. Karosserien (`kisten_look.gd`): Holzkiste, Badewanne, Rennfass, Schuh, der Reihe nach verteilt.
- **Niemand fällt heraus:** `Track.clamp_to_track` hält jede Kiste seitlich in der Bande und
  längs zwischen den Querbanden an Anfang und Ende (auch rückwärts, in der Luft, bei jedem
  Tempo); eine Kiste weit neben der Strecke oder mit kaputten Werten (NaN) kommt sofort an die
  nächste Stelle der Strecke zurück. Test: `godot --headless --path . res://tools/seifenkiste_strecken_test.tscn`
  (Geometrie aller Strecken, Auswahl aus der Saat, wilde Fahrten, Bot bis ans Ende, Versatz).
- **Gelände:** Der Oberflächen-Shader zeigt nur Vorderseiten, die Dreiecke müssen also nach oben zeigen,
  sonst ist der Boden durchsichtig. Neben der Bande bleibt es `SHOULDER` Meter flach, damit die Hänge nicht
  durch den Fahrbahnrand stoßen. Beides prüft derselbe Test auf allen Strecken.
- Hindernisse (`_place_obstacles`, feste Saat je Strecke, alle 26–40 m, nicht nahe Start, Ziel
  und Schanzen): einzelne Strohballen, Zweiergruppen mit Lücke in der Mitte, Strohballen-Wand
  mit einer Lücke, Reifen-Schikanen, Schlammpfützen (bremsen stark, rutschig) und
  Boost-Pfeile (+7 m/s). Auf den anderen Strecken sehen sie passend aus (Schneemann, Baumstumpf,
  Kaktus …), wirken aber gleich. Der Tastenhinweis warnt vor denen der Strecke (`THEMES`, `avoid`).
- **Rempler:** Berühren sich zwei Kisten, verliert jede einmal 10 % Tempo (`BUMP_COST`), egal wie lange sie aneinander kleben und wie schnell
  der Rechner ist. Die nächste Berührung zählt erst, wenn sie eine halbe Sekunde auseinander waren (`BUMP_APART`).
  Auseinandergeschoben wird nur zur Seite und nach hinten: Von hinten angestoßen kommt man nicht schneller voran, sonst wären Zeiten im Pulk leichter.
- Start: 3 s anschieben – jeder Druck auf die Leertaste gibt mehr Starttempo.
- Fahren (client-autoritativ wie im Kartrennen): Tempo aus Hangabtrieb minus Luft- und
  Rollwiderstand. W duckt (45 % weniger Luftwiderstand, Lenkung träger), S bremst, neben der
  Fahrspur (weiße Linie) bremst der Randstreifen. An der Bande schleift man entlang (wenig
  Tempoverlust); nur harte Einschläge kosten mehr. Schanzen: Abheben fest an der Kante
  (Streckenposition, nicht Höhensprung), Aufwärtstempo = 20 % des Tempos.
- Unter etwa 10 m/s beschleunigt das Gefälle 30 % stärker (`LOW_SPEED_BOOST`), bis 18 m/s läuft
  das aus. Mausrad gedrückt halten: nach hinten schauen.
- Kiste (`soapbox.gd`): Holzkiste mit Speichenrädern, bemalter Nase in Spielerfarbe und
  Fähnchen; Figur sitzt drin und beugt sich beim Ducken über das Lenkseil, auch bei den Mitspielern (letztes Feld des
  Zustands, ein `bool`, 8 Bytes je Paket). HUD: Platz, Tempo, Rangliste und Höhenprofil mit allen Kisten.
- Wertung: Zieleinlauf, danach Fortschritt; nach dem ersten Zieleinlauf noch 20 s,
  höchstens 180 s. Danach das Schlussbild wie im Kartrennen, im Auslauf hinter dem Ziel (4 s, `max_duration` 230 s). Bots wählen die freie Spur mit dem geringsten Lenkaufwand und ducken
  auf freier Strecke. Ist keine Spur ganz frei, zählt das nächste Hindernis am meisten; wer davor hängt, lenkt quer zur freien Spur.
- Tests: `tools/seifenkiste_rennen_test.tscn` (Rempler, Ducken, Hindernistext, Schlussbild, Bots vor Hindernissen); Rennzeiten mit Bots misst
  `tools/seifenkiste_messreihe.tscn`.
- **Führung für Neulinge:** Am Start steht die Taste zum Anschieben groß im Bild und geht im schnellen Takt auf und ab (`anschieb_taste.gd`), bis die Kiste rollt.
  Wer mindestens sechsmal gedrückt hat, sieht sie nie wieder.
- **Controller:** A anschieben, linker Stick lenkt, RT ducken, LT bremsen, RB zurückschauen.

## Kritzel-Raten

- Einer zeichnet, alle anderen raten im Chat (`minigames/kritzel_raten/`). Ab 4 Spielern, höchstens 5
  Durchgänge; niemand zeichnet zweimal, im Team zeichnet jedes Team höchstens einmal.
- Team-Modus nur mit 2er-Teams: `team_size = 2` in der `info.tres` (neues Feld in
  `MinigameInfo`; `GameManager` lässt dann nur passende Aufteilungen zu).
- Wörter: `assets/woerter/kritzel_raten.txt` (ein Nomen pro Zeile, 324 Stück, beliebig
  erweiterbar; beim Export über den `include_filter` dabei). Kein Wort kommt in einer Runde doppelt.
- Rater sehen das Wort als Unterstriche (mit Buchstabenzahl). Nach 30/50/65/80 % der Zeit
  (60 s) deckt der Server je einen Buchstaben auf, höchstens die Hälfte. Nur der Zeichner
  bekommt das Wort (`rpc_id`).
- **Controller:** Der Zeichner führt mit dem linken Stick einen eigenen Zeiger (`_move_pen`), RT oder A gehalten malt, LB/RB wechselt
  die Farbe, Steuerkreuz hoch/runter die Größe, Y nimmt den Radierer, X 0,6 s gehalten löscht alles. Rater bekommen die Bildschirmtastatur
  (`shared/pad_typing.gd`) neben die Leinwand; der Kasten mit dem Chat wird dafür kürzer.
- **Sprache:** Wörter in der Serversprache; auf Englisch 433 eigene in `locale/en/content/kritzel_raten.json`. Auch die Bots raten daraus.
- Raten: Groß-/Kleinschreibung, Leerzeichen und (auf Deutsch) ä/ae, ö/oe, ü/ue, ß/ss sind egal. Der erste
  richtige Rater beendet den Durchgang: +3 für ihn, +1 für den Zeichner. Falsche Versuche
  sieht jeder im Chat. Enthält ein Versuch das Wort („Eiszapfen“ bei „Eis“), erfährt es nur der Rater: „Knapp, das Wort
  steckt darin!“. `max_duration` 345 s: fünf Durchgänge zu 60 + 5 s, dazu 3 s Siegerbild.
- Zeichnen: 12 Farben, 4 Stiftgrößen, Radierer, „Alles löschen“. Die Striche gehen gebündelt
  (alle 0,05 s) zuverlässig und in fester Reihenfolge über den Server an alle; ein ruhender
  Stift schickt nichts. Gemalt wird in ein `SubViewport` mit
  `CLEAR_MODE_ONCE` (danach stellt Godot auf „nie“): Pro Frame kommen nur neue Striche dazu. Von Anfang an `NEVER` ließ
  die Fläche mit OpenGL leer.
- **Aussehen:** Maleratelier (`atelier.gd`), Staffelei-Rahmen genau um die Zeichenfläche, das Wort als Kacheln, die beim
  Aufdecken umklappen (`wort_kacheln.gd`). Wer errät, bekommt Farbkleckse.
- Unter der Leinwand steht die Figurenreihe; der Zeichner steht etwas vorne, wer errät
  (und der Zeichner) jubelt.
- Nach Enter bleibt das Ratefeld zum Weitertippen bereit, bis der Durchgang endet. Test:
  `godot --headless --path . res://tools/kritzel_chat_test.tscn`.
- Bots kritzeln Schleifen bzw. raten Wörter, die zu Länge und aufgedeckten Buchstaben passen.

## Spelling Bee

- **Probe für Neulinge** (`minigames/shared/practice.gd`, rund 13 s): ein Probewort der ersten Stufe, auf Deutsch immer mit großem Anfang.
  Alle tippen gleichzeitig und haben 4 s mehr Zeit. Wer es klein schreibt, erfährt, dass Groß und klein zählt. Für die Regeln
  (`rules.gd`) gibt es das Probewort nicht. Bei „Schwäbisch“ und „Zeichensalat“ kommt es aus deren Vorrat.
- **Aussehen:** Bühne in einem Bienenstock (`bienenstock.gd`), Wabenwand in `waben.gdshader`. Bei einem richtigen Wort schwärmen
  die Bienen aus, bei einem falschen stocken sie. Das getippte Wort steht absichtlich nicht in der Titelschrift: Darin
  sehen große und kleine Buchstaben gleich aus.
- Die Spieler stehen auf einer Bühne und sind nacheinander dran (`minigames/spelling_bee/`), nur
  solo, 1–12 Spieler. Das Wort wird **vorgelesen** (nicht angezeigt) und
  muss danach eingetippt werden (3 s + 0,4 s je Buchstabe). Falsch oder zu langsam = raus. Bei deutscher Serversprache zählt
  Groß- und Kleinschreibung („Hund“ richtig, „hund“ falsch; Idee aus dem Discord), ebenso Umlaute
  und ß; nur ein großes ẞ gilt als ß. In anderen Serversprachen ist Groß/klein egal, Regeln und Ladetipp sagen das dazu. Die Ansage sagt das, und wer nur an Groß/klein scheitert,
  bekommt das als Hinweis. Was bei Zeitablauf dasteht, gilt auch ohne Enter.
- Kurze Wörter: Wird vorgelesen (Sprachdatei da, nicht Schwäbisch/Zeichensalat), zieht `WordList.pick(level, MIN_SPOKEN_LENGTH)`
  nur Wörter mit mindestens 4 Buchstaben (die Stimme spricht kürzere schlecht aus). Die Liste bleibt unverändert;
  nur Stufe 1 hat 37 kurze Wörter, jede Stufe behält >200. Wäre eine Stufe leer, zählen wieder alle.
- Sprachausgabe: Alle Wörter liegen als Ogg-Clips in **einer** Datei, `assets/woerter/spelling_bee.bin`
  (zlib-gepackt, rund 17 MB, künstliche Stimme M1 von Supertonic 3; Aufbau und Laden in
  `minigames/spelling_bee/word_audio.gd`). Jeder Rechner spielt die Clips selbst ab, so hören auch
  Clients das Wort, ohne dass eine Systemstimme (Godot-TTS) nötig wäre: Die fehlt unter Linux oft
  und klingt überall anders. Wer dran ist, kann das Wort mit der **Leertaste** oder dem Knopf
  „Nochmal hören“ erneut abspielen (Wörter haben kein Leerzeichen, die Taste ist also frei). Server
  und Clients lesen die Länge aus demselben Clip, die Tippzeit beginnt nach dem Vorlesen + 0,4 s.
  Fehlt zu einem Wort der Clip (Datei nicht neu erzeugt), wird es wie früher kurz angezeigt.
  Nach dem Ändern von `spelling_bee.txt` die Datei neu erzeugen (bleibt für alte Wörter gleich):
  `python3 -m venv V && V/bin/pip install supertonic soundfile`, Stimme laden (Adresse im Skriptkopf), dann
  `V/bin/python tools/spelling_bee_sprache.py --stimme PFAD/supertonic-3`; `--pruefen` prüft ohne Stimme,
  dass Liste und Datei zusammenpassen. Klingt ein Wort undeutlich: in `tools/spelling_bee_aussprache.json`
  eine andere Saat, ein anderes Tempo oder eine andere Schreibweise für die Stimme eintragen, dann
  `--wieder WORT`. Andere Fassungen (`--fassung`) mit ihren Lizenzen stehen im Skript.
- Lizenz der Stimme: Supertonic 3, BigScience Open RAIL-M. Der Hersteller beansprucht keine Rechte an der
  Ausgabe, verlangt aber den klaren Hinweis, dass sie künstlich erzeugt ist. Er steht in den Credits
  (Einstellungen → „Credits …“, `core/credits.gd`) und darf nicht entfallen, solange die Stimme im Spiel ist.
- **Sprache:** Wörter und Aufnahmen gehören zur Serversprache, die Hinweise liest jeder in seiner. Englisch: 1200 Wörter in
  `locale/en/content/spelling_bee.json`, dieselbe Stimme in `spelling_bee.bin` daneben. Neu erzeugen und prüfen wie oben mit
  `--sprache en`, Schreibweisen für die Stimme in `tools/spelling_bee_aussprache_en.json`. Die Mutation „Schwäbisch“ gibt es nur auf
  Deutsch, „Zeichensalat“ überall mit denselben Zeichen. Tests: `spelling_bee_englisch_test.tscn`, übers Netz `tools/spelling_bee_lauf.sh`.
- Alle sehen mit, was der Spieler tippt. Für Tastaturen ohne Umlaute gibt es (bei deutschen Wörtern) Knöpfe für ä, ö, ü,
  ß, Ä, Ö und Ü.
- Sechs Stufen, jede Runde wird schwieriger; die schwierigste läuft dreimal, dann gewinnen alle,
  die noch leben. Bis 4 Spieler kommen alle Stufen dran, ab 5 fehlt Stufe 2, ab 7 geht es über
  die Stufen 2 und 4 gleich zur schwierigsten (sonst wird es zäh). Solange mehr als 8 dabei sind,
  tippen immer zwei zusammen dasselbe Wort, jeder für sich; die anderen sehen beide.
- Eine Runde wird immer zu Ende gespielt. Fliegen dabei alle Verbliebenen raus, teilen sie sich
  den Sieg. Wer später rausfliegt, ist besser; dieselbe Runde = derselbe Platz.
- Der Server prüft Wort, Reihenfolge und Zeit. Es gibt absichtlich kein Eingabefeld, nur
  einzelne Tasten: So lässt sich nichts einfügen (Strg+V).
- Antworten, die mehr als 0,3 s (`EARLY`) vor dem Ende des Vorlesens ankommen, verwirft der Server. Hängt er selbst, geht sein
  Zähler nach (Godot verwirft je Bild alles über 0,13 s), deshalb gilt dafür auch die Wanduhr seit Beginn des Zugs.
- Wörter: `assets/woerter/spelling_bee.txt`, je Zeile eines unter `[Stufe]`. Neue einfach dazuschreiben
  (Anleitung oben in der Datei), dann `python3 tools/spelling_bee_pruefen.py`.
- Testbots machen bei 20 % der Wörter Fehler, einstellbar mit `--bot-fehler N` (Prozent). Tests:
  `godot --headless --path . --script tools/spelling_bee_test.gd` (Regeln, Wörter) und
  `godot --headless --path . res://tools/spelling_bee_szene_test.tscn` (Tippen, ganze Runden).
- Zeiten und Regeln stehen in `rules.gd`.
- **Mutation „Alle gleichzeitig“ (20 %, ab 2 Spielern):** Alle Lebenden tippen zugleich dasselbe
  Wort. Falsch oder nicht rechtzeitig = raus. Haben es alle richtig, fliegt der raus, dessen
  Antwort als letzte beim Server ankam. Trennen die beiden Letzten höchstens 0,02 s, fliegt niemand.
  - Wer bei Zeitablauf richtig dasteht, aber Enter vergessen hat, kommt nach allen mit Enter.
    Sind das mehrere, fliegt, wer das Wort zuletzt fertig dastehen hatte (bis 0,12 s: niemand).
  - Was andere tippen, sieht nur, wer raus ist oder zuschaut; sonst steht nur „fertig“ über den Köpfen.
  - Es kommen immer alle sechs Stufen dran, weil eine Runde mit vielen Spielern nicht länger dauert.
- **Mutation „Schwäbisch“ (20 %):** Die Wörter kommen aus `assets/woerter/schwaebisch.txt`
  (Zeilen `Wort = Bedeutung`, Stufen nach Länge, rund 200 Wörter; prüfen mit
  `python3 tools/spelling_bee_pruefen.py --schwaebisch`). Weil Schwäbisch keine feste Schreibung hat
  und die Stimme Hochdeutsch spricht, wird das Wort gezeigt (1 s länger als sonst), darunter klein
  die Bedeutung; danach genau so abtippen. Fehlt eine Stufe, kommt die nächstleichtere.
- **Mutation „Zeichensalat“ (15 %):** Statt Wörtern sinnlose Folgen aus Sonderzeichen
  (`Rules.SYMBOLS`, genau die 25 von Josh vorgegebenen Zeichen), vom Server ausgewürfelt. Die erste Folge hat immer 2 Zeichen, auch wenn es
  bei vielen Spielern mit Stufe 2 losgeht (`symbol_length`): bis 4 Spieler 2, 3, 5, 7, 9, 11, mit 5 oder 6 Spielern 2, 5, 7, 9, 11, ab 7 Spielern 2, 6, 10. Gezeigt statt vorgelesen (2 s länger), Tippzeit x1,6.
  Sonderzeichen gelten überall als tippbar (`is_letter`); in normalen Runden sind sie einfach falsch.
  Umlautknöpfe gibt es hier nicht, und alle Texte (Steuerung, Probe, Hinweise, Auflösung) sprechen von Zeichen statt vom Wort.
  Was jemand tippt, geht deshalb immer durch `_literal()` auf die Tafel, sonst wäre `[` der Anfang von BBCode.

## Klavier-Hero

- Noten laufen auf vier Klaviertasten zu (D, F, J, K oder die Pfeiltasten), alle spielen gleichzeitig dasselbe
  Stück (per Zufall, aus `assets/klavier/`). Solo oder im
  Team, dann zählt der Durchschnitt der Punkte im Team. Eigene Stücke: [`docs/klavier.md`](klavier.md).
- Punkte je Note: perfekt (±50 ms) 100, gut (±110 ms) 50. Ab 10 Treffern in Folge zählt alles doppelt, ab 25
  dreifach, ab 50 vierfach. Verpasst oder daneben: Die Serie ist weg (Punkte behält man).
- Die Noten kommen aus dem Original: Man tippt die Melodie im Rhythmus der Partitur, Akkorde mit zwei oder drei Tasten,
  manche gerollt (vier Tasten schnell nacheinander). Die Stücke sind zusammenhängende Originalabschnitte mit echtem Schluss.
  Die angezeigte Schwierigkeit wird aus der fertigen Karte berechnet und ist nur eine Info.
- Noten mit Schweif hält man: Wer bis auf 110 ms genau an ihrem Ende loslässt, bekommt die Punkte des
  Anschlags noch einmal. Falsch losgelassen kostet nur diese Punkte, nicht die Serie.
- Wer verpasst, hört die Melodie nicht mehr, bis er wieder trifft; die Begleitung läuft weiter.
- Eine falsche Taste klingt schief. Wer die Musik stumm gestellt hat, bekommt einen Hinweis.
- **Controller:** LT, LB, RB und RT sind die vier Tasten, für jede ein eigener Finger; mit den Daumen gehen auch Steuerkreuz links und
  runter, A und B. Jeder Druck zählt als einzelnes Ereignis wie eine Taste (`_pad_input`), die Zeitfenster sind dieselben. Ein Trigger
  schlägt ab 40 % an und ist unter 30 % losgelassen. Rechter Stick hoch/runter: Ton-Versatz. Die Namen stehen auf den Tasten.
- Testbots treffen rund 80 % der Noten.
- Rechts steht der Punktestand aller. Die Figuren stehen als Band auf Podesten (`stage.gd`): Wer trifft,
  rockt, wer verpasst, stolpert. Ab einer Serie von 25 jubelt die Figur, und alle 25 Treffer das Publikum.
- **Aussehen:** Konzertsaal (`konzertsaal.gd`) mit Samtbühne, Logen und Kronleuchtern. Die Noten kommen aus einem goldenen Bogen;
  die Pfeifen der Orgel dahinter leuchten zu den Noten des Stücks auf (`orgel.gdshader`). Saal und Goldkante der Bahn
  nehmen die Farbe der eigenen Serie an. Bahn und Noten sind unbeleuchtet (`bahn.gdshader`), die weiße Linie auf der Note ist
  genau die Anschlagzeit. **Über der Bahn liegt nichts:** Urteil und Serienrad (`klavier_hud.gd`) stehen neben den Tasten,
  Effekte sind additiv und nur an der Trefferlinie.
- Am Ende 4 s Schlussbild (`shared/finale.gd`) mit der eigenen Auswertung. Prüfbilder: `tools/modus_schau.tscn` mit den
  Lagen aus `tools/schau/klavier_hero.gd` (feste Uhr statt Musik).
- **Zeit:** Maßgeblich ist, was gerade aus dem Lautsprecher kommt (Wiedergabestelle samt
  Ausgabeverzögerung). Den Versatz von Funkkopfhörern kennt das System oft nicht: „Ton-Versatz“ in den
  Einstellungen oder im Spiel Bild auf/ab. Am Ende steht da, ob man im Schnitt zu früh oder spät ist.
- **Netzwerk:** Ob ein Anschlag trifft, rechnet der eigene Rechner sofort, der Ping ist egal. Zehnmal pro
  Sekunde gehen Anschläge und Loslassen mit ihren Zeiten an den Server. Der prüft sie (Reihenfolge, Uhrzeit,
  Anzahl, Taste) und rechnet mit demselben Code (`judge.gd`) die Punkte selbst aus; nur die zählen. Nicht
  zu erkennen ist ein Programm, das im richtigen Moment drückt.
- Der Start ist bei allen gleichzeitig: Jeder zieht die halbe Paketlaufzeit vom Vorlauf ab.
- Tests: `godot --headless --path . --script tools/klavier_test.gd`, Stücke: `tools/klavier_pruefen.py`,
  Noten auf den Tönen: `tools/klavier_takt_test.py`.
- Spielkarten der mitgelieferten Stücke: `tools/klavier_karten_neu.py` (Anleitung „Weg 4“ in `docs/klavier.md`).

## Fast Typers

- Alle tippen denselben zufälligen Text ab, ihre Figuren laufen dabei um die Wette. Wer
  zuerst fertig ist, gewinnt. Nur solo, 1 bis 12 Spieler.
- Ist der Erste fertig, läuft für die anderen ein Countdown von 30 Sekunden. Wer dann nicht fertig
  ist, wird nach Fortschritt gewertet. Wird niemand fertig, ist nach 150 Sekunden Schluss; sind alle
  fertig, sofort.
- **Aussehen:** riesiger Schreibtisch am Abend (`schreibtisch.gd`), die Bahn ist ein liniertes Blatt (`papier.gdshader`: jede
  Zeile eine Bahn, ein Strich je 10 %). Getippte Buchstaben steigen aus der leuchtenden Taste auf, Falsches in Rot.
- Tippfehler sind sofort rot. Erst nach dem Löschen (Rücktaste, mit Strg alles Falsche auf einmal)
  geht es weiter; richtig Getipptes kann man nicht versehentlich löschen. Groß- und Kleinschreibung zählt.
- Texte: `assets/woerter/fast_typers.txt`, einer pro Zeile, 140 bis 170 Zeichen. Erlaubt sind nur
  Buchstaben (auch Umlaute und ß), Leerzeichen und `. , ! ? : ; -`. Ungültige Zeilen werden übersprungen.
- **Sprache:** Text und Riesentastatur gehören zur Serversprache. Englisch: 60 eigene Texte in `locale/en/content/fast_typers.json`, QWERTY,
  Apostroph erlaubt (auch als ’ getippt). Der **Rekord** (Anschläge pro Minute) zählt je Serversprache: Deutsch wie seit jeher unter
  `fast_typers`, Englisch unter `fast_typers/en`.
- **Netzwerk:** Jede Taste wirkt beim Spieler sofort und geht an den Server. Der tippt sie selbst nach
  (`typist.gd`) und misst die Zeit. Es gibt kein Textfeld, Einfügen geht also nicht. Mehr als 18 Zeichen
  pro Sekunde (mit etwas Reserve für Netzwerk-Hänger) lehnt er ab, setzt den Spieler auf seinen letzten
  anerkannten Stand zurück und lässt ihn zwei Sekunden pausieren (`referee.gd`). Nicht zu erkennen ist ein Programm, das langsamer tippt.
- Test (auch der Texte): `godot --headless --path . res://tools/fast_typers_test.tscn`.
- Bots tippen verschieden schnell, vertun sich manchmal und bessern es aus.

- **Mutation „Schwäbisch“ (20 %):** Texte aus `assets/woerter/fast_typers_schwaebisch.txt`
  (gleiche Regeln wie die normalen Texte, geprüft im `fast_typers_test`), eigener Rekord. Nur bei deutscher Serversprache.

## Woolblock

- Alle stehen auf einer großen quadratischen Plattform aus bunten Wollblöcken (3 m je Block,
  12 x 12 bis 18 x 18 Blöcke, je nach Spielerzahl; reicht auch für 12 Spieler). Oben in der Mitte
  steht die angesagte Farbe in dieser Farbe (z. B. „HELLBLAU“ in Hellblau, mit Umriss), darunter
  der Countdown. Läuft er ab, verschwinden alle andersfarbigen Blöcke gleichzeitig; wer nicht auf
  der Farbe steht, fällt und ist raus. Dann kommt die Plattform neu verteilt zurück (die Blöcke tragen sofort), die nächste
  Farbe wird angesagt (nie zweimal dieselbe).
- **Probe für Neulinge** (`minigames/shared/practice.gd`, rund 12 s): ein Durchgang mit 7 s Countdown auf der Startplattform, ein Pfeil
  in der Farbe zeigt auf die nächste passende Fläche. Wer fällt, bekommt ein Kreuz und steht gleich wieder auf einem Block. Danach
  liegt die Plattform wie vorher, alle stehen am Startplatz, und Runde 1 beginnt.
- Countdown: 8 s in der ersten Runde, jede Runde 0,8 s kürzer, mindestens 2,5 s. In der letzten
  Sekunde zittern die Blöcke, die gleich verschwinden.
- Endphase (`ENDGAME_TILES`, `ENDGAME_JITTER` in `woolblock_rules.gd`): Ab der ersten Runde, deren
  Countdown nicht mehr kürzer wird (Runde 9), bleiben von der angesagten Farbe nur noch 12, 8, 5, 3,
  2 und zuletzt 1 Block stehen (Runde 9 bis 14), die übrigen Blöcke der Farbe bekommen die Farbe
  eines Nachbarn. Stehen bleiben die zur Mitte nächsten (mit etwas Zufall aus der Saat), damit man
  sie von überall erreicht. Oben steht „nur noch N Blöcke“, im Verlauf eine Meldung zu Beginn der
  Endphase und der letzten Runde. Ein Spiel dauert so höchstens gut 2 Minuten (Zeitlimit 240 s).
- Sieg: Der Letzte gewinnt. Wer die letzte Runde (1 Block) übersteht, gewinnt gemeinsam mit den
  anderen, die sie überstanden haben. Fallen in einer Runde alle runter, gewinnen alle, die vor
  dieser Runde noch dabei waren. Wer in derselben Runde ausscheidet, teilt den Platz. Solo,
  1 bis 12 Spieler (so viele erlaubt der Server); allein spielt man, bis man fällt oder die letzte
  Runde übersteht.
- **Im Team-Modus** gewinnt das letzte Team, aus dem noch jemand steht; stehen nur noch Spieler eines Teams, ist sofort Schluss. Gewertet wird die
  Runde, in der der Letzte eines Teams fällt. Fallen die Letzten mehrerer Teams in derselben Runde, teilen sie sich den Platz. Links oben
  steht je Team, wie viele noch stehen (`resolve_team_round`, `team_scores`). Test: `tools/team_varianten_test.tscn`.
- Verteilung (`woolblock_rules.gd`): Die Plattform besteht aus zusammenhängenden Farbflächen
  unterschiedlicher Größe. Jede der 6 Farben kommt in mindestens 2 getrennten Flächen von je
  mindestens 4 Blöcken (6 x 6 m) vor, nie als Einzelblock, und liegt in mindestens 3 der 4
  Arena-Viertel. Nachbarflächen haben nie dieselbe Farbe. Die Verteilung kommt aus einer Saat,
  die der Server mitschickt; so sieht sie überall gleich aus. Taugt der Zufall nicht, gilt eine
  feste Notverteilung.
- **Netzwerk:** Der Server sagt Runde, Farbe, Saat und Countdown an, löst das Verschwinden aus
  und zählt Stürze (Figur tiefer als 9 m unter der Plattform). Die Bewegung ist wie überall
  client-autoritativ (AvatarSync).
- Test (Verteilung, Countdown, Endphase, Siegregel, Partien nur mit den Regeln für 1 bis 12 Spieler):
  `godot --headless --path . --script tools/woolblock_test.gd`. Szene (Blöcke tragen sofort, Weggang während der
  Stürze): `tools/woolblock_szene_test.tscn`.
- Bots laufen nach der Ansage zum nächsten Block der Farbe, bevorzugt mitten in einer Fläche, in
  der Endphase bevorzugt auf einen, auf dem noch niemand steht.

- **Aussehen:** riesiges Nähzimmer (`naehzimmer.gd`) mit Wollknäueln, Stricknadeln, Garnrollen und Knöpfen. Die Blöcke sind
  gestrickt (`strick.gdshader`); die Farben müssen klar unterscheidbar bleiben, vor allem Orange und Gelb.

## Pferderennen

Kennung `pferderennen`. Glücksspiel, alle gegen alle (nur solo, 1 bis 12 Spieler, kein Rekord).

- **Controller:** Steuerkreuz wählt die Läuferin, A setzt auf sie.
- **Ablauf:** 15 Sekunden Zeit, heimlich auf eines von fünf Pferden zu tippen (Tasten 1 bis 5 oder
  Mausklick; mehrere dürfen dasselbe Pferd wählen). Der Tipp gilt sofort und endgültig; sind alle
  fertig, geht es früher weiter. Dann läuft das Rennen rund 15 Sekunden mit Führungswechseln und
  knappem Zieleinlauf (Kamera fährt mit, rechts der Zwischenstand). Danach löst eine Tafel auf, wer
  auf welches Pferd gesetzt hat.
- **Wertung:** Ein zufälliges Pferd gewinnt, die übrigen kommen in zufälliger Reihenfolge knapp
  dahinter ins Ziel. Gewertet wird nach dem Platz des eigenen Pferds im Zieleinlauf: Wer auf das
  erste Pferd gesetzt hat, steht vorn, dann wer auf das zweite gesetzt hat und so weiter (übliche
  Punkte nach Platz). Wer auf dasselbe Pferd setzt, teilt sich den Platz; Pferde ohne Tipp zählen
  nicht, die Plätze rücken auf (wie bei jedem Minispiel). Wer nicht tippt, hat kein Pferd und ist
  Letzter. Endet die Runde vor dem Rennen (Zeitlimit), teilen sich alle Platz 1. Die Tafel nennt je
  Spieler den Zielplatz seines Pferds.
- **Läuferinnen:** fünf Pferdemädchen, eigene Figuren: Kirsch Komet, Wilde Welle, Donner Dotter, Lavendel Turbo, Minze Mirakel (`race_course.gd`, `HORSES`; Aussehen in
  `race_girl.gd`, `LOOKS`). Jede hat ein Thema für Jacke, Rock, Schleifen, Stiefel und Ohrschmuck: Kometenpilotin, Meer,
  Gewitter, Motorsport-Werkstatt, Konditorei. Eigene Shader für harte Schatten (`cel`), Strähnen mit Glanz (`haar`), gemaltes
  Gesicht (`gesicht`) und Faltenrock, den die Beine anheben (`rock`). Kulisse in `race_scenery.gd`. Prüfbilder: `tools/renn_schau.tscn`.
- **Netzwerk:** Der Server sammelt die Tipps und verrät sie erst bei der Auflösung (vorher sehen alle
  nur, *wer* schon getippt hat, nicht *worauf*). Er würfelt Sieger und Saat des Rennens und schickt
  nur diese zwei Zahlen; `race_course.gd` baut daraus auf jedem Rechner denselben Lauf. Wer zu spät
  tippt, wird abgewiesen.
- **Tests:** `godot --headless --path . res://tools/pferderennen_test.tscn` (Verlauf, Wahl, mehrere
  Sieger, Wertung nach Zieleinlauf, Dauer, Auflösung) und über das Netz `tools/pferderennen_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.
  Bots tippen nach einer kleinen Weile zufällig.

## Ritterturnier

Kennung `ritterturnier`. Lanzenstechen im K.-o.-Turnier wie beim Showdown (solo, im Team-Modus Team gegen Team, 2 bis 12
Spieler, kein Rekord). Paarungen lost der Server, bei ungerader Zahl gibt es ein Freilos (nie zweimal
an denselben, solange ein anderer noch keins hatte; steht in der Ansage des nächsten Duells); der
Turnierbaum steht links oben, der Punktestand des Duells oben in der Mitte.

- **Controller:** RT oder A senkt die Lanze.
- **Hilfen im Spiel** (`minigames/shared/game_help.gd`, siehe `docs/framework.md`, „Hilfen im Spiel“): Startmeldung „Senk die Lanze, wenn der Zeiger in der blauen Mitte steht!“ samt Hinweis aufs K.-o. Kennt ein Teilnehmer das Turnier noch nicht (sein Rechner meldet das in `setup()`), gibt es vor dem ersten Duell einen **Probe-Ritt** für alle (`PRACTICE_TIME` = 10 s): Jeder sieht den eigenen Zeiger, {primary}/{jump} zeigt „Volltreffer“, „Treffer“ … Das zählt nicht, die Turnierregeln bleiben gleich. Dazu Erklärungen beim eigenen ersten Duell, beim ersten Abwurf und beim Ausscheiden.
- **Aussehen** (`burgfest.gd`): Burgfest im späten Nachmittagslicht mit Burg, Dorf, Zelten, Marktbuden, Königsloge und Publikum an der ganzen
  Bahn; Fahnen wehen über `banner.gdshader`. Die Hufe wirbeln Staub auf, die Pferde tragen Turnierdecken in Spielerfarbe. Anzeigen
  (`ritter_hud.gd`): Zielleiste, Schilde mit Punktestand und Turnierblatt mit dem laufenden Duell.
- **Ablauf:** Zwei Ritter reiten auf einer Sandbahn mit Planke in der Mitte aufeinander zu (links an
  links vorbei), alle anderen sitzen auf der Tribüne. Ansage 3 s (ab 9 Spielern 2 s), dann trabt
  das Pferd an und ist nach 2,5 s in der Mitte. Während des Anritts pendelt unten ein Zeiger über
  das Schild des Gegners (Dreieckswelle, überall gleich schnell, für jeden Ritter mit eigener
  Phase). Mit `primary` oder `jump` senkt man die Lanze: Damit steht der Wert fest.
- **Wertung eines Ritts:** Mitte (|Zeiger| ≤ 0,12) Volltreffer 3, ≤ 0,35 Treffer 2, ≤ 0,6
  Streifschuss 1, sonst daneben 0 (auf der Leiste: Volltreffer hellblau, Treffer grün, Streifschuss
  gelb, daneben rot); wer die Lanze nicht senkt, bekommt 0. Die drei Treffer-Zonen werden mit jedem
  Ritt des Turniers um 8 % der Grundbreite schmaler (`Rules.zone_scale`, höchstens auf die Hälfte);
  der Server schickt die Breite mit jedem Ritt mit. Ein Volltreffer wirft den
  Gegner vom Pferd und gewinnt sofort, außer der trifft ebenfalls voll. Sonst gewinnt nach drei
  Ritten die höhere Summe. Bei Gleichstand folgen bis zu drei Stechen; danach entscheidet die
  Genauigkeit (Summe der Abweichungen), bei völligem Gleichstand das Los. Auch im letzten Ritt steht erst 1,2 s da, wer was
  getroffen hat (`HIT_SHOW`), dann der Sieger. Jeder Ritt macht den
  Zeiger schneller (0,7 → 0,85 → 1,0 … höchstens 1,3 Pendel je Sekunde).
- **Turnier:** Wer weiter kommt, ist besser; Verlierer derselben Runde teilen sich den Platz.
- **Im Team-Modus** Duelle Team gegen Team wie beim [Showdown](#showdown), jedes gewonnene ist ein Punkt. Jedes Duell beginnt mit den breitesten Zonen.
- **Netzwerk:** Bahn und Zeiger sind Funktionen der Serverzeit (`ritter_rules.gd`); der Server
  schickt je Ritt nur Startzeit, Phasen und Tempo, die Uhr gleichen die Clients wie beim Showdown
  ab (`minigames/shared/server_clock.gd`, ebenso das Pferd `horse.gd`). Beim Senken schickt der
  Client die Serverzeit, die er gerade sah; der Server rechnet den Zeiger zu dieser Zeit (höchstens
  0,5 s zurück, nie vor dem Start, nie nach dem Zusammenstoß). Keine Figuren-Synchronisation,
  daher auch kein Eintrag in `core/remote_motion.gd`.
- **Kamera:** Die beiden Ritter sehen sich von schräg hinten (Verfolgerkamera), alle anderen
  schauen von hinter der Tribüne zu.
- **Tests:** `godot --headless --path . res://tools/ritterturnier_test.tscn` (Zeiger, Bahn,
  Wertung, Zeitprüfung des Servers, Abwurf, Stechen, Abgang, Bot, ganzes Turnier) und über das
  Netz `tools/ritterturnier_lauf.sh AUSGABEORDNER [PORT [BOTS]]`. Bots senken die Lanze, wenn der
  Zeiger die Mitte kreuzt, mit kleinem Zeitfehler nach `--bot-staerke`.

## Mongo Date

- **Controller:** Steuerkreuz wählt die Antwort, A nimmt sie.
- Visual Novel mit absurden Dates: Jeder hat gleichzeitig sein eigenes Date mit einer anderen
  seltsamen Gestalt (ein Toaster, eine Taube mit Lebenskrise, ein Kaktus, der Mond, ein Leuchtturm, eine Forscherin mit Pferdeohren, ein bärtiger Philosoph, ein schwebender Roboter, der das Spiel entwickelt, ein Politiker mit Rednerpult …). Nur solo,
  1 bis 12 Spieler, jede Figur kommt pro Runde höchstens einmal vor. Inhalt immer jugendfrei: albern und ein bisschen romantisch, nie anzüglich.
- **Aussehen** (`dachterrasse.gd`, Himmel `abendhimmel.gdshader`): Dachterrasse über der Stadt im Abendrot, jeder Tisch mit Rosenbogen in Herzform.
  Je besser die Antwort, desto mehr Herzen steigen auf; im Textfeld füllen sich bis zu drei, und der gewählte Knopf färbt sich nach den Punkten.
  Die Sätze erscheinen Zeichen für Zeichen. Die Kamera steht seit 3.5.0 etwas weiter rechts, damit der eigene Kopf das Date nicht verdeckt.
- Ablauf im Gleichtakt für alle: Begrüßung (6 s), dann 6 Fragen mit je 4 Antworten (15 s zum
  Anklicken, danach 6 s Reaktion der Figur), zum Schluss ein Abschiedssatz je nach Herzen (6 s).
  Haben alle geantwortet, geht es sofort weiter. Höchstens gut 2 Minuten.
- Jede Antwort hat feste Herzen: 3 (beste), 2 (gute), 1 (mittlere), 0 (Troll-Antwort); keine
  Antwort 0. Die meisten Herzen gewinnen, Gleichstand teilt den Platz. Rechts oben stehen die
  Herzen aller.
- Figuren und Texte: `minigames/mongo_date/dates.gd` (19 Figuren mit je 7 Fragen plus einer
  Abschiedsfrage; pro Runde kommen 5 zufällige und die Abschiedsfrage). Aufbau oben in der Datei.
  Die Figuren sind Platzhalter aus einfachen Formen (`date_figure.gd`), eine Liste von Bauteilen
  pro Figur. Neue Figur: Eintrag in `DATES` ergänzen, der Test prüft Vollständigkeit, Herzen
  und Längen.
- **Figur abschalten:** Kennung in `SWITCHED_OFF` (oben in `dates.gd`) eintragen, dann wird sie nie gezogen. Gedacht für Parodien auf
  reale Personen, falls ein Shop sie nicht zulässt. `bibi` ist so eine: Satire auf Politiker-Gehabe (endlose Reden, Schautafeln,
  Ausweichen, Sitzenbleiben), bewusst ohne Krieg, Religion, Herkunft, echte Zitate oder Vorwürfe. Das gilt auch für spätere Texte.
- **Sprache:** Jeder liest sein Date in seiner eigenen Sprache, Englisch steht vollständig in `locale/en/content/mongo_date.json`. Neue oder
  geänderte Texte dort nachtragen (`tools/sprachen_inhalte.py en mongo_date --schreiben`), sonst erscheinen sie deutsch.
- Prüfbilder der Abschiedsszene: `tools/modus_schau.tscn -- --modus mongo_date --lagen sieg,niederlage,gleichstand --zeiten 2.5`.
- **Netzwerk:** Welche Figur, welche Fragen und welche Reihenfolge der Antworten jeder bekommt,
  folgt aus der Saat der Runde (`make_plan`), auf allen Rechnern gleich. Clients schicken nur die
  Nummer der angeklickten Antwort, die Herzen rechnet der Server und schickt sie mit der Auflösung.
- Kamera über der Schulter der eigenen Figur im Sessel, gegenüber das Date. Zuschauer sehen das
  Date des Führenden.
- Tests: `godot --headless --path . res://tools/mongo_date_test.tscn` (Texte, Plan, Wertung,
  Abgänge, Bildaufteilung), über das Netz `tools/mongo_date_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.
- Bots klicken nach 1,5 bis 5 s irgendeine Antwort.

## Stichfest

Kartenspiel mit Stichansage an einem runden Tisch auf einem Schiffsdeck (Kennung `stichfest`,
`minigames/stichfest/`). **Idee und erste Fassung von Nico** (GitHub: nicolasbecker2605-lab),
für Mongo Party angepasst. Farben, Zahlen, Sonderkarten, Boni und Varianten sind eigens für Mongo Party
entworfen; vom allgemeinen Prinzip der Stichspiele bleiben Ansage, Bedienpflicht und ein Trumpf. Neue Karten
bitte ebenso selbst erfinden, nichts aus vorhandenen Kartenspielen nachbauen.

- **Hilfen im Spiel:** Startmeldung, beim ersten Mal eine Karte mit Ansage, Spielregeln und Wertung; in der Ansage-Phase steht die Wertung unten („Genau getroffen: 10 + 5 je Stich · daneben: −5 je Stich · Ansage 0: ±10 je Karte“). Über der Punktliste eine Legende, die eigene Zeile wird grün bei genau erreichter Ansage, rot bei zu vielen Stichen. Töne: „du bist dran“ (pieps), eigener Stich (richtig), Rundenende (gong).
- **Anzeige-Hilfen (ändern keine Regel):** Über den Ansage-Knöpfen steht „Wie viele Stiche glaubst du in diesem Durchgang zu gewinnen?“ mit einem Satz, was ein Stich ist. Mit der Maus über einer Karte (Hand oder Tisch) erscheint sofort ihre Regel (`CardDeck.card_hint`); beim Papagei auf dem Tisch auch, als was er zählt. Die Karte, die den Stich gerade gewinnt, liegt auf einem leuchtenden Rahmen; in der eigenen Hand leuchten die erlaubten Karten, die ihn nach dem aktuellen Stand gewinnen würden („gewinnt“). Beides rechnen `CardDeck.winning_index`/`would_win` mit `evaluate`, also genau wie die Wertung des Servers. Versenkte und gefressene Karten sind abgedunkelt und tragen quer einen roten Stempel. Startmeldung und Erklärungen (`goal_width`, `note_width`) bleiben links neben der Punktetafel.
- **Aussehen:** Schiff in einer Tropenlagune (`piratendeck.gd`, Wasser `lagune.gdshader`). Die Kulisse dreht sich je Rechner so, dass der Bug
  vom eigenen Platz wegzeigt; vorher hatte der Platz gegenüber den Mast in der Kamera. Auf dem Tisch (`kartentisch.gdshader`) leuchtet
  der Rand vor dem, der dran ist, und vor jedem liegt je gewonnenem Stich eine Münze. Punktetafel `stich_tafel.gd`, Handkarten `karten_bild.gd`, Bilder der Farben und Sonderkarten `karten/*.svg` (eigene Zeichnungen);
  ab 10 Spielern liegen die Tischkarten kleiner, damit jede frei liegt.
- **Spieler:** 2 bis 12, nur solo. Alle sitzen in Sesseln um den Tisch (Sitzordnung nach ID, auf
  allen Rechnern gleich); die Kamera schaut von hinter dem eigenen Platz steil auf den Tisch,
  Zuschauer vom Platz des ersten Spielers.
- **Ablauf:** 3 bis 7 Durchgänge. Der Server würfelt die Zahl aus der Saat der Runde (`ROUND_WEIGHTS`, 1:2:3:2:1, also
  meistens 5) und legt damit den Plan der Partie fest (`make_plan`, `round_plan`); er steht als `plan` im
  Zustand. Die Hand wächst von Durchgang zu Durchgang (`HAND_RANGE`: zu zweit 3 bis 8 Karten, zu dritt 2 bis 6, zu viert 2 bis 5,
  bis 6 Spieler 1 bis 4, sonst 1 bis 3). Jeder Plan wird gedeckelt: Hand × Spieler höchstens 48 Karten
  (`MAX_DEALT`), höchstens 10 je Hand, und dauert er geschätzt länger als `PLAN_TIME` (640 s), werden alle Hände im
  selben Verhältnis kleiner. Jeder Durchgang: alle sagen gleichzeitig an, wie viele Stiche sie machen
  (12 s; die Ansagen der anderen sind erst sichtbar, wenn alle angesagt haben). Dann wird reihum
  gespielt, 15 s pro Zug; wer den Stich gewinnt, spielt den nächsten an. Den ersten Durchgang beginnt der
  erste Platz, jeden weiteren der nächste.
- **Karten** (`card_deck.gd`, 76 Stück): Krabbe (rot), Anker (blau), Palme (grün) und Muschel (violett) je 1–12, Gold
  1–10. Gold ist Trumpf. Bedienpflicht für Zahlen; Sonderkarten (`COUNTS`) gehen immer:

  | Karte | Kennung | Anzahl | Wirkung |
  |---|---|---|---|
  | Raketen-Mongo | `rocket` | 4 | schlägt jede Zahl; liegen mehrere, gewinnt der letzte, +20 je überholtem |
  | Kaiju | `kaiju` | 2 | frisst die stärkste Karte im Stich, die zweitstärkste gewinnt und bekommt +20 (mehrere fressen nur einmal) |
  | Kanone | `cannon` | 3 | versenkt die Karte direkt davor: Sie zählt und wirkt nicht mehr, auch ihr Bonus ist weg; ihre Farbe muss man weiter bedienen |
  | Heiße Kartoffel | `potato` | 5 | schwächste Karte; der Gewinner des Stichs bekommt −10 (nur einmal je Stich) |
  | Meuterei | `mutiny` | 2 | dreht die Rangfolge um: Kartoffeln vorn, dann kleine Zahlen, Raketen-Mongos hinten; gewinnt selbst nie |
  | Papagei | `parrot` | 2 | wiederholt die Karte davor (als erste Karte: Heiße Kartoffel) |

  Kaiju, Kanone und Meuterei gewinnen nur, wenn sonst nichts übrig ist (zu zweit also Kaiju und Kanone als zweite Karte).
  Bei Gleichstand gewinnt die zuerst gespielte Karte. Jeder Stich hat einen Gewinner.
- **Punkte je Durchgang** (`calculate_score`): Ansage getroffen 10 + 5 je Stich, daneben −5 je Stich Abweichung. Wer
  **0 ansagt**, bekommt bei 0 Stichen +10 je ausgeteilter Karte, sonst −10 je Karte.
  **Bonus** (`evaluate`, nur wenn die Ansage stimmt, sonst verfällt er): jede 7 im Stich +10, dazu die Boni der Tabelle oben.
  Die meisten Punkte nach allen Durchgängen gewinnen.
- **Mutationen** (je 10 %, `MUTATION_PLANS`; bei vielen Spielern werden die Hände im selben Verhältnis kleiner):

  | Mutation | Karten je Durchgang | Dreh |
  |---|---|---|
  | „Springflut“ (`springflut`) | 1, 2, 4, 8 | verdoppelt sich |
  | „Ebbe“ (`ebbe`) | 6, 5, 4, 3, 2, 1 | wird immer weniger |
  | „Drehwind“ (`drehwind`) | 4, 4, 4, 4 | Trumpf ist der Reihe nach Krabbe, Anker, Palme, Muschel; Gold ist eine gewöhnliche Farbe |
  | „Kartenberg“ (`kartenberg`) | 10, 10, 10 | wenige Durchgänge, riesige Hände |
  | „Langfinger“ (`langfinger`) | 2, 4, 2, 4, 2, 4, 2 | nach den Ansagen wandert eine zufällige Karte jeder Hand zum Nächsten in der Reihe („neu“ auf der Karte) |
- **Zeit:** 15 s pro Karte. Wer die ganze Zeit verstreichen lässt, bekommt eine Ansage bzw. Karte
  vom Server (wie ein Bot) und danach nur noch 5 s pro Zug, bis er wieder selbst spielt.
  Solange beim ersten Spiel jemand die Erklärkarte offen hat, steht die Uhr der ersten Ansage (`_rpc_reading`,
  höchstens 12 s). Bleibt nur einer übrig, ist Schluss. Lassen sich alle sehr viel Zeit, macht
  `_fitting_cards` die restlichen Durchgänge kleiner oder lässt sie weg, sodass nach spätestens 1180 s (`TIME_LIMIT`) Schluss ist, nie
  mitten im Stich (`max_duration` 1200 s).
- **Netz:** Der Server mischt mit der Saat der Runde, schickt jedem nur seine eigene Hand
  (`_rpc_hand`), prüft Ansage (Runde, Bereich, nur einmal) und Karte (dran, auf der Hand,
  Bedienpflicht) und wertet die Stiche aus. Clients schicken nur Ansage bzw. Kartenkennung; den
  Rest (Plan `plan`, Trumpf `trump`, Stich, Stiche, Punkte, wer dran ist) bekommen alle per `_rpc_state`. Abgänge: Der
  Gegangene behält seine Punkte, die übrigen spielen weiter.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/stichfest_test.tscn` (Regeln, Punkte, Pläne für 2 bis 12 Spieler, Mutationen, ganzer
  Ablauf, ungültige Eingaben, Abgänge, Zeitablauf, Bild mit 12 Spielern und mit zehn Handkarten, Leuchten gegen die
  Stichwertung an 3000 zufälligen Stichen, Tooltips in Hand und Tisch), über das Netz
  `tools/stichfest_lauf.sh AUSGABEORDNER [PORT [BOTS [MUTATION]]]`. Zahlen zum Balancieren (wie oft welche Karte
  gewinnt, Trefferquote der Bots, Vorteil je Karte): `tools/stichfest_messung.tscn`.
- Prüfbilder: `tools/modus_schau.tscn -- --modus stichfest --ohne-bot --lagen ansage,tisch,zug,stich,abrechnung …` (alle Lagen im Kopf von
  `tools/schau/stichfest.gd`). Die Menübilder sind Ausschnitte der Lagen `bild_…` (1920×1080), Lade-Clip und Vorschauvideo zeigen die Lage
  `partie` mit `--spieler 5 --saat 41 --sprung 6.1`: Der Kaiju frisst den Raketen-Mongo, und Krabbe 10 gewinnt.
- **Probe für Neulinge** (`minigames/shared/practice.gd`, höchstens 22 s): Übungsdurchgang nur auf dem eigenen Rechner (`lehrstich.gd`)
  mit einer niedrigen Karte und einem Trumpf. Die anderen haben schon gelegt: Im ersten Stich muss man bedienen und verliert, im zweiten
  sticht der Trumpf. Es ist immer genau ein Stich, Ansage 1 gibt also Punkte, 0 und 2 Abzug. Regeln und Anzeige sind die echten
  (`card_deck.gd`, derselbe Tisch). Wer neu ist, bekommt dafür keine Karte „So geht's“. Bei „Drehwind“ gilt dessen erster Trumpf.

## Leck im U-Boot

- Idee eines Mitspielers aus der Discord-Runde. Alle stecken in einem sinkenden U-Boot mit vier Räumen
  hintereinander, vom Bug zum Heck: Torpedoraum, Mannschaftsquartier, Kommandozentrale,
  Maschinenraum (je 9 x 8 m, Möbel nur an den Wänden). Zwischen zwei Räumen liegt ein kurzer Gang
  (2,4 m) mit je einer Luke an beiden Enden. Schilder an den Stirnwänden und eine Leiste unten
  zeigen, welcher Raum wo ist und wie viele Spieler gerade drinstehen.
- **Probe für Neulinge** (`minigames/shared/practice.gd`, rund 19 s): ein Probealarm mit 11 s Countdown. Die vier Räume haben genau die
  vier Stufen von trocken bis Strahl, der schlimmste läuft voll, niemand scheidet aus; Haken oder Kreuz sagen, warum. Ventile gehen
  schon. Danach stehen alle wieder am Startplatz. Wer neu ist, bekommt dafür keine Karte „So geht's“.
- **Aussehen** (`uboot_deko.gd`): genietete Platten mit Rost (`stahlplatte.gdshader`), Bullaugen mit Fischen (`bullauge.gdshader`), laufende Kolben,
  Sonarschirme, Kojen mit Wäscheleine. Jeder Raum hat eine eigene Farbe (`COLORS`) auf Boden, Schild, Pfeilen im Gang und in der Anzeige. Beim Fluten
  spritzt Wasser aus den Rohren (`flutwasser.gdshader` für die Oberfläche).
- **Anzeige** (`uboot_hud.gd`): unten ein Schnitt durchs Boot, jeder Lebende als Punkt in Spielerfarbe in seinem Raum; oben links die Köpfe.
- Jede Runde: Sirene, rot flackerndes Licht und ein Countdown (14, 12, dann 10 s, ab Runde 7 8 s). Bei null fahren alle
  Luken zu und ein Raum läuft voll, jede zweite Runde zwei, ab Runde 7 immer zwei, ab Runde 10 drei (nie alle vier); die
  Gänge laufen immer voll. Raus ist, wer in einem gefluteten Raum oder in keinem Raum steht. Danach pumpen die Lenzpumpen ab,
  die Luken gehen auf, die nächste Runde beginnt. Schubsen gibt es nicht.
- **Druck** (`uboot_druck.gd`): Der Server lost je Runde für jeden Raum 0 bis 3 aus. Beim Fluten zählt ein Raum damit 1, 2, 4
  oder 8 Lose; auch Druck 0 kann es also treffen. Keine Anzeige und kein Text nennt ihn (Wunsch von Niklas, 23.12.2026: nur mit
  den Augen zu erkennen). Man sieht ihn nur im Raum selbst: 0 trocken; 1 Tropfen und einzelne Pfützen; 2 dazu Rinnsale an den
  Seitenwänden, große Pfützen, Risse in den Platten an den Stirnwänden und Knarzen; 3 dazu Strahlen aus den aufgewölbten Platten,
  zitternde Rohre, Wasser auf dem ganzen Boden und zuckendes Licht. Jede Stufe geht auch ohne Ton. In den Luken der anderen Räume
  steht Dunst, solange man nicht drin ist. Sind die Luken zu, zeigt jeder Raum seinen Druck, und unter dem Bootsschnitt steht die
  Auflösung („Es rann“ mit Druckbalken). Die Uhren an den Seitenwänden sind nur Deko.
- **Ventil** (`uboot_ventil.gd`): Neben jeder Luke sitzt ein Handrad an einer Leitung, die mit wandernden Pfeilen in der Farbe des
  Nachbarraums durch den Gang bis dorthin führt. Die Taste „Benutzen“ 2,5 s halten schiebt 1 Druck hinüber, je Raum und Runde
  einmal: Das Wasser läuft durchs Rohr, danach gehen die Anzeichen hier langsam zurück und nehmen drüben zu. Benutzt: Sperrbalken,
  rote Lampe, „SCHON BENUTZT“. Trockener Raum: „NICHTS ZU SCHIEBEN“, aber erst direkt davor, sonst wäre das Ventil ein Messgerät.
  Wer mit im Raum steht, sieht, wer gedreht hat; nebenan zischt es nur, ohne Namen. Über 3 entweicht der Rest.
- **Balance** (1000 gewürfelte Partien je Größe, `_test_balance`): Wer auf die Anzeichen achtet wie ein Bot, gewinnt 1,4- bis 1,7-mal so
  oft wie jemand, der blind läuft. Keine Partie dauert über 270 s, dafür laufen ab Runde 7 und 10 mehr Räume voll.
- Sieg: Der Letzte gewinnt. Erwischt es alle Übrigen zugleich, gewinnen alle, die vor dieser
  Runde noch dabei waren (wie Woolblock). Wer in derselben Runde ausscheidet, teilt den Platz. Solo, im Team-Modus
  in Teams, 2 bis 12 Spieler; Zeitlimit 300 s, danach gewinnen alle Übrigen gemeinsam.
- **Im Team-Modus** hat jedes Team sein eigenes Boot. Das Boot, in dem zuletzt noch jemand im Trockenen steht, gewinnt; erwischt es alle übrigen Boote in
  derselben Runde, gewinnen sie gemeinsam. Platziert wird nach der Runde, in der es den Letzten im Boot erwischt hat.
  - Alle Boote beginnen jede Runde mit demselben Druck und bekommen dieselben Lose, auseinander laufen sie nur durch die Ventile. So
    entscheidet nicht, wer das ruhigere Boot erwischt.
  - Die Boote liegen in der Welt an derselben Stelle; jeder Rechner zeigt nur eines und blendet die anderen Besatzungen aus. Wer raus ist,
    schaut zuerst den eigenen Leuten zu, danach dem nächsten Boot.
  - Ungleiche Teams: ein Spieler Unterschied (ab 2 je Team, `team_variant_diff = 1`). Mit Bots gewinnt das kleinere Boot 44 % (3 gegen 2) bzw. 41 % (4
    gegen 3) der entschiedenen Partien (je 500 Partien). Bei größerem Unterschied spielt jeder für sich, und der Durchschnitt zählt.
- Regeln ohne Szene in `uboot_rules.gd` (Grundriss, wer wo steht, Countdown, Auslosung, Siegregel),
  Aussehen in `uboot_look.gd` (alles aus Code; das Wasser ist immer sichtbar und liegt trocken unter
  dem Boden, damit sein Shader schon beim Laden kompiliert).
- **Netzwerk:** Der Server liest die zuletzt gemeldeten Positionen (`AvatarSync.get_raw_position`), lost Druck und Räume aus,
  prüft jedes Drehen am Ventil und schickt geflutete Räume und Ausgeschiedene an alle. Den Druck schickt er nur an Spieler, die
  gerade im Raum stehen (`_send_readings`), nie an Ausgeschiedene oder Zuschauer. Die Bewegung ist wie überall
  client-autoritativ (AvatarSync).
- Test: `godot --headless --path . res://tools/uboot_flut_test.tscn` (Regeln, Balance, Level, Druck, Ventile, eine ganze
  Partie, alle zugleich raus, Verlassen, Zeitablauf, Bot). Über das echte Netz mit Bots:
  `tools/uboot_flut_lauf.sh AUSGABEORDNER [PORT [BOTS]]` (alle Rechner sehen dieselben Räume und
  dasselbe Ende).
- Bots (`uboot_bot.gd`) laufen in einen Raum, schätzen dort die Anzeichen ein (15 % liegen eine Stufe daneben, starke Bots
  seltener), wechseln ab geschätzt 2 zu 70 % einmal in einen anderen, wenn die Zeit reicht, und drehen zu 20 % am Ventil. Sie
  wissen nur, was ihr Spieler auch sieht. Überlebensquote messen: `godot --headless --path . --script tools/uboot_bot_messung.gd`
  (mittel 69 % je Runde, blind 62 %).
- Prüfbilder der Stufen und des Ventils: `tools/modus_schau.tscn` mit `--lagen druck0,druck1,druck2,druck3,ventil_drehen`.

## Mongo-Börse

Kurzes Börsenspiel nach dem Prinzip „ein Knopf, ein Graph, Farben statt Zahlen“ (Kennung
`mongo_boerse`, `minigames/mongo_boerse/`). Bis Dezember 2026 gab es fünf Aktien, Eilmeldungen und
einen Crash-Knopf; Niklas wollte es intuitiver (Inbox #3692), daher die radikale Vereinfachung.

- **Controller:** A kauft und verkauft.
- **Hilfen im Spiel:** Startmeldung „Kauf tief, verkauf hoch!“, beim ersten Mal drei Schritte
  (Farben, Knopf, Ziel), in den ersten 20 s die Zeile „Grünes Gerücht? Kaufen! Rotes? Verkaufen!“,
  beim ersten Gerücht jeder Farbe eine Erklärung. Jeder eigene Handel steht kurz unter dem eigenen
  Geld („gekauft bei 112 T“, „verkauft bei 140 T“).
- **Spieler:** 2 bis 12, nur solo. Alle stehen als Händler hinter einem langen Tresen, die Kamera
  ist fest; darüber liegt der Bildschirm (`boerse_hud.gd`): links ein großer Kursgraph über die ganze
  Runde, rechts die Gerüchte, darunter **ein** Knopf und das eigene Geld (grün im Plus, rot im
  Minus). Bedienung nur mit der Maus.
- **Aussehen:** Handelssaal bei Nacht (`boersensaal.gd`). Vor jedem Händler liegt ein Münzstapel, der mit dem Vermögen wächst;
  das Leuchtband am Tresen (`laufband.gdshader`) zeigt, wohin der Kurs gerade läuft.
- **Ablauf:** 90 s, jeder startet mit 1.000 Talern. Hat jemand die Erklärkarte vor sich (sein Rechner meldet das in `setup()`),
  öffnet die Börse erst, wenn alle Karten zu sind, spätestens nach 12 s. Es gibt **eine** Aktie (Mongo AG) mit **einem**
  Kurs, der kräftig schwankt (Start 100 T, Grenzen 10 bis 1.000 T, Grundschwankung 7 % je
  Wurzel-Sekunde, doppelt so viel wie früher, dazu die Gerüchte).
- **Ein Knopf, all in:** „KAUFEN (all in)“ steckt das ganze Geld in die Aktie, danach heißt der
  Knopf „VERKAUFEN (alles)“ und macht alle Aktien wieder zu Geld. Gekauft und verkauft wird zum
  selben Kurs, ohne Kurswirkung. Im Graphen zeigt eine gestrichelte Linie den eigenen Kaufkurs, die
  Kurslinie ist dann grün (darüber) oder rot (darunter).
- **Gerüchte:** Alle 4,5–6,5 s eines für alle, farbig: **grün** (Kurs steigt gleich um etwa 25–50 %),
  **rot** (fällt entsprechend), **gelb** (unklar: zieht 10–30 % in zufällige Richtung und lässt den
  Kurs stärker zappeln). Die Wirkung beginnt 1–2 s nach dem Gerücht und dauert 2,5–4 s. Grüne und
  rote stimmen in 85 % der Fälle, sonst passiert wenig (leicht das Gegenteil). Ein Punkt in
  Gerüchtefarbe markiert im Graphen, wann es kam. Steht der Kurs weit über oder unter 100, kommen eher
  rote bzw. grüne Gerüchte.
- **Wertung:** Geld (Bargeld + Aktien zum Schlusskurs), das meiste gewinnt. Rekord: höchstes
  Vermögen in Talern.
- **Netz:** Den Markt führt nur der Server (`market.gd`). Clients schicken nur den Klick
  (`_rpc_trade(kaufen)`, höchstens 3 pro Sekunde), der Server schickt alle 0,25 s Kurs und
  Kontostände (`_rpc_state`) und die Gerüchte an alle (`_rpc_rumor`). Der Kursverlauf folgt aus der
  Saat der Runde. Im Graphen steht jeder Kurs an der Stelle seiner Uhrzeit; geht einer im Netz verloren, wird die Linie überbrückt,
  der Graph aber nicht kürzer. Abgänge werden nicht mehr gewertet.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/mongo_boerse_test.tscn` (Marktregeln, Wirkung der
  Gerüchte je Farbe über 900 Märkte, Runde mit Knopf, Gerücht, Abgang und Wertung, Bild mit 12
  Spielern), über das Netz `tools/mongo_boerse_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.

## Brückenbauer

- Jeder baut seine eigene Brücke (Kennung `brueckenbauer`, `minigames/brueckenbauer/`), 90 s Bauzeit, festes Budget.
  Niemand kann einem anderen etwas kaputt machen. Solo, im Team-Modus in Teams, 2 bis 12 Spieler.
- **Bauen** (`bruecken_bau.gd`): Baustoff wählen (Mausrad oder Karte), dann mit `primary` von Punkt zu Punkt ziehen. Jeder
  Zug beginnt an einem Anker (gold) oder einem vorhandenen Punkt; lange Linien werden von selbst geteilt. `aim` reißt ab
  (halten und wischen), das Geld kommt voll zurück. `reload`: Probefahrt auf der eigenen Brücke, beliebig oft.
  Q/E (`spectate_prev`/`spectate_next`) wechselt den Baustoff auch. **Controller:** Die Sticks bewegen einen eigenen Zeiger, RT zieht, LT
  reißt ab, LB/RB Baustoff, Y Probefahrt.

  | Baustoff | Preis je m | höchstens | Eigenheit |
  |---|---|---|---|
  | Straße | 100 € | 3,3 m | nur darauf wird gefahren, nicht steiler als 35° |
  | Holz | 50 € | 3,45 m | günstig, knickt bei Länge |
  | Stahl | 130 € | 5,1 m | gut doppelt so stark |
  | Seil | 40 € | 9,5 m | hält nur auf Zug |

- **Statik** (`bruecken_statik.gd`): ebener Stabwerksrahmen (Verschiebungsmethode) mit Zug, Druck, Knicken und Biegung; schlaffe
  Seile fallen heraus. Rund 10 ms je Brücke, rechnet beim Bauen im Hintergrund. Danach sind die Teile nach Belastung gefärbt
  (grün, gelb, rot), und oben rechts steht, welche Fahrzeuge hinüberkämen. Das Geld steht unten links neben den Baustoffen: Oben links läge es auf den
  meisten Karten über der eigenen Figur und ihrem Namen; die Namen der Bahnen dahinter sind nur im Überblick zu sehen (`_test_nothing_hidden` prüft alle Karten in sechs Bildformaten).
- **Rampen** (`Rules.route`, `Rules.flight`): Führt die Straße nicht durch, fliegt jedes Fahrzeug an ihrem Ende geradeaus weiter und landet auf
  dem nächsten Straßenstück oder drüben; mehrere Sprünge hintereinander gehen. Führt sie durch, gibt es nie einen Sprung.
  - **Flug:** eine feste Parabel aus der Steigung des letzten Stücks (`JUMP_DROP`), für alle Fahrzeuge gleich. Auf gleicher Höhe: 1 Raster hoch auf 1,5 m
    fliegt 2,2 m, 1 auf 1 (3 m lang, 3 Raster) 3,3 m, 2 Raster auf 1,5 m 4,4 m; tiefer liegende Landungen weiter. Ohne Zufall und nur aus dem Bauplan,
    die Probefahrt zeigt also dasselbe wie die Kolonne.
  - **Landung:** Bis 20 cm unter der Kante hüpft das Rad noch hoch (`JUMP_LIP`), darunter prallt es ab. Beim Aufkommen drückt die Achse auf dem
    ersten Meter stärker (`JUMP_IMPACT` × Knick zwischen Flugbahn und Straße, auf gleicher Höhe je nach Rampe das 1,3- bis 1,7-Fache); ist der Knick größer als
    `JUMP_HARD` (flach abgesprungen: ab 1,5 m Fall auf eine ebene Straße), bricht das Straßenstück bzw. kippt das Fahrzeug am Ziel um.
  - **Keine Zusage:** Bei einer Sprungbrücke (`jump`: ein Sprung gelingt, oder das Ende zeigt nach oben über das Ziel hinaus) steht beim Bauen „Rampe: Sprung ohne
    Garantie!“, die Fahrzeuge oben rechts bleiben offen, und vor der Kolonne steht „Sprungbrücke: keine Garantie!“. Goldene Punkte zeigen nur den Absprung.
  - **Risiko und Gewinn:** kein Bonus, der Sprung spart Straße und Stützen, und das gesparte Geld zählt. Günstigste gefundene Bauten, die alle fünf
    Fahrzeuge tragen (Suche mit je fünf Startwerten), durchgehend gegen Sprung: Waldschlucht 1520 / 1150 €, Himmelsinseln 2280 / 1860 €, Geistermoor
    2240 / 1790 €, Eisbogen 2160 / 1890 €, Wasserfall 1760 / 1820 €. In Kirschgarten und Korallenriff trug keine gefundene Sprungbrücke den Panzer,
    durchgehende schon. Verschiebt man einen freien Punkt dieser Bauten um ein Raster, scheitert bei Sprungbrücken in rund der Hälfte der Fälle schon das Fahrrad,
    bei durchgehenden nie.
- **Kolonne** (`Rules.CONVOY`): Nach der Bauzeit fahren über jede Brücke gleichzeitig Fahrrad, Roller, Auto, Laster und Panzer
  (Gewicht 0,5 bis 8,5). **Versuch:** Früher fuhr kein Fahrrad mit und am Ende ein Elefant (Gewicht 13). Zurückdrehen: nur die Zeile
  `const CONVOY` in `bruecken_rules.gd` ändern (die alte steht darüber); Modell und Bild des Elefanten sind noch da, Anzeigen, Bots
  und Test richten sich nach der Zeile.
  Bricht ein Teil, wird mit dem Rest weitergerechnet, bis es hält oder das Fahrzeug abstürzt. Q/E wechselt die
  Brücke; ist die eigene hin, schaut man nach 3 s bei der besten zu, die noch steht.
- **Wertung:** erst geschaffte Fahrzeuge, dann wie weit das nächste kam, dann das gesparte Geld; nur bei gleichem Ergebnis geteilter Platz. Rekord je Karte: am
  meisten Geld übrig, wenn die ganze Kolonne drüben ist. Ohne Elefant ist das leichter, deshalb stehen diese Rekorde getrennt
  („Waldschlucht, bis Panzer“, `Rules.record_variant`).
- **16 Karten** (`Rules.MAPS`, gewürfelt mit `round_seed`, zum Testen `--map wald`): Waldschlucht (eben, Fels in der Mitte),
  Wasserfall (Ziel 4 m höher), Lavaspalte (2,5 m tiefer, zwei Basaltsäulen), Eisbogen (eben, Anker oben am Bogen: Seile!),
  Wüstencanyon (18 m breit, 3 m höher), Himmelsinseln (5 m tiefer, Inselchen und zwei Ballons), dazu:

  | Karte | Breite | Ziel | Budget | Bauaufgabe |
  |---|---|---|---|---|
  | Dschungeltal | 18 m | 3 m höher | 4600 € | aufhängen an zwei Urwaldriesen nah am Rand, der Tempelstumpf in der Mitte steht sehr tief |
  | Magmahöhle | 18 m | 1,5 m tiefer | 4600 € | nur Tropfsteine oben; über dem Geysir in der Mitte ist alles gesperrt |
  | Korallenriff | 21 m | eben | 4600 € | kaum Platz nach unten, zwei Korallenstöcke dicht unter der Straße |
  | Pilzwald | 15 m | 5 m höher | 4400 € | steiler Anstieg über zwei Pilze in Stufen |
  | Kirschgarten | 15 m | eben | 4800 € | kein Anker in der Schlucht, Durchfahrt für Boote gesperrt: von den Seiten oder von oben |
  | Geistermoor | 18 m | 1 m tiefer | 3600 € | drei ungleich hohe Pfähle, sehr wenig Geld |
  | Wolkenkratzer | 16,5 m | 4,5 m höher | 4600 € | ein Kranhaken hoch oben, unten fährt die Hochbahn (gesperrt) |
  | Zuckerland | 18 m | 4,5 m tiefer | 4600 € | links an die Zuckerstange hängen, rechts auf die Torte stützen |
  | Mondkrater | 22,5 m | 2 m höher | 6700 € | die breiteste, ein einziger Fels links der Mitte |
  | Tempelküste | 19,5 m | 3 m tiefer | 5000 € | zwei Marmorsäulen, dahinter ein weites freies Stück |

  Landschaft in `bruecken_land.gd` (Schlucht, Licht, Spuren), `bruecken_deko.gd` (Deko der ersten sechs), `bruecken_biome.gd`
  (Deko der zehn neuen) und `bruecken_anker.gd` (was dort die Anker trägt), Formen aus `bruecken_poly.gd`.
- **Gesperrte Bereiche** (`blocked` in `Rules.MAPS`, `[x0, y0, x1, y1]`): Kein Bauteil darf hindurch, am Rand entlang schon. Beim
  Bauen schraffiert, der Server prüft mit (`Rules.problem`).
- **Neue Karte:** Eintrag in `Rules.MAPS`, Aussehen in `Land.LOOKS`, Deko in `bruecken_biome.gd`, Träger der Anker in
  `bruecken_anker.gd`, dazu ein Musterplan in `tools/bruecken_plaene/`. Der Test verlangt, dass er im Budget die ganze Kolonne
  trägt und die einfachste Bot-Brücke das nicht schafft.
- **Mutation „Termiten“ (20 %):** Holz trägt nur halb so viel, Stahl kostet 40 % weniger.
- **Netzwerk:** Der Client schickt seinen ganzen Bauplan (höchstens zweimal je Sekunde), der Server übernimmt nur Erlaubtes und
  Bezahltes (`Rules.clean`). Nach der Bauzeit bekommen alle alle Baupläne und rechnen die Fahrt selbst; gewertet wird die
  Rechnung des Servers.
- **Im Team-Modus** (`team_match_variant`) baut jedes Team gemeinsam **eine** Brücke in Teamfarbe, mit einem Budget, das für jedes Team
  gleich hoch ist, egal wie viele daran bauen. Alles gilt für die Brücke des Teams: Wertung, Rekord (eigener Name „…, im Team“), Tafel, Siegtext.
  - Alle bauen gleichzeitig, jeder darf auch Teile der anderen abreißen. Die Zeiger der Mitspieler sind mit Namen und Farbe zu sehen, Gegner sehen nichts.
    Die Probefahrt läuft nur bei dem, der sie startet; was die anderen inzwischen bauen, erscheint danach.
  - Netz: Jeder schickt seine Änderungen (`_rpc_edit`, `Rules.edited`: ganz oder gar nicht), der Server antwortet dem ganzen Team mit dem
    Bauplan. Eigenes ist sofort zu sehen und verschwindet wieder, wenn das Geld schon weg war.
  - Geht jemand, bleiben seine Teile stehen, und der Rest baut weiter. Erst ein Team ohne Spieler wird nicht gewertet.
  - Ein Team aus einem Spieler baut wie solo. Mehr Hände bauen schneller, haben aber nicht mehr Geld.
- Bots bauen ein Fachwerk (`Rules.bot_plan`, drei Stufen), im Team alle am selben.
- Prüfbilder: `tools/bruecken_schau.tscn`. Kürzer testen: `--bauzeit 20`. Test: `godot --headless --path .
  res://tools/brueckenbauer_test.tscn`, über das Netz `tools/brueckenbauer_lauf.sh AUSGABEORDNER [PORT [BOTS [MUTATION [TEAMS]]]]`
  (alle Rechner kommen auf dasselbe Ergebnis), Team-Modus: `tools/team_varianten_test.tscn`. Sprungbrücke ansehen: `--karten wald --plan tools/bruecken_plaene/sprung_wald.txt`,
  misslungen mit `fehlsprung_wald.txt`.

## Pointen-Battle

Lückentexte mit der lustigsten Pointe füllen (Kennung `pointen_battle`, `minigames/pointen_battle/`).
Passt gut zu Mongo Date: albern, nie anzüglich.

- **Spieler:** 3 bis 12, nur solo. Alle stehen auf der Bühne eines Comedy-Kellers, die Kamera ist
  fest; darüber liegt die Anzeige (`pointen_hud.gd`) mit Lückentext, Eingabefeld bzw. den beiden
  Pointen und rechts dem Punktestand.
- **Aussehen** (`comedy_keller.gd`): Comedy-Keller mit Ziegelwand (`ziegel.gdshader`), Neonschildern, Klavier, Bar und Publikum. Die Pointen stehen
  in Sprechblasen; bei der Auflösung zeigen zwei Lachmeter links und rechts den Anteil der Stimmen, das Publikum lacht, bei einem Abräumer
  am lautesten. Unter der Anzeige ist nur die untere Bildhälfte zu sehen, deshalb liegt alles Wichtige tief.
- **Ablauf:** Bis 6 Spieler zwei Runden, darüber eine (sonst dauert es zu lange). Jede Runde bekommt
  jeder zwei Lückentexte („Das Schlimmste, was man beim ersten Date sagen kann: ___“) und hat 70 s
  für beide Pointen (tippen + Enter, höchstens 60 Zeichen). Was bei Zeitablauf noch ohne Enter im Feld steht, zählt auch: Die
  letzten 3 s schickt jeder seinen Stand als Entwurf (`_rpc_draft`). Runde 2 lost nur, wer noch da ist; sind es weniger als drei,
  könnte keiner abstimmen, und es ist nach Runde 1 Schluss. Jeder Lückentext geht an genau zwei
  Spieler (Ring über die gemischte Reihenfolge, also zwei verschiedene Gegner). Danach treten die
  Pointen Duell für Duell **anonym** gegeneinander an; alle anderen stimmen per Klick ab (12 s,
  vorbei, sobald alle abgestimmt haben). Erst bei der Auflösung treten die beiden Autoren ans
  Mikrofon, und man sieht, von wem was war.
- **Controller:** Unter dem Feld steht die Bildschirmtastatur (`shared/pad_typing.gd`): Steuerkreuz und A tippen, X löscht, Y ist das
  Leerzeichen, RT oder OK schickt ab. Die Pointen zum Abstimmen lassen sich erst nach 0,8 s wählen, damit der letzte Tipp-Druck nicht zählt.
- **Punkte:** 100 je Stimme, Abräumer (alle Stimmen) +100; die zweite Runde zählt doppelt. Wer
  nichts schreibt, bekommt eine Ersatzpointe vom Spiel („Ähm … Kartoffel?“), die nie Punkte bringt.
  Schreiben beide dasselbe (ohne Groß/klein und Satzzeichen am Ende), gibt es für keinen etwas. Die
  meisten Punkte gewinnen, Gleichstand teilt den Platz.
- **Mutation „Kurz und knapp“ (20 %):** Jede Pointe hat höchstens drei Wörter, der Rest wird
  abgeschnitten (auch vom Server).
- **Lückentexte:** `PROMPTS` in `rules.gd` (über 70; innerhalb eines Spiels kommt keiner
  doppelt). Neue einfach ergänzen: genau eine Lücke `___`, höchstens 110 Zeichen, jugendfrei; der
  Test prüft das.
- **Sprache:** Lückentexte, Ersatzpointen und Bot-Antworten gehören zur Serversprache, damit alle über dasselbe lachen. Englisch: 77 eigene
  Lückentexte in `locale/en/content/pointen_battle.json`. Über das Netz gehen nur Plätze in der Liste, die Sprache hält jeder Rechner beim Aufbau fest.
- **Netz:** Den Ablauf führt nur der Server. Er lost die Duelle mit der Saat der Runde aus, schickt
  jedem nur seine eigenen Lückentexte (`_rpc_prompts`), prüft Pointen (`_rpc_answer`: eigenes Duell,
  nur einmal, gesäubert) und Stimmen (`_rpc_vote`: kein Autor, nur einmal), schickt das Duell ohne
  Namen (`_rpc_duel`, je Empfänger mit „darfst abstimmen“) und dann die Auflösung mit Punkten
  (`_rpc_reveal`). Abgänge: Ihre Pointen bleiben im Duell, sie selbst werden nicht mehr gewertet.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/pointen_battle_test.tscn` (Texte, Duell-Auslosung,
  Säubern, Punkte, zwei ganze Runden mit ungültigen Eingaben, Ersatz- und gleichen Pointen, Abgang,
  Mutation, Bild mit 12 Spielern), über das Netz `tools/pointen_battle_lauf.sh AUSGABEORDNER [PORT [BOTS [SERVERSPRACHE]]]`.

## Mongo-Imbiss

Schnelles Imbiss-Spiel auf dem Marktplatz (Kennung `mongo_imbiss`, `minigames/mongo_imbiss/`), seit Dezember 2026
(Ticket #2252, Plan in [`plan-mongo-imbiss-neu.md`](plan-mongo-imbiss-neu.md)) ohne Preis, Zutaten und Werbung:
Man bedient Kunden, statt einen Preis einzustellen und zu warten.

- **Spieler:** 2 bis 12, solo oder in Teams (Teams zählen ihre Kassen zusammen, Ratten nur an Gegner).
  Jeder hat eine Bude mit gestreiftem Vordach in seiner Farbe, Budenschild (Mongo-Grill, Pommes-Palast …),
  Grill mit Rauch und Menütafel; die Figur steht hinter dem Tresen, davor eine **echte Schlange** (bis zu
  4 Kunden). Platz mit Brunnen, Wimpelketten, Fachwerkhäusern und Kirchturm (`marktplatz.gd`, nur Bild); die Kamera ist fest und rückt mit wenigen
  Buden näher heran. Bedienung mit der Maus oder am Controller mit Steuerkreuz und A (`imbiss_hud.gd`).
- **Tastatur-Kürzel** (`press_key`, stehen als Tastenkappe auf den Knöpfen, folgen der Tastenbelegung): **A/S/D** Wurst, Pommes, Limo
  (nebeneinander wie die Knöpfe), **Leertaste** Ratten verjagen, **E** Ratten schicken. Sie drücken genau diese Knöpfe, gesperrt bleibt
  gesperrt; Halten zählt einmal. T und 1 bis 8 (Emotes) und Esc bleiben frei.
- **Die Figur arbeitet** (`imbiss_arbeit.gd`, nur Bild): Bei jedem Gericht dreht sie sich zu Grill, Pommes oder Limo, greift zu und reicht es
  dem Kunden; Ratten schlägt sie weg. Bei den anderen liest das jeder Rechner aus dem Stand der Schlangen, ohne neuen Netzverkehr.
- **Ablauf:** 1 Minute. Der vorderste Kunde zeigt in einer Sprechblase, was er will (Wurst rot, Pommes gelb,
  Limo blau); unten steht dieselbe Bestellung als große Kacheln mit Haken und darunter **drei Knöpfe**.
  Jedes Gericht 2 T, Trinkgeld +3 T, solange die Geduld noch grün ist (+1 T bei gelb). Falsch geklickt: Der
  Kunde geht sauer. Geduld 8 s für den vordersten, die übrigen werden halb so schnell ungeduldig. Neue
  Kunden laufen erst 1,6 s zur Bude (so lange „Der Kunde kommt gleich …“: nicht bedienbar, keine Geduld),
  geflohene 1 s zur neuen Bude.
  Bestellungen wachsen: in den ersten 12 s ein Gericht, dann 1–2, im **Ansturm** (Sekunde 32–46, 1,6-mal so
  viele Kunden) 2–3, danach 1–3.
- **Kundenwahl** (`imbiss_rules.gd`): Neue Kunden (0,3 + 0,75 je Bude pro Sekunde) stellen sich zufällig an,
  Gewicht = freie Plätze der Schlange, nie bei Ratten; ist überall voll, gehen sie heim. Wer schneller
  bedient, hat also die kürzere Schlange und bekommt mehr Kunden.
- **Ratten:** Ein Knopf rechts unter der Rangliste schickt für 5 T ein Rudel an den **reichsten Gegner**
  (ohne Ratten, nicht geschützt), danach 10 s Wartezeit. Die Ratten rennen sichtbar 1,5 s über den Platz.
  Bei der Ankunft flieht die ganze Schlange zu anderen Buden, die Theke ist gesperrt (statt der drei Knöpfe
  ein roter „Ratten verjagen“), und jede Ratte klaut alle 0,4 s 1 T aus der Kasse für den Absender
  (höchstens 20 T je Rudel, dann ziehen sie ab). Jeder Klick vertreibt eine der drei Ratten, danach ist die
  Bude 6 s rattensicher. Warum klauen: In der Simulation (`_test_balance`) lohnte es sich nicht, dem
  Gegner nur die Kunden wegzunehmen, weil die eigene Schlange dann länger wird und weniger neue kommen.
- **Hilfen im Spiel:** Startmeldung mit Budenname bzw. Team, Schild „Deine Bude“ in
  den ersten Sekunden, Hinweiszeile die ersten 15 s. **Neulinge** bekommen keine Regelkarte: Eine Punktelinie führt vom vordersten Kunden
  zum Gericht, das ihm fehlt, bis der erste bedient ist (`mongo_imbiss_bedienen`); bei den ersten Ratten zeigt ein Pfeil auf „Ratten
  verjagen“ (`mongo_imbiss_ratten`). Erklärungen beim ersten Trinkgeld, beim ersten falschen Gericht, beim ersten
  Kunden, der geht, bei den ersten Ratten, sobald man sich Ratten leisten kann, beim Ansturm und 10 s vor
  Schluss. Rückmeldung unter der Kasse („+7 T  Trinkgeld!“, „Falsch!“, „+6 T geklaut“) und „+X T“ über der
  eigenen Bude.
- **Mutation „Rattenplage“** (20 %): Ratten kosten 3 T, und alle 8 s rennt von selbst ein Rudel zur Bude mit
  der längsten Schlange (was es klaut, ist weg).
- **Kassensturz** (`kassensturz.gd`): Nach Feierabend zählen alle Buden 2,6 s lang gleich schnell ihr Geld, wer am längsten zählt, hat also
  gewonnen und bekommt die Krone. Je Spieler stehen da Verkauf, Trinkgeld, Ratten (Beute minus Kosten und Gestohlenes) und Kasse, im Team
  darüber die Summe (`imbiss_rules.gd`, `sheet()`). Danach 3,5 s der Sieger im Bild (`finale.gd`), dann die Ergebnistafel.
- **Wertung:** Geld in der Kasse, das meiste gewinnt. Rekord: meiste Taler eines Spielers, eigene Variante
  „1 Minute“ (die alten Rekorde der 2:15-Fassung bleiben getrennt).
- **Netz:** Den Markt führt nur der Server (`imbiss_rules.gd`). Clients schicken Klicks (`_rpc_action`,
  höchstens 10 pro Sekunde, beim Bedienen mit der Kennung des Kunden, den sie gesehen haben, sonst zählt der
  Klick nicht). Der Server schickt alle 0,1 s den Stand aller Buden samt Schlangen (`_rpc_state`) und
  zuverlässig die Ereignisse (`_rpc_events`: bedient, sauer, gegangen, Ratten, geklaut). Die Kunden in der
  Welt folgen den Schlangen (`imbiss_customer.gd`, nur Bild); den Haken für das eigene Bedienen zeigt der
  Client sofort (Vorhersage bis zur Antwort). Abgänge werden nicht mehr gewertet.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/mongo_imbiss_test.tscn` (Regeln, Bilanz „schnell schlägt
  langsam, Ratten lohnen sich“, Runde mit Klicks, Mutation, Teams, Abgang und Wertung, Bild mit 12 Spielern),
  Kassensturz gegen Wertung, Tastatur gegen Maus, Arbeit der Figuren, über das Netz `tools/mongo_imbiss_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.

## Mongo-Küche

Zwei Küchen kochen um die Wette dieselben Bestellungen (Kennung `mongo_kueche`,
`minigames/mongo_kueche/`), Idee 20 der Ideenliste vom 13.12.2026.

- **Hilfen im Spiel:** Die Ansage der Küche (Laster, Eisschollen, Sahur) kommt jetzt erst beim Start und nicht mehr hinter dem Ladescreen. Startmeldung mit Team, beim ersten Mal die Kette „Zutat → schneiden/braten → Teller → Ausgabe“ als Karte, in den ersten 40 s darunter der nächste Schritt passend zur Hand (bei verbranntem Fleisch und fertigem Gericht immer). Warnung, sobald Fleisch gar ist (bevor es verbrennt), Erklärung beim ersten Servieren und Verfallen, Schild „Ausgabe ▼“, solange man ein fertiges Gericht trägt. Die Karte hat höchstens drei kurze Schritte.
- **Was man trägt und womit man was tut** (nur Darstellung, aus dem ohnehin übertragenen Stand, `kueche_rules.gd`
  `action_text`/`blocked_text`/`work_text`/`suggested`/`hand_text`): Über jeder Figur steht in Zutatfarbe, was sie trägt
  („Tomate (roh)“, „Burger fertig!“), der Gegenstand selbst ist größer. Über der Station vor einem steht die Taste mit
  dem, was sie dort tut („E: aufs Brett legen“, „Linksklick halten: schneiden“); geht dort nichts, ist die Markierung
  grau und der Grund steht da („nur Fleisch kommt auf den Herd“). Stationen der eigenen Küche, die zu dem passen, was man
  trägt, haben einen blau pulsierenden Rahmen (rohe Tomate → freie Bretter, fertiges Gericht → Ausgabe, Verbranntes →
  Müll, mit leeren Händen gares Fleisch und Ungeschnittenes). Unten im HUD dieselbe Zeile mit Farbstreifen.
- **Aussehen** (`kuechen_kulisse.gd`, nur Bild; Möbel in `kueche_look.gd`, Kollision unverändert): Laster mit Riesenburger, Markise und
  Lichterkette auf einer Landstraße (Landschaft läuft alle 48 m gleich durch), Schollen mit Dielen im Eismeer (`eiswasser.gdshader`) mit Iglus und
  Pinguinen, feste Küche als Gartenlokal mit Gästen. Gäste und Pinguine jubeln beim Servieren, dazu Konfetti an der Ausgabe.
  Bestellzettel zeigen die Zutaten als Bild (`kuechen_bon.gd`, Messer = geschnitten, Flamme = gebraten), Uhr und Punkte aus dem HudKit.
- **Kochen hören und sehen** (`kueche_fx.gd`, nur Darstellung): Wer schneidet, hackt mit Messer und Arm im Takt (0,26 s), dazu
  Ton und Schnipsel in Zutatfarbe; die eigene Figur sofort, ohne auf den Server zu warten. Fleisch brutzelt und spritzt, gar steigt
  weißer Dampf auf, verbrannt schwarzer Rauch. An der Ausgabe klingelt es zweimal. Töne nur aus der Küche, die man sieht;
  Hacken und Brutzeln rechnet `kueche_toene.gd`, Klingel und Zischen sind `lampe_ton` und `zischen`.
- **Glatte Balken:** Der Zustand sagt auch, wer wo schneidet (`working`, Anfang und Ende gehen sofort raus). Damit rechnen die
  Clients Brett und Herd zwischen den Paketen weiter (`_predict`) und gleiten zum Stand des Servers, ohne zurückzulaufen.
  Geschnitten, gar und verbrannt sagt nur der Server, so lange wartet der Balken kurz vor dem Ende.
- **Schlussbild** (`finale.gd`, 4 s): Die Sieger stehen in ihrer Küche beieinander, darunter Punkte und Gerichte. Bei
  Gleichstand zweier Teams bleibt die Kamera an der eigenen Küche, dort jubeln alle, und das Bild nennt beide Teams.
  Test: `tools/kueche_kochen_test.tscn`, Bilder: `tools/modus_schau.tscn -- --modus mongo_kueche --lagen hacken,braten,servieren,sieg,gleich`;
  Lade-Clip und Menübild kommen aus der Lage `clip` (`--spieler 8 --zuschauen --ohne-anzeigen`).
- **Pfanne in Ampelfarbe:** Platte und Pfannenrand leuchten orange (brät), grün (gar, runter damit) und rot blinkend
  (brennt gleich an, letzte Hälfte der Anbrennzeit).
- **Bestellungen** als Kärtchen mit Rand in Ampelfarbe: grün (mehr als die Hälfte der Geduld übrig), gelb (eilt), rot
  (verfällt bald, blinkt im letzten Siebtel).
- **Spieler:** 2 bis 12. Ab 4 Spielern immer zwei Teams, also zwei Küchen (`max_teams = 2`,
  `uneven_teams`: bei 5, 7, 9, 11 Spielern ist eine Küche einen Koch kleiner). Mit 2 oder 3 Spielern
  hat jeder seine eigene Küche (`supports_solo = false`, das Framework spielt dann trotzdem solo).
- **Küche:** 14 × 10 m, hinten Kisten (Tomate, Salat, Brötchen, Käse, Fleisch), drei Herde, Ablagen
  und Müll, vorne drei Schneidebretter, zwei Tellerstapel, Müll und zwei Ausgaben, in der Mitte eine
  Insel mit Ablagen. Feste Kamera schräg von vorn (W läuft in die Küche hinein), sie folgt der Figur
  ein Stück zur Seite. Die gelb leuchtende Platte zeigt die Station vor der Figur.
- **Steuerung:** `interact` (E) nimmt, legt ab, legt auf einen Teller oder nimmt mit dem Teller auf;
  `primary` (Linksklick) gedrückt halten schneidet auf dem Brett (2,4 s). Fleisch gart auf dem Herd
  von selbst (7 s) und brennt 10 s danach an (roter, zum Ende blinkender Balken). Eine fertige Zutat
  am Tellerstapel ergibt gleich einen Teller damit, das Brötchen kann man mit dem Teller in der Hand
  direkt aus der Kiste nehmen. Auf einen Teller passt nur, woraus noch ein Rezept werden kann.
  Der Müll leert auch Teller.
- **Rezepte** (`RECIPES` in `kueche_rules.gd`): Salat (Salat + Tomate, 20), Käsebrötchen (Brötchen +
  Käse, 20), Burger (Brötchen + Fleisch, 30), Käseburger (+ Käse, 40), Mongo-Burger (Brötchen,
  Fleisch, Salat, Tomate, 60). Dazu bis zu 10 Punkte Trinkgeld, je schneller desto mehr; eine
  verfallene Bestellung kostet 10. Links stehen die offenen Bestellungen mit Geduldsbalken und Ampel-Rand.
- **Bestellungen:** Ein Plan aus der Saat der Runde, für alle Küchen gleich: zwei leichte zum Start,
  dann alle 11–26 s eine (je mehr Köche in der größten Küche, desto schneller), höchstens 3 + Köche/3
  gleichzeitig offen. Die Geduld ist 45 s + 15 s je Zutat. 150 s Spielzeit. Die Bestellungen gehen nie aus:
  Hat eine Küche keine offene mehr (serviert oder verfallen, auch nach dem Ende des Plans), kommt sofort
  eine neue (`refill_recipe`, aus der Saat, jede Küche bekommt dieselbe Folge).
- **Die Küche bewegt sich** (eine von drei, die Saat der Runde entscheidet, alle Küchen gleich):
  - **Imbisslaster:** Die Küche ist die Ladefläche eines Lasters, die Straße zieht vorbei. Alle
    8–13 s eine Linkskurve, Rechtskurve oder Vollbremsung (1,5 s vorher angesagt), die jede Figur
    zur Seite schubst.
  - **Eisschollen:** Die Küche ist in der Mitte geteilt, links Kisten, rechts Herde und Ausgabe.
    Ab 12 s reißt alle 22 s ein Spalt bis 2,2 m auf (7 s offen). Wer ins Wasser fällt, verliert,
    was er trägt, und taucht nach gut einer Sekunde wieder auf.
  - **Sahur-Besuch:** Ab 8 s rennt Sahur (Holzklotz wie im Sahur-Minispiel) 11 s lang Runden um die
    Insel, abwechselnd andersherum, dann wartet er 9 s vor der Tür. Wen er erwischt, der fliegt
    weg und lässt alles fallen.
- **Wertung:** Punkte der Küche; ist eine Küche kleiner, zählen ihre Punkte × √(größte/eigene Größe)
  (3 gegen 2: × 1,22, 6 gegen 5: × 1,1, steht in der Anzeige). Nicht ganz im Verhältnis, weil ein
  Koch mehr nicht entsprechend mehr schafft (im Netzlauf mit 3 gegen 2 Bots servierten beide Küchen
  gleich viel). Mehr Punkte gewinnen, Gleichstand teilt den Platz.
- **Netz:** Der Server führt Stationen, Hände, Bestellungen und Punkte und schickt sie bei jeder
  Änderung an alle (`_rpc_state`, höchstens 10×/s, sonst 2×/s, mit seiner Uhr). Clients schicken
  nur `_rpc_use(station)` und `_rpc_work(station)`; der Server prüft Küche, Reichweite (gemeldete
  Position) und Regeln. Schollen, Laster-Ereignisse, Sahurs Weg und der Bestellplan sind reine
  Rechnung aus Saat und Uhr, auf allen Rechnern gleich. Stellt der Server die Uhr eines Clients, holen
  dessen Schollen das mit höchstens doppeltem Tempo ein (`_move_floe_clock`), sonst schleudert der Sprung
  jeden weg, der gerade abspringt. Kurven schubst jeder Rechner selbst bei
  seiner Figur, Sahurs Treffer prüft der Server.
- **Bots:** siehe `docs/bots.md`.
- Aussehen in `kueche_look.gd` (Stationen, Zutaten, Teller, Laster, Straße; alles aus Code, alle
  Materialien beim Laden). Regeln ohne Autoloads in `kueche_rules.gd`.
- Tests: `godot --headless --path . res://tools/mongo_kueche_test.tscn` (Zutaten, Stationen, Rezepte,
  Bestellplan, Schollen/Laster/Sahur, ganze Gerichte über den Server, Reichweite, Verfallen,
  ungleiche Teams, solo, Verlassen, Bot-Entscheidungen, ein Bot kocht wirklich, 12 Spieler, Hinweise: Tasten-Text
  passt zu jeder Regel, passende Stationen, Schild über der Figur, Pfanne, Bestell-Ampel, Schollen bei gestellter
  Uhr), über
  das Netz `tools/mongo_kueche_lauf.sh AUSGABEORDNER [PORT [BOTS]]` (alle sehen dasselbe Ergebnis,
  es wird serviert).
- **Probe für Neulinge** (`minigames/shared/practice.gd`, höchstens 22 s): ein Käsebrötchen, das Brötchen steht schon auf einem Teller. Ein
  Pfeil zeigt auf die nächste Station (`_practice_next`, folgt dem, was gerade wo liegt). Die Uhr steht, also bewegt sich auch die Küche
  nicht. Hände und Stationen führt nur der eigene Rechner, so kocht jeder ungestört; der Server erfährt nichts davon.

## Mongo-Taktik

Kleiner Auto-Battler mit den Helden aus der Liga der Mongos und acht eigenen (Kennung `mongo_taktik`,
`minigames/mongo_taktik/`). Man kauft Helden, stellt sie auf und schaut zu, wie sie von selbst kämpfen.

- **Spieler:** 2 bis 12, nur solo. Feste Kamera auf das **eigene Brett** aus 7 × 6 Feldern: unten die
  eigene Hälfte (3 Reihen) und die Bank (7 Plätze), oben die Hälfte des Gegners. Jeder Spieler hat
  ein eigenes Brett und steht links daneben auf einem Fleck in seiner Farbe (`HOME_SPOT`); bei jedem
  liegt das eigene Brett in der Mitte, die Bretter der anderen samt ihren Figuren links und rechts
  daneben (`BOARD_GAP`, am Bildrand angeschnitten). Als Zuschauer sieht man das Brett des ersten
  Spielers. Nach jedem Kampf jubeln oder ducken sich die Figuren.
- **Gegner im Kampf:** Der Gegner des gezeigten Kampfs tritt auf die andere Seite des eigenen Bretts
  (`RIVAL_SPOT`, hinter seine Helden, Blick zur Kamera, mit Namen und einem Fleck in seiner Farbe);
  gegen die Wilden Mongos steht dort ein grauer Mongo. Dazu „Kampf gegen NAME!“ als Meldung und im
  Titel. Beim nächsten Einkaufen gehen alle zurück an ihr Brett. Nur Anzeige: Jeder Rechner stellt
  die Figuren für seinen eigenen Kampf so auf, der Server schickt dafür nichts Neues.
- **Symbole** (`taktik_icons.gd`): Jede Einheit hat eine runde Plakette in ihrer Farbe mit einer
  eigenen weißen Form (Rekrut Helm, Säbel Schwert, Volta Blitz, Tüftler Zahnrad …), ebenso Banden,
  Fundstücke und Kraftfeld, aus Code gezeichnet (Abstandsfunktionen). Groß auf jeder Ladenkarte
  (Kartenhintergrund in der Farbe der Einheit) und über jeder Figur auf Bank und Brett, im Kampf über
  dem Lebensbalken, auch bei den Gegnern. Das Material (Billboard, durchsichtig) entsteht beim Laden
  und ist in `core/shader_warmup.gd` vorgewärmt. Der Test prüft, dass sich Formen und Farben
  deutlich unterscheiden.
- **Ablauf:** 3 Runden, jede mit **Einkaufen** (45/50/50 s, vorbei, sobald alle „Bereit“ gedrückt
  haben; bis zum Kampf lässt es sich mit „Doch nicht bereit“ zurücknehmen, dann läuft die alte Zeit weiter) und einem **Kampf** (höchstens 20 s, meist 8–17 s), danach 4 s Ergebnis samt „Held des
  Kampfs“ (meister Schaden). Die Paarungen lost der Server so, dass sich möglichst keine wiederholt;
  bei ungerader Zahl kämpft einer gegen die „Wilden Mongos“ (Computer-Mannschaft). Ist der eigene
  Kampf vorbei, zeigt der Server nach 1,6 s einen, der noch läuft (`_server_view`, `_watch`).
  Längste Partie: 145 s Einkaufen + 60 s Kampf + 12 s Ergebnis = 217 s, `max_duration` 300 s.
- **Laden:** Gold 12/11/13 je Runde (Rest bleibt), 5 Karten, „Neu würfeln“ kostet 1. Besitzt man schon
  Helden, ist mindestens eine Karte einer davon. Die Karte zeigt Bande, Preis und „2/3“ bzw. einen
  goldenen Rand mit „★★!“, wenn der Kauf drei gleiche voll macht. Aufs Brett dürfen 4/5/6 Helden; vor
  dem Kampf füllt der Server freie Plätze von der Bank auf (Nahkämpfer vorn). **Drei gleiche** Helden
  mit gleich vielen Sternen werden einer mit einem Stern mehr (★★ ×1,8, ★★★ ×3,2 auf Leben und
  Schaden); bei voller Bank geht ein Kauf nur, wenn er so verschmilzt. Verkaufen bringt den vollen
  Preis zurück (★★ dreifach).
- **Einheiten und Banden** (`taktik_units.gd`): 13 Einheiten, jede Bande hat eine für 1, 2 und 3 Gold.
  Ab 2 **verschiedenen** Helden einer Bande auf dem Brett bekommen **alle** eigenen Helden den Bonus,
  ab 3 den starken. Der **Gaukler** (4 Gold) zählt zu jeder Bande.

  | Bande | Helden (1 / 2 / 3 Gold) | Bonus ab 2 / ab 3 |
  |---|---|---|
  | Raufbolde | Rekrut / Säbel / Schleuder | +15 / +30 % Angriffsschaden |
  | Dickschädel | Knallkopf / Angler / Brocken | Schild zu Beginn, 14 / 30 % des Lebens |
  | Elemente | Volta / Frosti / Zunder | Start mit 30 / 55 Mana |
  | Helfer | Trommler / Pflaster / Tüftler | alle heilen sich, 2 / 3,5 % pro Sekunde |

  Eigene Fähigkeiten (`_cast_special`): Volta Kettenblitz (springt auf bis zu 3 weitere), Angler zieht
  den hintersten Gegner heran, Frosti friert eine Gruppe ein, Knallkopf knallt mit voller Mana und
  noch einmal beim Umfallen, Trommler macht alle schneller, Tüftler baut einen Roboter (steht schon
  vor dem Kampf unsichtbar in der Aufstellung, `State.WAITING`), Gaukler macht den stärksten Gegner
  2,5 s zum Huhn (`State.HEN`).
- **Fundstücke** (`taktik_perks.gd`): Vor Runde 2 und 3 wählt jeder eins von dreien, es gilt bis zum
  Ende (zehn Stück, z. B. Bananenschalen, Riesenkuchen, Klappstuhl, Kopierer). Wer nicht wählt,
  bekommt zum Kampfbeginn eins davon. Der Laden bleibt dabei bedienbar.
- **Kraftfeld:** ein Brettplatz mit Stern, jede Runde woanders und für alle gleich (beim Gegner
  gespiegelt): Wer dort steht, hat 30 % mehr Leben und Schaden.
- **Kampf** (`taktik_battle.gd`, nur Server, in Schritten von 0,1 s, ohne Zufall): Jeder Held läuft
  zum nächsten Gegner, greift in Reichweite an und sammelt Mana (Angriff +10, Treffer +5). Bei 100
  wirkt er statt des Angriffs seine **R-Fähigkeit** (Liga-Champions: Werte aus
  `minigames/liga_der_mongos/moba/champions/`, nur gelesen und auf das Brett umgerechnet: Leben und
  Fähigkeiten ×0,6, Heilung zusätzlich ×1,8, Reichweiten und Radien kleiner). Ab 11 s „Endspurt“:
  Aller Schaden wächst um 25 % pro Sekunde. Wer nach 20 s noch steht, gewinnt nach anteilig übrigem Leben.
  Jede Fähigkeit hat ihren eigenen Effekt (`_show_cast`, `taktik_fx.gd`): Meteor, Eiszapfen, Blitze,
  Angelschnur, Noten, Konfetti. Schaden und Heilung steigen gesammelt als Zahl auf.
- **Kulisse** (`taktik_arena.gd`): Burghof mit Fackeln, Fahnen in den Farben der Banden und Publikum, das
  nach jedem Kampf hüpft. Jede Runde ist es später: Mittag, Abendrot, Nacht. Beim Einkaufen schaut die
  Kamera steil von oben, im Kampf fährt sie herunter (`_move_camera`), die Burg kommt ins Bild.
- **Balance messen:** `godot --headless --path . --script tools/mongo_taktik_balance.gd -- 300` lässt
  Bots 2 × 300 Partien ohne Netz spielen (Siegquote je Einheit, Bande, Fundstück und Strategie, Kampfdauer).
- **Lebensbalken** über jedem Helden (Leben grün/rot, darunter Mana, darüber Schild): Hintergrund,
  Füllung und Schild liegen in getrennten Tiefen (`BAR_DEPTH_*`), sonst flackern sie durch Z-Fighting
  (war so bis Dezember 2026; der Test prüft die Tiefen).
- **Anzeige:** Oben links steht schon die allgemeine Rundenanzeige, deshalb beginnen Gold, Banden und
  Fundstücke erst darunter (`LEFT_TOP`, gezeichnete Teile in `taktik_hud_parts.gd`); der Test prüft das in sechs Bildschirmformaten. Zeigt die Maus auf
  Karte, Bande oder Fundstück, steht die Erklärung über dem Laden; im Kampf dort, was der Gegner hat.
  Links neben der Bank zählt `Parts.Places` die Helden auf dem Brett („2/4“, ein Symbol je Platz): gold, solange etwas frei ist,
  grün, wenn es voll ist. Kommt ein Platz dazu (neue Runde, Klappstuhl), steht dort kurz „+1 Platz“. Zieht man bei vollem Brett
  noch einen von der Bank auf ein freies Feld, lehnt der Server ab; der Zähler wackelt rot, und über dem Laden steht, was noch geht
  (`_check_wish`). Prüfbilder: `tools/taktik_schau.tscn -- --plaetze`.
- **Punkte:** Ein Sieg bringt in Runde 1/2/3 2/3/4 Siegpunkte, unentschieden die Hälfte (mit leerem
  Brett nichts). Bei gleichen Siegpunkten entscheidet der ausgeteilte Schaden.
- **Bedienung:** Karte anklicken = kaufen. Helden mit der Maus von der Bank aufs Brett (oder
  zurück) ziehen; auf einen besetzten Platz ziehen tauscht. Anklicken wählt aus (zeigt Rolle und
  Fähigkeit) und schaltet „Verkaufen“ frei; danach ein Feld anklicken setzt den Helden dorthin.
  Rechte Maustaste („Zielen“) hebt die Auswahl auf. Am Controller liegt über jedem Platz ein unsichtbarer Knopf
  (`taktik_felder.gd`): Steuerkreuz wählt, A kauft, nimmt einen Helden und stellt ihn auf dem nächsten gewählten Platz ab.
- **Führung für Neulinge** (`taktik_schritte.gd`, `_update_guide`): beim Einkaufen oben drei Schritte zum Abhaken. „Helden kaufen: 2/4“ (bis das
  Brett voll würde oder das Gold nicht mehr reicht; Pfeil auf eine Karte, die man sich leisten kann), „Aufs Brett ziehen: 2/4“ (bis das Brett voll oder
  die Bank leer ist; Punktelinie vom Helden auf der Bank zum Kraftfeld, danach zu freien Feldern), „Bereit“. Nach dem ersten „Bereit“ kommen sie nie wieder. Vor Runde 2 und 3 wartet die Leiste auf die Wahl des Fundstücks.
- **Netz:** Regeln (`taktik_rules.gd`) und Kämpfe führt nur der Server. Clients schicken Klicks
  (`_rpc_buy`, `_rpc_reroll`, `_rpc_move`, `_rpc_sell`, `_rpc_perk`, `_rpc_ready`) und bekommen ihren Stand privat
  (`_rpc_own`), den Ablauf (`_rpc_stage`), die Paarungen samt Aufstellung (`_rpc_battles`) und im Kampf
  alle 0,1 s die Einheiten nur des Kampfs, den sie ansehen (`_rpc_tick`, unzuverlässig), dazu das Ende
  jedes Kampfs (`_rpc_battle_done`). Jeder sieht zuerst seinen eigenen Kampf, die eigene Seite unten;
  Zuschauer den des ersten Spielers. Abgänge werden nicht mehr gewertet (letzter Platz).
- **Bots:** siehe `docs/bots.md`.
- Prüfbilder ohne Server: `tools/taktik_schau.tscn` (Aufruf im Skriptkopf).
- Tests: `godot --headless --path . res://tools/mongo_taktik_test.tscn` (Laden, Verschmelzen, Brett,
  Kampf, Banden, Fundstücke, neue Einheiten, Bots, eine ganze Partie mit drei Spielern, Abgang, Bild und Klicks mit 12 Spielern, Symbole,
  eigene Bretter und Gegner gegenüber im Bild und nicht unter den Anzeigen), über das
  Netz `tools/mongo_taktik_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.

## Schleuder-Mongos

Sich selbst per Schleuder in wackelige Bauwerke schießen (Kennung `schleuder_mongos`,
`minigames/schleuder_mongos/`). Idee von Niklas („man schießt seinen Charakter“).

- **Controller:** RT halten greift, der rechte Stick ist der Zug (ganz ausgelenkt = volle Kraft), RT loslassen schießt, LT bricht ab; linker Stick schwenkt, Steuerkreuz hoch/runter zoomt, LB/RB wechselt die Bahn.
- **Karten und Level:** Eine Runde spielt auf einer Karte, darauf drei von fünf festen Leveln
  nacheinander (`Rules.round_plan` aus `GameManager.round_seed`), je fünf Schüsse und 70 s; die Punkte
  zählen zusammen. Dazwischen 3 s Pause (`STAGE_PAUSE`) mit dem Namen des nächsten Levels, in der sich das
  neue Bauwerk setzt (`_rpc_stage`). Jede Karte hat ihr eigenes Gelände und ihre Stimmung (Himmel, Licht,
  Nebel: `Look.apply_mood`). Bauwerke in `Rules.build_level(karte, level)`, jedes Level hat 3 bis 6 Pokale,
  über mindestens 6 m und über verschiedene Höhen verteilt: in Stuben, auf Balkonen, Dächern und Brücken,
  hinter Mauern (oft braucht es mehrere Schüsse). Gebaut wird aus Bausteinen: `_hall` (Halle aus mehreren
  Feldern mit Pfeilern und Brettern, Pokal oder TNT in einzelnen Feldern), `_wall` (Mauer im Verband),
  `_merlons` (Zinnen), `_beams`, `_thin_floor`, `_gable`. TNT steht auf Burg, Brücke, Hüttendorf, Eiswall,
  Eistor, Pyramide, Tempel und Kistenberg:
  - **Wiese** (Holz, etwas Stein): Burg, Brücke, Hochstand, Hüttendorf, Fachwerkhaus.
  - **Gletscher** (leichtes Eis auf Steinfüßen): Eistürme, Eiswall,
    Eistor, Eistreppe, Eisschollen.
  - **Wüste** (schwerer Stein, Holzaufbauten): Pyramide (mit
    Sprengkammer, die TNT an der Flanke mitzündet), Tempel, Obelisk, Wehrturm, Kistenberg.
- **TNT** (rote Kiste mit Flammenzeichen und Zündschnur, 30 Punkte): Der Server zündet sie, wenn die Summe der
  Kontaktimpulse in einem Physikschritt `TNT_IMPULSE` (1,6) erreicht (Treffer der Figur, ein Teil fällt
  darauf; ruhende Last bleibt darunter), wenn sie schneller als 4 m/s fliegt oder umgeworfen wird
  (`_server_check_tnt`). Dann verschwindet sie, und alles in 3,5 m wird nach außen und etwas nach oben
  gestoßen (bis 10 m/s, nach außen weniger, unabhängig vom Gewicht, `_explode`); anderes TNT darin fliegt
  schnell genug, um selbst zu zünden (Kettenreaktion). Clients sehen einen Feuerball (`Look.explode`)
  und hören die Explosion über das normale `_rpc_knocked`. Nur während gespielt wird, nicht in Intro
  und Pause.
  Zum Testen: `--map wiese|gletscher|wueste` und `--level 1..5` (erstes Level), auf allen Rechnern gleich.
  Schwierigkeit mit Bots angeglichen (8 Bahnen je Level, gezielt): alle Pokale nach 5 Schüssen auf etwa
  2 bis 8 von 8 Bahnen, meist 3 bis 7 (schwankt von Lauf zu Lauf um etwa 2). Messen:
  `godot --headless --path . res://tools/schleuder_schwierigkeit.tscn [-- --map wiese --level 2]`
  (zeigt auch, welche Pokale stehen bleiben und wie oft TNT zündet).
- **Kulisse** (`schleuder_kulisse.gd`, nur Bild, erbt Bausteine vom Seifenkistenrennen): Flusstal mit Dorf,
  Viadukt und fahrendem Dampfzug (Wiese), Eisbucht mit Gletscherwand und Forschungsschiff (Gletscher),
  Schlucht mit Felsbogen, Oase, Säulenruine und Karawane (Wüste). Hinter den Bauwerken (x 11 bis 29) bleibt
  es niedrig. Eine Tribüne jubelt bei Pokalen auf der gezeigten Bahn, im Flug zieht die Figur eine Spur hinter
  sich her. Bauteile (`Look._piece_mesh`) haben Rahmen, Maserung und Glanz, ihr Umriss bleibt genau so groß wie
  der Körper auf dem Server. Anzeigen: `schleuder_hud.gd` und `shared/hud_kit.gd`.
- **Bahnen:** Jeder Spieler hat eine eigene Bahn (Abstand 9 m in z) mit Astgabel, Fahne und Feldrand in
  Spielerfarbe; alle Bahnen bekommen dasselbe Bauwerk (fair). Die Kamera schaut seitlich auf die eigene
  Bahn (Bahnen davor werden ausgeblendet), folgt der fliegenden Figur und wechselt mit Q/E
  (`spectate_prev`/`spectate_next`) zu den anderen. Mit A/D (`move_left`/`move_right`) schiebt man sie
  seitlich (höchstens 30 m, `PAN_LIMIT`), z. B. um sich das Bauwerk anzusehen; beim Zielen und Schießen
  springt sie zurück zur Schleuder. Mit dem Mausrad zoomt man heraus (bis 2,6-fach, `ZOOM_MAX`).
  Jeder Rechner stellt die eigene Bahn ganz nach vorn (`_display_z`), die anderen in ihrer Reihenfolge
  dahinter: Herausgezoomt verdeckt so keine fremde Bahn die eigene, und man sieht die anderen dahinter.
  Die Physik auf dem Server nutzt die echten Bahnen (Zustände sind in Bahn-Koordinaten).
- **Schießen:** Die eigene Figur sitzt klein in der Schleuder. `primary` halten, nach hinten ziehen
  (höchstens 2,4 m, das Band dehnt sich mit), weiße Punkte zeigen die Flugbahn; loslassen schießt,
  `aim` bricht ab. Fünf Schüsse und 70 s je Level. Ein Schuss ist vorbei, wenn die Figur 0,6 s fast ruht,
  nach 6 s oder wenn sie davonfliegt; dann sitzt sie wieder in der Schleuder (ohne Schüsse steht sie
  daneben und jubelt, wenn alle Pokale liegen).
- **Punkte:** Ein Teil zählt als umgeworfen, sobald es 0,5 m verrutscht oder sich um 0,4 rad dreht
  (Pokale bei 0,5 m bzw. 0,7 rad): Eis 5, Holz 10, Stein 20, TNT 30, Pokal 50. Liegen alle Pokale,
  gibt es einen Bonus je übrigem Schuss, und man ist fertig. Der Bonus hängt vom Level ab
  (`Rules.bonus_per_shot`): alle Teile außer den Pokalen zusammen plus ein Pokal (50), auf volle 10
  aufgerundet (Gletscher/Eistor 200 bis Wiese/Burg 650). Ein gesparter Schuss bringt so mehr als jeder
  weitere Schuss an Trümmern: Bei gleich vielen Pokalen gewinnt immer, wer weniger Schüsse braucht
  (vorher 40 je Schuss, da brachten mehr Schüsse mehr Punkte). Das HUD zeigt den Bonus unter den Schüssen. Auch spätes Nachrutschen zählt noch, bis alle fertig
  sind (danach 2 s Nachwackeln, 6 s Auswertung). Meiste Punkte gewinnen; im Team werden sie summiert.
  Solo und Team, 2 bis 12 Spieler. Punkte Gegangener zählen nicht, auch nicht für ihr Team (Tafel und Wertung).
  Rekord: meiste Punkte in einer Runde (alle drei Level zusammen), höchstens 8150 (`record_max`: die drei
  ergiebigsten Level der Wiese, je alles mit einem Schuss); ändern sich Level oder Punkte, meldet es der Test.
- **Stabilität:** Figur 5 (Bauteile wiegen um 1–1,5), Reibung 1,0. Alle 15 Level stehen von selbst (Test).
- **Auswertung mit Überblick:** Am Ende schaut die Kamera schräg von vorn oben auf alle Bahnen
  nebeneinander (Abstand je nach Bahnzahl, damit Schleuder und Bauwerk jeder Bahn im Bild sind), die
  Punktetafel oben rechts zeigt dann auch die Pokale der ganzen Runde. Q/E schalten wie im
  Brückenbauer zwischen den einzelnen Bahnen und dem Überblick um.
- **Mutation „Mondschwerkraft“ (20 %):** Schwerkraft × 0,4 für Figuren und Bauteile (die Zielhilfe
  rechnet mit).
- **Netzwerk:** Nur der Server rechnet Physik (Jolt; `RigidBody3D` mit gesperrtem z und nur Drehung um
  z, je Bahn eine Ebene). Clients schicken nur Winkel und Kraft (`_rpc_fire`, der Server prüft Bereich,
  Schusszahl, Zeit). Der Server schickt 20-mal pro Sekunde die Lage (x, y, Drehung) aller Teile, die
  sich bewegt haben, und der fliegenden Figuren (`_rpc_states`, unzuverlässig), alle 1,5 s und vor der
  Auswertung alles zuverlässig (`_rpc_states_full`); Clients ziehen die Teile weich nach. Jeder Stand trägt die Nummer des Durchgangs; verspätete Pakete
  des vorigen Levels fallen weg. Umgeworfene
  Teile, Punkte und Bonus kommen zuverlässig (`_rpc_knocked`).
- **Bots:** zielen auf einen zufälligen stehenden Pokal oder eine TNT-Kiste: Winkel zufällig, Kraft aus der Wurfparabel,
  Fehler nach `--bot-staerke` (siehe `docs/bots.md`).
- Aussehen in `schleuder_look.gd`, Regeln (Bauwerke, Punkte, Flugbahn, Bot-Rechnung) in
  `schleuder_rules.gd`.
- Tests: `godot --headless --path . res://tools/schleuder_mongos_test.tscn` (alle 15 Level: Pokale, Abstand, TNT-Schuss mit Explosion,
  nichts überlappt, jedes anders; Rundenplan; Zielhilfe, alle Level stehen von selbst, Schussgrenzen, Treffer und Punkte, Bonus, Client-Abgleich,
  ganze Partie mit Bots, Mondschwerkraft, Verlassen, Zeitablauf, 12 Spieler, eigene Bahn vorn und
  ganz herausgezoomt alles im Bild, Überblick mit 3 und 12 Bahnen ganz im Bild). Über das echte Netz:
  `tools/schleuder_mongos_lauf.sh AUSGABEORDNER [PORT [BOTS [MUTATION]]]` (alle Rechner sehen denselben
  Punktestand und dieselbe Lage der Teile).

## Chaos-Minigolf

Alle putten gleichzeitig auf derselben Bahn, und die Bälle stoßen sich gegenseitig weg (Kennung
`chaos_minigolf`, `minigames/chaos_minigolf/`). Idee 19 aus der Ideenliste vom 13.12.2026.

- **Controller:** rechter Stick zielt, RT halten und loslassen schlägt, LT bricht ab, LB/RB wechselt beim Zuschauen den Ball.
- **Spieler:** 2 bis 12, solo und im Team (die Schläge eines Teams zählen zusammen). Jeder hat einen
  Ball in seiner Farbe; die eigene Figur steht mit Schläger daneben, läuft dem Ball nach und jubelt
  am Rand, wenn er drin ist. Third-Person-Kamera hinter dem eigenen Ball.
- **Steuerung:** Maus zielt (Kamera), `primary` halten lädt die Kraft (die Anzeige pendelt in 2,2 s
  hoch und wieder runter), loslassen schlägt, `aim` bricht ab. Schlagen darf nur, wessen Ball still
  liegt. Wer eingelocht hat, schaut mit Q/E (`spectate_prev`/`spectate_next`) den anderen zu.
- **Drei Karten**, je Runde per `round_seed` gewählt, jede gleich oft (zum Testen `--map wiese|reichstag|schloss`), immer
  **drei Bahnen nacheinander** (`golf_course.gd`), je höchstens 50 s und 10 Schläge.
- **Karte Wiese** (Bahnen nebeneinander):
  1. **Windmühle:** Der einzige Weg führt durch den Durchgang unter der Mühle; steht ein Flügel unten
     (etwa ein Drittel der Zeit), prallt der Ball ab und wird zurückgehauen. Dahinter Pfosten.
  2. **Looping:** Eine Wand mit schmalem Kanal, im Kanal der Looping. Ab 6 m/s am Einstieg kommt der
     Ball herum (danach mit 75 % des Tempos), sonst rollt er zurück.
  3. **Lava:** Zwei schmale Brücken über ein Lavabecken, vor dem Loch ein Drehbalken. Ein Ball in der
     Lava schmilzt: zurück zum Ort des letzten Schlags und ein Strafschlag.
- **Aussehen der Karte Wiese** (`minigolfpark.gd`, Rasen `rasen.gdshader`): ein Minigolfpark mit drei Welten, je Bahn eine: Tulpenfelder am Kanal
  (Windmühle), Rummelplatz mit Riesenrad und Achterbahn (Looping), Vulkaninsel mit Palmen und Steinfiguren (Lava). Alles steht außerhalb der Banden,
  Banden und Pfosten haben je Bahn eigene Farben. Anzeigen (alle Karten): Uhr mit Bahnname, Schläge je Bahn und gesamt, Kraftbalken.
- **Karte Reichstag** (Wunsch eines Mitspielers, im Dezember 2026 komplett neu): das heutige Gebäude mit
  Säulenportal, Ecktürmen und begehbarer Glaskuppel. Sechs Bahnen, eine Runde spielt drei davon: 1–2 draußen,
  danach 1–2 drinnen (feste Reihenfolge, `round_plan`). Jede Bahn hat eine eigene Idee und mindestens drei Wege
  zum Loch, meist einen sicheren und einen schnellen. Eine **Öffnung im Boden** (rot-weißer Rand) wirkt wie Lava
  (zurück zum Schlagort, ein Strafschlag, „Durch die Öffnung gefallen!“). Jede Bahn liegt mit eigener Kulisse
  60 m neben der nächsten (ab x = 1000, `REICHSTAG_X`), zu sehen ist nur die gespielte. Links und rechts vom
  Abschlag aus gesehen (+x ist links):
  1. **Westportal:** in der Mitte die Freitreppe (nur mit Schwung, sonst rollt der Ball zurück), links ein
     Drehkreuz, rechts an Hecke und Blumenkübel vorbei. Danach durch die sechs Säulen, das Loch liegt im Portal.
  2. **Dachterrasse:** schmaler Steg zwischen zwei Lichthöfen (am Ende pendelt ein Putzroboter) oder außen herum;
     schräge Solarpaneele lenken den Ball zur Mitte.
  3. **Glaskuppel:** rechts ein Rollsteig, der jeden Ball ums Rund trägt (enger Einstieg), links eine freie, leicht
     bremsende Rampe, in der Mitte dicht am Spiegelkegel und zwei Öffnungen vorbei.
  4. **Rohrpost:** Wer in eine Saugöffnung trifft, saust durchs Glasrohr: das blaue bringt in den nächsten Raum,
     das goldene (hinter einer Theke) fast ans Loch. Ohne Rohr geht es links durch die Lücke; vor dem Loch
     pendelt ein Aktenwagen.
  5. **Hammelsprung:** drei Türen gehen im Takt auf und zu. JA (rechts) ist am seltensten offen, dahinter ist freie
     Bahn; hinter NEIN stehen Zählpulte; ENTHALTUNG (links) ist fast immer offen, führt aber im Zickzack.
  6. **Plenarsaal:** drei Bogenreihen blauer Sessel. Der Mittelgang ist schmal und gerade, die Seitengänge sind breit
     und versetzt. Vor dem Loch senkt sich die Präsidentenglocke (Regel der Stampfblöcke).

  Bausteine in `golf_course.gd`, die es nur hier gibt (auf den anderen Karten leer): **Schrägen** (`ramps`: Rechteck
  oder Ringstück mit Beschleunigung; über `ROLL_DECEL` rollt jeder Ball mit und gilt dort nie als liegend),
  **Türen** (`doors`), **Rohrpost** (`tubes`, Zustand `TUBE`), **Wagen** (`rovers`). Ab 25 Banden prüft `step()` nur
  die in Reichweite (`_near_walls`), das Ergebnis ist dasselbe.
- **Karte Drachenschloss** (Wunsch eines Mitspielers): eine finstere Lavaburg auf Felsen im Lavasee, bei
  Nacht. Sechs Bahnen, eine Runde spielt drei: 1–2 draußen, danach 1–2 in den Hallen (wie im Reichstag,
  `round_plan`). Lava wie auf der Wiese (zurück zum Schlagort, ein Strafschlag). Neu sind zwei bewegte
  Hindernisse in `golf_course.gd`, beide nur auf dieser Karte:
  **Feuerbalken** (`firebars`: einarmige Stange, dreht um einen Pfosten, stößt wie der Drehbalken) und
  **Stampfblöcke** (`stompers`: heben und senken sich im Takt von 3 s, `stomper_height`; unten sind sie
  ein Kasten, schlägt einer auf einen Ball, rutscht der zur näheren Seite nach vorn oder hinten heraus).
  Beide halten Abstand zu den Banden, damit nichts einen Ball einklemmt oder aus der Bahn schießt.
  Die Bahnen liegen ab x = 2000 (`CASTLE_X`).
  1. **Zugbrücke:** schmale Bohlenbrücke über den Lavagraben, dahinter zwei Torpfeiler und eine Feuerschale.
  2. **Fallgitter:** Torhaus in der Burgmauer, das Gitter fällt immer wieder (Regel der Windmühle);
     dahinter ein Steg zwischen zwei Lavabecken.
  3. **Lavafluss:** zwei Lavaarme quer durch den Hof, die Steinbrücke erst rechts, dann links.
  4. **Feuerbalken:** zwei Feuerbalken drehen gegeneinander, außen am Rand bleibt ein schmaler Weg.
  5. **Stampfblöcke:** ein Gang über der Lava, drei Blöcke stampfen nacheinander herunter.
  6. **Thronsaal:** Lavagraben mit zwei Stegen, ein Feuerbalken, ein Stampfblock vor dem Loch, dahinter der Thron.
- **Wertung:** je Bahn die Schläge, nicht eingelocht (Zeit um oder 10 Schläge verbraucht) zählt 12.
  Eine Bahn endet, wenn alle drin sind oder keiner mehr schlagen kann, sonst nach 50 s; dazwischen
  4,5 s Zwischenstand. Wenigste Schläge insgesamt gewinnt, Gleichstand teilt den Platz.
- **Physik** (`golf_course.gd`, ohne Autoloads): alles flach in der XZ-Ebene, 4 Unterschritte je
  Physik-Tick, Banden (Abprall 0,75), Pfosten (1,05), Bälle untereinander (gleiche Masse, 0,92),
  Rollwiderstand fest + mit dem Tempo. Langsame Bälle zieht das Loch im Umkreis von 0,9 m an, über
  8 m/s springen sie drüber. Windmühle und Drehbalken hängen nur von der Bahnzeit ab.
- **Netz:** Der Server rechnet alle Bälle mit Regeln (Loch, Lava, Looping) und schickt alle 50 ms den
  Zustand (`_rpc_snapshot`: Bahn, Bahnzeit, Restzeit, Lage und Tempo, Zustand und Schläge je Ball).
  Ein Schlag geht per `_rpc_shot` an den Server (prüft: liegt still, Schläge übrig, Werte endlich,
  Kraft begrenzt) und an alle (`_rpc_shot_done`). Clients rechnen dazwischen mit derselben Physik
  ohne Regeln voraus und gleichen sanft an; Ereignisse (`_rpc_holed`, `_rpc_lava`, `_rpc_loop`, `_rpc_tube`,
  `_rpc_hole_end`, `_rpc_hole_start`) kommen zuverlässig. Ältere Zustände über einem neueren
  Schlag (weniger Schläge), einem Einlochen oder einem laufenden Looping werden verworfen.
- **Aussehen** (`golf_look.gd`): Kunstrasen auf Sockel, Holzbanden mit weißer Kante, Mühle mit
  Ziegeldach und drehenden Flügeln, roter Looping, Lava mit dem Lava-Shader, gelber Drehbalken,
  Loch mit Fahne, Schild hinter dem Loch, Bäume (feste Saat). Alle Materialien beim Laden.
  Reichstag (`reichstag_look.gd`: Teile der Bahn; `reichstag_kulisse.gd`: Umgebung), im Baukasten-Stil des
  Minigolfparks (`low_poly.gd`, `crowd.gd`): Vorplatz mit Westfront, Giebel und Inschrift „Dem deutschen Volke“,
  Dachterrasse mit Solarfeldern, Café, Kuppel und Blick über Berlin, das Innere der Kuppel mit Wendelrampe und
  Spiegelkegel, Poststelle mit Briefregalen und Rohren, Abstimmungshalle mit wartenden Schafen und goldenem
  Hammel, Plenarsaal unter Glas mit Besuchertribünen. Banden und Rasen je Bahn in eigenen Farben (`STYLES`), Pfeile
  wandern in Rollrichtung über Schrägen. Hohe Teile (Türrahmen, Spiegelkegel) verschwinden, wenn sie vor dem Ball
  stehen. Nur die Farben Schwarz-Rot-Gold: keine Personen, Parteien, Wappen oder anderen Zeichen.
  Drachenschloss (`castle_look.gd`): dunkelroter Nachthimmel, rötlicher Dunst und schwaches Mondlicht
  (das Environment wird für die Runde kopiert), Lavasee mit dem Lava-Shader, Hauptburg mit Türmen und
  glühenden Fenstern in der Ferne. Draußen Mauern mit Zinnen, Ecktürme, Wandfackeln, Lavaarme bis an die
  Mauer, Zugbrücke aus Bohlen mit Ketten, Torhaus mit Eisengitter; drinnen hohe Hallen ohne Decke,
  Pfeiler, Fackeln, rote Banner mit Goldrand, Feuerbalken aus Eisen mit Feuerkugeln, Stampfblöcke mit
  Eisenbändern an Ketten unter einem Balken, im Thronsaal Podest und Thron. Alles eigene Formen aus
  Primitiven, keine fremden Modelle, Texturen, Klänge oder Zeichen.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/chaos_minigolf_test.tscn` (Ausrollen, Banden,
  Pfosten, Bälle stoßen sich, Loch, Lava, Looping mit und ohne Schwung, Windmühle, Drehbalken,
  Abschläge für 2 bis 12, Kraftanzeige, Schlagprüfung, alte Zustände, ganze Partien mit 2 und 12
  Spielern, Teams, Verlassen, Zeitablauf; Kartenwahl, alle Reichstag-Bahnen von Bots lösbar ohne
  Ausbrecher, jeder Weg einzeln und von überall aus, harte Zufallsschläge, Böden ohne Lücken, Öffnungen, Treppe,
  Rollsteig, Türen, Rohrpost auch am Client, Wagen, Reichstag-Partien mit 4 und 12; dasselbe fürs
  Drachenschloss, dazu Feuerbalken und Stampfblöcke: stoßen, halten auf, Dauerlauf ohne Einklemmen und
  Ausbrecher), über das Netz
  `tools/chaos_minigolf_lauf.sh AUSGABEORDNER [PORT [BOTS [KARTE]]]` (alle sehen dieselben Schläge).

## U-Boot im Dunkeln

Torpedo-Duell in einem stockdunklen Unterwasser-Becken, das man vor allem mit den Ohren spielt
(Kennung `uboot_sonar`, `minigames/uboot_sonar/`). Idee von Niklas: „Man sieht fast nichts und hört nur
Sonar-Pings. Jeder Ping zeigt einem kurz die Karte, verrät aber auch die eigene Position.“ Hat mit
„Leck im U-Boot“ nur das Wort U-Boot gemein: dort läuft man zu Fuß durch ein sinkendes Boot, hier
fährt jeder sein eigenes.

- **Controller:** linker Stick steuert, A Sonar-Ping, RT Torpedo, LB/RB wechselt beim Zuschauen das Boot.
- **Becken:** rund, Radius 20 m + 4,5 m je Spieler (29 m zu zweit, 47 m bei 6, 74 m bei 12), also
  etwa 1200 m² je Spieler: Kleine Runden sind eng, zu zweit liegen die Startplätze näher als die
  Ping-Reichweite; große Runden haben Platz. Felssäulen: 4 + eine je 900 m² (7 zu zweit, 23 bei 12),
  aus einer Saat der Spieler-IDs. Die Größe hängt nur an der Spielerzahl, die alle Rechner kennen,
  also baut jeder dasselbe Becken. Startplätze liegen gleichmäßig auf einem Ring (72 % des Radius),
  Felsen halten Abstand zu allen Start- und Wiederauftauch-Plätzen (`Rules.arena_radius`,
  `Rules.rock_count`, `Rules.make_rocks`; Test `_test_arena` mit 1–12 Spielern und vielen Saaten).
  Idee zur Größe: bscjannis. Der Rand ist
  ein schwach rot glimmender Bojen-Ring. Umgebung fast schwarz, dichter Nebel; nur das eigene Boot hat
  einen Scheinwerfer (ca. 16 m) und ein schwaches Licht rundum. Schwebeteilchen („Meeresschnee“)
  zeigen die eigene Bewegung.
- **Boot:** kleines U-Boot in Spielerfarbe mit Glaskuppel, darin sitzt die eigene Figur (mit Kosmetik).
  `move_*` steuern (vor/zurück, drehen), Höchsttempo 7 m/s, rückwärts langsamer. Kamera schräg
  hinter und über dem Boot.
- **Kollision:** Der Rumpf zählt als Kapsel (ganze Länge, auch der Bug). Felsen haben einen festen Kern
  von 0,6 × ihrem Radius (`Rules.ROCK_SOLID_SHARE`), der in Tauchtiefe ganz im sichtbaren Fels liegt
  (sichtbar im Mittel ca. 0,74 r, Form in `Look.ROCK_PROFILE`); Torpedos zerschellen am selben Kern. Wer einen Fels oder den Rand
  streift, gleitet daran entlang; gebremst wird nur der Anteil der Fahrt in die Wand hinein. Prüfung in
  `tools/uboot_sonar_test.gd` (`_test_rock_hitbox`, misst den Schnitt der Fels-Meshes in Tauchtiefe).
- **Sonar-Ping** (`jump`, Abklingzeit 4,5 s): Eine Welle läuft mit 30 m/s bis 46 m hinaus. Was sie
  erreicht, leuchtet 2,6 s grün auf (Felsen) bzw. erscheint als grünes Echo an der Stelle, an der das
  fremde Boot in diesem Moment war, und piept aus dessen Richtung. Hinter einem Fels liegt ein
  Sonar-Schatten. Dafür sehen alle anderen die Welle (in der Farbe des Pingers) und 2 s lang das
  Boot, von dem sie ausgeht, und hören den Ping aus seiner Richtung.
- **Ohren:** Jedes Boot brummt je nach Tempo (nur in der Nähe zu hören), Torpedos surren, Pings und
  Echos kommen räumlich aus ihrer Richtung. Alle Klänge entstehen im Code (`sonar_sounds.gd`), es
  gibt keine Tondateien.
- **Torpedo** (`primary`, Abklingzeit 2,2 s): läuft geradeaus mit 16 m/s, 3,5 s weit, explodiert an
  Felsen, am Rand und an Booten; der Abschuss verrät das Boot 0,8 s. Zwei Treffer versenken ein Boot;
  es taucht 3 s später am Startplatz wieder auf, der am weitesten von allen anderen liegt, und ist
  dann 2 s geschützt (blinkt). Ganz nah (9 m) sieht man fremde Boote auch ohne Sonar.
- **Wertung:** nach 150 s: wer die meisten versenkt hat, gewinnt; bei Gleichstand, wer seltener
  versenkt wurde (sonst geteilter Platz). Solo, im Team-Modus in Teams, 2 bis 12 Spieler. Rekord: meiste Versenkte in einer
  Runde.
- **Im Team-Modus** zählen die Versenkten des ganzen Teams zusammen (bei Gleichstand: wer seltener versenkt wurde).
  - **Eigene Boote** sind immer zu sehen, ihre Bullaugen leuchten, und darüber steht der Name in Teamfarbe; außer Sicht zeigt ein Pfeil am
    Bildrand hin. Torpedos laufen durch eigene Boote hindurch, versenken kann man sich also nicht, auch nicht aus Versehen.
  - Was der Ping eines Mitspielers trifft, sieht das ganze Team. Die Gegner sehen wie immer, wer gepingt hat.
  - Teams starten nebeneinander auf dem Ring. Mit gleich vielen Spielern je Team; bei ungleichen Teams spielt jeder für sich, und der Durchschnitt zählt
    (`team_variant_diff = 0`): In nachgerechneten Partien mit Bots gewann das kleinere Team bei 3 gegen 2 nur 10 von 60, bei 4 gegen 3 12 von 60.
- **Netzwerk:** Der Server rechnet Boote, Torpedos, Treffer und Wertung. Clients schicken Fahrt und
  Ruder (`_rpc_helm`, unzuverlässig) sowie Ping- und Torpedo-Wunsch (`_rpc_want_ping`,
  `_rpc_want_fire`; der Server prüft die Abklingzeit). Der Server schickt 20-mal pro Sekunde die Lage
  aller Boote (`_rpc_state`), Clients rechnen mit dem Tempo voraus und gleiten weich hin. Pings,
  Abschüsse, Treffer und Wiederauftauchen kommen zuverlässig; Torpedos laufen auf allen Rechnern gleich.
  Was eine Welle aufdeckt, rechnet jeder Rechner selbst (nur Anzeige).
- **Bots:** pingen, wenn sie keinen frischen Kontakt haben, merken sich Echos, fremde Pings,
  Abschüsse und Treffer, drehen zum Kontakt und schießen, wenn der Bug zeigt und kein Fels im Weg
  ist; Felsen und dem Rand weichen sie aus.
- Regeln in `sonar_rules.gd` (Becken, Felsen, Fahrphysik, Sonar, Torpedo, Wertung), Aussehen in
  `sonar_look.gd`, Anzeigen in `sonar_hud.gd`.
- **Aussehen, Regel dafür: Es bleibt dunkel, und nichts Neues verrät etwas.** Seegras, Korallen, Fische, Wrack und Anker am Grund
  sind nur beleuchtet, leuchten also nie selbst, und bleiben tiefer als die Boote. Felsen sind im Scheinwerfer so hell wie
  früher. Nur die eigene Welle tastet den Grund ab (`meeresgrund.gdshader`), eine fremde ist bloß der Ring
  (`welle.gdshader`). Das eigene Boot hat ein Licht auf eigener Ebene (`Look.OWN_LAYER`), das sonst nichts trifft; die
  Bullaugen fremder Boote gehen nur an, solange sie sich verraten. Das Echo eines Boots ist vorn und hinten gleich.
- **Schlussbild** (`auftauchen.gd`, 4 s): Alle Boote tauchen im Mondlicht auf, der Sieger liegt vorn. Prüfbilder:
  `tools/modus_schau.tscn` mit den Lagen aus `tools/schau/uboot_sonar.gd`.
- Tests: `godot --headless --path . res://tools/uboot_sonar_test.tscn` (Becken für 1–12, Fahrphysik,
  Sonar-Regeln, Ping deckt auf und verrät den Pinger, Torpedo-Treffer, Versenken und Wiederauftauchen,
  Fels fängt Torpedos, Rundenende und Platzierung, Verlassen, Klänge, Bot). Über das echte Netz mit
  Bots: `tools/uboot_sonar_lauf.sh AUSGABEORDNER [PORT [BOTS]]` (alle Rechner sehen gleich viele
  Pings, Torpedos und Treffer und denselben Endstand).

## Schwerkraft-Billard

Billard im Weltall: Jeder reitet auf seinem Mond um eine glühende Sonne und versucht, die anderen
hineinzustoßen (Kennung `schwerkraft_billard`, `minigames/schwerkraft_billard/`). Idee 28 aus der
Ideenliste vom 13.12.2026.

- **Spieler:** 2 bis 12, solo und im Team (Punkte eines Teams zählen zusammen; Teamkollegen tragen
  einen Ring in Teamfarbe um den Mond). Die eigene Figur steht verkleinert auf dem Mond in
  Spielerfarbe. Feste Kamera schräg von oben auf die ganze Arena.
- **Steuerung:** Die Maus zielt (Richtung vom eigenen Mond zum Mauszeiger), `primary` halten lädt die
  Kraft (pendelt in 1,6 s hoch und wieder runter), loslassen schießt, `aim` bricht ab. Gelbe Punkte
  zeigen die Flugbahn der nächsten 1,4 s samt Schwerkraft (ohne andere Monde). Nach jedem Schuss
  2,5 s Nachladen; geschossen werden darf auch im Flug (das Tempo wird ersetzt), etwa um sich aus dem
  Sog zu retten.
- **Aussehen** (`billard_look.gd`): Die Spielfläche ist ein Netz, das sich zu Sonne und Planeten biegt (`schwerefeld.gdshader`); der gestrichelte
  Kreis ist genau der Sog aus den Regeln. Planeten und Monde haben Tag- und Nachtseite (`himmelskoerper.gdshader`), die Bande leuchtet
  beim Aufprall auf, die Sonne flammt auf, wenn sie einen Mond verschluckt. Schnelle Monde ziehen eine Leuchtspur, der Ring unter dem eigenen Mond
  zeigt das Nachladen. Sterne in der Punktetafel = Abschüsse (höchstens vier).
- **Arena** (`billard_space.gd`, ohne Autoloads): Sonne in der Mitte (Radius 2,2), Bande als Ring
  (Radius 18), die kräftig zurückfedert (senkrecht 115 % des Tempos, mindestens 3, nie über das Höchsttempo 18), drei Planeten auf festen Kreisbahnen (Radius 5, 10,4 und 15,2; der
  äußere andersherum), die mit der Spielzeit wandern, Monde abprallen lassen (auch liegende anschubsen)
  und selbst etwas anziehen.
- **Kleine Runden** (`SMALL_ROUNDS`, `Space.configure(Spielerzahl)` in `setup`): Mit 2 bis 4 Spielern
  schrumpft das Sonnensystem, sonst treffen sich die wenigen Monde zu selten. Maßstab 0,75/0,78/0,85
  für Planetenbahnen und -größen und den Startring, Bande entsprechend (2 Spieler: Radius 13,9), Sonne
  0,59/0,64/0,71-mal so stark. Mehr geht dort nicht: Zwischen Sog und Startring bleiben so mindestens 1,6 m.
  Mond, Sonnengröße und Schusstempo bleiben, die Kamera rückt mit.
- **Physik:** alles flach in der XZ-Ebene, 4 Unterschritte je Physik-Tick. Anziehung der Sonne 150/r²,
  der Planeten schwächer. Sternenstaub bremst (1,4 m/s² fest + 0,45 × Tempo), ein Schuss (3–18 m/s)
  rollt ohne Schwerkraft rund 27 m. Innerhalb des **Sogs** (Radius √(150/1,4) ≈ 10,4 m, orange Linie)
  zieht die Sonne stärker, als der Staub bremst, und der Mond fällt hinein, wenn er nicht herausgeschossen
  wird. **Die Sonne wirkt auf der ganzen Karte:** Außerhalb des Sogs fängt der Staub einen langsamen Mond
  ab, er driftet aber langsam weiter zur Sonne (`sun_creep`), mit `SUN_CREEP` (0,147) × ihrer Anziehung
  (1/r², Mindestabstand Sonnenradius), höchstens `SUN_CREEP_MAX` (0,29 m/s): an der Bande 0,07 m/s, auf dem
  Startring 0,14 m/s, am Sog-Rand 0,21 m/s. Vom Startring bis in den Sog rund 13 s (2 Spieler: 10 s), wer
  nie schießt, muss also ab und zu nach außen. Zwei driftende Monde schieben sich nur auseinander (kein
  Stoß, keine Schuld). Fliegende Monde spüren die volle Anziehung ohnehin überall, auch in der
  Bahnvorschau. Monde stoßen sich (gleiche Masse, 0,95).
- **Rückstoß:** Wer angestoßen wird, bekommt doppelt so viel Schwung wie bei einem echten Stoß (`HIT_KICK`), der
  Stoßende nur den normalen. Der Verstärker endet bei 30 m/s (`KICK_MAX_SPEED`), sonst schaukeln sich Monde im Haufen auf.
- **Abstimmung (26.12.2026, Wunsch: leichter hinauswerfen):** Bot-Simulation ohne Netz, 90 s, vorher → nachher je Runde.
  Abschüsse: 2 Spieler 5,0 → 5,4, 4 Spieler 13,5 → 15,7, 8 Spieler 26,1 → 34,4; selbst hineingefallen 1,9 → 2,3,
  3,9 → 5,0, 6,7 → 8,7. Eine stärkere Sonne allein bringt fast nur mehr eigene Abstürze; es wirken Rückstoß und Schusstempo.
  Bots rechnen voraus und retten sich fast immer selbst, deshalb steigen ihre Zahlen zu zweit kaum.
- **Wertung:** Verglüht ein Mond, bekommt einen Punkt, wer ihn zuletzt angestoßen hat (höchstens 8 s
  her; angestoßen hat, wer schneller auf den anderen zuflog). Schießt der Angestoßene selbst, um sich zu retten, zählt der Stoß
  noch 3 s ab diesem Schuss (`RESCUE_CREDIT`). Ohne fremde Hilfe hineingefallen: −1 für
  den Besitzer, einen Teamkollegen hineingestoßen: −1 für den Schützen. Nach 3 s kommt der Mond an
  einem freien Platz außerhalb des Sogs zurück (weit weg von Monden und Planeten). 90 s Spielzeit,
  dann 3 s „Zeit um!“; meiste Punkte gewinnen, Gleichstand teilt den Platz.
- **Netz:** Der Server rechnet alle Monde mit Regeln und schickt alle 50 ms den Zustand
  (`_rpc_snapshot`: Spielzeit, Restzeit, Lage und Tempo, Zustand und Version je Mond). Ein Schuss geht
  per `_rpc_shot` an den Server (prüft: Spiel läuft, Mond da, nachgeladen, Werte endlich, Kraft
  begrenzt) und an alle (`_rpc_shot_done`). Clients rechnen dazwischen mit derselben Physik ohne Regeln
  voraus und gleichen sanft an; Verglühen (`_rpc_sun`, mit Punkteänderung), Rückkehr (`_rpc_respawn`)
  und Ende (`_rpc_game_over`, mit allen Punkten) kommen zuverlässig. Jeder Schuss und jede Rückkehr
  erhöht die Version des Monds; ältere Zustände werden verworfen.
- **Aussehen** (`billard_look.gd`): Sonne mit dem Lava-Shader und Licht aus der Mitte, Korona,
  pulsierender Sog-Ring, Planeten mit Ring bzw. Begleiter, Bahnlinien, leuchtende Bande, 700 Sterne
  (MultiMesh, feste Saat) und Nebel tief unten. Alle Materialien beim Laden.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/schwerkraft_billard_test.tscn` (Liegenbleiben nur
  außerhalb des Sogs, Sonne, Bande, Planeten, Stöße mit Schuld, Krümmung durch die Sonne, Start- und
  Rückkehrplätze für 2 bis 12, kleineres Sonnensystem für 2 bis 4 Spieler, Kraftanzeige, Bot-Wertung,
  Schüsse am Server, Punkte, Rückkehr, alte Zustände, ganze Partien mit 2 und 12 Spielern, Teams,
  Verlassen, Zeitablauf), über das Netz `tools/schwerkraft_billard_lauf.sh AUSGABEORDNER [PORT [BOTS]]`
  (alle sehen denselben Punktestand).
- **Führung für Neulinge:** Gerät der eigene Mond in den Sog, zeigt eine Punktelinie nach außen, bis man sich das erste Mal selbst herausgeschossen hat.
- **Controller:** Ein Stick zeigt die Richtung (losgelassen bleibt sie stehen), RT halten und loslassen schießt, LT bricht ab.

## Scharfschützen

- **Controller:** rechter Stick zielt, LT Zielfernrohr, RT schießt, Y lädt nach, B duckt, LB/RB zuschauen.
- Ego-Perspektive mit dem Kar98k (siehe unten „Das Kar98k der Sniper-Modi“): 5 Schuss, nach
  jedem Schuss repetieren (knapp 0,9 s), Patronen einzeln nachladen (von selbst, wenn leer, oder
  mit R; Linksklick oder Rechtsklick bricht ab). Ein Treffer reicht.
- Rechtsklick (halten): Gewehr an die Wange, dann Zielfernrohr, starker Zoom, langsamer laufen,
  Maus feiner. Ohne Zielen streut der Schuss; mit Zielen ist er genau, auch schon während des
  Reinzoomens (Quickscope).
- Schutzzeit: In den ersten 5 s eines Durchgangs zählen Treffer nicht (Figuren leuchten blau).
- Zone: Ab 45 s schrumpft ein Kreis (rote Wand, Mittelpunkt pro Durchgang zufällig vom
  Server) bis 80 s auf 8 m Radius. Außerhalb verliert man 14–30 Lebenspunkte pro Sekunde
  (Leiste unten, roter Bildschirmrand), bei 0 ist man raus. Den Schaden rechnet der Server.
- Solo oder Team (kein Eigenbeschuss). Teams starten beieinander, solo startet jeder
  möglichst weit weg von den anderen. Einen Namen sieht man nur über den eigenen Teamkollegen.
- Strg oder C (halten): ducken – langsamer, kein Sprung, Kamera und Trefferzone tiefer.
  Andere Spieler halten sichtbar ein Gewehr.
- 3 Durchgänge à max. 90 s. Ein Durchgang endet, wenn nur noch ein Spieler bzw. Team übrig
  ist. Punkte pro Durchgang: bei N Spielern/Teams bekommt Platz 1 N Punkte, Platz 2 N−1
  usw. Nach 3 Durchgängen entscheidet die Summe über die Platzierung.
- **Drei Karten**, 84 × 84 m, je Runde eine aus der Saat (`--map bauernhof | bergdorf | hafen`):
  - *Bauernhof:* Sommertag, zwei gespiegelte Hälften mit Mauern, Hecken, Heuwagen, Teich und Höfen. Oben: Plattform am
    Windrad (3,65 m) und Heuboden der Scheune mit Luken nach drei Seiten. Durch den Mais kann man laufen und schießen,
    aber nicht sehen.
  - *Bergdorf:* Schneefall, Fachwerkhäuser, Dorftanne. Oben: Glockenstube der Kirche (5 m, Außentreppe) und Gastzimmer mit
    Balkon im Gasthof. Das Eis des Teichs ist glatt (`ICE_GRIP`).
  - *Hafen:* Abenddämmerung, Containergassen mit Stegen auf einer zweiten Ebene (2,6 m), durchgehbare Container. Oben:
    Kabine des Krans (5,2 m) und Galerie der Lagerhalle.
- Jede Karte hat zwölf Startplätze, von keinem sieht man einen anderen; ein Team startet gemeinsam an einem davon.
- Karten bauen: Liste und Licht in `sniper_karten.gd`, je Karte ein Plan in `karten/`, Bausteine (Haus, Dach, Treppe, Mauer,
  Baum …) in `sniper_bau.gd`. Regel: Was wie Deckung aussieht, ist genauso groß auch fest (Quader oder konvexer Körper); die
  Optik liegt je Oberfläche und Kartenviertel in einem Mesh. Treppen melden sich mit ihren Wegpunkten als Aufstieg für
  die Bots an. `sniper_map.gd` rechnet aus den Grundrissen freie Plätze, Wege (`AStarGrid2D`, 0,5 m), Deckungen und die
  Übersichtskarte. Der Vorspann des Spiels fliegt über den Bauernhof. Alles jenseits des Rands und alles Bewegte:
  `sniper_kulisse.gd`.
- Anzeigen (`sniper_hud.gd`): Zeit und Durchgänge als Punkte in der Farbe der Sieger, Kopfreihe, fünf Patronen, runde Karte
  mit Zone, sicherem Kreis und eigenem Pfeil (nie Gegner), goldenes Kreuz mit „Treffer auf 63 m“. Die Punkteliste
  steht nur zwischen den Durchgängen und beim Zuschauen da.
- **Kugelkamera:** Beim Treffer, der einen Durchgang entscheidet, folgt die Kamera bei allen der Kugel (1,5 s Flug und 0,7 s
  Nachlauf, passt in die Pause); das Ziel fällt erst beim Einschlag. Damit die Kugel auf jedem Rechner in der Figur
  endet, schickt der Server mit dem Schuss, wo und in welcher Haltung er das Opfer getroffen hat; so steht es ab dem ersten
  Bild der Kamera still (`PlayerAvatar.hold_pose`), bis der nächste Durchgang beginnt. Bei Randtreffern (die Trefferkapsel ist
  breiter als die Figur) endet nur die gezeigte Kugel im sichtbaren Körper, Treffer und Entfernung bleiben. Verdeckt eine
  Wand die Sicht, nimmt die Kamera die andere Seite oder geht näher heran. Am Schluss kommt das gemeinsame Schlussbild
  (`shared/finale.gd`). Gong 5 s vor der Zone, leise Umgebung je Karte aus Code (`sniper_klang.gd`),
  darunter dumpfer, sehr leiser Wind (`wind_leise`, ohne Zischeln, weil er die ganze Partie läuft).
- Bots (`sniper_bots.gd`) laufen von Deckung zu Deckung, steigen ab und zu hinauf, halten an, wenn sie jemanden sehen,
  ducken sich nach dem Schuss 1 bis 2 s und ziehen vor der Zone nach innen.
- Prüfen: `tools/scharfschuetzen_karten_test.tscn` (Startplätze, Wege, Treppen, Zone, Ablauf),
  `tools/scharfschuetzen_kugelkamera_test.tscn` (Kugelkamera bei abweichender Figur, Randtreffern und Mauern), Partie über das Netz
  `tools/scharfschuetzen_lauf.sh ORDNER auto KARTE BOTS`, Bilder mit `tools/modus_schau.tscn` und den Lagen aus
  `tools/schau/scharfschuetzen.gd`.
- Der Server prüft jeden Schuss mit einem Strahl gegen Karte und Trefferzonen der Figuren, und zwar dort, wo der Schütze sie gesehen
  hat ([Lag und faire Treffer](framework.md#lag-und-faire-treffer)), dazu den Abstand zum letzten Schuss (`SHOT_COOLDOWN`, etwas kürzer als das Repetieren). Das Magazin zählt
  der Spieler selbst.

### Das Kar98k der Sniper-Modi

Scharfschützen und Sniper vs Runner (Sniper und Runner im Ziel) haben dasselbe Gewehr, angelehnt
an den Karabiner 98k mit vierfachem Zielfernrohr. Alles in `minigames/shared/`:

- `bolt_action.gd`: die Logik ohne Autoloads (Server und Spieler rechnen gleich). Kammer, Lauf und
  Kastenmagazin für 5 Patronen. Nach jedem Schuss repetiert das Gewehr von selbst: Rückstoß
  abfangen 0,28 s, Kammerstängel hoch 0,13 s, zurück 0,17 s (die Hülse fliegt heraus), vor 0,17 s
  (die nächste Patrone in den Lauf), runter 0,13 s. Ist das Magazin leer, hält der Zubringer die
  Kammer offen und es wird gleich nachgeladen. Nachladen: Kammer öffnen (eine Patrone im Lauf fliegt
  heraus, wie echt), jede Patrone einzeln 0,42 s, Kammer schließen; voll von leer etwa 3 s.
  Schießen oder Zielen bricht das Laden ab, sobald eine Patrone im Magazin ist. Test:
  `godot --headless --path . --script tools/bolt_action_test.gd`.
- `kar98k.gd`: das Modell aus Code in echten Maßen: Schaft als extrudiertes Seitenprofil mit
  Halbpistolengriff und Kolbenscheibe, gestufter Lauf, Handschutz, Ringe, Kornschutz,
  Reinigungsstock, polierte Kammer mit abgebogenem Kammerstängel und Sicherungsflügel, Abzugsbügel,
  Zielfernrohr mit Höhentrommel auf zwei Montagen, Patronen 7,92 × 57. Die Figuren der anderen
  halten dasselbe Modell ohne Kleinteile und repetieren nach ihren Schüssen (`play_cycle`).
- `kar98k_view.gd`: die Ego-Ansicht mit Händen (Finger, Daumen, Ärmel) in Spielerfarbe. Die rechte Hand greift beim
  Repetieren den Kammerstängel, beim Laden wird das Gewehr gekantet und jede Patrone von oben ins
  Magazin gedrückt. Rückstoß: Gewehr in die Schulter, Mündung hoch, Kamera-Kick (ein Teil bleibt,
  man muss neu anvisieren). Zum Zielen hebt sich das Gewehr in 0,2 s ans Auge, dann übernimmt das
  Zielfernrohr-Bild (`scope_overlay.gd` mit `post_reticle`: deutsches Absehen 1, Stachel mit Spitze
  als Haltepunkt, weicher Rand; es ruckt beim Rückstoß und beim Repetieren mit).
- `ejected_case.gd`: ausgeworfene Hülsen und Patronen fliegen nach rechts und klimpern am Boden.
- **Eigener Schuss ohne Verzögerung:** Knall und Rückstoß löst `kar98k_view.gd` im selben Bild aus,
  Blitz und Leuchtspur zeigt der Client beim Abdrücken selbst; die Antwort des Servers zählt nur noch
  für Treffer und für die Schüsse der anderen. Schussklänge dürfen vorn keine Stille haben.
- Bildprobe (Modell von allen Seiten, Ego-Ansicht in allen Griffen):
  `godot --path . res://tools/kar98k_bild.tscn -- --bilder ORDNER`. `tools/bolt_action_test.gd` prüft,
  dass der Schaft rundum geschlossen ist.
- Klänge (`Sfx`): `kar98k_schuss` (Schuss), `kammer_auf`, `kammer_zu`, `patrone`, `huelse`,
  geschnitten aus echten CC0-Aufnahmen von freesound.org (Mauser 98k, 8-mm-Mauser, Messinghülse)
  mit `tools/kar98k_sounds.gd` (Quellen in `assets/sounds/QUELLEN.md`). Der Schuss hat einen eigenen
  Namen, damit die anderen Spiele ihren `gewehr`-Schuss behalten.

**Allgemein bei Team-Spielen:** Das Framework platziert immer ganze Teams. Alle Spieler
eines Teams bekommen deshalb dieselben Punkte.

- Gewehr: brüniertes Metall, Holzschaft mit eigener Maserung (`gun_wood.gdshader`, im
  Objektraum, damit sie beim Bewegen nicht schwimmt), Linsen, Fernrohrringe,
  Mündungsbremse, Backenauflage und Kammerknopf aus Messing.

## Lasertag

- **Controller:** rechter Stick zielt, RT halten schießt, Y lädt nach, B duckt, LB/RB zuschauen.
- Ego-Perspektive, solo oder Team (kein Eigenbeschuss, Strahlen gehen durch Teamkollegen),
  ab 2 Spielern. Ein Durchgang von 2,5 Minuten. Jeder hat 3 Leben ohne Regeneration;
  der dritte Treffer schaltet aus und gibt dem Schützen einen Punkt.
- **Aussehen:** Schwarzlichthalle. Wände tragen leuchtende Kritzeleien in der Neonfarbe ihres Viertels (`wand.gdshader`), der Boden ist ein
  Spielhallen-Teppich (`teppich.gdshader`), oben hängen Röhren (`hallendecke.gdshader`, nur von unten sichtbar) und über dem Podest eine
  Spiegelkugel. Die Bilder an der Wand bleiben dunkler als Figuren und Strahlen, damit man Gegner erkennt. Anzeigen: `laser_hud.gd`.
- Laserpistole: 15 Schuss, 0,2 s zwischen zwei Schüssen (Maustaste halten = Dauerfeuer),
  2 s Nachladen (automatisch oder mit R).
- Wer ausgeschaltet wird, taucht nach 1,5 s mit vollen Leben wieder auf und ist 0,5 s geschützt (leuchtet, hat keine
  Trefferzone). Den Platz wählt der Server (`_choose_spawn`): der Startpunkt, dessen nächster
  anderer Spieler am weitesten weg ist und auf den niemand freie Sicht hat (Strahlen von
  Augenhöhe, Blickrichtung egal). Gilt auch für den Start der Runde.
- Arena (`minigames/lasertag/laser_map.gd`): Zellen von 6 m, punktsymmetrisch, aus fester Saat
  (`SEED`). Die Größe passt zur Spielerzahl (`LaserMap.cells_for`): bis 4 Spieler 8 × 8 Zellen
  (48 m), bis 8 Spieler 10 × 10 (60 m), ab 9 Spielern 12 × 12 (72 m). Die Spielerliste kennen alle
  Rechner gleich, deshalb bauen alle ohne eigene Nachricht dieselbe Arena; Startplätze gibt es nur
  darin. Test: `tools/lasertag_karte_test.gd`. Zwischen je zwei Zellen steht eine Wand, Wand mit Fenstern, Wand mit
  Tür, halbe oder niedrige Wand oder nichts (Anteile in `_random_edge`). Jede Zelle hat
  mindestens zwei Ausgänge, alle sind erreichbar. In der Mitte ein Podest mit zwei Rampen.
  Wege der Testbots: `bot_paths.gd`, entsteht erst beim ersten Bot. Test: `tools/lasertag_bots_test.tscn`.
- **Mutation „Energiekern“** (20 %, `energiekern.gd`): Nach 30 s erscheint über dem Podest ein leuchtender Kern mit Lichtsäule, alle hören einen
  Ton. Wer zuerst oben auf dem Podest steht, bekommt ihn (gleichzeitig: Los). 5 s lang nimmt jeder seiner Treffer zwei Leben statt eins, ein
  voller Gegner ist also nach zwei statt drei Treffern aus. Das endet auch, wenn der Träger ausgeschaltet wird oder geht. Der nächste Kern kommt
  25 s nach dem Einsammeln, ein liegender bleibt. Über dem Kopf des Trägers schwebt ein kleiner Kern. Nur der Server entscheidet (`_send`);
  Bots holen ihn, solange sie niemanden sehen. Ohne die Mutation gibt es den Knoten nicht. Test: `tools/lasertag_energiekern_test.tscn`,
  im Spiel `--minigame lasertag --mutation energiekern`.

## Sniper vs Runner

- Ab 3 Spielern, solo, im Team-Modus in Teams. 3 Durchgänge à max. 130 s; je Durchgang 1 Sniper (ab 5 Spielern 2, ab 11 drei),
  ausgelost. Niemand ist zweimal Sniper, solange andere noch nicht dran waren. Zu fünft reicht das im dritten Durchgang nur für einen
  Neuen, dann ist ein anderer noch einmal dabei.
- **Runner** (Third Person, 1 Leben): vom Start über Markt, Güterbahnhof und Baustelle in den Rohbau laufen (gut 140 m),
  springen, ducken, **Shift = Dash** (alle 5 s). Wer den Rohbau erreicht, bekommt ein Gewehr,
  wechselt in die Ego-Sicht und kann die Sniper erschießen.
- **Drei Wege** (`course.gd`): vorn (`FRONT`, breite Deckungen, größere Lücken), hinten im Zickzack
  (`BACK`) und je Abschnitt eine **Sprungstrecke** (`JUMPS`) hinter einer hohen Wand. Dort ist man bis
  auf zwei Lücken sicher, wer danebentritt, steckt aber im Schlamm (Tempo × 0,4, `MUD_SPEED`). Quer
  über die anderen Wege liegen kniehohe Hürden zum Drüberspringen.
- **Beweglich:** Erntewagen, Zug und Kranlast fahren vor der Strecke hin und her (`SHUTTLES`),
  Hubwände kommen aus dem Boden (`LIFT_WALLS`), Werbetafeln drehen sich (`TURNING_BOARDS`), in jeder
  Sprungstrecke schweben Plattformen; dazu Windmühle und Baukran als Kulisse. Alles ist nur eine
  Funktion der Zeit (`Course.update`), also ohne Netzverkehr überall gleich. Ihre Uhr läuft im
  Physikschritt und springt nie (`_move_course`): Rückt eine Plattform auf einmal weiter, gibt sie
  dem, der gerade abspringt, dieses Tempo mit und schleudert ihn weg.
- **Umland** (`horizont.gd`, nur Bild): Oasenstadt und geschichtete Berge hinter der Strecke, Zeltlager, Wasserturm und Oase hinter dem Turm, Ballons.
  Bewusst blasser als die Strecke, damit Runner davor auffallen; liegt außerhalb von `Course.FIELD` und ändert keine Schusslinie.
  Anzeigen aus dem HudKit: Uhr mit Durchgang, Köpfe aller Spieler, Punktetafel (Fadenkreuz = Sniper), Magazin mit Patronen und unter der Uhr
  die **Streckenleiste** (`Track`): je lebendem Runner ein Punkt zwischen Start und Ziel, Striche für die Abschnitte. Sniper sehen darauf nur den
  Abschnitt, nicht die genaue Stelle, und das Ziel links, wie vom Turm aus.
- **Führung für Neulinge:** Runner sehen den Wegweiser „ZIEL“, bis sie einmal im Rohbau waren. Sniper, die noch nie eine getroffen haben, dürfen
  in den 4 s vor dem Durchgang auf drei Zielscheiben schießen (`zielscheiben.gd`). Der Schießstand läuft nur auf dem eigenen Rechner: Niemand sonst
  sieht Scheiben oder Schüsse, und zum Start ist das Magazin wieder voll. Beides verlängert nichts. Prüfbilder: `tools/schau/runner_sniper.gd`.
- Einzelteile (Marktstände, Heuwagen, Fässer, Container, Bagger, Rohre, Kleinkram …) baut
  `course_props.gd`. Gleiche Form und Farbe landen in einem MultiMesh; jede Deckung hat eine
  durchgehende Wand, damit kein Schuss zwischen den Kleinteilen durchgeht.
- **Vorteil im Rohbau:** Er ist zum Turm gedreht, vorn vier schmale Schießscharten (0,8 m breit, 1,3 bis
  1,85 m hoch, `Course.SLITS`); geduckt ist man hinter der Brüstung sicher, die Eingänge liegen seitlich
  hinter einer Schutzwand. Jeder Runner bekommt dort eine **Schutzweste**, die den ersten Treffer
  abfängt (`gun["vest"]`). Das Gewehr ist dasselbe wie beim Sniper (Kar98k, siehe Scharfschützen), der
  Laser überhitzt aber nie. Solange ein Runner dort
  bewaffnet ist, leuchten Scheinwerfer über den Scharten und blenden den Sniper, der durchs
  Zielfernrohr darauf schaut (je genauer, desto heller, höchstens 90 %; nur Optik, `_update_glare`).
- **Sniper** (Ego-Sicht auf dem Turm, 1 Leben): Rechtsklick halten = zielen, Linksklick =
  schießen, R = nachladen. Schießen geht schon während des Reinzoomens (Quickscope), ohne Zielen
  gar nicht. Der Laser geht nach 6 s am Stück kurz aus. Kar98k: 5 Schuss, nach jedem Schuss repetieren, Patronen einzeln
  nachladen (Linksklick oder Rechtsklick bricht ab). Kammer und Magazin rechnet der Server mit
  derselben `BoltAction` (Spielraum `TIME_GRACE`, vorgezogenes Repetieren wird nachgeholt); der
  Spieler rechnet sein Gewehr voraus, `_rpc_gun` korrigiert es. Die Lampe über dem Sniper zeigt es den
  Runnern: rot = zielt, grün = lädt nach. Er darf ab „Los!“ schießen, einen Vorsprung der Runner gibt es nicht (der
  Start liegt hinter einer Mauer).
- Zeitfenster für die Runner: Nachladen, Laser, Rauchwolken (Schüsse gehen hindurch) und die
  bewegliche Deckung. Wer raus ist, schaut zu und wirft mit der Leertaste
  Rauch vor den beobachteten Runner (alle zusammen einmal in 10 s).
- Sind alle Sniper raus, haben die Runner noch 25 s freie Bahn; sind alle übrigen Runner im
  Ziel, dauert das Duell höchstens 20 s.
- Punkte je Durchgang: Runner je 1 für Markt, Güterbahnhof, Baustelle und Ziel, dazu 2 für einen
  erschossenen Sniper. Sniper 6 × Anteil der erwischten Runner (wer bei Zeitablauf nicht im
  Ziel ist, zählt halb). Am Ende entscheidet die Summe.
- **Im Team-Modus** stellt reihum ein Team die Sniper (höchstens 3, `Rules.TEAM_SNIPERS`), alle anderen Teams laufen, bis jedes gleich oft beide
  Rollen hatte: zwei Durchgänge bei zwei Teams, drei bei drei, vier bei vier. Zwei Teams mit mehr als 3 Leuten spielen vier, dann setzt jeder
  Überzählige nur einmal aus. Zwei gegen zwei stellt nur einen Sniper (`Rules.team_snipers`) und spielt auch vier: jeder läuft zweimal, ist einmal
  Sniper und setzt einmal aus. Mit Bots
  (`tools/runner_sniper_messreihe.tscn`, je 120 Durchgänge) erwischten zwei Sniper 90 % der Runner und in 81 % der Durchgänge alle, einer 84 % und 69 %; in
  der normalen Runde zu dritt sind es 81 % und 63 %. Die Bots zielen perfekt und weichen Lasern nicht aus: ein Vergleich, kein Maß für echte Spieler. Vier Durchgänge dauern höchstens 100 statt 130 s.
  - Punkte fürs Team: Durchschnitt je Runner in seinen Läufen plus die Punkte seiner Sniper-Durchgänge (auch im Durchschnitt), jede Rolle
    also höchstens 6. Die Punkte in den Zeilen der Spieler zeigen, wer wie viel beigetragen hat.
  - Nur mit gleich großen Teams (`team_variant_diff = 0`): Mehr Runner gegen gleich viele Sniper kämen leichter durch. Sonst spielt jeder für sich, und
    der Durchschnitt zählt.
- Alle Werte stehen in `rules.gd`, Strecke und Deckungen in `course.gd`. Keine offene Stelle
  ist länger als 1,6 s (prüft der Test). Der Server entscheidet alles und prüft die gemeldete Bewegung auf
  Tempo, Wände und Spielfeld; Unplausibles zählt nicht und wird zurückgesetzt.
- Bildprobe der Strecke: `godot --path . res://tools/runner_sniper_bild.tscn -- --bilder ORDNER`.
- Test (Dash, Gewehr, Weste; ein Bot läuft alle drei Wege ab, gemessen wird, wie lange man ihn vom Turm aus sieht): `godot --headless --path . res://tools/runner_sniper_test.tscn`.

## Mongo Royale

Battle Royale, Kennung `battle_royale`. Von Anfang an in der Auslosung (seit 28.12.2026, vorher ab Werk aus). Zum Testen `--minigame battle_royale` am Server.
2 bis 12 Spieler, solo oder in Teams zu 2 (bei 4, 6, 8 Spielern) oder 3 (bei 6, 9, 12), sonst solo. Kein
Rekord. Mutation „Turbo“ (20 %): doppeltes Lauftempo am Boden (`TURBO_FACTOR`, auch in der
Server-Prüfung der Meldungen); Fall und Fallschirm bleiben gleich.

- **Ablauf:** Ein dreimotoriges Flugzeug der 1930er quert die Insel in 20 s (große Insel: 30 s) auf 120 m Höhe, alle
  sitzen auf den Tragflächen. Leertaste springt ab, wer sitzen bleibt, fällt am Ende raus. Der freie
  Fall ist lenkbar (21 m/s), 30 m über dem Boden (oder Dach) öffnet der Fallschirm von selbst und
  gleitet (2,45 m/s, rund 12 s) mit Partikelspur an den Schirmkanten. Kein Fallschaden.
  Bis der Server die Landung feststellt (`Phase.GROUND`), schadet einem nichts (Schüsse, Explosionen, Zone), auch
  Bots schießen nicht auf Fliegende; danach ist man sofort verwundbar. Der Schutz hält höchstens `MAX_AIR_TIME` (30 s).
- **Emotes im Flugzeug:** Vor dem Absprung gehen das Emote-Rad (T) und 1–8 wie sonst im Spiel
  (`docs/emotes.md`, gleiche Logik und Netzwerkwege). Dafür `emotes_while_playing = true` in der
  `info.tres` und `emotes_allowed_now()` im Minispiel: nur in `Phase.PLANE`. Nach dem Absprung sind
  die Tasten wieder für Inventar und Kampf frei, ein laufendes Emote endet dann sofort. Nur Optik.
- **Zone** (`br_zone.gd`, Tabelle `STAGES`): Bis 1:30 gibt es keine, die ganze Insel ist frei und nirgends rot (`is_active`,
  Joshs Wunsch); oben steht „Zone kommt in …“. 30 s vorher (`WARNING`) erscheint der erste Kreis auf der Minikarte, dann zieht der Rand von
  außerhalb der Küste herein (`START_RADIUS` umschließt auch die Ecken) und schrumpft in vier Stufen auf null (5:45). Jeder weitere
  Kreis steht ebenfalls vorher auf der Minikarte. Schluss ist spätestens nach 6 Minuten.
- **Wertung:** Reihenfolge des Ausscheidens; wer im selben Moment stirbt, teilt sich den Platz. Im Team
  zählt der Platz des Teams (des letzten, der steht), auch für die schon Ausgeschiedenen.
- **Teams:** Schüsse und Explosionen verletzen Mitspieler nicht. Mitspieler erkennt man an Name (auch
  durch Wände) und Stirnband, auf der Minikarte (rotes Kreuz = am Boden) und unten links.
- **Am Boden** (`br_revive.gd`, nur im Team): Wer auf 0 Leben fällt, solange ein Mitspieler steht, kriecht
  25 s lang. In der ersten Sekunde ist er geschützt (`DOWN_GUARD`): Treffer und Explosionen zählen nicht,
  und auch außerhalb der Zone läuft die Uhr nur normal. Ein Mitspieler hält 5 s lang E (die Uhr steht so lange), danach geht es mit 30 Leben und ohne
  Schild weiter. Jeder Treffer kostet 5 s; außerhalb der Zone läuft die Uhr doppelt so schnell. Treffer
  unterbrechen das Aufhelfen nicht, Loslassen, Weglaufen oder selbst Umfallen schon (Fortschritt weg).
  Steht niemand mehr, ist das ganze Team sofort raus. Der Abschuss zählt für den, der zu Boden gebracht
  hat, beim Erledigen durch Treffer für den letzten Schützen.
- **Karte** (`br_map.gd`): Insel, 254 × 254 m begehbar, aus fester Saat. Kleinstadt in der Mitte, Wald
  (NW), Schneeberg (NO), Western-Wüste (SW), Hafen (SO); 28 begehbare Häuser, Liste `HOUSES`.
  Gegen Schüsse quer über die Insel: Hügelrücken zwischen den Gebieten (`RIDGES`), hohe Deckung auf
  den langen Sichtlinien (`COVER`) und wenige Fenster (`_has_window`, neben einer Rampe hinter deren Fuß). Wer an der Karte etwas ändert,
  misst mit `godot --headless --path . res://tools/battle_royale_sicht.tscn` nach.
  Der dedizierte Server baut nur die Kollision. Im Log steht eine Prüfsumme: Sie muss bei Server und
  Clients gleich sein.
- **Große Insel ab 4 Spielern** (`br_map_big.gd`, Joshs Wunsch): doppelt so lang und doppelt so breit, also vierfache Fläche. Es zählen die
  Teilnehmer der Runde (`BIG_FROM`, auch Bots, wie bei Punkten und Teams), keine Zuschauer. Der Server legt sie beim Rundenstart
  fest; alle bauen danach dieselbe Insel, auch wenn jemand geht. Bei 2 und 3 Spielern bleibt die kleine, wie sie war.
  - Die kleine Insel ist ihr Südosten, mit denselben Koordinaten (die Mitte der großen liegt also bei -128/-128). Nichts ist gestreckt. Maße
    stehen an der Instanz (`area()`, `center`, `half`), nicht an den Konstanten von `br_map.gd`.
  - Zehn neue Orte mit eigenem Boden, eigenen Bauten, Haltestelle, Tafel und Namen: Vulkan, Flugplatz, Tempel, Kraftwerk, Rummel, Moor,
    Plattenbau (vier begehbare Hochhäuser), Koppel, Burg, Camping. Dazwischen Wege (`ROADS`), Rücken (`MORE_RIDGES`), Äcker und Kleines am
    Wegrand. Die Bilder sind in `br_scenery_big.gd`.
  - 120 Kisten und 180 Fundstellen statt 40 und 60 (`BIG_CHESTS`, `BIG_GROUND_SPOTS`), drei oder vier Lootdrops statt zwei oder drei.
  - Zone (`BIG_STAGES`): fünf Stufen, die erste ab 1:20, null bei 7:00. Der Rand läuft höchstens 4,2 m/s (Laufen: 6 m/s). Von der
    ungünstigsten Stelle sind es rund 220 m bis in den ersten Kreis, mit Umwegen 45 s; Zeit ist gut anderthalb Minuten. Schluss spätestens nach 7:15.
  - U-Bahn: Ring mit 16 Haltestellen (`MORE_STATIONS`, `BIG_RING`), 2,5 km, sechs Züge, damit man nicht länger wartet als auf der kleinen.
  - Tests: `tools/royale_gross_test.tscn` (Aufbau, Beute, Linie, Zone, Namen) und `tools/royale_gross_runde_test.tscn` (Bot läuft in die Zone, ganze
    Runde). Bilder beider Inseln: `tools/schau/royale_orte_rundgang.gd`. Wer etwas dazustellt, lässt danach den ersten laufen: Er meldet
    verstellte Eingänge, leere Flächen, Beute ohne Weg und Zierde ohne etwas Festes dahinter.
- **U-Bahn** (Joshs Wunsch): Ein Ring durch alle sechs Orte mit zwei Gleisen, je Richtung ein Zug mit drei Wagen, ein Umlauf gut zwei
  Minuten. Kein Knopf: Treppe hinunter (blaues U), bei offenen Türen hineinlaufen, an irgendeinem Halt hinauslaufen.
  - `br_metro_line.gd`: Strecke, Haltestellen, Fahrplan, reine Rechnung aus der Spieluhr. Wer später dazukommt oder zuschaut, sieht den Zug
    also von selbst richtig. Alle Türen auf der Seite eines Bahnsteigs öffnen von selbst (im Hauptbahnhof auf beiden Seiten), nie die
    zum Gegengleis. Mittelbahnsteig: See und Westerndorf; Seitenbahnsteige: Hafen, Berg und Wald; Hauptbahnhof unter der Stadt
    mit Mittel- und Seitenbahnsteigen und vier Gleisen, die im Dunkeln enden (Kulisse).
  - `br_metro.gd`: Kollision, Wagen und Regeln. **Netzpositionen:** Wer im Wagen steht, meldet seine Stelle im Wagen, nicht in der Welt
    (`to_net`, `to_world`, y je Wagen um 1000 m versetzt). Jeder Rechner setzt die Figur in seinen Wagen, deshalb schiebt Verzögerung
    niemanden durch Wand oder Boden. Dasselbe gilt für Schüsse aus dem Wagen, Beute und Kisten darin. Wer eine Position aus `_avatars` braucht,
    nimmt `position_of` (Welt), nie `_latest`.
  - Der Server entscheidet: ein- und aussteigen nur bei offenen Türen (`may_change`), sofort raus auf den Gleisen vor einem fahrenden Zug
    (`_run_over_tick`, auch im Team ohne Aufhelfen), Zonenschaden wie oben, Kisten im Zug (`server_ride_chest`: zwei zu Beginn, dann alle 50 s eine
    in einem leeren Wagen).
  - Unter der Erde wechselt die Kamera in die **Ich-Sicht** (`_update_first_person`), auch beim Zuschauen. `br_first_person.gd`
    zeigt dann beide Arme (Quader und Ärmel der gezeigten Figur) mit dem Gegenstand vor der Kamera: Griffe je Art in `GRIPS`, beim Nachladen
    holt die linke Hand ein Magazin (`MAGAZINES`). Alles ist auf 40 % verkleinert und entsprechend näher, damit es nicht in Wänden steckt.
    Ein neuer Gegenstand braucht einen Eintrag in `GRIPS`.
  - `br_metro_view.gd` mit `br_metro.gdshader`: Tageslicht gibt es unten nicht, der Shader rechnet Lampen und den Schein der Züge selbst.
    Gezeichnet wird nur, was man von hier sehen kann (`_show_near`): die eigene Haltestelle mit ihren Tunneln, im Tunnel beide Enden.
    Durchsagen sind Dreiklang und Text. Geräusche: von Josh ausgesucht, mit Caduceus erzeugt (`tools/ubahn_klaenge.sh`, Szenen in
    `tools/ubahn_klaenge/`). Am Bahnsteig läuft „Zug fährt ein“ mit Rollen und Bremse in einem Stück, im Zug Fahrgeräusch und Bremse einzeln.
  - `br_metro_detail.gd`: alle Feinheiten (Wandpfeiler, Unterzüge, Werbung, Linienpläne, Gleise, Tunnel, Zug außen und innen, Eingänge), reine Deko
    ohne Kollision. Sie hängt an Wand und Decke (höchstens 20 cm tief), liegt flach oder sitzt auf festen Teilen und landet im Netz ihrer Halle, ihres
    Tunnelstücks oder Wagens, kostet also kaum Zeichenaufrufe. Beide Züge teilen ihre Netze.
  - **Abfahrtsanzeiger** (`_draw_boards`): über jedem Bahnsteig, Ziel und Wartezeit in Sekunden; hat der Bahnsteig nur ein Gleis, nur dessen Zug.
  - Bots laufen um die Eingänge herum (`bot_avoid`) und gehen, wenn sie doch unten landen, wieder hinauf (`bot_way`).
  - Tests: `tools/royale_ubahn_test.tscn`, `tools/royale_ubahn_bild_test.tscn` (Arme, Anzeiger, Deko nie im Weg der Züge), über das Netz mit
    schlechter Leitung `tools/royale_ubahn_lauf.sh` (alle im Standardlauf). Prüffilm:
    `tools/schau/ubahn_rundgang.gd`, Stellen `bahn` und `hand`. Wer eine Haltestelle verschiebt, braucht oben einen freien Platz auf dem 2-m-Raster.
- **Aussehen** (nur Optik, getrennt von der Kollision): `br_map.gd` sagt, was wo steht und fest ist, und ruft je Teil ein
  passendes Bild in `br_scenery.gd` auf (`look`), das genau seinen Kasten füllt. Zierde ohne Kollision ist flach (unter 45 cm),
  hängt an etwas Festem oder hoch über den Köpfen; das prüft `tools/royale_optik_test.tscn` für jede Fläche und vergleicht die Kollision
  mit einer festen Prüfsumme (`SHAPES`). Zwei Fassungen im Einzelnen vergleichen: `tools/royale_kollision.tscn -- --datei X.txt`,
  dann `diff`.
  - Je Ort ein Wahrzeichen auf Stangen über einem Dach (`BrMap.SIGNS`, `landmark()`): Münze, Sendemast, goldener Thron, Schwimmring,
    Würfel, Baustellenschild, darunter der Ortsname. Dazu eigene Häuser: Fachwerk in der Stadt, Blockhütten im Wald und Schnee,
    Scheinfassaden in der Wüste, Beton und Container am Hafen.
  - Ein Material für alles Feste (`br_mesher.gd`, `br_surface.gdshader`): Die Art der Fläche (Putz, Ziegel, Fels …) steht in den Ecken,
    deshalb kostet eine 64-m-Kachel einen Zeichenaufruf. Einrichtung und Kleinteile je 32-m-Kachel bis 60 m, Bewuchs als MultiMesh bis 58 m
    (weniger bei niedriger Grafikqualität). Schatten wirft ein eigenes, grobes
    Netz (`cast`: Quader statt Fels, Kegel statt Tanne). Der Boden (`br_ground.gdshader`) malt Wege, Pflaster und Hafen selbst, dazu den Rand der
    Zone, alles draußen rötlich und kurz vorher den nächsten Kreis.
  - Zone `br_storm.gdshader`, Meer `br_sea.gdshader`, Himmel `br_sky.gdshader`, Schüsse, Einschläge und Bänder der Fallschirme in einem Netz
    (`br_effects.gd`). Die Karte ist ein Foto der Insel von oben, beim Laden aufgenommen (`_photo_map`).
- **Führung für Neulinge** (`br_guide.gd`): immer nur der nächste Schritt, siehe `docs/probephase-modi.md`, „Paket 6“.
- **Schlussbild:** Nach dem letzten Treffer 2,5 s später fährt die Kamera zum Sieger (`minigames/shared/finale.gd`), dann kommt die Ergebnistafel.
- **Ortsnamen** (`br_places.gd`, `PLACES`, auf der großen Insel dazu `MORE_PLACES`): sechs bzw. 16 Orte mit Stabreim, albern; im Englischen eigene Namen, keine
  Übersetzung. Jeder nennt etwas, das man dort sieht (Joshs Wunsch nach der neuen Optik): Münzbrunnen und Marktstände, Holzhütten mit
  Sägewerk, goldenes Klo auf dem Gipfel, Schwimmbahnen im Eis, pleitegegangenes Westerndorf, Kran am Kai. Wer einen Ort umbaut, prüft
  seinen Namen mit. Festgelegt sind sie nur dort: Karte, Tafeln über den Orten, Haltestellen und Durchsagen lesen sie von da. Sie stehen auf der großen Karte: Die Anzeige oben rechts ist groß, solange man in der Luft ist, und
  mit `map` (M, Controller Kreuz links) jederzeit. Die Schilder weichen Figuren, Kisten, Zonenkreisen und
  der Flugroute aus; im kleinen Fenster wird die Schrift größer. Auf der kleinen Karte stehen keine Namen, sie deckten
  sie zu. Test: `tools/royale_orte_test.tscn`.
- **Server** entscheidet über Flugphase, Zone, Leben und Ausscheiden. Gemeldete Positionen nimmt er
  nur an, wenn sie möglich sind (`_check_report`, `_check_ground`: Tempo, Kartenrand, Wände, Schweben),
  sonst setzt er die Figur zurück. Was schneller als normal bewegt (z. B. ein Rückstoß), muss dort
  berücksichtigt werden.
- **Waffen** (`br_rules.gd`, dort stehen alle Werte): Pistole, Maschinenpistole, Sturmgewehr,
  Schrotflinte, Sniper (mit Zielfernrohr) und Raketenwerfer. Jede gibt es in **Seltenheitsstufen**:
  grau −10 % Schaden, grün −5 %, blau wie in der Tabelle, lila +5 %, gold +10 %. Pistole nur bis blau,
  Sniper nur lila und gold, Raketenwerfer immer gold. Erst wird die Waffe gewürfelt (`chance`), dann
  die Stufe (`RARITY_WEIGHTS`). Die Sniper (4 %) und der Raketenwerfer (2 % der Waffen) sind selten, die Sniper feuert höchstens alle 2,2 s. Die Farbe der Stufe leuchtet an der Waffe, am Boden und im Inventar.
- **Inventar:** Platz 1 ist das Messer, dazu 5 Plätze für alles (Tasten 1–5; das Messer wählt die Aktion `melee`, Standard F). Munition ist unbegrenzt
  (Raketenwerfer: 5 Raketen). Ist es voll, tauscht Aufheben den gewählten Platz; mit dem Messer in der
  Hand bleibt der Gegenstand liegen. Hält man das Messer, kommt Aufgehobenes gleich in die Hand. Wer
  ausscheidet oder geht, lässt alles fallen, nur das Messer nicht. **Aufheben-Sperre:** Was jemand
  selbst ablegt (G oder beim Tauschen), hebt er `PICKUP_LOCK` (1,5 s) lang nicht wieder auf: der Server
  lehnt es ab (`_locks` in `br_loot.gd`), der Rechner des Spielers bietet es nicht an (`_rpc_lock`), so
  geht anderes in Reichweite vor. Alle anderen dürfen es sofort nehmen.
- **Messer** (`Rules.KNIFE`, Art `knife`, immer grau): hat jeder ab dem Absprung fest auf dem ersten Platz (Taste `melee`, Standard F; die Beuteplätze heißen 1–5). Nicht
  ablegbar, nicht verschiebbar, nie in Kisten, am Boden oder in Lootdrops. Linksklick (gedrückt halten
  geht auch) sticht: 20 Schaden, alle 0,6 s. Der Server trifft den nächsten Gegner, dessen Trefferzone
  (dieselbe Kapsel wie für Schüsse) höchstens 1,6 m vor der Brust liegt, in einem Kegel von ±60° zur
  Blickrichtung und ohne Wand dazwischen (`_server_stab`). Animation: `Character.strike()` (ausholen
  über die Schulter, diagonal durchziehen, Rumpf dreht mit), dazu ein Lichtbogen und ein Zischen. Bots
  nehmen es ohne Schusswaffe oder wenn ein Gegner direkt vor ihnen steht.
- **Umsortieren** (`br_inventory.gd`): Tab öffnet das Inventar, Tab, ESC oder ein Klick daneben schließt
  es (wer Tab hält, schließt mit dem Loslassen). Ziehen tauscht zwei Plätze, ein Klick nimmt den Platz in
  die Hand, 1–5 über einem Gegenstand legt ihn auf diesen Platz (das Messer bleibt auf seinem Platz, Taste F). Laufen geht weiter, Schießen und Kamera
  ruhen. Den Tausch prüft der Server (`server_swap`); was man hält, bleibt in der Hand, Nachladen und
  Heilen laufen weiter. Beim Umfallen, Ausscheiden, Aufhelfen und Rundenende geht es von selbst zu.
- **Vorschaubilder** (`br_icons.gd`): entstehen beim Laden einmal aus den Modellen in `br_models.gd`,
  für jede Art in `Rules.KINDS` und jede Stufe. Ein neuer Gegenstand braucht also kein eigenes Bild. Je seltener eine Waffe am
  Boden, desto höher ihre Lichtsäule (`BEAM`).
- **Gegenstände:** Granate (2,5 s Zünder, Wurf mit 18,4 m/s plus 3,7 m/s nach oben), Verband, Verbandskasten, Schildtrank (mit 40 % der häufigste Fund); beim Heilen ist man
  langsam. Der Schild fängt Schaden zuerst ab, nur die Zone geht an ihm vorbei.
- **Flugbahn der Granate** (`br_throw_preview.gd`): `primary` halten (oder `aim`) zeigt den Bogen und einen Ring am ersten
  Aufprall, Loslassen wirft; ein kurzer Druck wirft gleich. Platzwechsel, Inventar oder Menü brechen ab, ohne zu werfen. Nur der
  Werfer sieht es. Gerechnet wird mit demselben Schritt wie beim echten Wurf (`throw_path`, `_grenade_step` in `br_combat.gd`).
- **Controller:** `PadPlay` mit eigener Belegung: LB/RB wechselt den Platz (`_pad_slots`), Steuerkreuz hoch Messer, runter ablegen.
  **Inventar am Controller:** Steuerkreuz rechts öffnet es, darin wählt das Steuerkreuz (oder LB/RB) einen Platz, A nimmt ihn in die Hand, X hebt
  auf und setzt ab (Tausch), Y legt ab, B oder Start schließt. Solange meldet `pad_play.gd` keinen Knopf ans Spiel (`window_open`), nur der linke
  Stick läuft weiter; was beim Schließen noch gedrückt ist, zählt erst nach dem Loslassen.
- **Beute** (`br_loot.gd`): 40 Kisten (je eine Waffe und ein Gegenstand) und 60 Fundstellen. Die Plätze
  stehen fest, den Inhalt würfelt der Server jede Runde neu; übers Netz gehen nur Änderungen.
- **Lootdrops:** zwei oder drei je Runde (`DROP_TIMES`), am Fallschirm in den Kreis, in den die Zone
  als Nächstes schrumpft. Angesagt, mit Rauchsäule und als goldenes Quadrat auf der Minikarte.
  Darin: immer eine lila oder goldene Waffe und Heilung oder Schild.
- **Lauftempo:** 93 % des üblichen (`RUN_SPEED`, rund 6 m/s), beim Zielen und Heilen noch weniger.
- **Kampf** (`br_combat.gd`): Clients schicken nur Wünsche (schießen auf Punkt X, aufheben ...). Der
  Server prüft Phase, Feuerrate, Munition, Reichweite und Wände und rechnet Streuung und Treffer.
- Tests: `godot --headless --path . res://tools/battle_royale_test.tscn`, über das Netz
  `[TEAM=2] tools/battle_royale_lauf.sh AUSGABEORDNER PORT BOTS`; das Inventar mit Server und zwei
  Clients: `tools/royale_inventar_lauf.sh AUSGABEORDNER`. Optik und Führung: `tools/royale_optik_test.tscn`. Ganze Runden mit Bots in
  einem Prozess: `tools/royale_messreihe.tscn` (solo und mit Teams). Prüfbilder (Orte, Häuser, Gefecht, Zone, Karte …, mit Zeichenaufrufen):
  Lagen in `tools/schau/battle_royale.gd`; Film: `tools/royale_film.tscn`, ohne Schrift
  für Lade-Clip und Vorschauvideo `tools/royale_still_film.tscn` (je Film höchstens rund 10 s aufnehmen).

## Tung Tung Tung Sahur

- Nur solo, ab 2 Spielern (`minigames/tung_sahur/`; Spielerzahl nach oben nicht begrenzt, getestet
  mit 12). Ein zufälliger Spieler ist **Tung Tung Tung Sahur**, der Jäger mit dem Baseballschläger.
  Alle anderen sind die Gejagten und laufen über einen Bahnsteig. Wen der Schläger trifft, fliegt
  wie ein Baseball davon (hohe Flugbahn mit Leuchtspur, am Ende liegt er auf dem Boden) und ist
  raus. Der Jäger steht die ersten 4 s still, damit die Gejagten loslaufen können.
- **Zeit:** 10 s Grundzeit plus 10 s für jeden anwesenden Spieler, der Jäger zählt mit
  (`Tung.time_limit`, 2 Spieler = 30 s, 12 Spieler = 130 s). Erwischt der Jäger alle, gewinnt er; sonst gewinnen die Überlebenden
  gemeinsam. Danach zählt, wer länger durchgehalten hat; der Jäger ist bei Misserfolg Letzter.
  Verlässt der Jäger das Spiel, gewinnen die Überlebenden; sind alle Gejagten weg, der Jäger.
- **Jäger, Steuerung:** Linksklick schlagen (Kegel von 160° bis 2,8 m, 0,9 s Abklingzeit, danach
  kurz langsamer), **Q Trommeln** („Tung Tung Tung“: alle Gejagten 4 s auf halbe Geschwindigkeit,
  orange Leuchten, Trommelklang, Bildblitz, 20 s Abklingzeit), **Rechtsklick Schläger werfen**
  (22 m weit mit 30 m/s, prallt an Säulen und Wänden ab, trifft jeden Gejagten auf dem Weg und
  fliegt dann zum Jäger zurück; solange er weg ist, kann der Jäger nicht schlagen; 10 s
  Abklingzeit ab der Rückkehr). Auch der Schlag geht nicht durch Säulen, Automaten oder den Kiosk
  (`_free_line`, Strahl von Brust zu Brust). Der Jäger ist 10 % schneller, glüht rot und blickt immer in
  Kamerarichtung.
- **Zug** (`tung_zug.gd`): Alle 25 s (`INTERVAL`, der erste bei 25 s) fährt auf dem freien Gleis 2 ein Zug durch, abwechselnd
  aus beiden Richtungen. 3 s vorher (`WARN`) kommen Gong, Meldung und blinkende rote Kanten, dann ist er in 2 s durch. Wer
  im Gleis steht, wird auf den Bahnsteig geschleudert, **niemand scheidet dadurch aus**. Der Jäger sitzt danach 2 s fest
  (`TRAIN_STUN`, nicht in der Schonzeit nach einer Falle); ein Gejagter ist 1,5 s sicher vor Schlag und Wurf
  (`TRAIN_SAFE`, leuchtet weiß), damit der Zug dem Jäger niemanden zuwirft. Kann der Zug vor dem Ende der Runde nicht
  mehr ganz durchfahren, kommt er nicht (bei 4 Spielern also nur einmal). Der Server gibt ihn frei (`_rpc_train`) und prüft
  die Treffer (`_rpc_train_hit`); erst nach 0,12 s im Zug zählt einer (`TRAIN_GRACE`, Laufzeit im Netz). Den Stoß führt der
  Rechner aus, der die Figur steuert.
- **Letzte 10 Sekunden** (`FINAL_TIME`, `_rpc_final`): Der Jäger läuft mit 1,15 statt 1,1 (`FINAL_SPEED`). Ein Gejagter kommt mit
  Boost im Schnitt auf 1,12, mit 5 m Vorsprung entkommt er also weiter.
- **Nähe spüren** (`tung_naehe.gd`, nur auf dem Rechner des Gejagten): Ab 14 m zum Jäger, auch wenn er
  hinter einer Säule steckt, glüht der Bildrand rot und das Herz klopft, bis 4 m immer kräftiger und
  schneller (1,05 bis 0,42 s). Der Ton entsteht im Code.
- **Anzeige** (`tung_hud.gd`): Fähigkeiten als Ringe (`HudKit.Ring`) mit Taste und Restzeit, beim Jäger Schlagen,
  Trommeln und Werfen, bei Gejagten Boost und getragene Falle, bei Ausgeschiedenen die Durchsage. Grau heißt: geht gerade nicht (Schonzeit,
  festgesetzt, Schläger unterwegs, keine Falle). Oben `HudKit.Clock` mit der Zahl der Gejagten und `HudKit.Heads` (erst der
  Jäger, dann alle anderen, wer raus ist, durchgestrichen); Hinweise und Meldungen sind Tafeln (`TungHud.Plate`).
- **Durchsagen:** Wer raus ist, löst mit der Sprungtaste eine Bahnhofsdurchsage aus (Dreiklang, einer von acht Texten in
  `SAYINGS`, auf der Abfahrtstafel und rechts in den Meldungen). Der Server würfelt den Text, er ist für alle derselbe und sagt nicht,
  von wem er kommt und wo jemand steckt. Eine Sperre für alle zusammen (`SAY_COOLDOWN` 12 s), die erste 4 s nach dem
  Ausscheiden, keine während Zugwarnung und Durchfahrt und keine in den letzten 10 Sekunden.
- **Führung für Neulinge:** Wer noch nie eine Falle benutzt hat, sieht als Gejagter einen Pfeil zur nächsten vollen Kiste (eine beim Jäger
  oder im Gleisbett kommt zuletzt) und mit der Falle in der Hand, wie man sie einsetzt. Nach der ersten kommt sie nie wieder.
- **Schlussbild:** 4 s mit `minigames/shared/finale.gd`, erst danach kommt die Ergebnistafel. Die Wertung steht vorher
  fest (`finish_after`): Weggang ändert nichts mehr, das Zeitlimit beendet das Bild sofort. Längste Runde
  130 s + 4 s bei `max_duration` 220 s. Überleben mehrere, steht dort „Gemeinsamer Sieg: Die Gejagten“ (`group_name`).
- **Server entscheidet:** Clients schicken nur „schlagen“, „trommeln“, „werfen“ (`_rpc_swing`,
  `_rpc_drum`, `_rpc_throw`). Der Server prüft Absender (nur der Jäger), Phase, Schonzeit,
  Abklingzeit und Reichweite an den Positionen, die er kennt, und erklärt dann Treffer. Den Flug
  des Schlägers rechnet nur der Server (mit Strahl gegen die Wand), die Clients bekommen die
  Position. Die Flugbahn der Weggeschlagenen rechnet jeder Rechner selbst aus Startort und
  Richtung (`FLY_H`, `FLY_V`, `FLY_G`), sie sieht überall gleich aus. Ein dedizierter Server
  zeichnet nichts davon.
- **Fallen und Boost für die Gejagten** (gegen einen zu starken Jäger): Auf der Karte liegen
  **versteckte Kisten** (`Map.CRATE_SPOTS`, 8 feste Plätze hinter Aufzugschächten, Automaten, Kiosk und
  Gepäckwagen, zwischen Zugwagen und im Gleisbett; keine Leuchtfarbe, kein Hinweis). Je Runde würfelt
  der Server die Plätze (3 Kisten bei 2 Spielern, alle 3 Spieler eine mehr, höchstens 6) und je
  Kiste eine **zufällige Falle**. Wer als Gejagter bis auf 1,4 m herangeht, nimmt sie auf (immer nur eine;
  der Jäger nimmt keine). Eine leere Kiste füllt der Server nach 30 s neu. Benutzen mit der Aktion
  `primary` (Linksklick):
  - **Fangnetz** (zum Werfen): fliegt mit 24 m/s geradeaus in Kamerarichtung bis 20 m, wird von
    Säulen und Wänden abgefangen und trifft den Jäger bei 1,25 m Abstand zur Körpermitte.
  - **Bärenfalle** (zum Auslegen): liegt sichtbar für alle am Boden (auch wer beim Legen springt), ist nach 1 s scharf und schnappt
    zu, wenn der Jäger bis auf 1,15 m herankommt (Springen darüber hilft).
  Eine Falle **setzt den Jäger 5 s fest**: keine Bewegung, kein Schlag, keine Trommel, kein Wurf; Sterne
  über dem Kopf, blaues Leuchten, Meldung für alle. Danach ist er **3 s gefeit** (Fallen wirken nicht
  und das Netz fliegt durch), damit niemand ihn dauerhaft sperren kann. Die Zeit läuft währenddessen
  weiter. Außerdem hat jeder Gejagte einen **Boost** auf die Taste „Sprinten / Dash“ (Shift): 1,2 s
  mit 1,5-facher Geschwindigkeit, dann 5 s Abklingzeit (ein gedrosseltes Tempo durch die Trommel
  wirkt weiter mit). Der Jäger hat keinen Boost. Werte: Konstanten `STUN_TIME`, `STUN_IMMUNE`, `NET_*`,
  `MINE_*`, `CRATE_*`, `BOOST_*` oben in `tung_sahur.gd`. Töne: vorhandene (`item`, `rempler`,
  `druck`, `zischen`, `gong`, `boost`).
  Der **Server entscheidet**: Clients schicken nur `_rpc_use_trap` (Blickrichtung) und `_rpc_boost`; der
  Server prüft Absender, Phase, Besitz einer Falle und Abstand zwischen Anfragen (`allow_request`),
  rechnet Aufnehmen, Netzflug, Zuschnappen und Betäubung und meldet jedes Ereignis per RPC. Das Netz
  fliegt auf den Clients nur als Optik von Startpunkt und Richtung aus; Treffer und Ende kommen vom
  Server. Der Jäger bekommt `controls_enabled = false` und kann die Fähigkeiten auch lokal nicht auslösen.
- **Karte** (`tung_map.gd`, nur Maße, Plätze und Kollision, ohne Zufall): Bahnsteig 64 × 12 m mit zwei Gleisen (Sprung hinunter und
  wieder hinauf, rund 1 m), einem stehenden Zug auf dem einen Gleis (Lücken zwischen den Wagen
  zum Durchschlüpfen; das andere führt an beiden Enden in einen Tunnel, dort fährt der Zug durch), 14 Säulen in zwei Reihen, Bänken,
  Automaten, Mülleimern, Gepäckwagen, Kiosk und Aufzugschächten. Hinter den Mauern liegt Boden, damit die Weggeschlagenen
  landen können. Spielerzahl-unabhängige Startplätze in einer Reihe über den Bahnsteig.
- **Aussehen:** Nachtbahnhof um 3:33 Uhr (`bahnhof.gd`, auf dem dedizierten Server ohne Wirkung). Gekachelte Halle mit Stahlbögen und Glasdach;
  Himmel, Mond, Wolken, Regen und die Dächer der Stadt rechnet `hallenglas.gdshader` aus der Blickrichtung, dahinter ist kein Raum.
  Blickfang ist die Uhr an der Stirnwand (eine kleinere hängt gegenüber über der Abfahrtstafel): Ihr langer Zeiger ist die Restzeit, eine
  Umdrehung je Minute, der rote Bogen vor der Zwölf sind die letzten zehn Sekunden. Boden und Wände: `fliesen.gdshader`. Säulen,
  Kiosk, Automaten und Möbel (`bahnhof_moebel.gd`) füllen genau die Kästen aus `tung_map.gd`; was darüber hinausragt, liegt über den Köpfen.
  Beide Züge sind dasselbe Modell (`zug_modell.gd`), in den Fenstern sitzen Reisende als Schattenriss (`zugfenster.gdshader`), auf den
  Galerien wartet das Publikum (`shared/crowd.gd`). Alles zusammen sind wenige große Meshes mit Eckfarben; echtes Licht kommt von
  den sechs Pendellampen und einem Licht am Zug, dazu kurz der Scheinwerfer und zwei rote Lichter bei der Durchfahrt.
  Die Halle spielt mit: Trommel (Licht bricht ein, Wetterleuchten, Tauben fliegen auf), Zugwarnung (Signale und Gleisschilder blinken, Tafel klappt um),
  Durchfahrt (Lampen pendeln, Zeitungen wirbeln), Treffer (die Reisenden schrecken hoch, der Weggeschlagene fliegt durchs Glas), letzte
  zehn Sekunden (Strom flackert, Mond und Uhren werden rot). Das Umgebungslicht bleibt dabei immer gleich, damit auch dunkle Ecken lesbar sind.
- **Verwandlung:** Der Jäger wird für alle sichtbar zu Tung Tung Tung Sahur (`tung_look.gd`): Holzklotz
  mit Rinde, Jahresringen, Astloch und Zweig als Rumpf, dünne Stockarme und -beine mit Zweigfingern und Wurzelfüßen (`sway` lässt ihn beim
  Laufen wanken, das ruft nur dieser Modus auf; in der Mongo-Küche steht derselbe Sahur ohne), das Holzgesicht der Kosmetik „Triple-T“
  (`assets/kosmetik/triple_t.json`) statt Kopf und Hut. Jeder Rechner baut es selbst aus der
  Jäger-Angabe, die schon über `_rpc_begin` kommt; ein dedizierter Server zeigt nichts. Beim
  Verlassen der Szene wird zurückverwandelt (`TungLook.revert`).
- **Erfolg „Triple-T“:** Jeder Treffer des Jägers (Schlag oder Wurf) zählt dem Konto als
  `tung_hits` (`PlayerProfiles.server_count`, gespeichert wie die anderen Zähler im Konto-Dienst).
  Gäste und Treffer gegen das eigene zweite Fenster zählen nicht. Bei 25 Treffern insgesamt schaltet
  das Gesicht „Triple-T“ frei (`{"type": "tung_hits", "count": 25}`).
- Bots: Gejagte laufen vom Jäger weg und weichen seitlich aus, der Jäger läuft zum Nächsten,
  schlägt in Reichweite, wirft auf 6–16 m und trommelt.
  Gejagte Bots holen sich bei Abstand eine Kiste auf dem Bahnsteig (nicht im Gleisbett), werfen das Netz
  bei freier Sicht auf 3–18 m, legen die Bärenfalle bei 3,5–12 m Abstand und zünden bei unter 5,5 m den Boost.
  Kommt der Zug, treten alle Bots vom Gleis zur Seite und laufen nicht wieder hinein (`_bot_mind_train`), ein Gejagter auf
  die Seite, auf der der Jäger nicht ist.
- Töne: `tung_trommel`, `tung_schlag`, `tung_wurf` (mit `tools/sounds_erzeugen.py` erzeugt).
  Den Dreiklang der Durchsage und den Herzschlag rechnet der Code. Vorschauvideo, Lade-Clip und Menübild: `tools/tung_film.tscn`.
- Tests: `godot --headless --path . res://tools/tung_sahur_test.tscn` (Regeln mit 12 Spielern:
  Schlag, Kegel, Abklingzeiten, Flug, Trommel, Wurf, Ende, Zeit, Weggehen, Verwandlung, Treffer-Zähler, Kisten,
  Fangnetz, Bärenfalle, Betäubung und Schonzeit, Boost), `res://tools/tung_sahur_spannung_test.tscn` (Schlag und Wände,
  Falle im Sprung, Bildblitz, Nähe, Ringe, Durchsagen, Kulisse, Schlussbild samt Weggang und Zeitlimit),
  `res://tools/tung_sahur_zug_test.tscn` (Zug: Zeitplan, wen er trifft, Wurf, Schutz, Betäubung; Endspurt; Bots) und über das Netz
  `tools/tung_sahur_lauf.sh AUSGABEORDNER [PORT [BOTS]]` (Server und Bots: derselbe Jäger,
  dieselben Flüge, Trommeln und Würfe sowie gleich viele Kisten, Netze, Fallen, Festsetzungen, Boosts, Züge und Zugtreffer auf jedem Rechner, dasselbe Ende).

## Kaiju-Alarm

- Nur solo, 2 bis 12 Spieler (`minigames/kaiju_alarm/`): **einer gegen alle.** Ein Spieler ist das
  Monster, seine Figur ist 14-mal so groß (rund 28 m) und trägt Korallen, Schwanzflosse, Klauen und
  eine Laterne an der Stirn (`riesen.gd`). Alle anderen sind die Armee. Wer das Monster ist, entscheidet die Rundensaat
  (`GameManager.round_seed`), deshalb weiß es jeder Rechner schon in `setup()`.
- **Stadt** (`kaiju_rules.gd`, auf jedem Rechner aus derselben Saat): 5×5 Blöcke mit je bis zu vier
  Häusern (6 bis 26 m hoch, in der Mitte höher), Straßen dazwischen, in der Mitte ein Platz mit
  Brunnen. Lebenspunkte je Haus 40 + 5 je Meter Höhe. Häuser haben einen Kollisionskasten auf Ebene 3
  (Wert 4): Soldaten und Panzer laufen dagegen, Monster und Mecha laufen hindurch. Ein Haus mit 0
  Lebenspunkten stürzt ein und hält ab diesem Augenblick nicht mehr auf, der Schutthaufen ist nur Bild.
- **Schaden an den Häusern** (`kaiju_schaden.gd`, nur Bild und Ton, nicht auf dem dedizierten Server): Die Stufe folgt allein aus den
  Lebenspunkten, die ohnehin übertragen werden. Wo ein Haus bricht, hängt nur vom Haus ab (`plan_of`, feste Saat aus Lage und Höhe),
  also sieht jeder Rechner dasselbe, auch wenn Meldungen gebündelt ankommen.

  | Rest der Lebenspunkte | Stufe | Bild |
  |---|---|---|
  | über 92 % | heil | unverändert, eigenes Material wie bisher |
  | bis 92 % | Risse | Rissnetz, abgeplatzter Putz, gesprungene Scheiben, alle Lichter aus |
  | bis 62 % | Bruch | zwei gegenüberliegende obere Ecken fehlen (man sieht in die Zimmer), Dachaufbauten weg, zwei Löcher in den Wänden |
  | bis 35 % | Brand | eine Ecke reißt weiter auf, drei Löcher, Ruß, Feuer hinter Fenstern, Flammen und Rauchsäule |
  | 0 | eingestürzt | zerbricht in 3 bis 5 Stücke, Staubring, Brocken, niedriger Schutthaufen mit Glut |

  Obergrenzen: höchstens 8 Häuser zeigen Flammen und Rauch (`MAX_BURNING`, weitere sind verrußt mit Glut), höchstens 4 zerbrechen
  zugleich (`MAX_FALLING`, ein fünftes beendet das älteste). Bruchstellen, Schutt, Rauch, Flammen, Staub und Brocken sind je ein
  MultiMesh für die ganze Stadt (Netze in `kaiju_teile.gd`), bewegt in Shadern (`shader/`), ohne Lichter und ohne neue Knoten im Spiel.
  Test: `tools/kaiju_schaden_test.tscn`, Prüfbilder: Lagen `haus_…`, `stadt_…` und `sicht_…` in `tools/schau/kaiju_alarm.gd`.
- **Aussehen:** `hafenstadt.gd` baut Häuser (fünf Stile, Läden, Dachgärten, Leuchtreklamen), Straßen, Parks, Basis, Flugfeld, Hafen und Berge;
  jedes Haus bleibt im Grundriss seines Kollisionskastens, Autos, Bäume und Laternen sind nur Bild. Fenster sind einfache Flächen, weil es Tausende
  sind. `riesen.gd` enthält den Baustellen-Mecha (Helm, Baggerschaufel, Abrissbirne; Knoten LegL/R, ArmL/R) und das Tiefseeungetüm.
- **Monster:** Linksklick Prankenhieb (15 m, 60° zu jeder Seite, 1 s), Rechtsklick Laternenstrahl (80 m, quer
  durch alles bis zum Boden, alle 11 s, ab 3 Soldaten 10 s, ab 6 Soldaten 9 s, lädt erst auf, siehe unten), Leertaste Stampfen (Fußsoldaten bis 10 m, Fahrzeuge und Häuser bis
  16 m, 6 s). Durchs Haus laufen zerstört es langsam (12 je Sekunde).
- **Lebenspunkte des Monsters** (`monster_hp`, `MONSTER_HP_STAGES`): bis 4 Soldaten 400 + 300 je Soldat, bei 5 und 6 Soldaten
  1400 + 300 je Soldat, ab 7 Soldaten 100 + 600 je Soldat. Soldaten sind alle Spieler außer dem Monster:

  | Spieler | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 |
  |---|---|---|---|---|---|---|---|---|---|---|---|
  | Lebenspunkte | 700 | 1000 | 1300 | 1600 | 2900 | 3200 | 4300 | 4900 | 5500 | 6100 | 6700 |

  Ab 6 Spielern sind sie so gewählt, dass das Monster gegen Bots (mittel) etwa jede dritte Partie gewinnt (vorher bei
  8 Spielern keine von 60). Eine Partie dauert dort im Mittel rund 90 s. Neu messen lässt sich das am schnellsten mit
  einem Lauf bei riesigen Lebenspunkten: Der Schaden bis zum Fall der Stadt ist je Saat die Schwelle zum Sieg.
- **Aufladung des Strahls** (`BEAM_CHARGE`, 0,7 s): Mit dem Klick stehen Stelle und Richtung fest, das Monster bleibt beim
  Laden stehen, hauen und stampfen kann es weiter. Der Server schickt die Ladung an alle (`_rpc_beam_charge`), jeder Rechner
  zeigt dieselbe Ankündigung (`kaiju_strahl.gd`): Die Laterne glüht auf (Ton `laser_laden`), eine dünne Linie zeigt den
  Weg durch die Luft, und am Boden liegt ein roter Streifen, wo der Strahl tief genug ist, um zu treffen; sein heller Kern
  wächst bis zum Schuss. Wer in der Bahn steht, liest „Der Strahl zielt auf dich! Weg da!“. Erst nach der Ladezeit prüft
  der Server, wer noch in der Bahn ist (`_fire_beam`). Zu Fuß trifft es bis 2,5 m neben der Mitte (so breit ist der sichtbare
  Strahl; mit 0,2 s Reaktion kommt man auch aus der Mitte heraus), Panzer und Flugzeuge bis 3,5 m, den Mecha bis 6,5 m.
  Endet die Runde beim Laden, verpufft der Strahl. Die Abklingzeit (`beam_cooldown`, vor der Aufladung 12 s) ist mit
  ganzen Bot-Partien so gewählt, dass das Monster nicht seltener gewinnt und nicht weniger Stadt umwirft als vorher.
- **Armee:** Soldaten schießen mit dem Gewehr (4 Schaden, 0,4 s, 70 m; Häuser halten Schüsse auf).
  Jedes Fahrzeug entert man **allein** mit E (Benutzen); ein freies Fahrzeug in Reichweite leuchtet
  grün (`TankVehicle.highlight`), sein Schild und die Hinweiszeile zeigen „E: einsteigen“
  (`_boardable_near`, dieselbe Regel auf Server und Client). E steigt auch wieder aus.
  Nach jedem Wechsel gilt 1,5 s Sperre (`SWITCH_LOCK`); 2 s unverwundbar ist man nur nach dem Einsteigen und
  bei der Rückkehr, nicht nach dem Aussteigen.
  - **Panzer** (Basis im Süden, 2, ab 6 Soldaten 3; 80 Lebenspunkte, Kanone 20 Schaden alle 1,6 s): die
    Panzer-Vorlage ([`docs/panzer.md`](panzer.md)). W/S Gas mit Schwung (bis 12 m/s, rückwärts 6),
    A/D drehen die Wanne (auch im Stand), der Turm dreht mit begrenztem Tempo zur Maus, das Rohr hebt
    sich mit. Geschossen wird, wohin das Rohr gerade zeigt (grüner Kreis), nicht wohin die Kamera
    schaut. R (Nachladen) wechselt die Lackierung (Oliv, Wald, Wüste, Winter, Nacht, Tiger,
    Spielerfarbe); ohne Wahl hat jeder Spieler eine feste. Die gewählte bleibt für die nächsten
    Runden (nur im Speicher). Abgestellte Panzer behalten Platz, Richtung und
    Schaden, man steigt daneben aus.
  - **Flugzeug** (Flugfeld im Südwesten, 2): fliegt wie im Minispiel „Flieger“
    (`minigames/shared/plane_flight.gd`, Drehraten aus `flieger.gd`, Tempo 15–32 m/s für die kleine
    Karte): Die Maus zeigt den Kurs (Kamerablick), das Flugzeug nickt, giert und rollt selbst dorthin,
    W/S Gas, A/D rollen. Geparkt steht der Standard-Doppeldecker; wer einsteigt, fliegt **sein
    Flugzeug aus der Kosmetik** (`Biplane`, Platz „plane“, wie im Flieger, mit seiner Figur im Cockpit).
    Raketen 12 Schaden suchen sich das Monster, wenn es vorn liegt; 30 s Treibstoff, dann landet es von
    selbst. Boden, Häuser und das Monster selbst bringen es zum Absturz (meldet der Pilot, 1,5 s nach dem
    Start nicht). Außerhalb der Karte oder über 75 m fliegt der Autopilot zurück.
  - **Mecha** (Plattform im Südosten): 220 Lebenspunkte, läuft durch Häuser, schlägt aus 15 m für 35 zu.
    Nach dem Aussteigen steht er 5 s später wieder auf der Plattform.
  Fußsoldaten und Flugzeuge fallen beim ersten Treffer, Panzer und Mecha nach ihren Lebenspunkten. Wer
  fällt, ist 5 s später zu Fuß zurück in der Basis (danach 2 s unverwundbar). Kaputte Fahrzeuge
  kommen wieder (Panzer 20 s, Flugzeug 15 s, Mecha 35 s).
- **Lebensbalken des Monsters:** blitzt bei jedem Treffer hell auf und wackelt kurz, ein heller Rest
  zeigt den gerade verlorenen Teil und läuft langsam nach.
- **Rückmeldung** (`kaiju_melder.gd`, nur auf dem eigenen Rechner, ohne Einfluss auf die Regeln): Kreuz und Ton beim eigenen
  Treffer, roter Bogen zur Richtung des eigenen Schadens (auch am Monster; ein Absturz zeigt einen Kreis ohne Richtung). Soldaten sehen
  „Dein Schaden 420 · Platz 2“ (Platz unter den Soldaten, danach wird die Armee bei einer Niederlage und in der letzten Runde gewertet). Die Startmeldung nennt die
  Rolle („Du bist das MONSTER!“ bzw. „Haltet das Monster auf!“), jede Rolle hat beim ersten Mal ihre eigene Karte. Wer noch nie
  eingestiegen ist, sieht einen Pfeil zum nächsten freien Fahrzeug, bis er das erste Mal in einem sitzt (auch nach dem Wiedereinstieg); alle anderen
  finden sie an den gewöhnlichen Schildern. Fehlen dem Monster noch 10 % der Stadt, heult einmal
  die Sirene; die letzten 10 s ticken; unter 30 % Lebenspunkten dampft das Monster.
- **Schlussbild** (`kaiju_schluss.gd` mit `minigames/shared/finale.gd`, 4 s vor der Ergebnistafel): Gewinnt die Armee, fällt das Monster
  dorthin um, wo am wenigsten steht, sonst brüllt es. Die Kamera sucht sich eine Stelle ohne Häuser im Blick. Längste Partie
  200 s + 4 s, `max_duration` bleibt 240 s. Ist das Monster nicht mehr da, zeigt das Bild die Soldaten.
  Die Armee gewinnt gemeinsam: Dann steht dort „Gemeinsamer Sieg: Die Armee“ (`group_name`), kein Gleichstand. In der letzten
  Runde steht dort der Soldat mit dem meisten Schaden.
- **Sieg:** Ist die Hälfte der Stadt (nach Lebenspunkten) kaputt, gewinnt das Monster; fällt es,
  gewinnt die Armee gemeinsam (alle teilen den ersten Platz, das Monster ist Letzter). Gewinnt das
  Monster, kommt die Armee nach Schaden am Monster dahinter. Zeitlimit 150 s + 5 s je Spieler über
  zwei; läuft es ab, gewinnt, wer seinem Ziel näher ist (Anteil zerstörter Stadt am Ziel gegen
  Anteil verlorener Lebenspunkte). Rekord: meister Schaden eines Soldaten (je Besetzung).
- **Letzte Runde einer Partie** (`GameManager.is_last_round`, Nutzervorgabe: jeder muss realistisch mehr Punkte als alle anderen
  holen können): Gewinnt die Armee, wird sie nach Schaden am Monster gereiht, gleicher Schaden teilt den Platz, das Monster bleibt
  Letzter. Die Startmeldung der Soldaten sagt es an. Alles andere bleibt gleich. Test: `tools/kaiju_melder_test.tscn`, Prüfbilder:
  `tools/modus_schau.tscn` mit `--letzte`.
- **Netzwerk:** Laufen, Fahren und Fliegen sind client-autoritativ (`AvatarSync`: Position und
  Richtung, ohne Vorhersage; im Panzer und im Flugzeug ist die Physik der Figur aus, das Spiel bewegt
  sie selbst). Dazu meldet der Fahrer 10-mal je Sekunde unzuverlässig Turm und Rohr bzw. Nase und
  Rollen des Flugzeugs (`_rpc_pose`, nur Optik, der Server reicht es weiter). Die Lackierung geht
  zuverlässig über den Server an alle (`_rpc_tank_skin`). Der Server prüft jeden Schuss und jeden Angriff (Abklingzeit,
  Einheit, Reichweite, Häuser im Weg) mit den zuletzt gemeldeten Positionen und rechnet allen Schaden.
  Häuser gehen gebündelt 10-mal je Sekunde als ganze Lebenspunkte an alle, dazu Schüsse, Angriffe,
  Einheitswechsel (mit Sprung an eine Stelle beim Einsteigen und bei der Rückkehr) und der Zustand
  der Fahrzeuge.
- **Bots** (`--bot`): Das Monster läuft zum nächsten großen Haus und haut darauf, stampft, wenn Armee
  nah ist, und brennt mit dem Strahl Flugzeuge, Panzer und den Mecha oder eine Häuserreihe weg; auf fahrende und
  fliegende Ziele hält es um die Ladezeit vor. Wer von der Armee in der angekündigten Bahn steht, bemerkt das in 70 %
  der Fälle (mittel) und läuft nach 0,12 bis 0,5 s ×Reaktion zur näheren freien Seite, jeder zu seiner eigenen Zeit; der Mecha
  ist dafür zu träge.
  Soldaten entern zuerst den freien Mecha, steigen in freie Panzer und Flugzeuge und suchen sich sonst
  einen Platz im Ring um das Monster mit freier Sicht (nicht bei den anderen), laufen bzw. fahren über
  die Straßenkreuzungen dorthin und schießen (im Panzer erst, wenn der Turm herumgeschwenkt ist).
  Flugzeug-Bots fliegen in 34 m Höhe an, drehen kurz vor dem Monster ab und setzen neu an. Zu nah am
  Monster laufen sie weg. Reaktion und Zielfehler nach `--bot-staerke`.
- Abklingzeiten prüft der Server nach `_elapsed` oder nach der Wanduhr (`_cooled_down`), damit nach einem Hänger des Servers kein
  Schuss und kein Angriff verfällt. Schneller als im Takt der Abklingzeit kommt trotzdem nichts durch.
  Genauso gilt die Sperre beim Ein- und Aussteigen (`SWITCH_LOCK`) nach einer der beiden Uhren als um.
- Tests: `godot --headless --path . res://tools/kaiju_alarm_test.tscn` (Anmeldung, Stadt und Straßen,
  Trefferzylinder, Schüsse und Häuser im Weg, Hieb, Strahl (Ankündigung, Treffer erst nach der Ladezeit), Stampfen, Zertrampeln, Rückkehr, Panzer
  mit Leuchten, Fahren, Lackierung und Aussteigen, Lebensbalken, Flugzeug mit Skin des Spielers,
  Abheben, Absturz und Treibstoff, Mecha allein, Sieg, Niederlage, Zeitablauf, Verlassen, Bots zu Fuß,
  im Panzer, im Flugzeug und als Monster, Ausweichen vor dem Strahl, 12 Spieler), die Panzer-Vorlage selbst in
  `tools/panzer_vorlage_test.tscn` und über das Netz `tools/kaiju_alarm_lauf.sh AUSGABEORDNER [PORT [BOTS [STÄRKE]]]`
  (Server und Bots: dasselbe Monster und dieselbe Stadt, gleich viele Schüsse, Treffer, Strahl-Ladungen, Angriffe,
  eingestürzte Häuser und Einheitswechsel, derselbe Ausgang). Rückmeldung und Schlussbild:
  `tools/kaiju_melder_test.tscn`; Prüfbilder: `tools/schau/kaiju_alarm.gd` (Lagen `start`, `treffer`, `schaden`, `beschuss`, `alarm`,
  `dampf`, `ladung`, `ladung_luft`, `faellt`, `bruellt`, `zeit`, `weg`).

## Mongo-Panzer

- **Controller:** linker Stick fährt, rechter Stick zielt (losgelassen bleibt der Turm stehen, `_stick_target`), RT schießt, LT oder A legt eine Mine.
- Solo und Team, 2 bis 12 Spieler (`minigames/mongo_panzer/`). Jeder fährt einen kleinen Panzer in
  Spielerfarbe, die eigene Figur schaut oben aus der Luke und dreht sich mit dem Turm. Die Kamera
  steht fest schräg über der ganzen Arena (Draufsicht), gezielt wird mit der Maus.
- **Aussehen** (`sandkasten.gd`, Sand `sand.gdshader`): Aufziehpanzer im Sandkasten. Mauern sind Bauklötze, der Rand ist der Holzrahmen, Kisten sind
  Pappkartons; Raster und Kollision kommen unverändert aus `panzer_look.gd`. Ketten hinterlassen Spuren im Sand (je Durchgang neu), der
  Schlüssel am Heck dreht sich beim Fahren. Anzeigen (`panzer_hud.gd`): oben ein Feld je Spieler oder Team um die Uhr herum, unten rechts
  Geschosse und Minen, alles neben dem Spielfeld.
- **Ein Treffer reicht:** Wer getroffen wird, ist für den Durchgang raus (sein Panzer bleibt als
  rauchendes Wrack stehen). Geschosse prallen **zweimal** von Mauern und Kisten ab, beim dritten
  Wandkontakt sind sie weg. Auch der eigene Abpraller trifft (nicht gleich beim Abfeuern, erst nach
  0,25 s); Teamkameraden treffen sich nie, weder mit Geschossen noch mit Minen. Zwei Geschosse, die
  sich treffen, löschen sich aus. Höchstens 5 eigene Geschosse zugleich, 0,3 s zwischen zwei Schüssen,
  kein Schuss, wenn das Rohr in der Mauer steckt.
- **Minen** (Rechtsklick oder Leertaste, höchstens 2 zugleich): nach 1,5 s scharf, dann löst ein
  Gegner in 1,4 m Nähe sie aus (0,5 s schnelles Blinken), nach 10 s gehen sie von selbst hoch, ein
  Geschoss zündet sie sofort. Die Explosion (2,2 m) trifft alle Panzer außer Teamkameraden des
  Legers, auch ihn selbst, sprengt Holzkisten, löscht Geschosse und zündet andere Minen (Kette).
- **Karte** (`panzer_rules.gd`): Raster aus 1,6-m-Zellen, 17×11 bis 4 Spieler, 21×13 bis 8, sonst 25×15.
  Mauerstücke, Kistenreihen und ein Riegel in der Mitte, punktsymmetrisch; Startplätze auf einer
  Ellipse um die Mitte, je mit freiem 3×3-Feld, alle ohne Kisten verbunden, Teams nebeneinander.
  Jeder Durchgang hat eine neue Karte (Saat vom Server, auf allen Rechnern gleich gebaut).
- **Ablauf und Punkte:** 3 Durchgänge à höchstens 60 s. Je Durchgang Punkte nach Platz wie beim
  Sumo-Ring (Überlebende teilen den besten Platz, dann umgekehrte Ausscheide-Reihenfolge), dazu
  1 Punkt je Abschuss (nicht für Selbst- und Teamtreffer). Am Ende wertet das Framework die Summe.
- **Netzwerk:** Fahren ist client-autoritativ (`AvatarSync`, fremde Panzer standardmäßig mit
  Extrapolation wie beim Sumo-Ring). Geschosse und Minen gehören dem Server: Er prüft jeden Schuss
  (Abklingzeit, Anzahl, Position, Rohr frei), rechnet Flugbahn und Treffer mit den neuesten gemeldeten
  Positionen und schickt Schuss, Ende, Mine, Explosion und Ausscheiden an alle. Die Flugbahn rechnet
  jeder Rechner selbst (`Rules.trace`, exakt an den Zellkanten), der eigene Schuss erscheint sofort
  und wird mit der Kennung des Servers übernommen. Turmrichtungen gehen 15-mal je Sekunde zum Server
  und gebündelt 10-mal je Sekunde an alle.
- **Bots** (`--bot`): schießen direkt, wenn frei, sonst probieren sie 240 Winkel mit bis zu zwei
  Abprallern durch und schießen nur, wenn der Schuss einen Gegner vor ihnen selbst oder einem
  Teamkameraden trifft. Sie weichen Geschossen seitlich aus, meiden Minen, fahren über das Raster
  (Breitensuche) zum nächsten Gegner, halten Abstand und legen ab und zu eine Mine. Reaktion und
  Zielfehler nach `--bot-staerke`.
- Zielhilfe: Eine Linie zeigt die Flugbahn samt Abprallern (`Rules.preview()`, rechnet mit derselben `trace()`
  wie das echte Geschoss); sie wird rot, wenn der Schuss den eigenen Panzer träfe. Nur lokal, kein Netzverkehr.
- Tests: `godot --headless --path . res://tools/mongo_panzer_test.tscn` (Karten für 2 bis 12 Spieler,
  Abprallen genau zweimal und an Ecken, Treffer = raus, eigener Schuss, Teams, Zusammenstoß,
  Schussgrenzen, Minen mit Scharfwerden, Kisten, Kette und Selbstzündung, Mine per Schuss, Punkte,
  Verlassen, Bot-Schüsse über die Bande, 12 Spieler solo und in Teams) und über das Netz
  `tools/mongo_panzer_lauf.sh AUSGABEORDNER [PORT [BOTS [solo|team]]]` (Server und Bots: dieselben
  Ausgeschiedenen je Durchgang, gleich viele Schüsse, Minen, Explosionen und Kisten, derselbe Endstand).

## Piratenschiffe

Seeschlacht mit **großen Schiffen**, auf denen die Figuren frei herumlaufen (Umbau Task 2258, vorher
kleine Schiffe mit festen Rollen, Gold, Schatzbucht und Entern). Seit Task 2559 (Wunsch Niklas) mit
Schwertkampf an Deck, Erobern, begehbaren Inseln, Sprung ins Wasser und tödlichen Volltreffern: **Gewertet
wird je Mannschaft, nicht je Schiff.**

- **Aussehen** (nur Bild): `piratenwelt.gd` baut Meer (`piratenmeer.gdshader`, türkise Untiefen und Brandung an den Inseln), Themeninseln
  (Leuchtturm, Hütte, Wrack, Ruinen, Lager, Schatzgrube, Steinkopf), Riff, ferne Vulkane, Möwen, Delfine und den Kraken hinter dem Riff. Die Hügel
  haben genau die Höhen aus `island_ground`; wer dort etwas ändert, ändert beides. `schiff_zier.gd` schmückt die Schiffe (gewölbte Segel,
  Heckspiegel, Galionsfigur, Wimpel, Kielwasser `kielwasser.gdshader`); an Deck steht nichts auf der Lauffläche. Teile mit dem Material
  `paint`/`stripe` färbt die Eroberung um. Anzeigen aus dem HudKit: Uhr, Mannschaften (ein Punkt je Lebendem, Rumpf in %), Rumpfbalken, Ladering.
- **Mannschaften:** 2 bis 12 Spieler (`minigames/piratenschiffe/`, `supports_solo = false`, bis 4 Teams
  „Die Rotbärte“, „Die Seeteufel“, „Die Krakenbande“, „Die Möwenschrecks“, `uneven_teams = true`). Jede
  Mannschaft hat ein Schiff in Teamfarbe; **ohne Teams** (2 oder 3 Spieler) segelt jeder allein in seiner
  Spielerfarbe (`schiff_rules.gd`, `make_crews`; mehr Spieler ohne Teams, etwa mit `--mode solo`, teilt
  das Spiel selbst auf drei bzw. vier Schiffe auf). Bei 12 Spielern also z. B. 2 Schiffe zu 6 oder 4 zu 3.
- **Karte:** Seegebiet mit 150 m + 15 m je Schiff Radius (2 Schiffe: 180 m), Felsen am Rand. Die Inseln sind jede Runde anders
  (`Rules.islands`, Saat ist `GameManager.round_seed` vom Server, also überall dieselbe Karte): eine von vier Karten (`Rules.MAPS`:
  Archipel, Große Insel, Lagune ohne Insel in der Mitte, Riffe), darauf zufällige Plätze. Jede Insel gibt es so oft wie Schiffe, um die
  Mitte gedreht: Von jedem Startplatz aus sieht die Karte gleich aus. 40 m um die Startplätze und 30 m zwischen den Inseln bleiben frei.
  Höchstens zehn Inseln, mehr kennt der Meer-Shader nicht. Der Test prüft 300 Saaten je Schiffszahl.
  Inseln sind Hindernisse und Deckung (Kugeln schlagen ein). **Nebel:** An Deck erkennt man Gegner nur bis
  95 m (Schild mit Name und Rumpf), aus dem Ausguck bis 260 m.
- **Kompass** (`kompass.gd`, unter der Uhr): Himmelsrichtungen, eigene Schiffe und nur die Gegner, die man gerade auch mit Schild sieht
  (`_spotted`), mit Entfernung. Verschwindet einer im Nebel, bleibt er 15 s als Ring dort stehen, wo man ihn zuletzt sah.
- **Schiff:** 22 m lang, ein begehbares Deck (Reling, schmaler Bug, Mast in der Mitte). Man läuft mit
  {move} relativ zur Kamera (Maus dreht die Kamera um die Figur). Die Figuren hängen am Schiff und
  fahren mit. Leben: 50 + 12 je Mann der größten Mannschaft, kleinere Mannschaften je fehlendem Mann
  20 % mehr (allein muss man zwischen Steuer und Kanonen hin- und herlaufen).
- **Stationen** (an einer freien in Reichweite: Leuchtring am Boden, Schild „E: Steuer übernehmen“ und
  Hinweis unten; {interact} übernimmt sie, nochmal {interact} lässt los; je Station nur einer):
  - **Steuer** hinten: {move_forward}/{move_back} Segel setzen bzw. reffen, {move_left}/{move_right} Ruder,
    Maus schaut ums Schiff. Ohne Steuermann fährt das Schiff mit dem gesetzten Segel weiter, das Ruder
    geht in die Mitte.
  - **Mast:** hochklettern (gut 1 s) in den Ausguck: Blick aus dem Mastkorb, kaum Nebel. Gegner bis 260 m
    sieht dann die **ganze Mannschaft** mit Namen und Rumpf (sonst nur bis 95 m); unten rechts „Gesichtet: N“.
  - **Kanonen:** drei an jeder Bordwand. Die Kamera schaut über das Rohr, die Maus zielt (seitlich bis 34°
    um die Breitseite, hoch/runter = Reichweite bis ca. 115 m; ein Ring auf dem Wasser und Punkte zeigen
    die Flugbahn), {primary} feuert. Danach lädt die Kanone 3 s nach (Anzeige unten rechts).
- **Schaden:** Kugel 6, Rammen ab 3 m/s Annäherung 1,2 je m/s darüber (frontal mit voller Fahrt etwa 19) (beide Schiffe, höchstens alle
  1,2 s je Paar). **Sinkt ein Schiff, stirbt jeder, der darauf steht** (Figuren sinken mit); wer woanders
  ist (drüben beim Entern, an Land), lebt weiter. Tote schauen zu ({spectate_prev}/{spectate_next}), es gibt
  keinen Wiedereinstieg.
- **Direkter Kanonentreffer:** Fliegt eine Kugel höchstens 1 m an der Körpermitte einer Figur vorbei
  (`Rules.ball_hits_body`, `BALL_HIT_RADIUS`), ist die Figur sofort tot (zerplatzt), an Deck, im Ausguck und
  an Land; die Kugel fliegt weiter (und trifft danach evtl. den Rumpf). Wer auf dem feuernden Schiff steht,
  wird nicht getroffen. Gerechnet vom Server mit `body_point` (Deck ohne Schaukeln, Ausguck oben, Insel mit
  Bodenhöhe).
- **Schwertkampf:** Jeder trägt einen Säbel (Teil aus `moba_gear.gd`, nur frei an Deck oder an Land zu sehen).
  {primary} frei an Deck oder an Land: Hieb auf den nächsten Gegner bis 2,2 m (`SWORD_RANGE`; wer im Ausguck
  sitzt, wird am Fuß des Masts erwischt). Ein Hieb kostet ein Leben (`SWORD_HP` = 3, ♥ unten links), wirft
  von der Station und sperrt 0,5 s Stationen und Sprünge (zurückschlagen geht); Abklingzeit 0,55 s. Beim dritten Hieb kippt die Figur um und
  verschwindet nach 2,5 s. Mannschaftskameraden trifft man nicht. **Schubsen** liegt jetzt auf {aim}.
- **Erobern:** Steht auf einem schwimmenden Schiff (lebend) nur noch **eine** Mannschaft und gehört es ihr
  nicht, gehört es ihr ab sofort (`_server_captures`, `_rpc_captured`): Bordwand, Segelstreifen, Fahne und
  Schild wechseln die Farbe (`Look.recolor`, Material wird getauscht, nicht geändert), Name wie die
  Mannschaft. Eine Mannschaft kann so mehrere Schiffe haben; leere Schiffe behalten ihren Besitzer.
- **Inseln und Wasser:** {jump} an der Reling (höchstens 0,35 m von der Deckkante, `Rules.at_rail`):
  - liegt ein Schiff nah genug (siehe Entern), springt man hinüber (eigene Mannschaft geht vor);
  - sonst, liegt der Inselrand höchstens 2,6 m weg (`ISLAND_REACH`), auf die Insel: Man landet ein Stück
    hinter dem Strand und läuft dort frei (bis 95 % des Radius, nicht in den Leuchtturm; Bodenhöhe wie
    gebaut, `Rules.island_ground`). Am Strand bringt {jump} einen zurück auf ein nahes Schiff
    (`Rules.deck_spot_from`, Reichweite wie Entern, kein Haken nötig). An Land gibt es Schwert und Schubsen,
    aber keine Stationen; gegen Volltreffer schützt die Insel nicht;
  - sonst **ins Wasser**: Hechtsprung über die Reling, Platscher, tot (Hinweis unten „über Bord springen
    (tot!)“, bewusst kein Schild über der Figur).
- **Entern** (Task 2439, Wunsch Niklas):
  - **Enterhaken:** Berühren sich zwei Rümpfe (Rammen oder Längsseitsgehen), hängen die Schiffe 8 s
    aneinander (`Rules.HOOK_TIME`, jede neue Berührung frischt auf): beide höchstens 2 m/s, sie werden bis
    auf 0,4 m Spalt zusammengezogen, zwei Leinen spannen sich von Reling zu Reling, Meldung „Enterhaken!“
    (beim ersten Mal mit Erklärung). Werden sie über 6 m auseinandergerissen, reißen die Leinen.
  - **Hinüberspringen:** Solange die Schiffe verhakt sind oder die Rümpfe weniger als 2 m auseinander liegen,
    springt man von der Reling (höchstens 2,6 m vom fremden Deck) mit {jump} hinüber (Schild „Leertaste:
    Entern!“ über der Figur, auch zusammen mit einem Kanonen-Schild; mitten an Deck steht unten „Enterhaken!
    An die Reling …“). Genauso geht es zurück („zurück an Bord“). Ohne Haken und mit Abstand sitzt man drüben
    fest, bis die Schiffe wieder nah sind.
  - **Drüben:** Man läuft auf dem fremden Deck wie auf dem eigenen (die Figur hängt am fremden Schiff) und
    nimmt dort **freie Stationen**: das Steuer (das fremde Schiff lenken, Segel reffen), Kanonen, auch den Mast.
    Belegt blockiert man sie zugleich.
  - **Schubsen:** Frei an Deck (oder an Land) schubst {aim} den nächsten Gegner am selben Ort (bis 1,9 m, nicht im
    Ausguck, keine Kameraden): Er verliert seine Station, rutscht 2,2 m weg und kann 1,2 s keine Station nehmen
    und nicht springen; Abklingzeit 0,9 s. Ein geschubster **Enterer fliegt zurück auf ein Schiff seiner Mannschaft**, wenn eins
    noch nah ist. So vertreibt die Mannschaft Enterer, und Enterer holen den Steuermann vom Steuer.
  - **Sinken:** Wer auf einem Schiff steht, wenn es sinkt, stirbt (auch Enterer). Sinkt das Schiff der
    eigenen Mannschaft, während man drüben ist, lebt man weiter (seit Task 2559).
  - Kanonentreffer auf Schiffe der eigenen Mannschaft (Enterer an fremder Kanone) zählen nicht für den Rekord.
- **Mutation „Überläufer“** (15 %, ab 4 Spielern, `MUTATION_DEFECT`): Wer ein fremdes Schiff betritt
  (Entern, vom Strand, zurückgeworfen), gehört sofort zu dessen Mannschaft (`_switch_crew`: Teamfarbe, neue
  Kameraden, Meldung). Läuft der Letzte einer Mannschaft über, ist sie raus. Wertung: jeder zählt für die
  Mannschaft, in der er am Ende ist (`make_ranking` je Spieler; im Team-Modus je Team der Schnitt,
  damit die größere Mannschaft keinen Vorteil hat). Läuft jemand auf ein leeres Schiff einer ausgeschiedenen
  Mannschaft über, ist sie wieder dabei.
- **Ablauf und Wertung:** 3 Minuten (`max_duration` 190 s). Eine Mannschaft ist raus, wenn keiner mehr lebt
  (`_check_crews_out`, auf allen Rechnern aus denselben Ereignissen; wer im selben Ereignis ausscheidet, teilt
  sich den Platz). Ist nur noch eine Mannschaft dabei, ist sofort Schluss. Rangliste (`Rules.rank_value` je
  Mannschaft): Mannschaften mit Lebenden vor Ausgeschiedenen, untereinander nach dem Anteil Lebender, dann
  nach dem heilsten eigenen Rumpf; Ausgeschiedene nach der Reihenfolge (zuletzt raus = besser). Team-Modus
  `make_team_ranking`, sonst teilt eine Mannschaft den Platz. Rekord: meiste Kanonentreffer eines Spielers.
- **Hilfen im Spiel:** Startmeldung „Besiegt die anderen Mannschaften! Wer stirbt, ist raus.“ mit
  Mannschaftsname und -größe (allein: „du bist allein an Bord“), beim ersten Mal drei Schritte (Laufen,
  Stationen, Steuer und Mast; Kanonen, Sinken und Volltreffer; Schwert, Schubsen, Springen und Erobern). In
  den ersten 30 s steht der nächste Schritt der aktuellen Station unten. Erklärt werden der erste eigene
  Treffer, der Ausguck beim ersten Hochklettern, das Alleinsegeln, der erste Gegner an Bord (Schwert), die
  Insel beim ersten Landgang und die Enterhaken (mit der Mutation: Überlaufen). Freie Stationen des eigenen Schiffs leuchten schwach, die in Reichweite hell,
  beim Übernehmen blitzt sie kurz auf.
- **Netzwerk:** Der Server ist autoritativ für Schiffe (`Rules.step`, Kollision mit Inseln, Felsenrand
  und anderen Schiffen über je vier Kreise), Kugeln, Treffer, Sinken und wer an welcher Station steht
  (`_rpc_use`, zuverlässig; er prüft Abstand, Belegung und ob das Schiff noch schwimmt). Die Figuren
  laufen in **Schiffskoordinaten**: Jeder bewegt seine eigene Figur und schickt die Deckposition
  (`_rpc_walk`, unzuverlässig, 15-mal je Sekunde; der Server hält sie auf dem Deck), fremde Figuren
  gleiten zur gemeldeten Stelle. Weil die Figuren am Schiff hängen, ruckeln sie nicht, egal wie das
  Schiff übers Netz kommt. Steuer (10-mal je Sekunde) und Zielrichtung (12-mal) unzuverlässig, Feuer
  zuverlässig (Server prüft Station, Nachladen, Schwenkbereich). 20-mal je Sekunde schickt der Server
  Schiffe, Deckpositionen und Ziele; die Schiffe laufen beim Client über den Netz-Sync (`RemoteMotion`,
  Standard Extrapolation, im Menü „Netz-Sync“ als „Piratenschiffe“). Kugeln fliegen auf allen Rechnern
  gleich (`Rules.ball_step`), Wasser und Inseln rechnet jeder selbst, Rumpftreffer meldet der Server.
- **Bots** (`--bot`): Steht ein Gegner auf demselben Deck (oder derselben Insel), lassen sie ihre Station
  los (der Steuermann erst, wenn er näher als 8 m ist), laufen hin und schlagen zu. Hängt das eigene Schiff
  per Haken an einem fremden mit Leuten darauf, entern alle außer dem Ersten der Mannschaft an Bord. An
  Land springen sie auf das nächste Schiff, sobald eins nah ist; ins Wasser springen sie nie. Auf Schiffe
  mit eigenen Leuten darauf schießen sie nicht. Sonst: Der Erste einer Mannschaft steuert (auf den nächsten Gegner zu, ab 110 m breitseits
  drehen und 28 bis 55 m Abstand halten, Inseln und Rand umfahren), ab vier Mann sitzt der Dritte im
  Ausguck, alle anderen laufen zu einer Kanone auf der Seite des nächsten Gegners (wechseln die Seite,
  wenn er auf die andere zieht), zielen mit Vorhalt und feuern. Allein: am Steuer, bis ein Gegner
  breitseits in Reichweite liegt, dann zur Kanone, ein Schuss, zurück ans Steuer.
- Tests: `godot --headless --path . res://tools/piratenschiffe_test.tscn` (Mannschaften für 2 bis 12,
  Karte, Fahrphysik, Inseln, Rammen, Deck und Stationen mit Leuchten und Hinweisen, Steuer nur am Steuer,
  Mast und Sicht, Kanonen mit Nachladen, Treffer, Sinken = raus, Ende beim letzten Schiff und nach Zeit,
  Verlassen, Bots, ein Allein-Bot spielt selbst, 12 Spieler in allen Aufteilungen, Entern: Haken und
  Fenster, Reichweite an der Reling, Haften am fremden Deck, fremdes Steuer, Schubsen, Zurück, Sinken mit
  Enterern; Schwertkampf, Erobern, Inseln, Sprung ins Wasser, Volltreffer an Deck/im Ausguck/an Land,
  „Überläufer“, Bots kämpfen und springen nie ins Wasser) und über das Netz
  `tools/piratenschiffe_lauf.sh AUSGABEORDNER [PORT [BOTS]]` (Server und Bots: dieselben Mannschaften,
  gleich viele besetzte Stationen, Schüsse, Treffer, versenkte Schiffe, Tote und Eroberungen, derselbe Endstand; es muss
  gelaufen, geschossen und getroffen werden).
- **Entern, Kampf und Inseln im Netz:** Mannschaften stehen in `_crews` (`members`, `name`, `color`, `out`),
  Schiffe haben `owner`. Jeder Spieler hat `home` (Mannschaft) und `ship` (Deck, auf dem er steht; -1 an
  Land, dann `island`, und `deck` ist dort ein Weltpunkt x/z). Der Server verhakt (`_rpc_hook`), prüft
  Sprünge (`_rpc_jump(Art, Index)`: Schiff, Insel oder Wasser, mit 0,8 m Spielraum), Schubser
  (`_rpc_shove`) und Hiebe (`_rpc_strike`) und meldet `_rpc_boarded` / `_rpc_landed` / `_rpc_shoved` /
  `_rpc_struck` / `_rpc_killed` / `_rpc_captured` an alle (zuverlässig); die Figur hängt am Schiffskörper bzw.
  an der Welt. `_rpc_walk` und der Zustand tragen den Ort als eine Zahl mit (Schiff oder `ISLAND_PLACE` +
  Insel), damit eine verspätete Position vom alten Ort nicht an den neuen übertragen wird.
- **Probe für Neulinge** (`minigames/shared/practice.gd`, höchstens 20 s): Hafenmanöver. Die Schiffe liegen vor Anker, auf jeder Seite
  treiben drei Flöße (`hafenziele.gd`), nie genau vor einem Rohr. Jeder nimmt eine Kanone und versenkt eins; Schüsse und Treffer rechnet der
  Server. Steuer und Mast sind gesperrt, ein Sprung ins Wasser gibt nur ein Kreuz. Danach stehen alle am Startplatz, Kanonen geladen.

## Liga der Mongos

Kleines MOBA für **zwei Teams** (Kennung `liga_der_mongos`, `minigames/liga_der_mongos/`). **Etappe 3:**
fünf Champions (Brocken, Säbel, Zunder, Schleuder, Pflaster) mit allen Fähigkeiten; davor Bahn mit Turm und
Kern je Team, Vasallenwellen, Heilpakete, Stufen und Bewegungsprüfung (Plan: `docs/plan-liga-der-mongos.md`). Von Anfang
an in der Auslosung (seit 28.12.2026, vorher ab Werk aus), aber nur bei 4, 6, 8, 10 oder 12 Spielern und nie in der letzten Runde (die ist ohne Team-Modus solo).

- **Spieler:** mindestens 4, höchstens 12, nur Teams (`supports_solo = false`, `max_teams = 2`,
  „Team Sonne“ gegen „Team Mond“). Bei gerader Zahl lost das Framework die Teams aus. **Ungerade Zahl**
  (5, 7, 9, 11): Das Framework kennt dann keine Teams und würde eine Solo-Runde melden. Das Spiel
  teilt selbst in zwei Teams (abwechselnd nach Spieler-ID, auf allen Rechnern gleich), das kleinere
  Team hat 20 % mehr Leben, die Wertung ist dieselbe. (Sauberer wäre, `MinigameRegistry._fitting()`
  Spiele mit `supports_solo = false` bei ungültiger Aufteilung auslassen zu lassen: Kernänderung, Punkt 1
  der Fragen an Josh im Plan.)
- **Steuerung** (Tasten werden per Code in die InputMap eingetragen, `moba_actions.gd`):
  **Rechtsklick** auf den Boden läuft (Wegsuche um Hindernisse, gehalten läuft der Champion der Maus
  nach), Rechtsklick auf einen Gegner, Vasallen oder ein Bauwerk läuft hin und greift an. **Q W E R**
  wirken die Fähigkeiten: Taste halten zeigt Reichweite und Ziel, loslassen wirkt (kurz tippen = sofort
  Richtung Maus). **S** bleibt stehen, **Leertaste** zentriert die Kamera, das **Mausrad** zoomt.
  WASD und Springen sind aus. Die Tasten stehen noch nicht im Fenster „Tastenbelegung“: Sie teilen sich S, W, E, R, Leertaste und Rechtsklick mit Spielaktionen, dafür braucht `Keybinds.conflicts()` eine eigene Gruppe (wie beim Zuschauen), eine Kernänderung nach Absprache mit Josh; die Anzeigen der Liga lesen die Taste schon aus der InputMap.
- **Controller** (`moba_pad.gd`, Knöpfe in `PadPlay.BINDINGS`): linker Stick läuft; **A** greift den Gegner in Richtung des rechten Sticks
  an (ohne ihn den nächsten, bis 12 m) und läuft hin, gehalten geht es mit dem nächsten weiter, und der linke Stick ruht so lange. **LT LB RB RT** sind Q W E R:
  halten, mit dem rechten Stick zielen (ganz ausgelenkt = volle Reichweite), loslassen. Ohne rechten Stick geht die Fähigkeit auf den nächsten Gegner
  (Champions zuerst), eine Heilung auf den mit dem wenigsten Leben, ein Sprung in Laufrichtung. **B** bleibt stehen, **Y** setzt die Kamera zurück, Steuerkreuz hoch/runter
  zoomt. Champion-Wahl: Steuerkreuz und A, LB/RB erklären die Fähigkeiten. Der Controller liefert nur den Punkt, auf den sonst die Maus zeigt;
  Reichweiten, Abklingzeiten und Prüfung auf dem Server sind dieselben.
- **Karte** (`liga_map.gd`, 56 × 26 m, spiegelsymmetrisch): eine Bahn von links (Team Sonne) nach rechts.
  Je Team von hinten nach vorn: **Kern** (x = ±25), Startplätze/Basis (±21), **Turm** (±13). Zwei
  Steinwände begrenzen die Bahn, in der Mitte liegen zwei neutrale **Heilpakete** (z = ±11,4).
- **Aussehen „Sonne gegen Mond“** (nur Optik, Maße und Kollision stehen in `liga_map.gd`): `liga_kulisse.gd` baut eine schwebende
  Insel über einem Wolkenmeer, links Sonnentempel (Sandstein, Sonnenblumen, Feuerschalen), rechts Mondgarten (blauer Stein,
  Leuchtpilze, Kristalle), hinten je eine Tribüne mit Anhängern. Der Boden ist ein einziges Muster (`liga_boden.gdshaderinc`), das beim Laden einmal in ein Bild gemalt wird: Wiese,
  gepflasterte Bahn, runde Plätze um die Kerne (genau so weit heilt die Basis) und ein Mosaik in der Mitte. Licht und Mosaik kippen leicht zum
  führenden Team, die Tribünen jubeln bei Besiegten. Die Ruinen füllen genau ihr Hindernis und sind nur 1,5 m hoch, damit sie
  niemanden verdecken. `liga_bauten.gd`: Turm mit Rissen ab 66 %, Flammen und Rauch ab 33 %, danach Trümmerhaufen; der Kern steht unter einer
  Kuppel, solange der Turm steht, und zerbricht am Ende. Strahlenkrone und Sichel unterscheiden die Seiten auch ohne Farbe.
- **Zauber** (`moba_fx.gd`): Jede Fähigkeit hat eine eigene Form (Schlüssel Champion + Taste, z. B. `zunder3` = Meteor, der so lange fällt, wie
  gewarnt wird). **Gefahr liest man am Boden:** Flächen, die einen selbst treffen, sind rot mit Warnstreifen und füllen sich bis zum Einschlag;
  die eigenen und die der Mitspieler sind ruhig in ihrer Farbe. Geschosse zeigen am Boden ihre volle Breite. Zustände sieht man an der Figur
  (`moba_aura.gd`): Schutzhülle, Steinplatten, Sterne (betäubt), Ranken (festgehalten), Eisring (langsamer), laufende Winkel (Tempo, Dauerfeuer), Tropfen
  (Blutdurst). Beim gegnerischen Turm erscheint seine Reichweite, rot, sobald er auf einen selbst zielt. Alle Muster am Boden teilen sich einen Shader,
  der Rest nutzt Varianten aus `core/shader_warmup.gd`; mehr als `MAX_LIVE` Effekte gibt es nie zugleich.
- **Anzeigen** im Stil von PartyTheme: `moba_hud.gd` zeichnet über der Welt (Schild je Champion mit Wappen, Stufe, Name, Leben in Kästchen zu 100;
  Schilder weichen einander aus), `moba_panels.gd` die festen Tafeln: oben Spielstand mit „DEIN TEAM“, unten Fähigkeiten mit Bild, rechts Verlauf und
  kleine Karte, links zu Beginn das Blatt des eigenen Champions. Bilder dazu: `moba_symbols.gd`. Der Name der Figur ist dafür aus.
- **Führung für Neulinge** (`liga_fuehrung.gd`): laufen, angreifen, Fähigkeit, Turm, jeder Schritt nur, bis man ihn getan hat
  ([probephase-modi.md](probephase-modi.md)).
- **Champion-Wahl** (`moba_pick.gd`): Vor der Runde hat jeder 15 s, um im Auswahlfenster einen Champion
  zu wählen (die eigene Figur in der Ausrüstung jedes Champions, darunter Rolle, Nah-/Fernkampf, Stärken und die vier
  Fähigkeiten als Bild; unter der Maus steht, was sie tun. Ein Klick auf die Karte genügt, Umentscheiden geht). Was ein Mitspieler schon hat, ist gesperrt (mit 6 je Team darf jeder Champion zweimal vorkommen),
  die Gegner dürfen dasselbe wählen. Wer nicht wählt, bekommt zufällig einen, den im Team noch niemand
  hat. Haben alle gewählt, geht es nach 2 s los. Die Spielzeit läuft erst danach. Bots (`--bot`) wählen
  nach 0,5 bis 2,5 s selbst; mit `--moba-champion ID` gibt es keine Wahl. Der Server prüft jede Wahl.
- **Tempo:** Champions laufen 30 % langsamer als eine normale Spielfigur (`ChampionDef.SPEED_SCALE` = 0,7,
  also etwa 4 bis 4,5 m/s), damit Angriffe und Fähigkeiten zu verfolgen sind.
- **Angriffe sichtbar:** Jeder normale Angriff eines Champions holt mit dem rechten Arm aus (`Character.strike()`).
  Nahkämpfer ziehen eine Hiebspur vor sich, Fernkämpfer und Türme schießen eine leuchtende Kugel mit Schweif,
  die dem Ziel folgt (24 m/s); am Ziel blitzt ein Stern auf, dazu ein Ton (lauter, wenn man selbst beteiligt
  ist). Jeder Fernkämpfer hat sein eigenes Geschoss (Glut, Kiesel, Note), der Turm einen Stern. Das eigene Angriffsziel hat einen pulsierenden roten Ring, der Gegner unter der Maus einen dünnen
  (dann ist auch die eigene Angriffsreichweite zu sehen). Hiebspur, Schweif und Ringe zeichnet das HUD.
- **Regeln:** Wer stirbt, kommt nach 5 s in der eigenen Basis wieder. Gewonnen hat das Team, das den **gegnerischen
  Kern zerstört**. Der Kern ist erst angreifbar, wenn der eigene Turm davor gefallen ist (HUD: „geschützt“).
  Nach 180 s zählt: mehr **Kern-Leben** (Anteil), dann mehr **Turm-Leben**, dann mehr **Besiegte**;
  ganz gleich = alle teilen Platz 1. Geht ein ganzes Team, gewinnt das andere sofort.
  Am Ende fährt die Kamera zum zerbrechenden Kern (2,2 s), dann folgt das Schlussbild mit den Siegern (`finale.gd`, 4 s).
  Besiegte zählen nur für Champions (Vasallen nicht).
- **Vasallen** (`moba_lane.gd`, nur Server): ab 4 s, dann alle 14 s je Team 3 Nahkämpfer (170 Leben,
  15 Schaden, 3,4 m/s), jede Welle 5 % stärker (bis ×1,8). Sie folgen der Bahn und greifen das
  Nächste in 5 m an (Vasall vor Champion vor Bauwerk), halten Abstand zueinander.
- **Turm** (800 Leben, Rüstung 25, 80 Schaden alle 1,1 s, Reichweite 9 m): schießt auf Vasallen, auf
  Champions erst, wenn kein Vasall in Reichweite ist oder der Champion in den letzten 3 s einen
  Champion angegriffen hat. **Kern:** 1200 Leben, schießt nicht.
- **Heilung:** In der Basis (6,5 m um den Kern) heilt jeder 12 % Leben pro Sekunde. Ein Heilpaket gibt
  35 % und kommt nach 25 s wieder; bei vollem Leben bleibt es liegen.
- **Stufen** (`moba_levels.gd`): Erfahrung für besiegte Vasallen (14), Champions (45) in 13 m Nähe und
  Türme (80, ganzes Team). Stufe 1 bis 6 (40, 60, 80 … Erfahrung): je Stufe +8 % Leben (die Differenz wird
  geheilt) und +7 % Schaden. Anzeige: Stufe am Wappen neben dem Lebensbalken.
- **Champions** (gewählt, siehe oben; Namen und Aussehen sind eigene Erfindungen, das Ausrüstungsteil baut `moba_gear.gd`). Werte
  sind Startwerte zum Ausbalancieren. Schaden = Wert × 100 / (100 + Rüstung), mal Stufenbonus. Alle
  Fähigkeiten treffen auch Vasallen und Bauwerke (Kontrolleffekte nur Champions). Die große Fähigkeit (R)
  hat bei allen mindestens 30 s Abklingzeit.

  | Champion | Rolle, Leben, Rüstung, Angriff | Q | W | E | R |
  |---|---|---|---|---|---|
  | **Brocken** | Tank, Nahkampf; 940, 40, 40 Schaden, 2,4 m, langsam (×0,88 × 0,7) | Schildwurf: Geschoss, 70 Schaden, 40 % langsamer 1,5 s (7 s) | Steinhaut: Schild 15 % des Lebens, 3 s (12 s) | Stampfer: 3 m um sich, 50 Schaden, 0,75 s betäubt (11 s) | Lawine: Sprung bis 8 m, 3,5 m Umkreis, 120 Schaden, 3 m Rückstoß (40 s) |
  | **Säbel** | Kämpfer, Nahkampf; 720, 25, 48 Schaden, 2,4 m | Wirbel: 2,5 m um sich, 75 Schaden (6 s) | Blutdurst: Angriffe heilen 50 % des Schadens, 4 s (14 s) | Satz: Sprung bis 6 m, 60 Schaden am Landeplatz (10 s) | Richtspruch: Gegner nahe der Maus bis 4,5 m, 150 Schaden, +50 % unter 40 % Leben (38 s) |
  | **Zunder** | Magier, Fernkampf; 560, 15, 38 Schaden, 7,5 m | Feuerball: Geschoss, 85 Schaden (4 s) | Glutfeld: Boden, 3 m, 0,8 s Warnung, 60 Schaden, 40 % langsamer (9 s) | Funkensprung: Teleport bis 6 m (12 s) | Meteor: Boden, 4 m, 1,2 s Warnung, 230 Schaden (40 s) |
  | **Schleuder** | Schütze, Fernkampf; 480, 10, 55 Schaden, 9 m, Angriff alle 0,75 s | Durchschlag: Geschoss durch alle in der Linie, 80 Schaden (7 s) | Dauerfeuer: 60 % schnellere Angriffe, 4 s (13 s) | Hechtrolle: Sprung bis 4 m (9 s) | Riesenkiesel: Geschoss 30 m, 140 Schaden, 1 s betäubt (40 s) |
  | **Pflaster** | Unterstützer, Fernkampf; 520, 15, 30 Schaden, 7,5 m | Heilwelle: Verbündeter nahe der Maus (oder man selbst) bis 7 m, +130 Leben (8 s) | Schutzkuppel: Boden, 3,5 m, Schild 110 für alle Verbündeten, 4 s (14 s) | Fessel: Geschoss, 20 Schaden, 1,25 s festgehalten (12 s) | Hymne: Verbündete in 8 m ×1,3 Tempo und +30 Leben je Sekunde, 4 s (45 s) |

  Beim Rundenstart steht 9 s lang links das Blatt „Du bist …“ mit den vier Fähigkeiten. Dazu trägt jeder die Waffe und Schulterstücke seines
  Champions und einen Umhang in Teamfarbe (`moba_gear.gd`; Piratenschiffe und Mongo-Taktik hängen nur die Waffe an).
- **Zielarten und Wirkungen** (`ability_def.gd`): `DIRECTION` (Geschoss, auch `pierce`), `GROUND` (Fläche mit
  Verzögerung), `BLINK` (Teleport), `DASH` (Sprung mit Wirkung am Landeplatz), `SELF` (sofort um sich
  herum und auf sich selbst), `UNIT` (die Einheit nahe der Maus; mit `target_allies` Verbündete). Wirkungen
  auf Gegner: Schaden, Verlangsamung, Betäubung (kein Laufen, Angriff, Zauber), Festhalten (kein Laufen und
  Springen), Rückstoß, Zusatzschaden bei wenig Leben; auf Verbündete: Heilung, Schild, Tempo-Schub, Heilung
  über Zeit; auf sich selbst: Schild, Angriffstempo, Lebensraub. Das Schild nimmt Schaden vor dem Leben auf
  (hellblauer Streifen am Lebensbalken), ein schwächeres ersetzt nie ein stärkeres, der Tod löscht alle
  Statuseffekte. Eine `UNIT`-Fähigkeit ohne Ziel in Reichweite bleibt bereit.
- **Netz:** Der Server entscheidet. Clients schicken nur Wünsche (`_rpc_cast`, `_rpc_attack`); der Server
  prüft Leben, Abklingzeit, Reichweite und führt aus. Geschosse, Flächen, Vasallen, Turm und Heilung
  rechnet nur er; Schaden, Tod, Stufen, Pakete und neue Vasallen kommen als Ereignisse, die Vasallen
  10 × pro Sekunde als Zustandspaket (`_rpc_minion_states`), das die Clients mit `StateBuffer`
  glätten (`moba_lane_view.gd`); alle 0,5 s ein Abgleich der Lebenspunkte. Die **Bewegung** bleibt
  client-autoritativ (`AvatarSync`), wird aber vom Server geprüft (`moba_avatar_sync.gd`, wie `check` im
  Battle Royale): Jede Meldung verbraucht ein Wegstrecken-Guthaben (Tempo × 1,25 × Zeit, höchstens
  2,5 s Vorrat); zu weite Sprünge, Positionen außerhalb der Karte, NaN oder Höhenflüge werden
  verworfen und der Spieler zurückgesetzt. Sprünge, Rückstoß und Wiederbelebung meldet der Server vorher an
  (`allow_jump`); das Tempo-Limit steigt mit dem Tempo-Schub. Statuseffekte kommen als `_rpc_status`
  (Betäubung, Festhalten, Tempo, Schild) beim Besitzer an, der dann nicht mehr läuft; Heilung als `_rpc_heal`,
  Rückstoß als `_rpc_knock`. Ein dedizierter Server zeichnet nichts.
- **Klick-Bewegung ohne Kernänderung** (Variante A im Plan): Die eigene Figur bekommt `bot = true` und
  als `bot_brain` die Richtung aus `MobaMover`. Wer wirklich ein Bot ist, merkt sich die Arena aus `--bot`.
- **Aufbau:** `liga_der_mongos.gd` (Teams, Regeln, Wertung) und `liga_map.gd` kennen die Steuerung nur
  über `moba/` (später `core/moba/`): `moba_arena.gd` (Einheiten, Fähigkeiten, Schaden, Netz),
  `moba_unit.gd` (Champion, Vasall, Turm, Kern; negative IDs für alles außer Champions),
  `moba_lane.gd` (Server: Wellen, Turm, Heilung), `moba_lane_view.gd` (Vasallen und Pakete zeigen),
  `moba_levels.gd`, `moba_avatar_sync.gd`, `moba_pathing.gd`, `moba_mover.gd`, `moba_camera.gd`,
  `moba_hud.gd`, `moba_panels.gd`, `moba_symbols.gd`, `moba_fx.gd`, `moba_aura.gd`, `moba_bot.gd`, `moba_actions.gd`, `ability_def.gd`, `champion_def.gd`.
- **Neuen Champion anlegen:** `moba/champions/brocken.gd` (Nahkampf) oder `schleuder.gd` kopieren, Werte
  und vier Fähigkeiten (`AbilityDef.build(Name, Text, Zielart, { Werte })`, Felder siehe `ability_def.gd`)
  ändern, in `moba/champions.gd` eintragen und in `moba_gear.gd` ein Ausrüstungsteil ergänzen. Dazu Wappen und vier Bilder in `moba_symbols.gd`,
  vier Effekte in `moba_fx.gd` und Töne in `CAST_SOUNDS` (`moba_arena.gd`); ohne sie gibt es allgemeine, der Test verlangt eigene.
  `problems()` meldet unvollständige Champions beim Test; die Bots spielen jeden Champion nach seiner
  Beschreibung (Zielart und Wirkung bestimmen, wann sie zaubern).
- **Bots:** bleiben hinter dem vordersten eigenen Vasallen, kämpfen gegen Champions und Vasallen in 9 m
  (nicht innerhalb der Turmreichweite ohne Deckung), greifen den Turm nur an, wenn mindestens 2 eigene
  Vasallen in 7 m um ihn sind und das Leben über 50 % liegt, danach den Kern; holen Heilpakete unter
  65 % Leben und ziehen sich unter 35 % in die Basis zurück (bis 85 %). Fähigkeiten: Geschosse und
  Flächen auf Ziele in 90 % der Reichweite (Flächen auf Vasallen erst ab 2 beieinander), „große“
  (Abklingzeit ab 30 s) nur gegen Champions, Rundumschläge bei einem Champion (oder 2 Vasallen) in
  Reichweite, Schilde und Lebensraub im Kampf, Richtspruch erst bei angeschlagenem Ziel, Angriffssprünge
  gegen Champions mit Abstand, Fluchtsprünge und Schilde auf dem Rückzug; Pflaster heilt Verbündete unter
  60 % und schützt, wenn ein Gegner-Champion in 14 m ist.
- **Zum Testen** (Kommandozeile): `--moba-struct F` (Faktor auf Leben von Turm und Kern, z. B. 0.25),
  `--moba-time S` (Spielzeit in Sekunden), `--moba-champion ID` (alle spielen diesen Champion).
- **Noch nicht** (spätere Etappen): „Plötzlicher Tod“ und Wiederbelebungszeit nach Spielzeit, Fernkampf-Vasallen, Tastenbelegung im
  Fenster, eigene Sounds (bisher klingen Treffer, Fähigkeiten und Türme mit vorhandenen Dateien).
- **Prüfbilder:** `tools/schau/liga_der_mongos.gd` (Wahl, Karte, Basis, Teamkampf mit 12, Turm, Schluss, alle Zauber je Champion, Führung),
  auch Vorlage für Menübild (`assets/modi/liga_der_mongos.webp`), Lade-Clip und Vorschauvideo.
- **Tests:** `godot --headless --path . res://tools/liga_der_mongos_test.tscn` (Eintrag, Champions, Karte
  und Wegsuche, Teilung, Fähigkeiten, Angriff, Tod, Bauwerke, Wellen, Turmziele, Pakete, Basisheilung, Stufen,
  Bewegungsprüfung, Sieg, Zeitlimit, Weggang, ungerade Zahlen, die vier weiteren Champions mit allen
  Fähigkeiten und Statuseffekten, Verteilung, Bot-Entscheidungen), `tools/liga_optik_test.tscn` (Bild und Effekt je Fähigkeit, Gefahrenflächen,
  Zustände, Bauwerke, Tafeln, Führung) und über das Netz
  `tools/liga_der_mongos_lauf.sh AUSGABEORDNER [PORT [BOTS [SEKUNDEN]]]` (alle sehen dieselben Niederlagen
  wie der Server, Runde endet mit Ergebnis).

## Rocket Mongos

Raketen-Fußball mit Autos (Kennung `rocket_mongos`, `minigames/rocket_mongos/`): zwei Teams, ein
riesiger Ball, zwei Tore, 3 Minuten. Boost, Sprung und Salto; wer andere rammt, schubst sie weg. Ein
Tor lässt die Arena explodieren und alle fliegen durch die Gegend, dann folgt der nächste Anstoß.

- **Spieler:** 2 bis 12, immer zwei Teams („Team Orange“ verteidigt das Tor bei +z, „Team Blau“ das bei
  −z; `supports_solo = false`, `max_teams = 2`). Bei gerader Zahl ab 4 lost das Framework die Teams
  aus. Bei 2, 3, 5, 7, 9 und 11 Spielern meldet das Framework eine Solo-Runde, und das Spiel teilt
  selbst (abwechselnd nach Spieler-ID, auf allen Rechnern gleich, wie in der Liga der Mongos): 1 gegen 1,
  1 gegen 2, 2 gegen 3 … Das kleinere Team füllt Boost 2,5-mal so schnell nach und hat schwerere
  Autos (Masse 1,35: wird beim Rempeln weniger weit geschubst, schubst stärker). Die Anzeige rechts
  sagt „Unterzahl: mehr Boost, schwerer“.
- **Steuerung** (Standardtasten, alles über die InputMap, also mit der Tastenbelegung der Spieler):
  **W/S** Gas und Bremse/rückwärts (in der Luft: Nase kippen), **A/D** lenken (in der Luft: drehen),
  **rechte Maustaste** (`aim`) springen, ein zweites Mal in der Luft mit Richtung = Salto in diese
  Richtung (Schub), ohne Richtung = Doppelsprung, **Shift** oder **linke Maustaste** Boost (in der Luft
  schiebt er in Richtung der Nase), **Leertaste** (`jump`) zwischen Ball- und Autokamera umschalten,
  **Mausrad gedrückt** nach hinten schauen.
- **Arena** (`arena.gd`): Größe nach Spielerzahl (Breite 48 + 3 m je Spieler, Länge 72 + 4,2 m, Torbreite 21,6 + 0,54 m),
  Wände bis zur Decke bei 25 m mit abgeschrägten Ecken, Tore 11,5 m hoch und 6,5 m tief. Unten an den Wänden liegen
  Luftpolster (`CUSHION_…`, nur für den Ball): Er federt hoch, statt an der Wand liegen zu bleiben. `collide` löst immer
  erst die tiefste Berührung und misst dann neu. 6 große Boostfelder (+100, 10 s) und 10 kleine (+25, 4 s).
- **Kulisse** (`startrampe.gd`): Startrampe über den Wolken. Hinter jedem Tor steht eine Rakete, sie hebt beim Tor ab. Die
  Energiewände leuchten nahe am Ball, die Fugen des Balls (`ball.gdshader`) in der Farbe des Teams, das zuletzt dran war.
  Prüfbilder: `tools/modus_schau.tscn -- --modus rocket_mongos --ohne-bot --lagen ball,tor`.
- **Autos:** das Kart aus dem Kartrennen (also mit dem Auto aus der Kosmetik), lackiert in Teamfarbe,
  dazu eine leuchtende Antennenkugel in Teamfarbe. Fahrphysik ohne Physik-Engine (`car_physics.gd`):
  16 m/s, mit Boost 27 m/s, Boost 0–100 (Start 34, Verbrauch 33/s, nachfüllen 2,9/s).
- **Ball** (`ball_physics.gd`): Radius 1,9 m, Schwerkraft 13 m/s², Abprall 0,62, höchstens 42 m/s.
  Ein Auto ist für den Ball eine Kapsel; der Stoß hängt von der Annäherung und dem Tempo des Autos ab
  (flacher als die Berührung, sonst flöge der große Ball fast nur nach oben).
- **Netz:** Autos fährt jeder selbst (client-autoritativ wie im Kartrennen, 30 Zustände pro Sekunde
  mit Tempo als Vektor), fremde Autos zeigt `RemoteMotion` (Standard Extrapolation, Schalter
  „Rocket Mongos“ im Netz-Sync-Menü). Den **Ball rechnet der Server**, er entscheidet auch die **Tore**.
  Jeder Client rechnet mit denselben Regeln eine Vorhersage: Zustand vom Server plus halbe Pingzeit
  (eigener Ping jede Sekunde) vorausgerechnet, Versatz mit 12/s geglättet, ab 20 m gesprungen.
  Berührt das eigene Auto den gezeigten Ball, stößt der Client ihn sofort selbst an und meldet den Stoß (Ball, Tempo,
  Tempoänderung, eigene Position); der Server prüft ihn (`accept_touch`). War höchstens 0,3 s vorher ein anderer dran
  (`DUEL_WINDOW`, Pressschlag), rechnet er beide Stöße zusammen (`BallPhysics.add_impulse`), und der Ball bleibt, wo er
  beim Server ist; sonst übernimmt er den gemeldeten Ball. Jeder Spieler bekommt die Nummer seines eigenen letzten Stoßes
  bestätigt, auch wenn er abgelehnt wurde; bis dahin übergeht der Client ältere Ballzustände. Nach einem Stoß schiebt
  dasselbe Auto den Ball 0,08 s lang nur heraus. Klemmt er zwischen Auto und Wand, weicht das Auto zurück (`squeeze_out`).
- **Rempler:** `minigames/shared/ram_physics.gd` (`RamPhysics`), eigenes Modul außerhalb des Kerns, auch
  im Kartrennen benutzt. Nur der Server rechnet, aus den gemeldeten Zuständen: Stoß entlang der
  Verbindungslinie nach Annäherung (ab 2,5 m/s) und Masse, Rückprall 0,35. Wer mehr als 1,5 m/s
  schneller in den anderen hineinfährt, ist der Rammende: Er gibt 70 % seines Vorsprungs zusätzlich
  weiter und spürt nur 45 % des Rückstoßes; der Getroffene hüpft ein Stück. Frontal gleich schnell
  ist ein fairer Abpraller. Höchstens 30 m/s je Stoß, dasselbe Paar erst nach 0,5 s wieder.
  Jeder Fahrer schiebt sein Auto nur selbst aus den anderen heraus (`push_apart`, ohne das Tempo zu
  ändern); damit der Server den Rempler trotzdem sieht, zählt eine Berührung bis 0,35 m Abstand.
- **Ablauf:** Anstoß (beim ersten direkt nach dem Countdown des Frameworks, danach 3 s eingefroren
  mit Zählung), Spiel, Tor (3,5 s Jubel: Explosion in Teamfarbe, jedes Auto bekommt Schub vom Ball weg,
  bis 72 m spürbar), nächster Anstoß. Die Uhr läuft nur beim Anstoß nicht. Zeit um: Wer vorne liegt,
  gewinnt; bei Gleichstand einmal 60 s Verlängerung mit Golden Goal, danach unentschieden (alle
  teilen Platz 1). Geht ein ganzes Team, gewinnt das andere sofort. Wertung: Siegerteam Platz 1,
  das andere Platz 2. Torschützen stehen in der Liste rechts (⚽), Eigentore werden genannt.
- **Paraden und Vorlagen** (`spielzuege.gd`, nur der Server, alle bekommen dasselbe Ergebnis): *Parade* = ein Gegner war zuletzt dran, der
  Ball wäre ohne den Stoß in den nächsten 1,6 s ins eigene Tor geflogen (vorausgerechnet mit Boden und Wänden) und tut es danach nicht mehr;
  derselbe Spieler erst nach 3 s wieder. *Vorlage* = vor dem Torschützen war ein Mitspieler am Ball, höchstens 6 s vor dem Tor, kein Gegner
  dazwischen. Beide werden unter dem Spielstand angesagt (die eigene groß) und stehen als „P“ und „V“ neben den Toren. **Punkte bringen sie
  nicht:** Gewertet werden Mannschaften nach Toren. Sie zählen nur beim Spieler des Spiels im Schlussbild (Tor 3, Vorlage 1, Parade 1).
- **Ball finden** (`ball_anzeige.gd`, nur Bild): Ein goldener Ring am Boden zeigt, wo ein hoher Ball aufkommt, der weiße zieht sich bis dahin
  zusammen. Ist der Ball nicht im Bild, zeigt am Bildrand ein Pfeil in der Farbe des letzten Teams mit Entfernung zu ihm.
- **Schluss:** Die Sieger stehen mit ihren Autos am Mittelkreis, vorn der Spieler des Spiels, die Verlierer in einer Reihe dahinter; 4 s mit
  Endstand (`finale.gd`), dann die Ergebnistafel. Auch mit 25 Toren bleibt die Runde unter `max_duration`.
- **Bots** (`bot.gd`): Wer im Team am nächsten am Ball ist, fährt hinter den Ball und schiebt ihn aufs
  gegnerische Tor (springt mit Salto bei hohem Ball), der zweite folgt mit Abstand, die anderen
  verteilen sich vor dem eigenen Tor und warten zum Ball gedreht. Ist der Ball weit weg, rammen sie
  gern einen Gegner. Festgefahren setzen sie zurück. Zu einem ruhigen Ball bremsen sie vor engen Kurven, sonst
  kreisen sie endlos um ihn; auf der Torlinie fahren sie ihm bis in die Toröffnung nach. Stärke: `docs/bots.md`.
- **Server-Log:** alle 20 s und am Ende „Rocket Mongos: …, Stand a:b, Ballkontakte N (abgelehnt N, Pressschläge N),
  Rempler N, Boostfelder N“, dazu jedes Tor (auch bei den Clients).
- **Tests:** `godot --headless --path . res://tools/rocket_mongos_test.tscn` (Eintrag, Teams 2–12,
  Arena, Ball, Fahrphysik, Rammphysik, Prüfung gemeldeter Stöße, Bot-Partien ohne Netz, Ablauf mit
  Tor, Verlängerung, Unentschieden, Weggang, Rempler im Kartrennen, Paraden und Vorlagen, Landering und Pfeil,
  Bot-Stärken gegeneinander) und über das Netz `tools/rocket_mongos_lauf.sh AUSGABE [PORT [BOTS [SPIELZEIT [SEKUNDEN]]]]` (Spielzeit zum Testen
  kürzer mit `--rocket-time S`).
- **Führung für Neulinge:** Wegweiser „HIER REIN“ auf dem gegnerischen Tor, bis man den Ball das erste Mal deutlich in diese Richtung gestoßen hat.
- **Controller:** RT Gas, LT Bremse, linker Stick lenkt, A springen, B Boost, Y Ballkamera, RB zurückschauen (`PadPlay.BINDINGS`).

## Flugzeuge abschießen

Nachtangriff auf das zerstörte Berlin (Kennung `flugabwehr`, `minigames/flugabwehr/`): Alle Teams stehen als Gruppen auf
einem Gelände zwischen Reichstag und Brandenburger Tor und holen mit 2-cm-Flak so viele Flugzeuge herunter wie möglich.
2:30 Minuten, dann gewinnt das Team mit den meisten Punkten.

- **Controller:** X setzt sich ans Gerät und steht auf, linker Stick richtet, LT fein, RT Dauerfeuer, Y nachladen.
- **Ablauf:** Zum Start heult die Sirene (echte Aufnahme), jedes Team steht zu Fuß in der Mitte
  seiner Geräte (`Rules.spawn_points`). Über jedem freien Geschütz des eigenen Teams steht „Flak“; jeder sucht sich eins aus und setzt sich mit **E** (`interact`) daran. Der Server
  nimmt das nächste freie Gerät des Teams im Umkreis von 3,4 m; wer zuerst kommt, sitzt. Nach 20 s
  (`Rules.PREP_TIME`) kommen die ersten Flugzeuge; wer dann noch steht, wird an ein freies Gerät
  gesetzt (zuerst an seinen ausgelosten Vorschlag `home`). Vorher nimmt der Server weder Richtungen
  noch Schüsse an.
- **Verlassen** (Idee von bscjannis): Am Gerät steht man mit **E** wieder auf (Hinweis unten
  „E: verlassen“). Der Server gibt das Gerät frei (`_rpc_leave` → `_rpc_left`), die Figur steht 2,3 m
  daneben (`LEAVE_OFFSET`, zur Teammitte hin) und kann sich an dieses oder ein anderes freies Gerät
  setzen. `SEAT_LOCK` = 0,6 s nach Hinsetzen/Aufstehen sperrt Client und Server gegen einen
  Doppeltipp. Wer einmal saß, wird nach der Vorbereitung nicht mehr zwangsweise hingesetzt. Das
  Magazin bleibt beim Gerät (der Nächste bekommt den Stand des Servers), und eine Granate zählt für
  den, der sie abgefeuert hat, auch wenn er inzwischen aufgestanden ist. Bots stehen nie auf. Verliert jemand
  die Verbindung, wird sein Gerät ebenso frei.
  Test: `tools/flugabwehr_test.tscn`.

- **Spieler:** 2 bis 12, nur Team (`supports_solo = false`, bis 4 Teams). Mit `uneven_teams` gibt
  es auch bei 5, 7, 9, 11 Spielern Teams, die sich um einen Spieler unterscheiden. Zu zweit und zu dritt
  bildet jeder ein eigenes Team (`single_teams`).
- **Geschütze** (`rules.gd`): Jeder Spieler hat eine Flak. Die Geschütze eines Teams stehen im Kreis um die Mitte ihrer
  Gruppe (`CENTERS`, `GUN_SPACING`). Wer welches bedient, wählen die Spieler selbst (siehe Ablauf); die Auslosung mit
  der Saat ist nur der Vorschlag für Bots und Nachzügler.
- **Stadt** (`berlin.gd`, Gelände und Ränder in `field.gd`): Innenstadt aus Code im Maßstab 1:1, Norden ist −Z. Reichstag
  (137 × 104 m, Türme 40 m, Kuppelgerippe bis 75 m), Brandenburger Tor (62,5 m breit, Säulen 13,5 m) mit beschädigter
  Quadriga und Torhäusern, Pariser Platz, Unter den Linden, Tiergarten, Spree, in der Ferne Dom, Schloss, Gendarmenmarkt
  und Siegessäule. Häuserzeilen sind zwölf Ruinen-Muster als MultiMesh, ab 290 m in einfacher Fassung (mit den Ruinen rund
  600.000 Dreiecke). Brände und Rauchsäulen: `FIRES` und `brand.gdshader`. Bewusst ohne Hoheitszeichen der NS-Zeit.
- **Ruinen** (`ruinen.gd`): Was man vom Gelände aus nah sieht (Ostseite der Straße, Pariser Platz, Palais am Reichstag), sind
  einzelne Häuser aus fester Saat: Wo die Front fehlt, sieht man in Zimmer mit Tapeten, Öfen und Möbeln, dazu Dachstühle,
  Schornsteine und Schuttberge. Auf der Straße Straßenbahnen, Litfaßsäulen, Laternen, Oberleitung und Barrikade, darüber
  Funkenflug. Prüflagen `zeile` und `haus`.
- **Straßen** (`strasse.gd`, Belag `pflaster.gdshader`): Kopfsteinpflaster mit Gleisen und Pfützen, Gehwegplatten, Bordsteine,
  Trichter, verbogene Schienen, ausgebrannte Autos, ein Bus, Koffer, Handkarren und Splitt. Prüflagen `strasse`, `allee`.
- **Tiergarten** (`tiergarten.gd`, Boden `waldboden.gdshader`): bis 250 m verzweigte und zersplitterte Bäume, umgestürzte Stämme,
  Unterholz, Fußweg mit Bänken, Gräben und Teich; dahinter die einfachen Bäume aus `berlin.gd`. Prüflage `wald`.
- **Reichstag** (`reichstag.gd`): achsweise gebaut mit Quaderwerk, Halbsäulen, Fenstergiebeln, zugemauerten Fenstern, Gesims,
  Balustrade und Figurenresten, Breschen mit Blick in die Säle (`BREACHES`), Ecktürmen und Fachwerkkuppel. Prüflagen
  `front`, `kuppel`, `reichstag`.
- **Boden** (`schlachtfeld.gd`): geformtes Gelände mit 46 echten Kratern (auch zum Hineinlaufen), Gras (`gras.gdshader`), 13
  Wracks (Panzer, Lkw, Halbkette, Geschütz, Flugzeugheck; eigene Entwürfe), Trümmerteile, Stacheldraht und Gefallene ohne Blut,
  teils zugedeckt. `_clearance` hält Geschütze und Laufwege frei. Der dedizierte Server rechnet mit flachem Boden.
- **Luft** (`dunst.gd`, `dunst.gdshader`): ziehende Nebelbänke als ein MultiMesh (im Gelände dünn und flach, dichter über
  Spree, Straße und im Tiergarten), heller Schwelrauch aus Kratern und Ruinen (`SMOULDER`, `brand.gdshader` Art 2) und
  treibende Asche. Bei niedriger Grafikqualität halb so viele Bänke und keine Asche.
- **Einschläge:** Alle 2,5 bis 9 s eine Explosion irgendwo in der Stadt, ein Viertel nah und laut, sonst fern und dumpf; der
  Knall kommt nach dem Blitz. Jeder Rechner würfelt für sich, ohne Wirkung.
- **Flugzeuge** (`plane_model.gd`, Flugplan in `rules.gd`): Wellen alle 11 bis 15,5 s (die ersten
  beiden mit je einem Flugzeug weniger), abwechselnd
  aus Ost und West, leicht schräg. Bomber (zweimotorig, 10 Treffer, 3 Punkte) fliegen im Keil auf
  150–250 m, jede dritte Welle sind es Jäger (4 Treffer, 4 Punkte, schneller, schlingern). Bahnen
  sind Funktionen der Spielzeit; ohne Licht sind sie fast schwarz und matt, kaum mehr als ein
  Schattenriss vor Mond und Wolken mit ganz schwach glimmenden Auspuffflammen, aber zu hören (3D-Motorbrummen). Im Lichtkegel leuchtet die Haut
  silbrig auf (für **alle** Teams, Licht hilft also auch dem Gegner). Wer an der Flak sitzt, sieht
  sie ohne Licht noch schlechter (`PlaneModel.set_flak_view`: noch dunkler, kein Glanz, kein
  Auspuffglimmen); die Flak ist also auf den Scheinwerfer angewiesen. Abgeschossene stürzen brennend
  ab und explodieren am Boden.
- **2-cm-Flak 38** (`flak38.gd`): Dreibein mit Stellspindeln, Oberlafette mit Schild (links niedriger
  für das Visier), Sitz, Handräder, Stangenmagazin, Mündungsfeuerdämpfer. Ego-Sicht durch das
  Schwebekreisvisier, kein Fadenkreuz: Der innere Ring ist der Vorhalt für Bomber, der äußere für
  Jäger. Kadenz 450 Schuss/min, Magazin 25 Schuss, Wechsel 3 s (automatisch, wenn leer, oder
  **R**). Granate 560 m/s mit Fallkurve, Leuchtspur, nach 2,6 s Selbstzerlegung (kleiner Blitz).
- **Flakscheinwerfer 34, 150 cm** (`searchlight.gd`): Trommel mit Kühlrippen, Streifenglas,
  Lüfterhaube, Gabel, Handräder, Maschinensatz mit Kabel. Kamera hinter und neben der Lampe.
  Der Kegel (`beam.gdshader`): Das Mesh ist nur eine geschlossene, etwas größere Hülle (Rückseiten).
  Der Shader schneidet jeden Blickstrahl selbst mit dem Kegel (Kegelgleichung), mit Glas und Ende
  des Strahls und mit dem Tiefenpuffer und summiert das Streulicht auf dieser Strecke (drei
  Stützstellen): weicher Rand, längs gesehen hell, Vorwärtsstreuung (gegen die Lampe heller), Dunst
  schluckt mit der Entfernung, ziehende Schwaden. So ist der Kegel von jeder Seite rund, auch am
  Glas und an der Spitze. Dazu ein echtes `SpotLight3D` und ein Blendfleck, wenn man in die Lampe schaut.
- **Scheinwerfer:** acht Stück rund um das Gelände (`Rules.LIGHTS`), niemand bedient sie. `Rules.light_target` rechnet auf
  allen Rechnern dasselbe Ziel aus Spielzeit und Flugplan, `_update_lights` folgt ihm träge.
- **Licht-Bonus:** War das Flugzeug beim Abschuss in einem Lichtkegel, gibt es `Rules.LIGHT_BONUS` = 1 Punkt extra
  (Bomber 4, Jäger 5).
- **Richten:** mit den Bewegungstasten wie an den Handrädern: **A/D** schwenken, **W/S** heben und
  senken, **rechte Maustaste** gedrückt fein. Das Gerät läuft mit Trägheit an und aus (Flak flott,
  Scheinwerfer träger, 1,12/0,8 rad/s); die Handräder drehen sich mit, dazu Kurbelgeräusch. Bots richten weiter auf
  ein Ziel.
- **Schein-Flak:** Alle paar Sekunden schießt anderswo in der Stadt eine unsichtbare Batterie einen
  Feuerstoß (Leuchtspuren, ferner Knall) auf einen Verband oder ins Blaue. Jeder Rechner würfelt
  das für sich; der Server weiß nichts davon, es gibt keinen Schaden.
- **Wertung:** Den Abschuss bekommt das Team mit dem letzten Treffer. Der Feed nennt Schützen und
  wer das Flugzeug gerade im Licht hatte.
- **Netz:** Alle rechnen Flugplan und Bahnen aus der Saat und der Spielzeit; Clients schätzen dazu
  die Serveruhr (`minigames/shared/server_clock.gd`). Richtungen gehen 15-mal pro Sekunde zum
  Server und von dort an alle. Jeder Schuss nennt die Spielzeit, zu der er fiel; der Server rechnet
  die Granate ab da nach (höchstens 0,4 s zurück), prüft Kadenz und Magazin und meldet Treffer und
  Abschüsse. Leuchtspuren und Lichtkegel zeichnet jeder Client selbst.
- **Bots:** Flak sucht das nächste (am liebsten angestrahlte) Flugzeug, hält mit Vorhalt drauf und
  schießt, wenn das Rohr passt. Scheinwerfer folgen dem nächsten Flugzeug oder suchen den Himmel ab.
- **Sounds:** `flak_schuss` (Aufnahme aus der Free Firearm Sound Library, tiefer und mit Druckstoß)
  und `sirene` (echter Fliegeralarm, gemeinfrei, siehe `assets/sounds/QUELLEN.md`); erzeugt mit
  `tools/sounds_erzeugen.py`: `flak_nachladen`, `flak_leer`, `flak_detonation`, `flak_treffer`,
  `kurbel`, `scheinwerfer_an`, `scheinwerfer` (Bogenlampe), `bomber`, `jaeger`.

## Mongo Fighters

Prügelspiel von der Seite (Kennung `mongo_fighters`, `minigames/mongo_fighters/`), solo, im Team-Modus in Teams, 2–12 Spieler,
immer **1 gegen 1**, solo im K.-o.-Turnier, in Teams als Staffelkampf.

- **Probe für Neulinge** (`minigames/shared/practice.gd`, höchstens 22 s, nach der Heldenwahl): Jeder steht allein mit dem gewählten
  Helden an einem Sandsack auf einer Feder (`training.gd`). Oben stehen vier Schritte mit Taste: Schlag, starker Schlag, Spezial,
  Blocken. Ist das Blocken dran, holt der Sack aus und schwingt zurück. Rechnet nur der eigene Rechner mit den Trefferboxen des Kampfs.
- **Arenen** (`arena.gd`, nur Bild): sechs Schauplätze, einer je Arena-Nummer (Tempel, Hafen bei Nacht, Bambusgarten, Rummelplatz, Dampfwerk,
  Bergkloster) mit eigenem Licht (`LIGHTS`), Farben (`THEMES`) und gemaltem Himmel (`himmel.gdshader`). Gezeichnet wird nur die gezeigte
  Arena (`set_shown`). Das Publikum jubelt bei Treffern und beim K.O.
- **Ablauf:** Heldenauswahl (12 s, endet früher, wenn alle bestätigt haben; wer nicht bestätigt, kämpft
  mit dem zuletzt markierten Helden), dann je Turnierrunde
  Ansage (3 s), Kampf, Ergebnis (4 s, nach dem Finale 2,5 s), am Ende das Schlussbild (`finale.gd`, 4 s) und
  erst danach die Tafel. **Alle Kämpfe einer Runde laufen gleichzeitig** in eigenen
  Arenen nebeneinander (Arena 1 bis 6, je 40 m auseinander). Die Verlierer sind raus und sitzen auf der
  Zuschauerbank einer Arena, die Sieger kommen in die nächste Runde. Bei ungerader Zahl bekommt einer
  ein **Freilos**: jemand, der bisher am wenigsten Freilose hatte (zufällig unter diesen).
  Rundennamen: Runde N, Viertelfinale (5–8), Halbfinale (3–4), Finale.
- **Zeitlimit** je Kampf (`fight_rules.gd`): 45 s, ab 9 Spielern 40 s, im Finale 60 s. Ist die Zeit um,
  gewinnt, wer **mehr Leben übrig** hat, gemessen als Anteil am eigenen Höchstwert (die Helden haben
  verschieden viel). **Gleichstand** (weniger als 0,5 % Unterschied): wer mehr Schaden ausgeteilt hat,
  sonst wer den letzten Treffer gelandet hat, sonst Münzwurf des Servers.
- **Wertung:** nach der Runde des Ausscheidens; wer in derselben Runde verliert, teilt sich den Platz.
  Der Turniersieger ist Erster, der Finalverlierer Zweiter. Wer mitten im Kampf geht, verliert ihn.
- **Tribüne** (`bench_names.gd`): Die Ausgeschiedenen sitzen bei wenigen weit auseinander, bei vielen enger. Ihre Namen sind kleiner und nehmen je Bild
  die erste Zeile, auf der sie weder auf einem anderen Namen noch hinter einer Anzeige liegen. Sitzt jemand hinter dem Kampf, steht die Kamera höher:
  40 cm, wenn man selbst kämpft, 85 cm beim Zuschauen, weil die Uhr dann tiefer hängt. Eine freie Zeile behält ein Name; muss er weg, springt er
  und blendet kurz ein (glitte er, liefe er über andere hinweg). Im Schlussbild gilt dessen Kamera (`view_camera()`, `taken()` in `finale.gd`).
  Prüfbilder: `tools/modus_schau.tscn` mit `--lagen tribuene,rundensieg,endsieg,sieg`.
- **Im Team-Modus: Staffelkampf** (`team_relay.gd`, `team_strip.gd`). Von jedem Team steht einer in der Arena, die anderen lösen ihn reihum ab: nach einem
  K.o. (1,3 s später) oder wenn seine Zeit um ist. Der Neue kommt auf der Seite seines Balkens herein (steht der Gegner dort, gegenüber), hat volles Leben und ist 1 s geschützt.
  - **Wertung:** Ein Kampf läuft immer bis zum Zeitlimit. Es zählt, wie viel Leben ein Team den Gegnern abnimmt, gemessen am Höchstwert des Getroffenen
    (100 Punkte = ein ganzer Kämpfer). Ein K.o. beendet nichts, die Ablösung rettet keine Punkte.
  - **Jeder kämpft:** Ein Einsatz dauert höchstens 15 s, bei vielen Leuten kürzer (`shift_time`, mindestens 6 s), so dass auch ohne ein einziges K.o. jeder
    drankommt. Deshalb auch kein „wer steht, bleibt“: Dort könnte einer allein alle besiegen, und der Rest seines Teams sähe nur zu.
  - **Zwei Teams** spielen einen Kampf (75 bis 120 s, 15 s je Kopf des größeren Teams), **drei und vier** jeder gegen jeden in drei Durchgängen zu 48 s
    (bei vieren zwei Kämpfe gleichzeitig). Platz nach Siegen (unentschieden zählt halb), dann nach dem Punkteabstand.
  - **Anzeige:** Unter den Lebensbalken je Team ein Schild mit Punkten, Restzeit des Einsatzes und den nächsten beiden. Wer wartet, liest unten, wie viele vor
    ihm sind und wann er spätestens dran ist.
  - **Tribüne:** Die Wartenden sitzen auf der Seite ihres Teams; Abstand und Namen wie im Turnier, die Kamera steht immer 40 cm höher.
  - **Weggang:** Geht der Kämpfende, steht sofort der Nächste da. Hat ein Team niemanden mehr, gewinnt das andere den Kampf, seine übrigen entfallen.
  - **Ungleiche Teams:** jede Größe, auch ein Einzelner (er steht nach einem K.o. selbst wieder auf). Es kämpft immer einer gegen einen mit
    vollem Leben. Mit Bots gewann das kleinere Team 101 von 200 (3 gegen 2), 107 von 200 (4 gegen 3) und 107 von 200 (5 gegen 1) Kämpfen, je einer unentschieden
    (`tools/mongo_fighters_staffel_messung.gd`).
  - Test: `tools/mongo_fighters_team_test.tscn`.
- **Steuerung** (über die Tastenbelegung): `move_left`/`move_right` laufen, `jump` oder `move_forward`
  springen, `crouch` oder `move_back` ducken, `dash` (Shift) blocken, `primary` leichter, `aim` schwerer,
  `interact` Spezialangriff. **Gamepad** (das erste angeschlossene, feste Belegung, weil die
  Tastenbelegung keine Gamepad-Tasten kennt): Stick/Steuerkreuz laufen, A oder hoch springen, runter ducken,
  LB/RB/RT blocken, X leicht, Y schwer, B Spezial; in der Auswahl Stick und A; Start öffnet das Pausenmenü. Zuschauer schalten mit
  `spectate_prev`/`spectate_next` (LB/RB) zwischen den laufenden Arenen.
- **Kampf:** Ducken senkt die Trefferzone (Feuerball fliegt drüber, außer beim großen Brummbär),
  Blocken hält nur nach vorn und lässt 20 % (Erdbeben 30 %) durch. Getroffene sind kurz benommen und
  fliegen zurück, ihr eigener Angriff bricht ab. Kämpfer schieben sich weg, Wände an beiden Seiten.
  **Kombo-Grenze** (`fight_rules.gd`, für alle Helden): Ein Treffer zählt zur Kombo, wenn er den Gegner
  noch benommen oder höchstens 0,15 s danach erwischt (geblockte Treffer beenden sie). Beim 4. Treffer in
  Folge bricht der Getroffene aus: nur 0,15 s benommen, mindestens 6 m/s Rückstoß und 0,8 s unverwundbar
  (endet früher, wenn er selbst angreift); Anzeige „Ausgebrochen!“. So gibt es keine Endloskombos
  (Wiesels Handkante war einmal schneller wiederholbar, als die Benommenheit dauerte).
- **Vier Helden** (je eine Datei in `heroes/`), sichtbar verschieden durch Größe und Zierteile auf der
  Spielfigur in Spielerfarbe:

  | Held | Spielstil | Spezialangriff |
  |---|---|---|
  | Ritter Rüdiger | ausgewogen, große Reichweite (Schwert, Schild, Helm) | Wirbelklinge: trifft vorn und hinten |
  | Brummbär | groß, 130 Leben, langsam, steckt wenig Rückstoß ein (Ringergürtel, Boxhandschuhe) | Erdbeben: Bodenwelle rundum, Springen hilft |
  | Wiesel | klein, schnell, Doppelsprung, 85 Leben (Ninja-Maske, Stirnband) | Blitzschritt: Vorstoß quer durch die Arena |
  | Funkel | Fernkampf (Zauberhut, glühende Hände) | Feuerball: Geschoss, man kann sich ducken |

  **Balance:** Wiesels Vorteil ist Tempo, nicht Schaden. Bei Schaden pro Sekunde (leicht und schwer, ohne Pause geschlagen)
  darf sie nicht über dem Schnitt der anderen liegen (Handkante 4 Schaden je 0,29 s, Drehtritt 9 je 0,54 s); das hält
  `tools/mongo_fighters_test.gd` fest (`_test_weasel_balance`).

  **Neuen Helden hinzufügen:** eine Datei in `minigames/mongo_fighters/heroes/` anlegen, fertig.
  Anleitung mit allen Feldern: [`docs/mongo_fighters.md`](mongo_fighters.md).
- **Netz** (wie Lasertag und Scharfschützen): Jeder rechnet seinen Kämpfer selbst (`fighter_sim.gd`)
  und schickt den Zustand 30×/s; der Server bündelt und verteilt. Fremde Kämpfer zeigen Clients mit
  `RemoteMotion` (Standard Hybrid, im Menü „Netz-Sync“ umschaltbar), der Server (auch als Host) mit dem
  bisherigen Puffer. Angriffe meldet der Client mit Ort und Tempo beim Ausholen; der Server prüft
  Kampfphase, Benommenheit, Abklingzeit und Ort (höchstens 1,5 m neben dem letzten Zustand), rechnet die
  Trefferbox selbst (auch Vorstoß und Sprungbahn) gegen die Trefferzone, die er vom Gegner sieht, und
  entscheidet Treffer, Block, Leben, Rückstoß und Sieg. Geschosse fliegen auf dem Server, Clients zeigen sie.
- **Wucht** (nur Darstellung, `fighter_view.gd` und `fighter_fx.gd`): Ein Treffer hält das Bild beider Kämpfer an
  (geblockt 0,03 s, leicht 0,05 s, schwer 0,1 s, K.o. 0,25 s), der Getroffene zittert und zuckt zurück, danach holt
  das Bild auf. Die Rechnung läuft weiter: `feet`, `facing` und `flags` der `FighterView` sind immer der wahre Stand, nur
  `position` ist das Bild. Farbschweif in der Heldenfarbe an Faust, Fuß oder Klinge (Länge aus den Zierteilen), Staub
  bei der Landung, Lichtring bei schweren Treffern. Beim K.o. fährt die Kamera an den Verlierer heran und schwenkt
  nach 1,3 s zum Sieger. Angriffshaltungen gehen aus der Deckung über Ausholen und eine Zwischenstellung in den Treffer und
  schwingen nach (`attack_pose`). Jeder Held hat eine eigene **Siegerpose** (`victory_pose`, nach Kennung); neue
  Helden ohne Eintrag jubeln wie die Spielfigur.
- **Anzeige:** Spezialangriff als Ring mit Symbol (nach Art des Angriffs), Taste und Restzeit; wieder bereit = Aufblitzen und
  Ton. „3 Treffer!“ steht unter dem Balken des Angreifers, ab dem zweiten Treffer in Folge (die Zahl schickt der Server).
- **Bank tippt:** Wer ausgeschieden ist, tippt je Kampf der nächsten Runde auf einen Sieger (Klick oder
  `move_left`/`move_right`), während der Ansage und bis 4 s nach „Los!“. Der Server nimmt die Tipps an und zählt sie
  (`bench_tips.gd`); Kämpfe, die durch einen Weggang enden, zählen nicht. **Keine Punkte**, nur im Schlussbild
  „Bester Riecher: Lena, 5 von 7“ (meiste richtige, bei Gleichstand weniger Tipps). Mit 2 Spielern gibt es keine Bank.
- **Bots** (`--bot`) tippen auf der Bank zufällig, wählen zufällig einen Helden, laufen zum Gegner, schlagen in Reichweite zu, blocken
  manchmal, springen über Bodenwellen, ducken sich unter Geschossen und nutzen den Spezialangriff passend.
- Dateien: `mongo_fighters.gd` (Ablauf, Netz, Server-Treffer), `fighter_sim.gd` (Bewegung, Trefferboxen),
  `fighter_view.gd` (Figur, Zierteile, Haltungen), `fighter_fx.gd` (Schweif, Funken, Staub), `fighter_hud.gd`,
  `tip_panel.gd` und `bench_tips.gd` (Tippzettel und Zählung), `fighter_bot.gd`, `fight_rules.gd`
  (Paarungen, Zeitlimit, Gleichstand, Kombo-Grenze), `arena.gd`, `hero_registry.gd`.
- **Tests:** `godot --headless --path . res://tools/mongo_fighters_test.tscn` (Helden, Bewegung,
  Trefferboxen, Regeln, keine Endloskombo mit Dauerklick, ganze Turniere mit 2–12 Spielern im Host-Modus, Block, abgelehnte Angriffe, Abgang
  im Kampf, Tipps, Trefferpause ohne Einfluss auf die Rechnung, Haltungen ohne Sprünge, längstes Turnier gegen `max_duration`:
  222,5 s von 330 s), Prüfbilder mit `tools/modus_schau.tscn` und den Lagen aus `tools/schau/mongo_fighters.gd` und über das Netz `tools/mongo_fighters_lauf.sh AUSGABE [PORT [BOTS]]` (Server und Bots:
  dieselben Paarungen, Freilose, Helden, Kampfausgänge und Treffer auf allen Rechnern, Platzierung).

## Mongo-Mechs

- Solo und Team, 2 bis 12 Spieler (`minigames/mongo_mechs/`). Erst bauen sich alle in 30 s einen
  Riesenroboter aus vier Teilen, dann 90 s Arena, jeder gegen jeden (oder Team gegen Team). Die
  eigene Figur sitzt oben im offenen Cockpit, die Kamera ist Third-Person hinter dem Mech.
- **Bauen:** Je Platz (Beine, Arm, Waffe, Modul) lost der Server für die Partie drei von fünf Teilen aus
  (`MechParts.pick_options`, immer mindestens eine Fernwaffe); jeder klickt eines je Zeile an und
  drückt „Fertig!“. Sind alle fertig, geht es nach 2 s los. Jeder startet mit einem zufälligen Mech
  aus der Auswahl. Alle sehen die Mechs der anderen live mitwachsen.
- **Teile** (`mech_parts.gd`, Werte dort; Grundwert 100 LP):

  | Beine | Tempo | Sprung | LP |
  |---|---|---|---|
  | Läuferbeine | 105 % | 100 % | +15 |
  | Spinnenbeine | 120 % | 120 % | −10 |
  | Kettenlaufwerk | 80 % | nein | +45 |
  | Räder | 138 % | 60 % | −20 |
  | Stampfer | 70 % | 55 % | +70 |

  | Arm | Wirkung |
  |---|---|
  | Schildarm | fängt 30 % jedes Treffers ab, Tempo 94 % |
  | Boxarm | Rechtsklick: Schlag (18, 3,4 m, Rückstoß, alle 1,6 s), +10 LP |
  | Düsenarm | Rechtsklick: Sprint in Laufrichtung (alle 3,5 s) |
  | Reparaturarm | +3 LP/s, wenn man 4 s nicht getroffen wurde, nur bis 70 % |
  | Ladearm | Waffe feuert 35 % schneller |

  | Waffe | Schaden | Reichweite | Takt | Eigenheit |
  |---|---|---|---|---|
  | Maschinenkanone | 4 | 24 m | 0,13 s | Dauerfeuer (Taste halten), leichte Streuung |
  | Raketenwerfer | 26 | 34 m | 1,35 s | langsam (19 m/s), Explosion 3,2 m |
  | Schrotkanone | 6 × 6 | 13 m | 0,95 s | Fächer |
  | Plasmawerfer | 17 | 30 m | 0,7 s | – |
  | Riesenhammer | 32 | 4,2 m | 1,05 s | Nahkampf mit Rückstoß |

  | Modul (`interact`) | Pause | Wirkung |
  |---|---|---|
  | Energiekuppel | 15 s | fängt 3 s lang 85 % des Schadens ab |
  | Schockwelle | 13 s | 8 m Umkreis: 8 Schaden, Gegner 2,5 s lang halb so schnell |
  | Kampfdrohne | 20 s | schießt 8 s lang selbst auf den nächsten Gegner mit freier Bahn (2,5 alle 0,4 s) |
  | Minenleger | 6 s | Mine (24, Umkreis 3,4 m), höchstens drei, je 25 s |
  | Überladung | 16 s | 4 s lang 30 % schneller laufen, 60 % schneller schießen |

  Module stehen in `mech_modules.gd`; der Server entscheidet über Pause, Treffer, Minen und Drohnenschüsse.
- **Aussehen:** Gekämpft wird auf einem Schrottplatz im Abendlicht (`mech_arena.gd`, Boden `schrottplatz_boden.gdshader`).
  Hinter der Mauer lehnt der Titan, der erste Mech von allen, halb überwuchert: Er schaut langsam hin und her, bei jedem
  Abschuss flammen seine Augen auf und er blickt dorthin, am Schluss hebt er den Daumen. Immer in Bewegung sind der
  Magnetkran mit einem Autowrack, das Förderband mit dem Schredder, der Rauch des Schmelzofens und die Scheinwerfer.
  Auf Containern stehen zwei Tribünen. Treffer machen das Publikum unruhig und die Gasfackeln auf der Mauer größer; bei einem
  Abschuss jubelt es, die Fackeln schießen hoch (nur dann leuchten vier echte Lampen), die Scheinwerfer schwenken auf das
  Wrack, der Kampfkreis glimmt und der Kran lässt seine Last fallen. Mauern und Deckungen baut weiter `mongo_mechs.gd` (nur
  Kollision, `_add_solid`), `dress()` kleidet sie ein: Schrottpresse in der Mitte, Container, Reifenstapel, Schrottsäulen,
  Gitterboxen, Stromkästen. Der Test hält ihre Lage je Spielerzahl per Prüfsumme fest und lässt nichts ins Spielfeld ragen.
  Steht die Kamera hinter dem eigenen Mech über der Mauer, blendet die Kulisse diese Seite aus (`_clear_view`), damit weder
  Publikum noch Titan im Weg sind. Schatten werfen nur grobe Kästen. Auf dem dedizierten Server entsteht nichts davon.
- **Anzeigen** (`mech_hud.gd`): unten links der eigene Mech als Umriss (Beine und Waffe wie gewählt) mit Lebenspunkten, unten rechts
  je Teil ein Ring mit Abklingzeit und Taste (Arme, die von selbst wirken, grün und ohne Taste), oben die Uhr, rechts die
  Punkte mit einem Stern je Abschuss, links die letzten Abschüsse, über Gegnern ein Lebensbalken. Das Fadenkreuz füllt beim
  Nachladen einen Bogen; Trefferkreuz und Schadensrichtung kommen aus `shared/hit_marker.gd`.
- **Schlussbild** (`mech_schluss.gd`, Name und Konfetti aus `shared/finale.gd`): 2 s „wer steht noch“, dann 4 s der Sieger nach
  Punkten vor dem Titanen. War sein Mech Schrott, steht er dafür wieder auf. Längste Runde 126 s von 155 s.
- **Mechs** (`mech_look.gd`, Prüfbilder `tools/mech_schau.tscn`): jedes Teil aus Quadern und Zylindern, deutlich verschieden (Knie nach
  hinten, vier Spinnenbeine, Ketten mit Laufrollen, Räder, Säulenbeine; Schild, Boxhandschuh, Düse
  mit Flamme, Schraubenschlüssel, Munitionskiste; drehende MG-Läufe, Raketenkasten auf der Schulter …),
  Rumpf in Spielerfarbe, 1,3-mal so groß wie der Bauplan. Zerstörte Mechs bleiben als dunkles Wrack stehen.
- **Kampf:** Geschosse fliegen waagerecht in Höhe der Mündung (rechts am Mech), das Fadenkreuz zeigt,
  wohin. Container, Reifenstapel, Säulen und der Block in der Mitte halten sie auf. Bei 0 LP ist man raus und schaut zu.
  Teamkameraden treffen sich nie (auch nicht mit Raketen). Der Kampf endet nach 90 s oder 1,5 s,
  nachdem nur noch eine Gruppe steht.
- **Wertung:** Punkte = verursachter Schaden + 30 je Abschuss + 1 je überlebter Sekunde (wer bis zum
  Schluss steht, bekommt die vollen 90). Die Punkte stehen oben rechts; daraus macht das Framework die
  Plätze (im Team die Summe).
- **Arena:** Schrottplatz mit Mauern, 14 m + 1,75 m je Spieler halbe Kantenlänge (2 Mechs 35 m, 12 Mechs 70 m
  breit), ab fünf Mechs ein zweiter Ring Deckung, auf allen Rechnern gleich.
  Startplätze auf einem Kreis, Teams nebeneinander.
- **Netzwerk** (Hybrid wie Lasertag): Laufen ist client-autoritativ (`AvatarSync`, fremde Mechs
  per Netz-Sync vorhergesagt). Schüsse, Treffer und Nahkampf gehören dem Server: Er prüft jeden Schuss
  (Abklingzeit, Abschussort), rechnet Flugbahn und Treffer mit den neuesten gemeldeten Positionen und
  schickt Schuss, Treffer, Lebenspunkte und Abschuss an alle. Wo ein Geschoss an der Wand endet, rechnet
  jeder selbst (`MechParts.flight_time`); der eigene Schuss erscheint sofort und wird mit der Kennung
  des Servers übernommen. Reparierte LP schickt der Server viermal je Sekunde.
- **Bots** (`--bot`): wählen nach ein paar Sekunden zufällig und melden sich fertig, laufen auf den
  nächsten Gegner zu, halten Abstand passend zur Waffe, laufen seitlich, umgehen Deckungen, schießen nur
  mit freier Bahn (zielen aus der Mündung), schlagen oder sprinten mit dem Arm. Mit `--bot-staerke` drehen leichte Bots
  langsamer, streuen mehr und warten nach jedem Schuss länger; schwere drehen schneller, streuen weniger und halten zum
  Teil vor. Mittel spielt wie immer.
- Tests: `godot --headless --path . res://tools/mongo_mechs_test.tscn` (Teile und Werte, Auswahl je
  Partie, Geometrie, alle Kombinationen bauen und bewegen, Bauphase und „Fertig“, Schüsse,
  Abklingzeit, Abschussort, Deckung, Teams, Raketen-Fläche, Hammer, Boxarm, Schild, Düse, Reparatur,
  Abschuss und Wrack, Bots, Wertung, Verlassen, 12 Spieler solo und in Teams), über das Netz
  `tools/mongo_mechs_lauf.sh AUSGABEORDNER [PORT [BOTS [solo|team]]]` (überall dieselben Mechs,
  Geschosse auf derselben Bahn, dieselben Abschüsse, Lebenspunkte und Endstand) und mit zwölf Bots
  `tools/zwoelf_lauf.sh AUSGABEORDNER PORT mongo_mechs`.
- **Führung für Neulinge:** Beim Bauen führt der eigene Mech jedes angeklickte Teil vor (Schuss, Schlag, Laufen, Modul) und nennt die Taste. Das ist reine
  Anzeige auf dem eigenen Rechner. Im Kampf stehen die Tasten der eigenen Teile da, bis jede einmal benutzt ist. Prüfbilder dafür, für Arena, Anzeigen und
  Schlussbild sowie die Vorlagen für Menübild und Lade-Clip: Lagen in `tools/schau/mongo_mechs.gd`.
- **Controller:** Bauen mit Steuerkreuz und A, im Kampf RT Waffe, LT Arm, X Modul.
