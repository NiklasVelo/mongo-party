# Plan: alle übrigen Modi auf das Niveau von Joshs Umbauten bringen (Task 2772, Schritt 1)

**Aktueller Stand: siehe „Abgleich mit Joshs Stand (23.12.2026)“ direkt hierunter.** Der Rest ist die Bestandsaufnahme vom 22.12.

Bestandsaufnahme: 22.12.2026, Basis `dev` = `979bdeae38cee4dcbe765133cc93da1c97ec8abc`. Reine Bestandsaufnahme, am Spiel wurde nichts geändert.

Grundlage: Code und Doku von 42 Modi einzeln gelesen, dazu die 48 Menübilder und Joshs Diffs. **Nicht gespielt, keine Tests gestartet.**
Fehler sind am Code belegt, nicht im Lauf nachgestellt; Unsicheres heißt „Verdacht“. Zeiten sind Schätzungen für KI-Arbeit samt
Testläufen und Prüfbildern: S unter 1,5 h, M 1,5 bis 3 h, L 3 bis 4 h oder mehr als ein Auftrag. Nutzen von 1 bis 5.

Inhalt: 1. Schon erneuert · 2. Maßstab und Bauanleitung · 3. Rangliste · 4. Pakete und Reihenfolge · 5. Konflikte und Prüfbefehle ·
6. Aufträge 0 bis 6 im Wortlaut · 7. Alle gefundenen Fehler · 8. Offene Entscheidungen · 9. Jeder Modus einzeln

---

## Abgleich mit Joshs Stand (23.12.2026, 05:20 Uhr) – dieser Abschnitt gilt

Geprüfter `dev`-Stand: `3414dc7e5beb6bfef9a1cb489f29ef174120ad20` im Original `devjosh8/mongo-party` (enthält `52ecdfb04fe88c59e2f0ad8b6a2af01d09c0f74a`).
Verglichen mit der Basis dieses Plans (`979bdeae3`) durch Lesen der Diffs. Nichts gespielt, keine Tests, keine neuen Bilder.
Alles unterhalb dieses Abschnitts ist der Stand vom 22.12.; was überholt ist, trägt dort einen Vermerk. Bei Widerspruch gilt dieser Abschnitt.

**Kurz:**
- Josh hat in gut vier Stunden (01:01 bis 05:11) **23 der 42 Modi** erneuert. Nicht auf der bisherigen Liste standen **Ritterturnier** und **Bodenlava** (05:11, während dieses Abgleichs).
- In allen 23 hat er nur Kulisse, Effekte und Anzeigen gebaut. Keine Rundenzeit, Punktzahl, Regel und kein Netzbefehl ist geändert.
- **18 Modi** hat er seit der Bestandsaufnahme nicht angefasst. Einer (Scharfschützen) ist durch uns fertig.
- Im gleichen Takt (rund 11 min je Modus) wäre er mit den 18 in etwa dreieinhalb Stunden durch. Das ist hochgerechnet, nicht angekündigt.
- Folge: **Wir bauen Regeln, Spielgefühl und Rückmeldung, keine Kulissen mehr.** Das übersteht einen Umbau von Josh: Im U-Boot liegen Druck und Ventil heute auf seinem neuen Boot (`e4a674b54`).

### A. Jeder Modus: was Josh geändert hat, was bei uns bleibt

„Schluss“ = Der Server ruft beim Spielende sofort `finish()`, die Ergebnistafel verdeckt Siegertext, Jubel und Joshs neue Siegereffekte. Kommt in Paket N1.
Die Zahlen sind neue/entfernte Zeilen im Modusordner.

**Von Josh groß erneuert (23)**

| Modus | Joshs Commit | Was sich geändert hat | Unsere Folge | Was genau bleibt |
|---|---|---|---|---|
| Plattform-Fallen | `a0d89d55c`, `e94656fd5` (+334/−15) | Himmelsuhrwerk, Platten glühen beim Wackeln | schrumpft | Schluss |
| Woolblock | `a0d89d55c` (+304/−8) | Nähzimmer, gestrickte Blöcke | entfällt | Fehler sind mit #2817 behoben. Idee: Schubsen in der Endphase |
| Heiße Kartoffel | `a8f76b917` (+550/−105) | Erntefest, Glutring, Glutrand | schrumpft | Schluss |
| Jump and Run | `9a4f71405` (+598/−82) | Drei volle Kulissen, Uhr, Rangliste | entfällt | Idee: nach dem eigenen Ziel zuschauen können |
| Wissensabfrage | `ae4dfd5fc` (+333/−83) | Fernsehstudio; Leuchten-Fehler miterledigt | schrumpft | Schluss |
| Sumo-Ring | `1b1732f1d` (+385/−71) | Polarnacht, Pinguine, neue Anzeigen | schrumpft | Schluss. Idee: Aufladen und Kontern |
| Fast Typers | `63845e59a` (+371/−37) | Schreibtisch, leuchtende Tasten | entfällt | – |
| Kritzel-Raten | `773a6c3f3` (+279/−46) | Atelier, Staffelei, Wortkacheln | schrumpft | Zeichnen dauert noch 80 s, angekündigt sind 60 s; zwei kleine Fehler; Schluss. Idee: Wortwahl und Rückgängig |
| Spelling Bee | `a6c906994`, `01825636f` (+300/−37) | Bühne im Bienenstock | entfällt | Idee: zu früh getippte Buchstaben merken |
| Malerei-Arena | `2a8d9d25d` (+351/−102) | Farbenfabrik, nasser Boden | schrumpft | Schluss; Fehler sind mit #2817 behoben. Idee: Rolle und Fass (liegen fertig auf `aris/2807-malerei-woolblock`, `ac11f952b`) |
| Kissenschlacht | `616cd26db` (+476/−230) | Riesenbett, neue Anzeigen | schrumpft | Schluss |
| Mongo-Börse | `86fe0d0c0` (+248/−58) | Handelssaal, Münzstapel, Kursgraph | schrumpft | Schluss; Graph verliert Punkte; Erklärkarte verdeckt den Handel |
| Stichfest | `8e233967b` (+773/−147) | Schiff, Tisch, Karten, Punktetafel | schrumpft | nur Schluss. Keine Regeländerung, kein Pulverfass |
| Schwerkraft-Billard | `a6415ccfc` (+637/−139) | Schwerkraft-Netz, Sonne, Spuren | schrumpft | Rettungsschuss löscht den Punkt des Angreifers |
| Pointen-Battle | `f5e300b8a` (+433/−153) | Comedy-Keller, Sprechblasen, Lachmeter | schrumpft | Getippter Text ohne Enter geht verloren; Runde 2 lost Gegangene ein; Schluss |
| Mongo Date | `bc9695dcc` (+509/−146) | Dachterrasse, Textfeld, Herzen | entfällt | Schluss dauert schon 6 s. Idee: Blick zum Nachbartisch |
| Mongo-Panzer | `6314623ea` (+493/−153) | Sandkasten, Kettenspuren, Anzeigen | schrumpft | Schluss. Idee: enger werdendes Feld |
| Lasertag | `418205298` (+484/−70) | Schwarzlichthalle, Trefferkreuz | schrumpft | Schluss. Idee: Energiekern in der Mitte |
| Leck im U-Boot | `1c97b33d1` (+670/−62) | Genietete Räume, Bootsschnitt | entfällt | Unser Druck und Ventil samt Schlussbild sind schon drin (`e4a674b54`) |
| Ritterturnier | `417193f54`, `bd6887489` (+640/−161) | Burgfest, Publikum, Zielleiste | schrumpft | Entscheidender Treffer und Freilos nie zu lesen; Schluss |
| Showdown | `bd6887489` (+613/−147) | Westernstadt, Revolver, Glocke bei „ZIEH!“ | schrumpft | Freilos nie zu lesen; Schluss |
| Chaos-Minigolf | `e76ed754f` (+673/−116) | Minigolfpark, Anzeigen | entfällt | Schluss dauert schon 4 s |
| Bodenlava | `3414dc7e5`, 05:11 Uhr (+536/−102) | Drei Höhenstufen, Höhenmesser | schrumpft | Schluss. Idee: jede Runde ein anderer Turm (Saat steht fest auf 9172) |

**Von Josh seit der Bestandsaufnahme nicht angefasst (18).** Geändert wurde dort höchstens durch unsere Fehlerrunde (`c12a09889`).

| Modus | Unsere Folge | Was bleibt oder schrumpft | Paket |
|---|---|---|---|
| Kaiju-Alarm | bleibt | Angriffe ankündigen, Trefferzeichen, eigener Schaden, Finale. Neue Stadt erst später | N2, später 13 |
| Mongo Fighters | bleibt | Wucht, Spezial-Anzeige, Bank mit Tipp. Sechs Bühnen zurückgestellt | N3 |
| Mongo-Küche | bleibt | Kochen hör- und sichtbar, glatte Balken, Gegner im Blick. Teller bleiben | N4 |
| Tung Tung Tung Sahur | bleibt | Zug fährt durch, Herzschlag, Schlag nicht durch Wände. Zweite Karte zurückgestellt | N5 |
| Schleuder-Mongos | bleibt | Wucht, Klang, Teamstand | 23, ohne Billard |
| Piratenschiffe | bleibt | Kompass, Schiffsanzeige, Schubser-Ruck; Seegebiete zurückgestellt | 24 |
| Rocket Mongos | schrumpft | Paraden, Vorlagen, Ball-Pfeil, Landering. Stadion zurückgestellt | 18 |
| Liga der Mongos (aus) | bleibt | Eigenes Team, Fähigkeiten unterscheidbar | 22 |
| Mongo Royale (aus) | bleibt | Tempo nach Spielerzahl, Zonenansage. Seltenheiten bleiben | 21 |
| Klavier-Hero | bleibt | Trefferfunken. Timing der Stücke bleibt | 30, ohne Börse |
| Sniper vs Runner | bleibt | Wegweiser; bei 5 Spielern in Durchgang 3 zwei Sniper | 28 |
| U-Boot im Dunkeln | bleibt | Sonarschirm; Zuschauer landen auf Booten Gegangener | 28 |
| Mongo-Imbiss | bleibt | Tasten zusätzlich zur Maus, Kassensturz | 28 |
| Kartrennen | schrumpft, ans Ende | Startampel, Zuschauen im Ziel, driftende Bots. Kulisse überlassen wir Josh | 5 |
| Verstecken | schrumpft, ans Ende | Auflösung am Ende, Vorwarnung vor dem Auto-Pfiff, Bots nur in passende Objekte | 10 |
| Seifenkistenrennen | schrumpft, ans Ende | Rempler, sichtbares Ducken; „Strohballen“ steht auch auf Schnee- und Wüstenstrecken | 17 |
| Flieger | wartet auf Joshs Ja | unverändert | 26 |
| Flugzeuge abschießen | wartet auf Joshs Ja | unverändert | 27 |

**Durch uns fertig:** Scharfschützen (`6d5365fd8`, drei Karten). Außerhalb der 42: Mongo Taktik (#2768).

### B. Neue Reihenfolge

| Platz | Paket | Warum hier | Aufwand |
|---|---|---|---|
| 1 | **N1** Siegerbild und Restfehler in Joshs Modi | Wirkt in 15 Modi auf einmal und macht seine Siegereffekte erst sichtbar | M |
| 2 | **N2** Kaiju-Alarm: Angriffe und Rückmeldung | Höchster Nutzen (5) unter den unberührten Modi | M |
| 3 | **N3** Mongo Fighters: Wucht | Viel Wirkung, wenig Risiko | S bis M |
| 4 | **N4** Mongo-Küche: Kochgefühl | Wie N3 | S bis M |
| 5 | **N5** Tung Tung Tung Sahur: Zug und Spannung | Braucht ein Ja zu Frage 2 | M |
| 6 | Schleuder-Mongos | Nur Wucht und Anzeige | S bis M |
| 7 | Piratenschiffe | Kompass zuerst | S bis M |
| 8 | Rocket Mongos ohne Stadion | Paraden, Ball-Anzeige | M |
| 9 | Kleine Runde: Sniper vs Runner, U-Boot im Dunkeln, Mongo-Imbiss | Kleine Fehler | M |
| 10 | Klavier-Hero, dann Liga, Royale | Klavier nur Optik; die anderen beiden sind ab Werk aus | je M |
| 11 | Kaiju-Alarm Teil 2 (Stadt) | Nur, wenn Josh sie nicht baut | M bis L |
| Ende | Kartrennen, Verstecken, Seifenkistenrennen | Joshs eigene Modi; vermutlich seine nächsten | je S bis M |
| wartet | Flieger, Flugzeuge abschießen | Nur mit Joshs Ja | je L |

Dass Kartrennen, Verstecken und Seifenkiste als Nächstes bei ihm drankommen, ist eine **Vermutung**: Er hat sie angelegt, und seine übrigen eigenen Modi
hat er bis auf Flieger und Flugzeuge abschießen schon erneuert. Er nimmt sich aber auch unsere vor (Börse, Stichfest, Panzer, Date).

Aufwand: S unter 1 h, M 1 bis 2 h, L mehr. Das sind Schätzungen für unsere Aufträge auf diesem Server. Den größten Teil machen Testläufe,
Prüfbilder und Warten auf freien Speicher aus; #2809 brauchte rund 3 h, weil mittendrin Joshs neues Boot kam.

**N1 bis N5 teilen sich keine Spieldateien** und dürfen gleichzeitig laufen, wegen des Speichers höchstens drei. Gemeinsam sind nur `docs/minigames.md`
und `assets/ladeclips/tipps.json`: jeder nur seinen Abschnitt und seine Zeile.

### C. Regeln für alle Pakete ab jetzt

Es gilt der Standardteil aus Abschnitt 6 mit diesen Änderungen:
1. **Keine neue Kulisse, kein neuer Anstrich der Anzeigen.** Nur Regeln, Rückmeldung, Ton und Anzeigen, die etwas Neues zeigen. Neue Teile in eigene Dateien.
2. Vor dem Start und alle 15 min `git fetch origin && git log --oneline HEAD..origin/dev -- minigames/ID`. Kommt Josh dazwischen, seine Fassung nehmen und
   nur unsere Regel oder Rückmeldung darauf setzen, wie bei #2809.
3. Bausteine aus `minigames/shared/` benutzen (`docs/framework.md`, „Gemeinsame Bausteine“), dort nichts ändern.
4. Nur der Standardlauf `tools/tests.sh` und der eigene Netzlauf, kein `--lang` (Niklas, 23.12.). Prüfbilder mit `tools/modus_schau.tscn`.
5. Wer `GameHelp` neu einbaut, ändert die Liste `HELP_GOALS` in `tools/ladeclips_test.gd` **nicht**, sondern nennt es im Bericht. Sonst stoßen N2, N3 und N5 dort zusammen.

### D. Die nächsten fünf Pakete

#### N1: Siegerbild und Restfehler in Joshs erneuerten Modi (M)

**Ziel:** Seine Optik bleibt, wie sie ist. Man soll sein Finale nur endlich sehen, und die belegten Fehler verschwinden.

1. **Ergebnistafel 3 s später.** Neue Funktion `finish_after(ranking, seconds := 3.0)` in `core/minigame.gd` (nur Server, zählt einmal, kürzt sich vor `max_duration`).
   Den `finish()`-Aufruf beim Spielende ersetzen in 15 Modi: `plattform_fallen`, `hot_potato`, `wissensabfrage`, `sumo_ring`, `kritzel_raten`, `malerei`, `kissenschlacht`,
   `mongo_boerse`, `stichfest`, `pointen_battle`, `mongo_panzer`, `lasertag`, `ritterturnier`, `showdown`, `bodenlava`. Kein eigenes Bild und nicht `finale.gd`:
   Das legte einen zweiten Schriftzug über seinen.
   - `force_finish()` muss weiter sofort ein Ergebnis liefern (`tools/zwoelf_test.gd` prüft das direkt).
   - In `core/game_manager.gd`: Läuft die Wartezeit, wertet `_abort_round` die wartende Rangliste, und der 12-s-Abbruch bei nur einer Partei greift nicht. Sonst gingen
     Punkte oder Rekorde verloren. `on_player_left` darf die Runde in dieser Zeit nicht ein zweites Mal beenden.
   - `max_duration` je Modus nachrechnen.
2. **Kritzel-Raten** (`kritzel_raten.gd`, `info.tres`): `TURN_TIME` 80 → 60. Fünf Durchgänge dauern dann 5 × 65 = 325 s, dazu 3 s Schluss; `max_duration` 300 → 345.
   Enthält ein Tipp das Wort („Eiszapfen“ bei „Eis“), bekommt nur der Rater „Knapp, das Wort steckt darin“ statt nichts. `_on_turn` ruft `_update_scores()`, damit der Stift
   beim Zeichner steht. Kommentar „bis zu 3“ → 5.
3. **Pointen-Battle** (`pointen_battle.gd`, `pointen_hud.gd`): Text im Feld kurz vor Zeitablauf als Entwurf an den Server schicken; ohne Enter zählt der Entwurf. Runde 2 lost nur
   Anwesende (`_active` statt `players` in `_begin_round`), auch mit nur zwei Übrigen prüfen.
4. **Schwerkraft-Billard** (`schwerkraft_billard.gd`, `_on_shot`): Wer gestoßen wurde und vergeblich gegensteuert, zählt noch 3 s als Treffer des Angreifers.
5. **Mongo-Börse** (`mongo_boerse.gd`, `_apply_state`): Platz im Graphen aus `elapsed / TICK` statt „hinten anhängen“. Der Handel beginnt erst, wenn die Erklärkarte bei allen zu
   ist, höchstens 12 s später (Vorbild `_reading` in `stichfest.gd`); 90 + 12 + 3 s passen in 130 s.
6. **Ritterturnier und Showdown:** Im entscheidenden Ritt steht erst „Treffer (2)“, nach 1,2 s der Sieger; `PASS_RESULT_TIME` ist dafür schon eingerechnet. „X hat ein Freilos“ kommt
   als zweite Zeile in die Ansage des nächsten Duells.

**Dateien:** `core/minigame.gd`, `core/game_manager.gd`, die Hauptskripte der 15 Modi, `schwerkraft_billard.gd`, `pointen_hud.gd`, `kritzel_raten/info.tres`, die betroffenen Abschnitte in `docs/minigames.md`.
**Tests:** neu: Wartezeit zählt einmal, Zeitlimit und Weggang währenddessen, Rekord bleibt. Dazu `kritzel_chat_test`, `pointen_battle_test`, `mongo_boerse_test`, `schwerkraft_billard_test`,
`ritterturnier_test`, `showdown_test`, `freilos_test`, `weggang_test`, `zwoelf_test`.
**Abhängig von:** nichts. **Beim Kürzen:** Punkt 6, dann die Erklärkarte in Punkt 5.

#### N2: Kaiju-Alarm, Angriffe lesen und Wirkung spüren (M)

1. **Strahl lädt 0,7 s:** Der Server merkt sich Richtung und Zeitpunkt, erst danach trifft er. In der Zeit glühen die Rückenstacheln, dazu der Ton `laser_laden`. Abklingzeit 12 → 11 s.
   Stampfen zeigt 0,35 s vorher den Bodenring. Hieb bleibt sofort. (Frage 3.)
2. **Trefferzeichen** mit `hit_marker.gd`: Kreuz und Ton beim eigenen Treffer (`_shot` kennt Schütze und Treffer), Bogen zur Richtung beim eigenen Schaden.
3. **„Dein Schaden 420 · Platz 2“** für die Armee, aus dem vorhandenen `_damage`.
4. **Rolle klar:** `GameHelp`: „Du bist das MONSTER“ bzw. „Haltet das Monster auf!“, in den ersten 20 s Pfeile zu freien Fahrzeugen.
5. **Spannung:** bei 40 % zerstörter Stadt Sirene und „Noch 10 %!“, letzte 10 s Ticken, Monster dampft unter 30 % Leben.
6. **Finale 4 s** mit `finale.gd`: Monster fällt um oder brüllt, danach die Ergebnistafel.
7. **Bots:** Armee weicht beim Laden zur Seite aus, Reaktion nach `BotLevel`.

**Dateien:** `minigames/kaiju_alarm/` (`kaiju_alarm.gd`, `kaiju_rules.gd`, `kaiju_look.gd` nur für die Stacheln), neu `kaiju_melder.gd`, eigene Testdateien.
Nicht ändern: `flieger/`, `shared/tank/`, `shared/plane_flight.gd`.
**Tests:** `kaiju_alarm_test` (Strahl-Prüfungen brauchen die Ladezeit), `kaiju_alarm_lauf.sh`, `zwoelf_test`, `weggang_test`; mit Bots vorher und nachher zählen, wie oft das Monster gewinnt.
**Abhängig von:** nichts; Punkt 1 von Frage 3. Nicht zugleich mit Paket 26 (Flieger). **Beim Kürzen:** Punkt 5.

#### N3: Mongo Fighters, Wucht und Beschäftigung auf der Bank (S bis M)

1. **Treffer mit Gewicht**, nur in der Darstellung: kurzes Innehalten (leicht 0,05 s, schwer 0,1 s, K.o. 0,25 s), beim K.o. fährt die Kamera heran, Farbschweif an Faust und Waffe, Staub bei der Landung. Die Rechnung
   in `fighter_sim.gd` läuft unverändert weiter.
2. **Haltungen:** Zwischenstellung und Nachschwung in `attack_pose`, eine Siegerpose je Held.
3. **Spezial als Ring** mit Symbol und Taste (`HudKit.Ring`) statt Text, mit Aufblitzen und Ton bei „bereit“; Zähler „3 Treffer!“.
4. **Bank:** Ausgeschiedene tippen vor jeder Runde auf einen Sieger. Zählt nicht, am Ende steht „Bester Riecher: Lena, 5 von 7“.
5. **Finale** mit `finale.gd`, 4 s, vor der Ergebnistafel.

**Dateien:** `minigames/mongo_fighters/` (`mongo_fighters.gd`, `fighter_view.gd`, `fighter_hud.gd`), neu `fighter_fx.gd`, eigene Testdateien. Nicht ändern: `fighter_sim.gd`, `heroes/*.tres`, `arena.gd` (Bühnen, falls Josh sie baut).
**Tests:** `mongo_fighters_test` (Turnier 2 bis 12, keine Endloskombo), `mongo_fighters_lauf.sh` (Ausgänge gleich), `zwoelf_test`; `max_duration` 330 s mit 4 s Finale bei 12 Spielern nachrechnen.
**Abhängig von:** nichts. **Beim Kürzen:** Punkt 4.

#### N4: Mongo-Küche, Kochen spüren (S bis M)

Teller, Rezepte, Punkte, Grundriss und die 150 s bleiben.
1. **Hören und sehen:** Figur hackt mit dem Arm, Ton im Takt, Schnipsel in Zutatfarbe; Brutzeln je belegtem Herd, Dampf ab gar, schwarzer Rauch ab verbrannt; Klingel an der Ausgabe. Töne aus Code wie `uboot_sonar/sonar_sounds.gd`.
2. **Glatte Balken:** Clients rechnen den Fortschritt weiter und gleichen beim nächsten Paket an (heute springt er alle 0,5 s). Dafür muss der Zustand mitschicken, wo gerade geschnitten wird.
3. **Gegner im Blick:** oben ein Tauziehen-Balken in Teamfarben, dazu kurz das zuletzt servierte Gericht der anderen.
4. **Letzte 20 s Stoßzeit:** Ticken, Bestellungen blinken. Der Bestellabstand bleibt, damit Rekorde vergleichbar sind.
5. **Finale** mit `finale.gd`, 4 s.

**Dateien:** `minigames/mongo_kueche/` (`mongo_kueche.gd`, `kueche_look.gd`), neu `kueche_fx.gd`, `kueche_toene.gd`, eigene Testdateien. Nicht ändern: `kueche_rules.gd`, `tung_sahur/tung_look.gd`, `_orders_box` (Test greift darauf zu).
**Tests:** `mongo_kueche_test`, `mongo_kueche_lauf.sh`, `hilfen_test`, `zwoelf_test`. **Abhängig von:** nichts. **Beim Kürzen:** Punkt 3 ohne das Gericht.

#### N5: Tung Tung Tung Sahur, Zug und Spannung (M)

1. **Der Zug fährt durch** auf dem leeren Gleis, alle 25 s: 3 s vorher Gong, „Zug fährt durch!“ und blinkende Kante, dann 2 s Durchfahrt. Wer im Gleis steht, wird auf den Bahnsteig geschleudert; niemand
   scheidet dadurch aus, der Jäger ist zusätzlich 2 s betäubt. Zeitplan aus Uhr und Saat, Treffer prüft der Server. (Frage 2.)
2. **Nähe spüren:** Herzschlag und roter Rand ab 14 m zum Jäger.
3. **Fähigkeiten als Ringe** (`HudKit.Ring`) statt der langen Textzeile, für beide Seiten.
4. **Letzte 10 s „SAHUR DREHT DURCH“:** Jäger 15 % schneller, Licht flackert.
5. **Finale** mit `finale.gd`, 4 s.
6. **Fehler:** Schlag geht durch Säulen und Kiosk (`_server_swing`, Sichtstrahl wie beim Wurf); Bärenfalle hängt in der Luft, wenn man beim Legen springt (`Map.ground_height`); Trommelblitz bleibt nach einer
   Betäubung blau (`_flash.color`).
7. **Bots** verlassen das Gleis bei der Warnung.

**Dateien:** `minigames/tung_sahur/` (`tung_sahur.gd`, `tung_map.gd` nur für den Zug), neu `tung_zug.gd`, eigene Testdateien. Nicht ändern: `tung_look.gd` (die Küche nutzt es).
**Tests:** `tung_sahur_test` (Zug dort abschalten, Positionen sind fest), `tung_sahur_lauf.sh`, `kleidung_test`, `zwoelf_test`; mit Bots zählen, wie oft der Jäger gewinnt.
**Abhängig von:** Frage 2 für Punkt 1 und 4. Ohne Ja die Punkte 2, 3, 5 und 6 bauen. **Beim Kürzen:** Punkt 4.

### E. Offene Fragen

| Nr. | Für | Frage | Möglichkeiten | Empfehlung |
|---|---|---|---|---|
| 1 | Josh | Welche Modi erneuerst du als Nächstes? Wir würden Kaiju-Alarm, Mongo Fighters, Mongo-Küche und Tung Sahur nehmen. | a) Nehmt die vier, ich lasse sie so lange. b) Ich mache überall die Kulisse, ihr nur Regeln und Rückmeldung. c) Ich mache alles selbst. | b |
| 2 | Niklas | Soll bei Tung Sahur alle 25 Sekunden ein Zug durchfahren, der jeden vom Gleis schleudert, und der Jäger am Ende schneller werden? | a) Beides. b) Nur der Zug. c) Nichts davon. | a |
| 3 | Niklas | Soll das Monster im Kaiju-Alarm seinen Strahl kurz aufladen, damit man ausweichen kann? Heute trifft er sofort. | a) Ja, 0,7 Sekunden, dafür ist er etwas öfter bereit. b) Nur zeigen, aber weiter sofort treffen. c) So lassen. | a |
| 4 | Niklas, danach Josh | Dürfen Joshs neue Modi noch kleine Regel-Ideen bekommen? Seine Optik bliebe. | a) Drei: Panzerfeld wird am Ende enger, Zeichner wählt aus drei Wörtern, Energiekern im Lasertag. b) Nur die Wortwahl. c) Keine. | a |
| 5 | Josh | Dürfen wir an Flieger und Flugzeuge abschießen? | a) Ja, beide. b) Nur Anzeige und Rückmeldung. c) Nein. | b |

Nicht mehr offen: Druck und Ventil im U-Boot sind eingebaut, 60 s bei Kritzel-Raten sind entschieden (fehlen aber noch im Code, N1), Seltenheiten im Royale und Klavier-Timing bleiben.

### F. Nicht geprüft

- Nichts gespielt oder gemessen. Die Restfehler sind im Code von `dev` nachgelesen, nicht nachgestellt.
- Joshs reine Kulissen-Dateien und Shader sind nur nach Umfang gesichtet, nicht Zeile für Zeile. Gelesen sind die Änderungen an den Hauptskripten.
  Ob seine neuen Szenen auf schwachen Rechnern flüssig laufen, ist offen.
- Was Josh lokal baut, sieht man erst nach seinem Push.

---

## 1. Schon erneuert oder in Arbeit: nicht einplanen

> **Überholt (23.12.2026):** Die Liste ist unvollständig, es sind 23 weitere Modi dazugekommen. Es gilt Tabelle A oben.

| Modus | Beleg | Was |
|---|---|---|
| Brückenbauer | `fc067c800`, `63f08c778` (Josh, 22.12.) | Neu gebaut: freies Bauen, Statik, sechs Karten |
| Mongo Mechs | `db90323d6` (Josh, 22.12.) | Module, größere Arena, neue Roboter |
| Tasten-Duell | `47885115b` (Josh, 22.12.) | Neue Kulisse, Türme aus Tastenkappen; Regeln gleich |
| Lampenfieber | `47885115b` (Josh, 22.12.) | Theater; Regeln gleich |
| Pferderennen | `47885115b`, `b81917341` (Josh, 22.12.) | Eigene Figuren, Kulisse; Regeln gleich |
| Mongo Taktik | Branch `aris/2768-mongo-taktik` (`dd4de193f`) | Eigener Auftrag #2768 |
| Seifenkiste, nur Gelände | `f75e38290` | #2753 fertig; der Rest des Modus steht unten |

**Weitere Modi, die Josh in letzter Zeit groß erneuert hat** (aus der Historie seit 1.12., nur Commits ab etwa 250 neuen Zeilen Code):

| Modus | Beleg | Folge für den Plan |
|---|---|---|
| Sniper vs Runner | `456374060` (17.12., +1134/−276): doppelt so lange Strecke, Weste | Kein Umbau. Nur Wegweiser und Anzeige (Paket 28) |
| Schleuder-Mongos | `85a944318`, `99d091f20`, `bdd7e6a1a` (15. bis 18.12.): 15 Level, drei Karten | Level und Physik bleiben. Nur Wucht und Anzeige (Paket 23) |

Keine Neubauten, aber von Josh gerade angefasst: Klavier-Hero (Stücke, zuletzt `e6ac40277`) und acht Modi mit je einer neuen
Mutation (`4c49a7b0f`: Heiße Kartoffel, Bodenlava, Lasertag, Rocket Mongos, Malerei, Woolblock, Panzer, Kissenschlacht). Diese
Mutationen müssen jeden Umbau überleben. Josh committet als `devjosh8` **und** als `t <t@t>`; wer nur nach `devjosh8` sucht, übersieht
alle fünf Umbauten.

---

## 2. Maßstab: was Josh gemacht hat, als Bauanleitung

Es gibt zwei Stufen. Vor jedem Auftrag entscheiden, welche gilt:

- **Stufe A, neue Hülle** (Lampenfieber +234 Zeilen, Tasten-Duell +279): Regeln, Netz und Tests bleiben, dazu kommen Kulisse, Licht,
  Reaktion auf den Spielstand und Anzeige. Richtig, wo das Spielprinzip trägt.
- **Stufe B, neuer Kern** (Brückenbauer von 1883 auf 3266 Zeilen, 877 Zeilen im Hauptskript auf 462): Die Entscheidung des Spielers wird
  interessanter. Richtig, wo der Modus heute Zufall ist oder nach zwei Runden alles gezeigt hat.

### Bauanleitung

| Bereich | Vorher beim Brückenbauer | Was Josh gebaut hat | Regel für uns |
|---|---|---|---|
| **Spieltiefe** | Bauteile auf ein Raster setzen, Gegner ansägen | Vier Baustoffe mit klaren Stärken, frei verbinden, festes Budget, echte Rechnung | *Eine* gute Entscheidung mit sichtbarer Folge statt fünf neuer Regeln. Was nervt (Sägen), fliegt raus |
| **Ausprobieren** | Erst am Ende sah man, ob es hält | Probefahrt beliebig oft, Färbung live | Rückmeldung während des Tuns; Fehler kosten Sekunden, nicht die Runde |
| **Karten** | Eine Schlucht | Sechs Karten, die die *Lösung* ändern (Höhe, Anker, Breite), nicht nur die Farbe; aus `round_seed`, mit `--map` prüfbar | Drei gute Karten reichen. Jede hat einen Blickfang und eine Eigenheit beim Spielen. Rekorde je Karte (`record_variant()`) |
| **Verständlichkeit** | Lange Hinweiszeile | Ziel in einem Satz, drei Schritte beim ersten Mal, höchstens 3 bis 4 Tasten, Kosten am Mauszeiger | Prüfliste „in 10 Sekunden verstanden“ (`docs/entwicklung.md`) |
| **Oberfläche** | Labels in Kästen | Selbst gezeichnete Bausteine: Bild statt Text, Zahlen laufen weich, Auswahl hebt sich an | `Control._draw()` mit `PartyTheme`-Farben und `TitleFont`; keine Textlisten mit Sonderzeichen |
| **Kulisse** | Ein paar Quader | Eigene Datei, wenige gemeinsame Meshes, Licht und Himmel je Karte, etwas bewegt sich immer | Kulisse kennt keine Regeln. Sie hat `build()` und `set_mood()`/`animate()` und reagiert auf den Spielstand |
| **Animation** | Harte Wechsel | Alles bewegt sich mit `lerp(…, 1 − exp(−k·delta))`, Kamera fährt, Kamerastoß bei Bruch, Figur duckt sich oder jubelt | Kein Zustand springt. Jeder Treffer hat Bild, Ton und Bewegung zugleich |
| **Finale** | Laster fahren, dann Tabelle | Kolonne von leicht nach schwer, eigene Brücke hin: Blick wandert zur besten, 3,5 s stehen lassen | Höhepunkt zeigen, **dann** `finish()`: Es wechselt sofort zur Ergebnistafel |
| **Ton** | Wenige Effekte | Vorhandene Töne in anderer Höhe, Tonfolge steigt mit dem Fortschritt | Keine Downloads. Tonhöhe und Lautstärke als Ausdrucksmittel, Countdown mit `Sfx.countdown` |
| **Bots** | Vorhanden | Drei Stufen, bauen echte Lösungen (`Rules.bot_plan`) | Bots müssen jede neue Regel und Karte benutzen, Stärke aus `core/bot_level.gd` |
| **Aufbau** | Ein großes Skript | Regeln, Rechnung, Land, Deko, Bedienung, Anzeige getrennt; Regeln ohne Szene testbar | Hauptskript nur Ablauf und Netz. Neue Teile in eigene Dateien, nichts über rund 600 Zeilen |
| **Netz** | Einzelne Schritte | Ganzer Plan als Zustand, Server prüft und rechnet, Clients rechnen die Anzeige nach | Was aus Saat und Uhr folgt, nicht senden. Regeln zählt nur der Server |
| **Prüfbilder** | Botlauf | `tools/bruecken_schau.tscn`: feste Lagen ohne Server als Bilder | Jeder Umbau bekommt Prüfbilder, und jemand **sieht sie an** |

**Die übrigen Umbauten kurz:** Mechs zeigt, wie man *eine* Ebene ergänzt, ohne den Kern anzufassen: neue Kategorie in eigener Datei
(`mech_modules.gd`), eine Taste, Abklingzeit, Bots benutzen sie; zugleich wurde ein zu starkes Teil geschwächt. Beim Pferderennen waren
eigene Figuren mit Persönlichkeit der Gewinn (der erste Wurf wurde eine Stunde später noch einmal ersetzt). Lampenfieber und Tasten-Duell zeigen,
wie viel 150 bis 280 Zeilen Kulisse bringen, wenn Licht oder Hintergrund den Spielstand erzählen. Die **Zwischenbildschirme** (`9b213fc8f`)
legen das Aussehen fest: dunkles Violett, Gold, Milchglas, Leuchtrahmen, Zeilen gleiten beim Platztausch. Jede neue Anzeige muss daneben passen.

### Wiederverwendbare Bausteine, die es schon gibt

| Baustein | Pfad |
|---|---|
| Farben, Kästen, Titel, Leuchtrahmen, Aufploppen, Funken | `ui/party_theme.gd` (`box`, `title`, `text`, `glow`, `drop_in`, `pop`, `burst`, `make_glass`) |
| Vorbild gezeichnete Anzeige | `minigames/brueckenbauer/bruecken_hud.gd` (`Draw`, `Money`, `Tools`, `Convoy`, `Board`) |
| Zeilen mit Gesicht, Platztausch, Medaille; Zeitring | `ui/rank_row.gd`, `ui/face_thumbs.gd`, `ui/time_ring.gd` |
| Landschaft als ein Mesh (Quader, Kegel, Fels) | `minigames/brueckenbauer/bruecken_poly.gd`; Baumarten, Berge, Schnee, Rauch in `bruecken_deko.gd` |
| Theater: Samt, Lichtkegel, Lichterrahmen, Publikum | `minigames/lampenfieber/theater.gd`, `samt.gdshader`, `lichtkegel.gdshader` |
| Tribüne, Wimpel, Konfetti; Publikum als MultiMesh | `minigames/pferderennen/race_scenery.gd`; `minigames/klavier_hero/stage.gd` (`_build_crowd`) |
| Hintergrund, der mit dem Stand wechselt | `minigames/tasten_duell/duell_kulisse.gd`, `hoehe.gdshader` |
| Shader | `core/shaders/` (`glass`, `lava`, `surface`, `sky`, `shockwave`, `sunburst`, `curtain`) |
| Oberflächen | `core/surface_material.gd`; feine Struktur kommt über `core/surface_detail.gd` von selbst |
| Startmeldung, Karte beim ersten Mal, Hinweiszeile, Randpfeil, „+5“ | `minigames/shared/game_help.gd` |
| Zuschauen, Musik, Serveruhr, Freilos, Rempler, Panzer, Flug | `Minigame.show_spectating`, `minigames/shared/` |
| Bilder, Clips | `tools/modus_bild.sh`, `tools/lade_clips.sh`, ohne Grafikkarte erst `tools/software_grafik.sh` |

Fast alle übrigen Modi sind auf dem Stand vor Joshs neuem Aussehen: **Keiner der 42 benutzt `PartyTheme` ausdrücklich**, nur sechs benutzen
`GameHelp` (Küche, Stichfest, Piratenschiffe, Imbiss, Börse, Ritterturnier), und bei vielen verschwindet der Sieger sofort hinter der Ergebnistafel.

---

## 3. Rangliste

> **Überholt (23.12.2026):** Es gilt die Reihenfolge in Abschnitt B oben.

Sortiert nach Nutzen für die Spieler, dann nach Aufwand. Bei Gleichstand zuerst, was heute am schlichtesten ist und in jeder
Besetzung vorkommt. „Aus“ = ab Werk ausgeschaltet. Die Paketnummer ist die Baureihenfolge; gemeinsame Arbeit an verwandten Modi verschiebt einzelne.

| Rang | Modus | Nutzen | Aufwand | Stufe | Größter Gewinn | Paket |
|---|---|---|---|---|---|---|
| 1 | Malerei-Arena | 5 | S | A+ | Farbe, die wie Farbe aussieht; Auszählung als Finale | 1 |
| 2 | Leck im U-Boot | 5 | S | B | Heute reiner Zufall, künftig Spuren lesen und bluffen | 6 |
| 3 | Scharfschützen | 5 | M | A+ | Drei richtige Karten statt einer Quaderwiese | 2 |
| 4 | Pointen-Battle | 5 | M | A+ | Vortrag, Lacher, Pointe des Abends | 3 |
| 5 | Kritzel-Raten | 5 | L | A+ | Wortwahl, Rückgängig, Galerie; heute bricht die Runde ab | 4 |
| 6 | Kartrennen | 5 | L | A+ | Strecken mit Kulisse, Startampel, Ziel ohne Leerlauf | 5, 14 |
| 7 | Kaiju-Alarm | 5 | L | A+ | Häuser stürzen richtig ein, lesbare Angriffe | 7, 13 |
| 8 | Plattform-Fallen | 4 | S | A | Schauplatz, Ebenen-Anzeige, Finale | 6 |
| 9 | Woolblock | 4 | S | A+ | Wolle, Symbole je Farbe, Schubsen am Ende | 1 |
| 10 | Tung Tung Tung Sahur | 4 | S | A+ | Zug fährt durch, zweite Karte, Herzschlag | 10 |
| 11 | Heiße Kartoffel | 4 | S | A+ | Wurf statt Umspringen, Karte mit Wegen | 9 |
| 12 | Bodenlava | 4 | S | A+ | Jede Runde ein anderer Turm, Gipfel als Ziel | 9 |
| 13 | Mongo-Küche | 4 | S | A | Kochen hör- und sichtbar, Gegner im Blick | 12 |
| 14 | Verstecken | 4 | S | A | Auflösung, Leben auf der Karte, Anzeige | 10 |
| 15 | Lasertag | 4 | S | A+ | Westen, wechselnde Arena, Energiekern | 11 |
| 16 | Mongo Fighters | 4 | M | A | Wucht, echte Bühnen, Siegmeldung | 8 |
| 17 | Showdown | 4 | M | A | „ZIEH!“ ist heute stumm; Nahbild, Tribüne spielt mit | 15 |
| 18 | Mongo-Panzer | 4 | M | A+ | Vier Themen, enger werdendes Feld | 11 |
| 19 | Wissensabfrage | 4 | M | A | Studio, Zahlenstrahl bei Schätzfragen | 3 |
| 20 | Seifenkistenrennen | 4 | M | A+ | Eigene Kisten, lebendige Fahrer, Rempler | 17 |
| 21 | Jump and Run | 4 | M | A+ | Strecken mit Gesicht, Zuschauen nach dem Ziel | 16 |
| 22 | Ritterturnier | 4 | M (mit Wetten L) | A | Treffer-Regie, volle Tribünen | 15 |
| 23 | Rocket Mongos | 4 | L | A | Stadion mit Publikum, Paraden, Wiederholung | 18 |
| 24 | Stichfest | 4 | L | A | Gezeichnete Karten, die sich bewegen; keine Regeländerung | 19 |
| 25 | Mongo Date | 4 | L | A+ | Alle sehen die besten Patzer | 20 |
| 26 | Mongo Royale (aus) | 4 | M | A+ | Tempo nach Spielerzahl, Anzeige; Seltenheiten bleiben | 21 |
| 27 | Liga der Mongos (aus) | 4 | M | A | Eigenes Team klar, Karte, Fähigkeiten unterscheidbar | 22 |
| 28 | Flieger | 4 | L | A+ | Radar, Trefferzonen, Wetter | 26 |
| 29 | Flugzeuge abschießen | 4 | L | A+ | Man sieht etwas, Dorf als Einsatz | 27 |
| 30 | Chaos-Minigolf | 3 | S | A | Stöße hören, Bahn vorher zeigen | 12 |
| 31 | Piratenschiffe | 3 | S bis M | A | Kompass, Schiffsanzeige, Seegebiete | 24 |
| 32 | Kissenschlacht | 3 | S | A | Sturz auskosten, Prozent erklären | 25 |
| 33 | Sumo-Ring | 3 | S | A+ | Aufladen und Kontern | 25 |
| 34 | Fast Typers | 3 | M | A | Stadion, Gegner im Textfeld | 29 |
| 35 | Spelling Bee | 3 | M | A | Tippen puffern, Mitraten | 29 |
| 36 | Schleuder-Mongos | 3 | M | A | Splitter, Klang, Anzeige | 23 |
| 37 | Schwerkraft-Billard | 3 | M | A+ | Andere Sonnensysteme, Sog-Warnung | 23 |
| 38 | Mongo-Börse | 3 | M | A | Vermögen der anderen sehen; ein Knopf bleibt | 30 |
| 39 | Klavier-Hero | 3 | M | A | Trefferfunken, Bühne im Takt; Timing bleibt | 30 |
| 40 | Sniper vs Runner | 2 | S | A | Nur Wegweiser und Anzeige | 28 |
| 41 | U-Boot im Dunkeln | 2 | S | A | Nur Sonarschirm und Feinschliff | 28 |
| 42 | Mongo-Imbiss | 2 | S | A | Nur Oberfläche, am 15.12. schon neu | 28 |

Stufe „A+“ = neue Hülle plus eine kleine spielerische Ergänzung.

---

## 4. Pakete und Reihenfolge

> **Überholt (23.12.2026):** Reihenfolge und Zuschnitt stehen jetzt oben in B und D. 0a, 0b, 2 und der U-Boot-Teil von 6 sind fertig; 1, 3, 9, 11, 12 (Golf), 15, 16, 19, 20, 25, 29 sowie Billard (23) und Börse (30) entfallen bis auf das, was in N1 steht.

Jedes Paket ist auf höchstens 4 Stunden geschnitten. „Nach“ nennt echte Abhängigkeiten; alles andere darf gleichzeitig laufen.

| Paket | Inhalt | Schätzung | Nach | Darf nicht gleichzeitig laufen mit |
|---|---|---|---|---|
| **0a** | Fehlerrunde: Kern (Weggang vor dem Start) und belegte Fehler | 3 h | – | allen Moduspaketen |
| **0b** | Gemeinsame Bausteine in `minigames/shared/`, Prüfbild-Werkzeug | 2,5 h | – | – (parallel zu 0a) |
| **1** | Malerei-Arena + Woolblock | 3 h | 0 | – |
| **2** | Scharfschützen | 2,5 h | 0 | 21, 28 (`scope_overlay.gd`, `kar98k*`) |
| **3** | Pointen-Battle + Wissensabfrage | 3,5 h | 0 | – |
| **4** | Kritzel-Raten | 3,5 h | 0 | – |
| **5** | Kartrennen Teil 1: Anzeige, Start, Ziel, Kulisse | 4 h | 0 | 18 (`kart.gd`) |
| **6** | Leck im U-Boot + Plattform-Fallen | 3 h | 0 | – |
| 7 | Kaiju-Alarm Teil 1: Anzeige, Rückmeldung, Ladezeit des Strahls | 3 h | 0 | 26 (`flieger.gd`-Werte, `biplane.gd`), 11 (`shared/tank/`) |
| 8 | Mongo Fighters | 2 h | 0 | – |
| 9 | Bodenlava + Heiße Kartoffel | 3 h | 0 | – |
| 10 | Verstecken + Tung Tung Tung Sahur | 3 h | 0 | 12 (`tung_look.gd`) |
| 11 | Mongo-Panzer + Lasertag | 3 h | 0 | 7, 13 |
| 12 | Mongo-Küche + Chaos-Minigolf | 3 h | 0 | 10 |
| 13 | Kaiju-Alarm Teil 2: Stadt, Einsturz, Lagen, Finale | 3 h | 7 | 11, 26 |
| 14 | Kartrennen Teil 2: Strecke „Nachthafen“, driftende Bots | 2,5 h | 5 | 18 |
| 15 | Showdown + Ritterturnier (ohne Zuschauer-Wetten) | 4 h | 0 | – |
| 16 | Jump and Run (ohne Kurven) | 2,5 h | 0 | – |
| 17 | Seifenkistenrennen | 3 h | 5 (Renn-Anzeige) | – |
| 18 | Rocket Mongos (ohne Wiederholung) | 3,5 h | 0 | 5, 14 |
| 19 | Stichfest, nur Darstellung | 3,5 h | 0 | – |
| 20 | Mongo Date | 3,5 h | 0 | – |
| 21 | Mongo Royale | 2,5 h | 2 | 28 |
| 22 | Liga der Mongos | 3 h | 0 | 24 (`moba_gear.gd`) |
| 23 | Schleuder-Mongos + Schwerkraft-Billard | 3,5 h | 0 | – |
| 24 | Piratenschiffe | 2,5 h | 0 | 22 |
| 25 | Sumo-Ring + Kissenschlacht | 3 h | 0 | – |
| 26 | Flieger (vorher mit Josh absprechen) | 4 h | 13 | 7, 13 |
| 27 | Flugzeuge abschießen (vorher mit Josh absprechen) | 4 h | 0 | – |
| 28 | Kleine Runde: Sniper vs Runner, U-Boot im Dunkeln, Imbiss | 3 h | 2 | 21 |
| 29 | Fast Typers + Spelling Bee | 3,5 h | 3 (Bühne erprobt) | – |
| 30 | Klavier-Hero + Mongo-Börse | 3,5 h | 0 | – |

**Wellen:** 0a und 0b zusammen, übernehmen, dann 1 bis 6, dann 7 bis 12 (dabei 7 vor 11 und 10 vor 12), dann der Rest. Nach den ersten beiden fertigen Paketen einmal
anhalten und Niklas Bilder zeigen: Trifft der Stil, geht es weiter; sonst ist wenig verloren.

**Wie viele gleichzeitig:** Fachlich gehen alle sechs. Der Server hat 16 Kerne, aber nur 13 GB Speicher (beim Schreiben 3 GB frei), und
Netztests werden unter Last wacklig. Darum höchstens **drei** Aufträge zugleich und immer nur **eine** volle Testreihe
(gemeinsame Sperre: `flock /srv/autoai/projects/_worktrees/.mongo-tests.lock tools/tests.sh`).

---

## 5. Konflikte vermeiden und Joshs Vorrang prüfen

### Gemeinsam genutzte Dateien

| Datei | Warum Konflikt | Regel |
|---|---|---|
| `docs/patchnotes/<Version>.md` | Alle hängen unten an | **Nicht ändern.** Fertigen Satz ohne Modusnamen in den Bericht; Aris trägt beim Übernehmen ein |
| `assets/ladeclips/tipps.json` | Eine Zeile je Modus, Nachbarzeilen stoßen an | Nur die eigene Zeile. Das Ziel aus `GameHelp.intro` muss wörtlich darin stehen (`tools/ladeclips_test.gd`) |
| `docs/minigames.md` | Ein Abschnitt je Modus | Nur den eigenen Abschnitt, Inhaltsverzeichnis nicht |
| `docs/bots.md`, `docs/framework.md`, `docs/entwicklung.md` | Tabellen für alle | Nicht ändern, Text in den Bericht (Ausnahme: Paket 0b) |
| `core/shader_warmup.gd` | Alle Effekte an einer Stelle | Nur Paket 0b. Moduspakete wärmen eigene Shader selbst vor: winziges Mesh beim Laden, wie `mech_modules.gd` `_ready()` |
| `core/game_manager.gd`, `core/minigame.gd`, `core/keybinds.gd`, `core/character/*` | Kern | Nur Paket 0a. Ausnahmen: `core/keybinds.gd` in Paket 21 (Karte auf Taste M), `player_avatar.gd` (Ausblendhöhe je Figur) in Paket 25. Sonst als offene Frage melden |
| `minigames/shared/*` | Neue Bausteine | Nur Paket 0b legt an. Fehlt etwas: im Modusordner ergänzen und im Bericht nennen |
| `tools/zwoelf_test.gd`, `net_sync_test.gd`, `ladeclips_test.gd`, `hilfen_test.gd`, `mutation_test.gd` | Listen über alle Modi | Nur ändern, wenn sie sonst rot sind, und dann nur die eigene Zeile |
| `tools/lade_clips.sh` | Startzeiten-Liste | Nur die eigene Zeile |
| `project.godot`, `core/minigame_registry.gd`, `AGENTS.md` | Version, Liste | Nicht ändern |
| `assets/modi/<id>.webp`, `assets/ladeclips/<id>.ogv`, `minigames/<id>/*` | Je Modus eigene Dateien | Konfliktfrei. Wer ein Paket verwirft, verwirft sie mit |

**Modi, die Dateien anderer Modi laden:** Rocket Mongos nutzt `kartrennen/kart.gd`; Ritterturnier nutzt `showdown/horse.gd`; Kaiju nutzt
Werte aus `flieger/flieger.gd` (über `shared/plane_flight.gd`), `flieger/biplane.gd` und `shared/tank/`; Royale nutzt
`scharfschuetzen/scope_overlay.gd`, `flieger/biplane.gd` und `flieger/water.gdshader`; Piratenschiffe und Mongo Taktik (#2768) nutzen `liga_der_mongos/moba/moba_gear.gd`; Küche nutzt
`tung_sahur/tung_look.gd`. Diese Dateien im Umbau nur ergänzen, nie Namen oder Werte ändern.

### Prüfen, ob Josh den Modus selbst erneuert hat

Seine Fassung gilt, unsere wird verworfen. `ID` ist der Modusordner (bei mehreren Modi alle Ordner nennen).

**Vor dem Start** (alles außer Niklas' eigenen Commits seit diesem Plan):

```bash
git fetch origin && git log --no-merges --perl-regexp --author='^(?!.*ennigen)' --date=short \
  --format='%h %ad %an | %s' --shortstat 979bdeae38cee4dcbe765133cc93da1c97ec8abc..origin/dev -- minigames/ID
```

**Vor der Übernahme** (alles seit dem Abzweig des Branches, im Worktree des Auftrags):

```bash
git fetch origin && git log --no-merges --perl-regexp --author='^(?!.*ennigen)' --date=short \
  --format='%h %ad %an | %s' --shortstat $(git merge-base HEAD origin/dev)..origin/dev -- minigames/ID
```

- **Leer:** weiter.
- **Kleiner Fix** (wenige Zeilen, keine neuen Dateien): Fix in unsere Fassung übernehmen, weiter.
- **Neubau** (neue Dateien, neue Kulisse oder grob ab 150 Zeilen): Paket stoppen bzw. verwerfen und melden.

Auf GitHub liegen nur `dev` und `main`. Was Josh gerade lokal baut, sieht kein Befehl: Vor jeder Welle sollte Niklas ihm die Liste der Modi schicken.

---

## 6. Aufträge im Wortlaut

Jeder Auftrag = **Standardteil** + eigener Text. Beides zusammen in den Auftrag kopieren.

### Standardteil (gilt für 0a, 0b und jedes Moduspaket)

> Repo mongo-party, Basis `origin/dev` frisch geholt, eigener Worktree `/srv/autoai/projects/_worktrees/mongo-party-wt<Ticket>`, Branch
> `aris/<Ticket>-<Wörter>`. Lies `AGENTS.md`, dann in `docs/plan-modi-2772.md` Abschnitt 2 (Maßstab), 5 (Konflikte) und den Eintrag des Modus in Abschnitt 9.
> Sieh dir als Vorbild `minigames/brueckenbauer/` an, vor allem `bruecken_hud.gd`.
>
> **Zuerst prüfen**, ob Josh den Modus selbst erneuert hat (Befehl in Abschnitt 5). Bei einem Neubau nichts bauen, sondern das melden. Vor dem
> Abschluss mit dem zweiten Befehl noch einmal prüfen.
>
> **Regeln:** Der Kern des Modus bleibt. Hauptskript nur Ablauf und Netz; Kulisse und Anzeige in eigene Dateien. Server autoritativ, Kulisse und
> Karten aus fester Saat bzw. `GameManager.round_seed`. 1 bis 12 Spieler, Solo und Team wie in `info.tres`. Tasten nur über InputMap und
> `Keybinds.fill`. Material-Features nie zur Laufzeit einschalten, eigene Shader beim Laden vorwärmen. `one_shot`-Partikel vor `add_child` auf
> `emitting = false`. Keine Downloads, keine Nachbauten bestehender Spiele, keine echten Privatpersonen als Vorlage, nichts mit dem Hund Lucky.
> Vorhandene Mutationen, Rekorde und Kosmetik müssen weiter gehen. Bots spielen jede neue Regel und Karte.
>
> **Nicht ändern:** Patchnotes, `docs/bots.md`, `docs/framework.md`, `core/`, `minigames/shared/`, `project.godot` (Ausnahmen nennt der Auftrag).
>
> **Prüfen:** Prüfbilder mit `tools/modus_schau.tscn` (Paket 0b), je Karte und Phase, solo mit 4 und mit 12 Spielern, bei 1280×720 und 1920×1080. **Ansehen**
> und nachbessern, bis nichts verdeckt, abgeschnitten oder leer wirkt. Dann die Tests des Modus, sein Netzlauf (`tools/<id>_lauf.sh`, sonst
> `tools/test_run.sh`), zuletzt einmal `tools/tests.sh` unter der gemeinsamen Sperre (`flock`, Abschnitt 4). Danach Menübild, Lade-Clip, die eigene Zeile in
> `tipps.json` und den eigenen Abschnitt in `docs/minigames.md` erneuern.
>
> Nicht pushen, nicht mergen. **Bericht:** Branch, letzter Commit, was neu ist, Testergebnis, zwei bis vier Bilder (Pfade), ein Patchnote-Satz ohne
> Modusnamen, Offenes. Reicht die Zeit nicht: hinten in der Bauliste kürzen, nie bei Tests oder Bildern.

---

### Paket 0a: Fehlerrunde (Schätzung 3 h)

> **Überholt (23.12.2026):** Erledigt mit #2805 (`c12a09889`).

**Warum zuerst:** Die Fehler nützen auch dann, wenn Josh einen Modus später selbst erneuert, und der Kern-Fix betrifft viele Pakete.
`core/game_manager.gd`, `core/minigame.gd` dürfen hier geändert werden, `minigames/shared/` nicht (Paket 0b).

1. **Kern: Weggang vor dem Start.** `GameManager._on_player_left` ruft in INTRO und COUNTDOWN sofort `minigame.on_player_left`. Manche Modi beenden sich
   dort; `_on_minigame_finished` verwirft das Ergebnis, weil noch nicht PLAYING ist, `Minigame._finished` bleibt aber gesetzt. Die Runde steht dann bis zum
   Zeitlimit, ohne Punkte. Lösung: in INTRO und COUNTDOWN in `_left_early` ablegen wie bei TEAM_DRAW; `_set_phase` meldet es nach dem Start.
   Vorher alle `on_player_left` durchsehen, ob ein Modus den frühen Aufruf braucht. Betroffen: Kaiju-Alarm, Lasertag, Leck im U-Boot, Rocket Mongos.
2. **Allein übrig zwischen den Durchgängen:** Flieger, Scharfschützen, Sniper vs Runner, Schwerkraft-Billard prüfen beim Start jedes Durchgangs bzw. beim
   Weggang, ob noch zwei Parteien da sind, und enden sonst. Dazu Tung Sahur: Jäger nur aus Anwesenden losen.
3. **Turnierbaum** in Showdown (`:195`) und Ritterturnier (`:228`): nur Paare ab `_pair_index * 2` filtern. Test in `tools/freilos_test.gd`: Drei
   Duelle, im ersten geht einer.
4. **Mausfang beim Start** nur mit `can_capture_mouse()`: dreizehn Modi, Liste in Abschnitt 7.
5. **Alle übrigen Zeilen aus Abschnitt 7, die dort „0a“ tragen.** Jeder Fehler wird zuerst nachgestellt oder am Code bestätigt; stimmt einer nicht, das im
   Bericht sagen statt etwas zu ändern.

**Tests:** ein neuer Test „geht im Ladescreen, im Countdown, nach dem Start“ über **alle** Modi zu zweit: Die Runde endet, es gibt eine Rangliste. Dazu die Tests der
geänderten Modi und einmal die volle Reihe mit `--lang`.
**Fertig, wenn** kein Modus mehr nach einem Weggang bis zum Zeitlimit steht.

---

### Paket 0b: gemeinsame Bausteine (Schätzung 2,5 h)

> **Überholt (23.12.2026):** Erledigt mit #2806 (`8c8f119e7`).

**Nur neue Dateien** in `minigames/shared/` und `tools/`, dazu `core/shader_warmup.gd` und `docs/framework.md`. Kein Modus wird umgestellt, Joshs Dateien
bleiben unberührt (deshalb kopieren statt verschieben). Umfang klein halten: nur, was mindestens drei Pakete brauchen.

| Datei | Inhalt | Zuerst gebraucht von |
|---|---|---|
| `shared/hud_kit.gd` | Gezeichnete Teile nach `bruecken_hud.gd`: `panel()`, `title()`; `Board` (bis 12 Zeilen, Farbe, Name, Wert, Zusatzsymbole, Zeilen gleiten beim Überholen, eigene Zeile immer sichtbar, Teamsummen, „weg“); `Heads` (Kopfreihe: dabei, raus, Farbe); `Ring` (Abklingzeit mit Symbol und Taste); `Bar` (Balken mit Nachlauf); `Clock` (Zeit, letzte 10 s rot) | allen |
| `shared/hit_marker.gd` | Trefferkreuz, Bogen zur Schadensrichtung, kurzer Ton | 2, 7, 11, 21, 26 |
| `shared/low_poly.gd` | Kopie von `bruecken_poly.gd` plus Nadelbaum, Laubbaum, Busch, Fels, Haus mit Satteldach, Zaun, Laterne | 2, 5, 9, 13 |
| `shared/crowd.gd` + Shader | Publikum als MultiMesh, `set_mood(0…1)`, `cheer()`, Farben je Block, Hüpfen im Shader | 3, 5, 8, 15, 17, 18, 29 |
| `shared/show_stage.gd` | Samtvorhang, Lichtkegel, Dielen, `set_mood(farbe)`, `spot(position)` nach `theater.gd`, mit eigenen Shaderkopien | 3, 29, 30 |
| `shared/finale.gd` | Schlussbild: Kamera fährt zum Sieger, Name groß, Konfetti, `jubel`; der Server ruft `finish()` erst nach Ablauf (einstellbar 2,5 bis 6 s) | allen |
| `shared/fx.gd` | Vorrat für Splitter, Staub, Konfetti, Lichtring; auf jedem Rechner höchstens 12 zugleich | allen |
| `tools/modus_schau.gd/.tscn` | Prüfbilder für jeden Modus nach `bruecken_schau.gd`: `--modus ID --spieler N --karte K --zeiten 2,10,30 --bilder ORDNER`, feste Zeitschritte, kein Server | allen |

**Schnittstellen:** Jeder Baustein mit einem Aufrufbeispiel in `docs/framework.md` (neuer Abschnitt „Gemeinsame Bausteine“). Auf dem dedizierten Server baut keiner
etwas auf; Aufrufe dort sind folgenlos (wie `game_help.gd`). `finale.gd` verträgt `force_finish()` und den Weggang des Siegers und bleibt unter `max_duration`.
**Tests:** `tools/shared_bausteine_test.tscn`: 1, 4 und 12 Zeilen, lange Namen, Teams, 1280×720; Finale ruft `finish()` genau einmal. Dabei das Theme des Spiels
installieren (`PartyTheme.install()`), sonst misst der Test das falsche Aussehen. Ein Übersichtsbild aller Bausteine erzeugen und ansehen.
**Fertig, wenn** ein Moduspaket ohne Änderung an `shared/` auskommt.

---

### Paket 1: Malerei-Arena und Woolblock (Schätzung 3 h)

> **Überholt (23.12.2026):** Entfällt, Josh hat beide Modi erneuert (`2a8d9d25d`, `a0d89d55c`). Die Fehler sind mit #2817 behoben.

Beide leben vom Boden: Er soll das Schönste am Bild sein. Ordner `minigames/malerei`, `minigames/woolblock`. Regeln für Fläche, Farben und Sieg bleiben.

**Malerei-Arena**
1. **Farbe statt Schachbrett:** Die Datentextur bleibt ein Pixel je Feld. Der Shader liest die Nachbarn und zieht verlaufende Kanten mit Rauschen, Tropfen und
   nassen Glanz, der in 2 s abtrocknet. Gewertet wird unverändert je Feld. Spritzer auf Wänden und Klötzen.
2. **Farbbombe fliegt:** 0,3 s Bogen, dann Klecks, Funken, Schubs. Liegt die Mitte jenseits der Bande, zählt der Teil auf dem Feld (heute: nichts).
3. **Drei Eimer**, weiter höchstens einer gleichzeitig, von außen erkennbar: Extra-Bombe (heute), Rolle (5 s doppelte Pinselbreite), Fass (Bahn 12 × 2,5 m nach vorn).
4. **Drei Arenen** aus `round_seed`: Atelier (Staffelei, Tuben, Gipskopf), Hinterhof (zwei Mauern mit Durchgängen, Container), Museum (Säulenring, Mitte frei).
   Bemalbare Fläche auf ±2 % gleich.
5. **Anzeige** `mal_hud.gd`: oben *ein* Balken, der die Fläche live nach Farben aufteilt; eigener Anteil groß; Bombenring am Fadenkreuz; „ENDSPURT“ in den letzten 10 s.
6. **Finale:** Kamera steigt senkrecht über die Arena, Balken wachsen 2,5 s vom Letzten zum Ersten, Konfetti in Siegerfarbe. `finish()` 4 s später (`max_duration` 95 reicht).
7. **Bots:** steuern das nächste große fremde Gebiet an und werfen nur, wenn mindestens 8 fremde Felder oder ein Gegner im Kreis liegen.
8. **Rekord:** `record_max` 900 passt nicht zur großen Arena (1268 Felder). Neue Eimer machen alte Rekorde schlagbar, darum `record_variant()` um ein Kürzel ergänzen.

**Woolblock** (Regeln in `woolblock_rules.gd` nicht ändern)
1. **Wolle:** `wolle.gdshader` mit Maschenmuster und weichem Rand, je Farbe ein großes helles Zeichen (Rot Herz, Hellblau Schneeflocke, Grün Blatt, Gelb Stern,
   Orange Kreis, Lila Raute). Dasselbe Zeichen steht neben dem angesagten Wort; bei der Mutation „Falsche Farbe“ gehört es zum **Wort**, sonst löst es das Rätsel falsch auf.
2. **Großmutters Stube** (`wolle_stube.gd`): Das Feld ist eine Häkeldecke auf einem Tisch, dahinter Ohrensessel, Kamin, Lampe und eine erfundene strickende Oma,
   deren Hände schneller werden, je weniger Zeit bleibt.
3. **Verschwinden:** Blöcke ribbeln sich in 0,25 s zu einem Faden auf. Kollision geht wie bisher sofort weg, kommt aber gleich beim Wiederauftauchen zurück (heute 0,5 s zu spät).
4. **Takt:** Nadelklackern, in den letzten 3 s doppelt so schnell und höher, bei null Schnitt und Stille.
5. **Schubsen ab Runde 9** wie in Bodenlava (5,5 m/s, höchstens alle 0,7 s je Opfer), groß angesagt. Serverprüfung aus `bodenlava.gd:196-256` in den Modusordner kopieren.
6. **Anzeige** `woll_hud.gd`: Knäuel mit Farbe, Zeichen und Wort, der Faden läuft als Uhr ab; Kopfreihe der Lebenden. Finale mit dem Baustein.

**Tests:** `woolblock_test`, `mutation_test`, `zwoelf_test` (Startplätze in jeder Arena), `ui_schau` nutzt Malerei. Neu: `malerei_test` (gleiche Fläche je Arena, Bombe am Rand,
alle Eimer, Rekordgrenze) und Schubsen nur ab Runde 9.
**Fertig, wenn** man die Bilder beider Modi für ein anderes Spiel als vorher hält und niemand mehr Farben erraten muss.

---

### Paket 2: Scharfschützen (Schätzung 2,5 h)

> **Überholt (23.12.2026):** Erledigt mit #2808 (`6d5365fd8`).

Ordner `minigames/scharfschuetzen`. Gewehr und Regeln sind hervorragend und bleiben: Kar98k, Quickscope, ein Treffer, 3 Durchgänge, Zone, 5 s Schutz, Namen nur bei Teamkollegen.
`shared/kar98k*`, `bolt_action.gd` und `scope_overlay.gd` nicht ändern. Neu ist der Ort.

1. **Aufteilen:** `sniper_karten.gd` (Daten), `sniper_bau.gd` (Bausteine aus `low_poly.gd`; Optik in gemeinsamen Meshes, Kollision bleibt aus Quadern), `sniper_hud.gd`.
   Name `SniperMap` und `spawn_points` behalten, `tools/zwoelf_test.gd` lädt sie.
2. **Drei Karten**, 84 × 84 m, aus `round_seed`, Test mit `--map`:
   - **Bauernhof** (heutiger Grundriss): Scheune mit Heuboden, Maisfeld als Sichtschutz, Windrad.
   - **Bergdorf im Schnee:** Kirche mit begehbarem Turm, Fachwerkhäuser, zugefrorener Teich, Schneefall.
   - **Hafen bei Dämmerung:** Containergassen auf zwei Ebenen, Kran mit Kabine, Lagerhalle, Laternen.

   Je Karte zwei erhöhte Stellungen, die von mindestens zwei Seiten einsehbar sind, und kein Startplatz mit Sicht auf einen anderen. Häuser haben Fensterrahmen, Dach, Innenraum.
3. **Anzeige:** Durchgänge als drei Punkte, Zeit, Kopfreihe der Lebenden; fünf gezeichnete Patronen; runde Karte nur mit Zone, nächster Zone und eigenem Pfeil (keine Gegner).
   Treffer: goldenes Kreuz und „Treffer auf 63 m“.
4. **Finale je Durchgang:** Der letzte Schuss 2 s als Kugelkamera vom Lauf zum Ziel (Start und Ende stehen in `_rpc_shot`); sie muss in die vorhandene Pause passen.
5. **Ton:** Wind, Vögel oder Hafen leise, Gong vor der Zone, Trefferglocke, Jubel.
6. **Bots** laufen zwischen Deckungen (Punkte je Karte, AStar), ducken sich nach dem Schuss 1 bis 2 s, Stärke aus `BotLevel`.
7. `GameHelp`: „Ein Treffer reicht!“ und drei Schritte.

**Tests:** `zwoelf_test`, `net_sync_test`, `bolt_action_test`, `runner_sniper_test` (gleiche Waffe). Neu `scharfschuetzen_karten_test`: je Karte 12 freie Startplätze ohne
Sicht aufeinander, alles erreichbar, Zone überall begehbar, auf allen Rechnern gleich. Je Karte ein Botlauf mit 4 und 12.
**Fertig, wenn** jede Karte auf dem Bild sofort erkennbar ist. Reihenfolge beim Kürzen: Kugelkamera zuerst weglassen, nie eine Karte halb fertig lassen.

---

### Paket 3: Pointen-Battle und Wissensabfrage (Schätzung 3,5 h)

> **Überholt (23.12.2026):** Entfällt, Josh hat beide Modi erneuert (`f5e300b8a`, `ae4dfd5fc`). Restfehler in N1.

Zwei Bühnenshows. Beide nutzen `show_stage.gd`, `crowd.gd` und `finale.gd`, sollen aber deutlich verschieden aussehen: Comedykeller und Fernsehstudio.

**Pointen-Battle** (Anonymität bis zur Auflösung, Ersatzpointen und Punkte bleiben)
1. **Vortrag, 4 s vor der Abstimmung:** Lückentext als Leuchtschild, dann Pointe links Wort für Wort mit Tusch, danach rechts. Abstimmen erst danach.
2. **Comedykeller** (`comedy_club.gd`): Backsteinwand, Neonschild, runde Tische mit Lampen, dunkles Publikum. Es lacht in drei Stärken nach Stimmen, bei Ersatzpointen zirpen
   Grillen. Klänge selbst erzeugen (`tools/sounds_erzeugen.py`), Herkunft in `QUELLEN.md`.
3. Bis zur Auflösung stehen zwei **gleiche** Schattenfiguren am Mikrofon, sie dürfen nichts verraten. Dann geht der Spot an und der Autor läuft hin. Verlierer: Tomate, Abräumer: Konfetti.
4. **Stimmen** fallen als Chips in Spielerfarbe nacheinander auf die Karten.
5. **Finale 7 s:** „Pointe des Abends“ mit Lückentext und Autor, daneben die ersten drei. Dann `finish()`.
6. **60 weitere Lückentexte**, jugendfrei, ohne echte Personen. Bots antworten passend zur Art der Lücke (Name, Grund, Ding).
7. **Fehler, die der Umbau löst:** Nicht abgeschickter Text zählt bei Zeitablauf (Client schickt den Stand); Runde 2 lost nur Anwesende; Abräumer-Bonus erst ab 2 Stimmen.
8. **Zeit:** 12 Spieler 329 s, 6 Spieler mit zwei Runden 399 s, darum `max_duration` 460.

**Wissensabfrage** (Fragenformat, Leben, Schätzfragen und Teamwertung bleiben)
1. **Studio** (`quiz_studio.gd`): Bodenring aus 12 Segmenten als Uhr (letzte 5 s rot), LED-Wand, Scheinwerfer, Publikum; Podest zeigt je Kategorie ein Symbol.
2. **Auflösung in den vorhandenen 6 s:** 1 s Trommelwirbel bei dunklem Licht, dann die Lösung. Verlorenes Leben: Herz platzt. Ausscheiden: kurze Kamerafahrt zum versinkenden Sessel.
3. **Schätzfrage als Zahlenstrahl:** Köpfe fallen auf ihren Wert, der Zeiger fährt zur Lösung, „Punktlandung“ für den Nächsten. Eigene Schätzung bleibt sichtbar.
4. **Anzeige:** Fragekarte, vier Antwortkarten mit Buchstaben, nach der Auflösung Farbchips der Spieler darauf; die eigene Figur ist nicht mehr verdeckt.
5. **„DUELL“** ab zwei Übrigen, Siegerbild 3,5 s vor `finish()`.
6. `_set_lamp` schaltet kein Material-Feature mehr um.

**Tests:** `pointen_battle_test` steuert `_server_next()`, `_stage`, `hud._field`, `hud._status`, `hud._prompt`; die neue Phase dort einarbeiten. `fragen_pruefen.py`. Neu
`wissensabfrage_test`: Ablauf solo und Team, alle falsch, letzter Verbliebener, 12 Spieler, Ende genau einmal.
**Fertig, wenn** man beim Zusehen eines Duells auf die zweite Pointe wartet. Beim Kürzen: zuerst die Bot-Antworten, dann die Zusatztexte auf 30.

---

### Paket 4: Kritzel-Raten (Schätzung 3,5 h)

> **Überholt (23.12.2026):** Entfällt, Josh hat den Modus erneuert (`773a6c3f3`). Zeichenzeit und Restfehler in N1; Wortwahl ist Frage 4 oben.

Ordner `minigames/kritzel_raten`, heute eine Datei. Fest und unverändert: Team nur 2er-Teams, höchstens 5 Durchgänge, niemand zeichnet doppelt, der Erste mit dem Wort beendet
den Durchgang, Punkte, Unterstriche mit Aufdecken, Ratefeld bleibt immer bereit.

1. **Aufteilen:** `kritzel_rules.gd`, `kritzel_leinwand.gd`, `kritzel_hud.gd`, `kritzel_atelier.gd`.
2. **Wortwahl:** Zeichner sieht 6 s lang drei Wortkarten (leicht, mittel, schwer; gleiche Punkte), sonst wählt der Server. Nur der Zeichner bekommt die Wörter geschickt.
3. **Zeit:** 60 s zeichnen, 6 s wählen, 5 s auflösen = höchstens 355 s, dazu 8 s Galerie; `max_duration` 400. Heute dauern fünf Durchgänge bis 425 s bei 300 s Limit, die Runde bricht ab.
4. **Werkzeug:** gezeichnete Palette mit Tuben und Pinseln, Stiftvorschau am Mauszeiger, **Rückgängig** (jeder Rechner merkt sich die Striche mit Nummer und zeichnet neu). Kein Füllen:
   Es liefe auf jedem Rechner leicht anders.
5. **Atelier:** Leinwand auf einer Staffelei, Fenster mit Licht, Regale, Farbkleckse. Zeichner steht daneben, Pinsel in der gewählten Farbe, Arm folgt den Strichen. Falsche Tipps steigen als
   Sprechblasen über den Ratern auf.
6. **„Knapp!“** nur für den Rater, wenn genau ein Buchstabe fehlt oder falsch ist (ab 4 Buchstaben). Tipps, die das Wort enthalten, bekommen ebenfalls eine private Rückmeldung statt zu verschwinden.
7. **Galerie:** 8 s alle Bilder gerahmt an der Wand, mit Zeichner, Wort und wer es erriet. Bilder aus den gemerkten Strichen, keine Übertragung.
8. **Bots:** 25 Strichvorlagen (Haus, Sonne, Baum, Fisch …) statt Schleifen; ein Bot wählt ein Wort mit Vorlage.
9. Stiftsymbol neben dem Zeichner beim Beginn des Durchgangs setzen.

**Netz:** Rückgängig läuft im selben zuverlässigen Kanal wie die Striche, sonst weichen die Bilder ab. Menge begrenzen wie bisher. Wer später dazukommt, darf eine leere Leinwand sehen, aber keinen Fehler.
**Tests:** `kritzel_chat_test` greift auf `_input`, `_chat`, `_drawers`, `_turns_total`, `_next_turn()`, `_on_turn()`, `_end_turn()` zu; Wortwahl dort ergänzen. Neu: Rückgängig ergibt auf zwei
Rechnern dasselbe Bild, Wörter gehen nur an den Zeichner, Zeichner geht während der Wahl, 12 Spieler, Gesamtdauer unter `max_duration`. Netzlauf mit `tools/test_run.sh`.
**Fertig, wenn** alle Durchgänge gespielt werden und die Galerie zum Lachen einlädt. Beim Kürzen: Strichvorlagen auf 12.

---

### Paket 5: Kartrennen, Teil 1 (Schätzung 4 h)

> **Überholt (23.12.2026):** Zurückgestellt ans Ende. Die Kulisse (Punkt 1) überlassen wir Josh.

Ordner `minigames/kartrennen`. Nicht ändern: Fahrwerte, Drift, Aufholbonus, Rempler, Rundenmessung, die drei Grundrisse (Rekorde!), Pfeilrichtung der Boost-Felder (gerade berichtigt, `7cac562a9`),
Kosmetik, Mutation „Verdreht“, Namen in `kart.gd` (Rocket Mongos nutzt sie). Nachthafen und driftende Bots kommen in Paket 14.

1. **Kulisse** aus `track.gd` nach `strecken_kulisse.gd` ziehen; je Strecke vier bis fünf Orte, die man beim Fahren wiedererkennt:
   - **Wiese:** Haupttribüne mit Publikum, Windmühle, Heißluftballons, Kühe, Fachwerkdorf.
   - **Wüste:** Felsentor über der Bahn, Tankstelle, Güterzug am Horizont, Staubteufel.
   - **Winter:** Seilbahn, Skihütte mit Rauch, Tannenwald, Schneefall, Eisskulpturen.

   Sanfte Hügel außerhalb der Begrenzung, Fahrbahn bleibt auf y = 0, nichts ragt in die Bahn oder die Kamera. Publikum springt bei Vorbeifahrt.
2. **Startampel** mit drei Lichtern; wer {move_forward.1} in den letzten 0,35 s vor Grün drückt, startet mit 1 s Boost. Keine Strafe. In die Startphase einbauen, nicht zusätzlich warten.
   Startboost zählt **nicht** für Rekorde: solche Runde 1 und Gesamtzeit wie beim Aufholbonus ausnehmen (`_sv_mark_comeback` als Vorbild).
3. **Anzeige** `renn_hud.gd` im Modusordner, aber ohne Kart-Wissen geschrieben (das Seifenkistenrennen übernimmt sie): Platz groß mit Hüpfer beim Überholen, drei Rundenflaggen, Tacho
   mit Boost, Driftbalken in zwei Stufen, Abstand vor und hinter mir in Sekunden, Rangliste mit Gesichtern, Minikarte in Glas.
4. **Gefühl:** Reifenspuren (Vorrat, höchstens 200 Stücke), mehr Rauch beim Drift, Bildkanten ziehen beim Boost.
5. **Im Ziel:** Kamera auf den nächsten offenen Zweikampf, {spectate_prev}/{spectate_next} wechseln, eigenes Kart rollt aus und blockiert niemanden. Schluss: Podest mit den ersten drei Karts, dann `finish()`.
6. **Team:** farbiger Ring unter dem Kart und Fähnchen, Teampunkte live in der Rangliste.
7. **Fehler:** Geister-Fortschritt gegangener Spieler, falls Paket 0a ihn nicht schon behoben hat.

**Tests:** `kart_test`, `kart_strecken_test` (Szene je Strecke, 12 Startplätze, Bot-Runden), `kart_abgleich_test`, `boost_richtung_test`, `highscore_test`, `rocket_mongos_test`. Neu: Ampel-Boost nur im Fenster und
ohne Rekord; keine Kulisse näher als 1,5 m an der Bahn. Bildzeit vorher und nachher auf derselben Strecke messen: höchstens 15 % langsamer.
**Fertig, wenn** man auf jedem Standbild erkennt, auf welcher Strecke und wo man ist. Beim Kürzen: zuerst Minikarte in Glas und Ausrollen, dann je Strecke ein Ort weniger.

---

### Paket 6: Leck im U-Boot und Plattform-Fallen (Schätzung 3 h)

> **Überholt (23.12.2026):** U-Boot erledigt mit #2809 (`e4a674b54`) auf Joshs neuem Boot. Plattform-Fallen entfällt (`a0d89d55c`).

**Leck im U-Boot** (Stufe B). Heute entscheidet reiner Zufall. Bleiben müssen: vier Räume in einer Reihe, Luke zu, Wasser, letzter Überlebender gewinnt, gleichzeitiges Aus = geteilter Sieg, Musik, Alarm.
**Vor dem Bau klären:** Punkt 1 und 2 ändern die Regel (Abschnitt 8, Frage 1). Ohne Ja nur Punkt 3 bis 7 bauen.
1. **Druck 0 bis 3 je Raum**, vom Server je Runde gelost, Gewicht beim Fluten 1/2/4/8. Man erkennt ihn nur im Raum selbst: Manometer, bei 1 Tropfen, bei 2 Rinnsal und Knarzen, bei 3 Strahl und zitterndes Licht.
   Unten steht je Raum nur, was man selbst zuletzt gesehen hat („vor 6 s: Druck 2“). Der Server schickt den Druck nur an Spieler, die im Raum stehen.
2. **Ventil:** {interact} 2,5 s halten senkt den Druck um 1 und erhöht ihn in einem Nachbarraum um 1; je Raum und Runde einmal. Im Nachbarraum zischt es.
3. **Tempo:** Countdown 14, 12, 10 s, ab Runde 7 8 s.
4. **Fluten zeigen:** Strahl, Schaumkante, Figuren treiben hoch und strampeln, Blasen; kurze Stille, dann Knall aus genau dem Raum. Überlebende sehen es durch das Bullauge.
5. **Anzeige** `flut_hud.gd`: Längsschnitt des Boots mit Köpfen in vier Kammern, eigene Kammer golden, Wasserstand, Countdown als Manometer.
6. **Finale** ab drei Übrigen: Notlicht. Sieger mit dem Baustein.
7. **Bots:** lesen den Druck im Raum, wechseln ab Druck 2 mit 70 % einmal, 20 % drehen am Ventil. „in **der** Kommandozentrale“.

   Vor dem Bau die Gewichte mit 1000 Runden rechnen: Bots mit Druckwissen sollen öfter überleben als Zufallsspieler, aber höchstens doppelt so oft; keine Partie über 270 s.

**Plattform-Fallen** (Stufe A, Regeln bleiben; Bots auf unteren Ebenen **nicht** beheben, Vorgabe in `AGENTS.md`)
1. **Fabrikturm** (`fallen_kulisse.gd`): vier Stahltürme, Rohre mit Warnlampen je Ebene, unten ein Trichter mit Mahlwerk und Dampf. Lampen und Mahlwerk folgen dem Rest an Boden.
2. **Drei Ebenen, drei Materialien:** Holzpaletten, Blech, Glas. Optik als drei MultiMesh, Kollision einzeln wie bisher; wackelnde und fallende Kacheln aus einem Vorrat von 60.
   Namen `_build_tiles`, `_tiles`, `_tile_states`, `_tile_index_at`, `_spawn` behalten (zwei Tests).
3. **Warnung in drei Stufen** innerhalb derselben Sekunde: Risse, Orange, Rot mit Ruck; Ton steigt.
4. **Anzeige** `fallen_hud.gd`: Turm-Querschnitt mit drei Ebenen, je Spieler ein Punkt, „noch x % Boden“; „Jetzt fällt alles!“ ab 45 s.
5. **Ebenenwechsel** mit Kamerastoß und Staubring; „DUELL!“ zu zweit; Sieger steigt auf seiner Kachel 3 m hoch, Konfetti.

**Tests:** `uboot_flut_test` (`_test_countdown`, `_test_flood_pick`, `_test_bot` anpassen), `uboot_flut_lauf.sh`, `plattform_fallen_feld_test`, `plattform_fallen_springen_test`, `zwoelf_test`.
Neu: Druck kommt nur bei Spielern im Raum an; ein Ventil je Raum und Runde.
**Fertig, wenn** man im U-Boot über die Raumwahl streitet. Beim Kürzen: zuerst das Bullauge, dann das Mahlwerk vereinfachen.

---

## 7. Alle gefundenen Fehler

> **Überholt (23.12.2026):** Zeilen mit „0a“ sowie die von Malerei, Woolblock, U-Boot und Scharfschützen sind behoben, ebenso das Leuchten in der Wissensabfrage. Offene Reste stehen oben in A und D; Zeilennummern gelten für den Stand vom 22.12.

✔ = vom Verfasser des Plans an der Codestelle nachgelesen, sonst nur in der Einzeldurchsicht belegt. „Wo“ nennt das Paket, das ihn behebt; verschiebt sich ein Umbau, gehört er in 0a.

### Spürbar im Spiel

| Modus | Fehler | Stelle | Wo |
|---|---|---|---|
| Kaiju, Lasertag, Leck im U-Boot, Rocket Mongos ✔ | Geht einer im Ladescreen oder Countdown und bleibt nur eine Partei, läuft oder steht die Runde bis zum Zeitlimit (Kaiju 240 s, U-Boot 300 s); bei Kaiju, Lasertag und U-Boot ohne Punkte | `game_manager.gd:1149`, `:881`; `kaiju_alarm.gd:232`, `lasertag.gd:145`, `uboot_flut.gd:120`, `rocket_mongos.gd:204` | 0a |
| Flieger, Scharfschützen, Sniper vs Runner, Billard ✔ | Bleibt zwischen den Durchgängen (Billard: mittendrin) nur eine Partei übrig, spielt sie allein weiter | `flieger.gd:204`, `scharfschuetzen.gd:170`, `runner_sniper.gd:173`, `schwerkraft_billard.gd:154` | 0a |
| Tung Sahur ✔ | Ein schon Gegangener kann Jäger werden, die Runde läuft ohne Jäger | `tung_sahur.gd:202` | 0a |
| Showdown, Ritterturnier ✔ | Geht jemand, dessen Duell schon dran war, verrutscht der Turnierbaum; ein Unbeteiligter kommt nie dran | `showdown.gd:195`, `ritterturnier.gd:228` | 0a |
| Kritzel-Raten ✔ | Fünf Durchgänge brauchen bis 425 s, Limit 300 s: Abbruch mitten im vierten | `info.tres`, `kritzel_raten.gd:19` | 4 |
| Kaiju ✔ | Ein- und Aussteigen ohne Sperre: dauerhaft unverwundbar, Panzer wird repariert | `kaiju_alarm.gd:455-501` | 0a |
| Piratenschiffe ✔ | Mutation „Überläufer“, ungleiche Teams: Summe je Team, die größere Mannschaft gewinnt trotz schlechterem Schiff | `piratenschiffe.gd:623`, `core/minigame.gd:234` | 0a |
| Piratenschiffe ✔ | Überläufer auf ein ausgeschiedenes, leeres Schiff lebt, zählt aber als raus | `:1245`, `:1371` | 0a |
| Liga ✔ | Siegmeldung läuft nur auf dem Server, Clients sehen sie nie | `liga_der_mongos.gd:183` | 0a |
| Fighters ✔ | „SIEG!“/„K.O.“ des letzten Kampfs wird sofort durch „Runde vorbei“ ersetzt | `mongo_fighters.gd:309` | 0a |
| Fighters ✔ | Mausrad über einer Heldenkarte bestätigt endgültig | `fighter_hud.gd:237` | 0a |
| Kartrennen ✔ | Gegangene bleiben im Server-Fortschritt: falscher Aufholbonus, Rekorde gestrichen | `kartrennen.gd:641-660`, `:842` | 0a |
| Flugabwehr ✔ | Gerät eines Gegangenen bleibt besetzt, auch der einzige Scheinwerfer; wer in der Vorbereitung geht, wird danach noch hingesetzt | `flugabwehr.gd:235`, `:426` | 0a |
| Showdown ✔ | Wiederholungen unbegrenzt: Zwei Abwesende blockieren bis 360 s | `showdown.gd:177` | 0a |
| Verstecken ✔ | Server misst zur Figurenmitte: Richtige Treffer an großen Häusern werden stumm abgelehnt | `verstecken.gd:296` | 0a |
| Pointen-Battle ✔ | Text ohne Enter wird bei Zeitablauf verworfen; Runde 2 lost Gegangene ein | `pointen_battle.gd:210`, `:150` | 3 |
| Stichfest ✔ | Erklärkarte (12 s) verdeckt die ganze erste Ansage (12 s), danach nur 5 s für die erste Karte. Abhilfe ohne Regeländerung: Uhr startet nach der Karte | `stichfest.gd:39` | 0a |
| Stichfest ✔ | Letzter Verbliebener spielt alle Runden allein zu Ende | `stichfest.gd:157` | 0a |
| Kartoffel ✔ | „Doppelt heiß“: Die letzten beiden können je eine tragen, keiner kann abgeben | `hot_potato.gd:192`, `:241` | 0a |
| Malerei ✔ | Bombe, deren Mitte jenseits der Bande liegt, färbt nichts | `malerei.gd:209` | 1 |
| Woolblock ✔ | Wiederkehrende Blöcke sind 0,5 s ohne Kollision, während der Countdown läuft | `woolblock.gd:378` | 1 |
| Bodenlava ✔ | Uhr der bewegten Blöcke läuft ab dem Laden: auf jedem Rechner andere Lage, bis 2,8 m | `bodenlava.gd:164` | 0a |
| Plattform-Fallen ✔ | Wer in Durchgang 1 geht, zählt in Durchgang 2 als Überlebender; Team bekommt unverdiente Punkte, solo fehlt der Siegername | `plattform_fallen.gd:274-310` | 0a |
| 13 Modi ✔ | Mausfang bei „Los!“ trotz offenem Pausenmenü: Zeiger weg, bis ESC das Menü schließt. Plattform-Fallen, Sumo, Woolblock, Malerei, Kissenschlacht, Lasertag, Verstecken, Royale, Sniper vs Runner, Leck im U-Boot, Scharfschützen, Minigolf, Piratenschiffe | jeweils `start()` | 0a |

### Falsche Wertung in seltenen Fällen

| Modus | Fehler | Stelle | Wo |
|---|---|---|---|
| Sumo, Kissenschlacht, Flieger im Team ✔ | Gleichzeitiges Ausscheiden wird nach Listenreihenfolge gewertet statt als Gleichstand | `sumo_ring.gd:329`, `kissenschlacht.gd:334`, `flieger.gd:364` | 0a |
| Billard ✔ | Eigener Rettungsschuss löscht den Punkt des Angreifers (Doku sagt: bis 8 s danach) | `schwerkraft_billard.gd:364` | 23 |
| Sniper vs Runner ✔ | Bei 5 Spielern im dritten Durchgang ein Sniper, Doku sagt zwei | `runner_sniper.gd:302` | 28 |
| Imbiss ✔ | Im Team jubelt die vollste Einzelkasse statt des Siegerteams | `mongo_imbiss.gd:394` | 0a |
| Malerei | `record_max` 900 passt nicht zur großen Arena (1268 Felder) | `info.tres` | 1 |
| Schleuder | Verdacht: `record_max` 6000 unter dem rechnerisch Möglichen (6790) | `info.tres` | 23 |
| Stichfest, Ritterturnier | Verdacht: rechnerische Höchstdauer (1140 s bzw. 450 s) über dem Limit (900 s bzw. 420 s) | `info.tres` | 0a |

### Anzeige, Text, Tasten

| Modus | Fehler | Stelle | Wo |
|---|---|---|---|
| Wissensabfrage, Pointen-Battle, Börse ✔ | Schlussbild sofort von der Ergebnistafel verdeckt | `:309`, `:284`, `:162` | 3, 30 |
| Ritterturnier ✔ | Trefferanzeige des entscheidenden Ritts sofort überschrieben | `ritterturnier.gd:308` | 15 |
| Showdown, Ritterturnier ✔ | Freilos-Meldung nie zu sehen | `showdown.gd:216`, `ritterturnier.gd:241` | 15 |
| Kritzel-Raten ✔ | Stiftsymbol erscheint nicht; Tipp mit enthaltenem Wort verschwindet stumm | `:806`, `:261` | 4 |
| Leck im U-Boot ✔ | Luken öffnen bei Clients zu spät; „im Kommandozentrale“ | `uboot_flut.gd:346`, `:292`, `:509` | 6 |
| Bodenlava ✔ | „Verbrannt! …“ bleibt bis zum Ende groß im Bild | `bodenlava.gd:412` | 0a |
| Woolblock | Siegerliste fehlt, wenn jemand geht, während alle gestürzt sind | `woolblock.gd:124` | 1 |
| Malerei ✔ | Anzeige der Extra-Bomben kann um eins zu niedrig sein | `malerei.gd:309` | 1 |
| Börse ✔ | Verlorene Pakete verkürzen den Graphen; Erklärkarte verdeckt bis 12 der 90 s | `mongo_boerse.gd:201`, `:101` | 30 |
| Sonar ✔ | Zuschauer landen auf Booten Gegangener | `uboot_sonar.gd:575`, `:827` | 28 |
| Tung Sahur ✔ | Trommelblitz bleibt nach Betäubung blau; Bärenfalle hängt in der Luft | `:961`, `:728` | 10 |
| Piratenschiffe | Schubser springt im ersten Bild 1,1 m hoch | `:1287` | 24 |
| Verstecken ✔ | Bots verwandeln sich in Objekte anderer Karten | `:693`, `:702` | 10 |
| Scharfschützen | Verbindung verloren nach 45 s heißt „(Zone)“ | `:699` | 2 |
| Wissensabfrage | Leuchten wird zur Laufzeit umgeschaltet (Regelverstoß, kaum Folgen) | `:561` | 3 |
| Tasten fest im Code oder Text | Tung Sahur ✔ (Linksklick, Rechtsklick, Q), Liga (alle), Royale ✔ („WASD“), Verstecken ✔ („E“), Seifenkiste ✔ („A/D, W, S“), Woolblock („Q/E“) | `tung_sahur.gd:1309`, `moba_actions.gd:12`, `battle_royale.gd:982`, `verstecken.gd:885`, `seifenkiste.gd:776`, `woolblock.gd:473` | 0a, Liga in 22 |

### Doku

- `docs/minigames.md`: Heiße Kartoffel (unterer Teil: 12 %, 1,35 m, 9 bis 16 s, richtig 20 %, 2 m, 13 bis 21 s); Seifenkiste (Ducken 45 % statt 35 %); Liga (Bots greifen ab 1 Vasall an); Piraten (Spalt beim Entern).
- `flugabwehr.gd:6`: Kommentar sagt Jäger 2 Punkte, der Code gibt 4. `kritzel_raten.gd:154`: „bis zu 3 Spieler“, es sind 5.
- `docs/patchnotes/3.4.1.md` ✔: Der Punkt „Beim Wettrennen laufen jetzt fünf Pferdemädchen …“ steht doppelt (alte und neue Fassung). Vor dem Release die erste streichen.

---

## 8. Offene Entscheidungen

> **Überholt (23.12.2026):** Es gelten die Fragen in Abschnitt E oben. Nr. 1 und 2 sind entschieden, Nr. 5 entfällt mit den Umbauten. Nr. 4 (Name „Agnes Tachyon“) steht unverändert im Code; eine Entscheidung dazu ist hier nicht bekannt.

| Nr. | Frage | Empfehlung |
|---|---|---|
| 1 | Leck im U-Boot: Dürfen Druck und Ventil dazukommen? Das ist eine neue Regel. | Ja. Ohne sie bleibt der Modus Zufall, nur hübscher |
| 2 | Kritzel-Raten: Zeichenzeit 60 statt 80 s? | Ja, dafür kommen alle Zeichner dran. Sonst 80 s lassen und `max_duration` auf 480 |
| 3 | Josh fragen, welche Modi er als Nächstes selbst baut. Flieger und Flugzeuge abschießen sind überwiegend seine. | Vor jeder Welle fragen; diese beiden erst mit seinem Ja |
| 4 | Mongo Date: „Agnes Tachyon“ (`dates.gd:982`) trägt Namen und Merkmale einer Figur aus einem bestehenden Spiel. Bleibt sie? | Umbenennen, da Nachbauten ausgeschlossen sind |
| 5 | Neue Eimer (Malerei) und Energiekern (Lasertag) machen Rekorde leichter. | Neue Rekordkennung, alte Rekorde bleiben stehen |

Alles andere ist Darstellung oder kleine Ergänzung und kann ohne Rückfrage gebaut werden.

---

## 9. Jeder Modus einzeln

Vorschläge sind der volle Wunschumfang; was in ein Paket gehört, steht in Abschnitt 4 und 6. Weicht der Wortlaut ab, gilt Abschnitt 6. „Konzept“ meint `docs/konzept-verstaendlichkeit.md`.

### Gruppe: Arena und Laufen

#### Plattform-Fallen (`plattform_fallen`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`a0d89d55c`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Drei Schichten Kacheln (6×6 bis 15×15 je Schicht), betretene Kacheln wackeln 1 s und fallen; ab 45 s fallen zusätzlich zufällige. 2 Durchgänge zu höchstens 90 s, Solo und Team, eine Karte, keine Mutation. HUD sind vier nackte Labels, keine Musik, Töne nur `wackeln`/`faellt`/`runter`. Bots spielen brauchbar, aber nur auf der obersten Ebene (laut AGENTS.md so gewollt). 729 Zeilen, eine Datei.
- **Schwächen:**
  - Keine Kulisse: Kacheln mit flachem `StandardMaterial3D` im leeren Himmel (`plattform_fallen.gd:445-470`, Szene hat nur Himmel und Sonne). Das Bild sieht nach Prototyp aus.
  - Man sieht nicht, wie es unter einem steht: keine Anzeige, auf welcher Schicht man selbst und die anderen sind (`:638-651`), obwohl genau das die Spannung ausmacht.
  - Vorwarnung ist nur ein Farbwechsel auf Orange (`:564`), von oben auf der Schicht darunter kaum zu unterscheiden; kein Takt, der schneller wird.
  - Ausscheiden ist eine Textzeile und ein leiser Ton (`:358-365`), der Sieg ein Label und Jubelpose (`:422-440`). Kein Finale.
  - 675 Kacheln mit je eigenem Material bei 12 Spielern (`:451-470`), also entsprechend viele Zeichenaufrufe.
- **Behalten:** Regel (betreten, wackelt, fällt), drei Schichten, Feldgröße nach Spielerzahl, Landungserkennung gegen Dauerspringer, zwei Durchgänge mit Summe.
- **Vorschlag:**
  - Schauplatz „Fabrikturm“ als eigene Datei `fallen_kulisse.gd` (nur Optik): vier Stahltürme an den Ecken, zwischen ihnen je Schicht ein Ring aus Rohren mit Warnlampen, unten ein riesiger Trichter mit rotierendem Mahlwerk und Dampf. `set_stage(schicht_mit_den_meisten, rest_anteil)` färbt die Warnlampen von Grün über Gelb nach Rot und beschleunigt das Mahlwerk.
  - Drei Schichten als drei Materialien: oben Holzpaletten, Mitte Blechplatten, unten Glasziegel, über `SurfaceMaterial` (für das Glas ein neuer Preset). Kacheln als drei `MultiMesh` mit Instanzfarbe, Kollision bleibt einzeln; wackelnde und fallende Kacheln wechseln in einen Vorrat von rund 60 Einzelkacheln.
  - Vorwarnung in drei Stufen innerhalb der 1 s: 0 bis 0,4 s Risse, 0,4 bis 0,8 s orange, 0,8 bis 1 s rot mit Ruck nach unten; `wackeln` steigt dabei in der Tonhöhe.
  - HUD `fallen_hud.gd` (gezeichnet, PartyTheme): links Turm-Querschnitt mit drei Ebenen, je Spieler ein Punkt in seiner Farbe auf seiner Ebene, daneben „noch x % Boden“ je Ebene. Oben Durchgang und Zeit als Balken, der ab 45 s rot blinkt („Jetzt fällt alles!“).
  - Sprung auf die nächste Ebene als Moment: Kamerastoß, Staubring, Einblendung „Ebene 2“.
  - Finale: Bei zwei Lebenden Einblendung „DUELL!“ und die Lampen pulsieren. Beim Sieg steigt die Kachel unter dem Sieger wie ein Podest 3 m hoch, Konfetti, `jubel`.
  - Keine neue Karte, keine Mutation.
- **Aufwand:** S (rund 60 bis 80 min).
- **Risiko:** mittel. `tools/plattform_fallen_feld_test.gd:33-36,78-85` ruft `_build_tiles()` und `_tiles.size()` auf, `tools/plattform_fallen_springen_test.gd:61-101` liest `_tile_states`, `_spawn`, `_tile_index_at`: diese Namen behalten. Der MultiMesh-Umbau darf die Kollision nicht anfassen. Netz unverändert.
- **Nutzen:** 4
- **Fehler:**
  - `plattform_fallen.gd:274-282` mit `:383`: Verlässt jemand in Durchgang 1 oder in der Pause das Spiel, wird `_elimination_time` für Durchgang 2 geleert und er bekommt keinen Eintrag mehr. Er zählt dort als Überlebender (Vorgabe 1000000) und erhält einen Punkt für jeden, der fällt. Folgen: (a) Solo: hat er dadurch die höchste Summe, filtert `:297` ihn aus der Siegerliste, sie ist leer, und am Ende steht „Alle sind runtergefallen!“ (`:436`) ohne Jubel, obwohl es einen Sieger gibt. Die Punkte stimmen trotzdem, weil `game_manager.gd:931` Verbundene aufrücken lässt. (b) Team: `:306-307` nimmt den besten Wert des Teams, das Team des Verlassenen wird also mit Punkten gewertet, die niemand erspielt hat.
  - `plattform_fallen.gd:127`: Mausfang ohne `can_capture_mouse()`, siehe Abschnitt 7.

#### Bodenlava (`bodenlava`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`3414dc7e5`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Klettern über schwebende Basaltblöcke, die Lava steigt nach 8 s Vorlauf immer schneller, Schubsen möglich, höchstens 100 s, Solo und Team. Eine Karte mit fester Saat, dazu die Mutation „Blackout“. Höhenleiste links gezeichnet, sonst Labels; Musik und Lavaton (lauter bei Nähe) vorhanden. Bots klettern mit Neustart bei Feststecken. 952 Zeilen, eine Datei.
- **Schwächen:**
  - Immer derselbe Turm: `rng.seed = 9172` (`bodenlava.gd:586`). Nach drei Runden kennt man den besten Weg.
  - Kein Abschluss: Bei 100 s steht die Lava bei rund 30 m, die oberste Ebene liegt bei rund 35,7 m (`:20-21`, `:156-160`). Wer oben ist, steht dort sicher, und alle teilen sich Platz 1 (`:434`). Die Gipfelfahne (`:531-553`) hat keine Funktion.
  - Karger Schauplatz: Kraterwand aus 28 gleichen Quadern (`:515-522`), die Lava steigt nur als Fläche, ohne Fontänen oder Einstürze.
  - Schubsen wird nirgends angezeigt; der Hinweistext nennt nur Laufen und Springen (`:903`), nur die Beschreibung im Ladescreen erwähnt es.
- **Behalten:** Blockerzeugung mit garantierten Wegen, drei Blockarten, Lavahöhe als Funktion der Zeit, Schubsen, Höhenleiste, Blackout.
- **Vorschlag:**
  - Saat je Runde aus `GameManager.round_seed` (gleich auf allen Rechnern, Jump and Run nutzt sie schon). Dazu drei Kraterformen als Datensatz, die nur Radius, Blockmischung und Farbe ändern: „Alter Krater“ (heute), „Kristallschlot“ (Radius 13, mehr kleine Blöcke, leuchtende Kristalle als Landemarken), „Tempelruine“ (Radius 17, mehr lange Stege und Säulen).
  - Gipfel als Ziel: Ab 85 s fährt oben ein Rettungskorb an einem Ballon ein (Plattform 3 × 3 m, Glocke). Wer als Erster darin steht, gewinnt allein, die Runde endet; sonst steigt die Lava in den letzten 15 s bis über die oberste Ebene (Endgeschwindigkeit anpassen). So gibt es immer einen Sieger.
  - Lava lebt: alle 9 s eine Fontäne an einer zufälligen Stelle (Saat), 1,2 s vorher ein heller Fleck. Sie wirft Figuren im Umkreis 1,5 m weg wie ein Stupser (Server prüft wie `_rpc_bump`).
  - Kulisse in `krater.gd`: gestaffelte, schräge Felsplatten mit glühenden Rissen, die mit steigender Lava heller werden, Funkenflug, Steinschlag an der Wand bei 40 und 70 s.
  - HUD `lava_hud.gd`: Höhenleiste größer, mit Namenskürzeln, Lavakante animiert, Gipfelsymbol und „Abstand zur Lava 4,2 m“ groß und farbig neben der eigenen Marke; roter Bildschirmrand unter 2 m.
  - Startmeldung über `GameHelp`: „Rauf! Und schubs andere runter.“
  - Bots: Zielwahl nach „führt weiter nach oben“ statt nächster Block, Korb als letztes Ziel.
- **Aufwand:** S (rund 70 bis 90 min).
- **Risiko:** mittel. Kein eigener Test im Repo; `tools/zwoelf_test.gd` prüft Startplätze und HUD und muss über viele Saaten laufen, weil `_free_start` (`:119-132`) bei Pech in einem Block landet. Neuer Test: 200 Saaten je Form, jede Ebene erreichbar, oberste Ebene vorhanden. Balance der Lava zu Beginn unverändert lassen.
- **Nutzen:** 4
- **Fehler:**
  - `bodenlava.gd:164-168`: `_clock` läuft ab `setup()` statt ab `start()`. Clients laden später als der Server und unterschiedlich schnell, die Uhren gehen also dauerhaft verschieden. Bewegte Blöcke stehen auf jedem Rechner woanders (Versatz bis zum doppelten Ausschlag, 2,8 m), fremde Spieler auf solchen Blöcken scheinen in der Luft zu stehen. Jump and Run macht es richtig (Uhr nur bei `_running`).
  - `bodenlava.gd:411-412`: „Verbrannt! Du schaust jetzt zu.“ (Schriftgröße 48, Bildmitte) wird erst beim Spielende ersetzt und steht die ganze restliche Runde im Bild. Kein anderer Aufruf leert `_center_label`.

#### Jump and Run (`jump_and_run`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`9a4f71405`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Drei Strecken mit 9 bis 10 Abschnitten aus zehn Bausteinen, alle laufen gleichzeitig als halbdurchsichtige Figuren, Checkpoints, Rekord je Strecke. Zeitlimit 140 s, nur solo. Timer und Rangliste als Labels, Musik da. Bots laufen los, kommen aber kaum voran (in AGENTS.md als bekannt notiert). 1040 Zeilen in drei Dateien.
- **Schwächen:**
  - Die drei Strecken unterscheiden sich nur durch Farben und Reihenfolge: überall dieselben Quader mit Deckplatte (`course_builder.gd:226-236`, `:326-349`), schnurgerade Richtung -Z (`course_builder.gd:3`).
  - Keine Umgebung neben der Strecke: Boden und 45 Wolkenquader (`jump_and_run.gd:447-494`), kein Wahrzeichen, das „Tempel“ oder „Festung“ zeigt.
  - Wer im Ziel ist, steht bis zu 140 s herum: Eingabe aus (`:354-357`), Kamera bleibt auf der eigenen Figur, kein Zuschauen per Taste. Reine Zuschauer hängen am ersten Spieler (`:109`).
  - Fortschritt nur als Prozentliste (`:564-595`): kein Streckenbalken, keine Zwischenzeit zum Rekord oder zum Ersten.
  - Bots: nächster Punkt und Zufallssprung mit 15 % je Bild (`:400-410`), ohne Rücksicht auf bewegte Teile.
- **Behalten:** Bausteine und ihre Sprungweiten, gleiche Uhr für bewegte Teile, Checkpoints, Geisterfiguren ohne Kollision, Landeschatten, Rekorde je Strecke (Namen nicht ändern, sie sind der Schlüssel), Finale mit Explosion der Verlierer.
- **Vorschlag:**
  - Strecken mit Gesicht: `strecken_deko.gd` mit einer Funktion je Strecke. Wolkenpfad: fliegende Inseln mit Windmühlen, Regenbogenbogen am Ziel, Heißluftballons. Lavafestung: Türme mit Zinnen, Ketten, Lavafälle, Katapulte, die im Hintergrund feuern. Dschungeltempel: Stufenpyramide als Ziel, Steinköpfe, Lianen, Vögel. Alles ohne Kollision und mindestens 6 m neben der Strecke.
  - Je Strecke ein neuer Baustein, der nur dort vorkommt: `["bounce", 3]` Trampolinwolken (Absprung 1,6-fach) im Wolkenpfad, `["hammers", 14.0, 3]` Pendelhämmer über einem Steg (Pendel nach der Uhr, Stoß wie die Drehbalken) in der Lavafestung, `["rope", 3]` drei schwingende Baumstämme quer in der Tempelstrecke (als `mover`).
  - Kurven: Bausteine bekommen je Abschnitt eine Drehung um 0 oder ±45 Grad. Das ändert die Fortschrittsmessung über z (`:277-283`), die `finish_rect`-Prüfung und die Bot-Punkte. Nur machen, wenn Fortschritt vorher auf „Checkpoint plus Anteil im Abschnitt“ umgestellt ist; sonst weglassen.
  - HUD `lauf_hud.gd`: unten ein Streckenbalken mit Fahnen und allen Spielern als Farbpunkte, an jedem Checkpoint 2 s „+1,4 s auf Lena“ gegen den Führenden, oben Zeit und Rekordzeit.
  - Zuschauen nach dem Ziel: `show_spectating` und die Zuschauertasten wie in Plattform-Fallen, Start auf dem Bestplatzierten, der noch läuft.
  - Schlussphase: Sobald der Erste im Ziel ist, Einblendung „Noch 30 s!“ und Zeitlimit auf höchstens 30 s Rest.
  - Bots: Punkte je Baustein mit Art; auf bewegte Teile warten, bis Abstand unter 3 m, Drehbalken per Vorausrechnung überspringen. Bis zur Hälfte der Strecke genügt.
- **Aufwand:** M (rund 90 bis 120 min, Teststrecken mit Bots dauern am längsten).
- **Risiko:** hoch, wenn Kurven dabei sind, sonst mittel. Neue Bausteine und die 30-Sekunden-Regel verändern die alten Bestzeiten: Rekorde je Strecke würden unfair, also entweder Strecken-Schlüssel neu („Wolkenpfad 2“) oder Bausteine zeitneutral halten. `tools/highscore_test.gd:231-246` benutzt den Modus und den Streckennamen. Neuer Test: jeder Baustein ist mit Sprungweite 6 m überwindbar.
- **Nutzen:** 4
- **Fehler:** keine gefunden. (Zuschauer ohne Zielwechsel siehe Schwächen: `jump_and_run.gd:109` setzt das Ziel einmal; verlässt dieser Spieler die Runde, bleibt die Kamera eines Zuschauers stehen.)

#### Sumo-Ring (`sumo_ring`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`1b1732f1d`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Rutschige Eisscholle, Sprint-Rempler, Randstücke brechen von außen nach innen ab, 2 bis 3 Durchgänge zu 75 s, Solo und Team. Eine Karte, Mutation „Schneebälle“ mit eigenem Test. HUD als Labels mit Blockzeichen als Abklingbalken. Sumo-Musik ist abgeschaltet (`minigame_music.gd:28`). Bots rempeln und weichen aus. 1464 Zeilen.
- **Schwächen:**
  - Rempler hat keine Stufen: immer 15 m/s Sprint, immer 12 m/s Stoß (`sumo_ring.gd:51-57`). Kein Aufladen, kein Kontern, dadurch wenig Können.
  - Animation: Sprint ist nur eine schnelle Laufbewegung (`:814-825`), der Getroffene hat keine Taumelpose.
  - Sturz ins Wasser: Sobald man ausscheidet, wechselt die Kamera sofort zu einem anderen (`:863-880`), den eigenen Platscher sieht man kaum.
  - Kulisse statisch: 14 Kegel als Eisberge (`:1099-1113`), nichts reagiert auf das Spiel.
- **Behalten:** Scholle mit abbrechenden Ringen, Netzprüfung der Rempler, Ablauf und Punkte, Schneebälle, Eis-Shader, Extrapolation.
- **Vorschlag:**
  - Aufladen: Taste halten bis 0,8 s, Sprint 12 bis 19 m/s, Stoß 10 bis 15 m/s; kurzes Tippen entspricht etwa heute. Beim Laden geht die Figur in die Hocke, Eiskristalle sammeln sich an den Füßen, ein Ring füllt sich. Server prüft die Ladezeit über zwei Meldungen (`_rpc_charge`, `_rpc_dash`).
  - Kontern: Treffen zwei Sprints innerhalb 0,25 s aufeinander, prallen beide 6 m/s zurück, mit lautem Schlag, Funken und „PATT!“.
  - Neue Posen in `character` über `forced_anim`: „ram“ (Schulter vor), „stagger“ (Armrudern, wenn man näher als 0,8 m an einer Kante rutscht).
  - Kulisse `polarmeer.gd`: Pinguine auf vier Randschollen (12 bis 16, je zwei Quader und ein Schnabel), die bei jedem Rauswurf hüpfen und bei „noch 2 übrig“ mit den Flügeln schlagen; Polarlicht, das mit jedem Durchgang kräftiger wird; ein Wal, der beim Durchgangsende auftaucht.
  - Sturzkamera: 1,2 s auf dem eigenen Platscher bleiben, dann zuschauen (wie `_blast_view_until` in der Heißen Kartoffel).
  - HUD `sumo_hud.gd`: Abklingring um das Fadenkreuz statt Text, unten Schollen-Minikarte (Ringe, blinkende Stücke, Spielerpunkte), Rempler-Bilanz im Rundenende („Lena: 4 Rauswürfe“).
  - Bots: laden bei 3 bis 5 m Abstand auf, sprinten nur, wenn der Gegner zwischen ihnen und dem Rand steht.
- **Aufwand:** S (rund 70 bis 90 min).
- **Risiko:** mittel. `tools/sumo_schnee_test.gd` greift auf `_start_round`, `_begin_fight`, `_snow_wait`, `_shrink_timer`, `_timer`, `_last_bump`, `_feed` zu (Zeilen 61-198), `tools/net_sync_test.gd:472-493` auf den Netz-Sync, `tools/zwoelf_test.gd:352-354` auf `_choose_spawns`. Aufladen verändert die Balance, also mit Bots Rauswürfe je Durchgang vorher und nachher zählen.
- **Nutzen:** 3
- **Fehler:**
  - `sumo_ring.gd:329-332` mit `:483-484`: Fallen zwei im selben Serverbild unter die Grenze, bekommen sie nacheinander verschiedene Plätze, der in `_alive` zuerst Stehende den schlechteren. Trifft es die letzten beiden, entscheidet die Listenreihenfolge über den Sieg des Durchgangs. Plattform-Fallen und Bodenlava werten gleichzeitig als Gleichstand.
  - `sumo_ring.gd:201`: Mausfang ohne `can_capture_mouse()`, siehe Abschnitt 7.

#### Heiße Kartoffel (`hot_potato`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`a8f76b917`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Fangspiel auf einem runden Grillplatz (Radius 18 m), Kartoffel wandert bei Berührung, Lunte 13 bis 21 s, bis einer übrig ist; ab 5 Spielern, nur solo. Eine Karte, Mutation „Doppelt heiß“. Ausdauer-Sprint, Träger brennt und blinkt, Explosion mit Kamerastoß. HUD als Labels plus Ausdauerleiste, keine Musik. Bots fliehen und jagen. 914 Zeilen.
- **Schwächen:**
  - Keine Übergabe-Animation: Beim Weitergeben taucht die Kartoffel mit 0,25 s Skalierung beim Nächsten auf (`hot_potato.gd:315-335`), dazu gibt es keinen Ton.
  - Der Träger wird nur über Flammen und eine Textzeile angezeigt (`:829`); steht er hinter einem, merkt man es nicht. Kein Randpfeil, kein Herzschlag.
  - Die Karte ist eben, alle Hindernisse sind Quader ohne Funktion (`:652-679`): keine Höhe, keine Abkürzung.
  - Außer dem Laufen gibt es nichts zu tun; wer früh raus ist, schaut bei 12 Spielern bis zu gut 3 min zu.
- **Behalten:** Regel, geheime Lunte, Tempo des Trägers, Sprint mit Ausdauer, Rückgabesperre, schnellere Lunte bei mehr als 8, Zerplatzen.
- **Vorschlag:**
  - Übergabe als Wurf: Kartoffel fliegt 0,25 s im Bogen, Geber macht `strike()`, Empfänger fährt zusammen, Ton `tung_wurf` und Zischen, „ZISCH!“ über dem Empfänger.
  - Bedrohung spüren: roter Bildschirmrand auf der Seite, aus der der Träger kommt (ab 7 m, stärker bei Nähe), Randpfeil auf den Träger mit `GameHelp.add_marker`, ab Hitze 0,7 Herzschlag für alle im Umkreis 6 m.
  - Karte mit Wegen: Zelte bekommen offene Eingänge zum Durchlaufen, ein Steg mit Rampe (1,6 m hoch) quer über den Platz, zwei Strohballen als Trampolin (Absprung 1,5-fach), der Bach am Rand bremst auf 70 %. Startkreis bei 8 m Radius frei halten.
  - Kulisse `grillplatz.gd`: Abendstimmung, Lichterketten, die mit der Hitze flackern, Grillgäste (6 Blockfiguren in Grau) hinter dem Zaun, die sich bei hoher Hitze ducken und nach der Explosion jubeln.
  - Beschäftigung für Ausgeschiedene: Sie wählen beim Zuschauen einen Spieler und können einmal je Kartoffel eine Wassermelone über den Zaun rollen (2 s vorher sichtbarer Schatten, bremst 1 s). Der Server vergibt sie, also nur ein RPC.
  - HUD `kartoffel_hud.gd`: oben Kopfreihe aller Spieler mit Ruß auf den Ausgeschiedenen, die Kartoffel wandert sichtbar von Kopf zu Kopf.
  - Finale zu zweit: Lagerfeuer lodert auf, Zaun zieht sich optisch zu, „LETZTES DUELL“.
- **Aufwand:** S (rund 70 bis 90 min).
- **Risiko:** mittel. Testdateien: `tools/net_sync_test.gd:295-303,367-394` (Netz-Sync-Einstellungen des Modus), `tools/mutation_test.gd:169,206,433,475` (braucht 5 Spieler), `tools/zwoelf_test.gd` (Startplätze dürfen nicht in Hindernissen stehen). Begehbare Höhen können Bots festsetzen.
- **Nutzen:** 4
- **Fehler:**
  - Mutation „Doppelt heiß“, `hot_potato.gd:192-199` mit `:241-244`: Sind noch drei übrig und Kartoffel 1 platzt, während Kartoffel 2 noch jemand trägt, tut `_drop_second()` nichts (Kartoffel 1 ist gerade ohne Träger). Nach der Pause bekommt der andere der letzten beiden Kartoffel 1, denn für `k == 0` wird nur `_alive.size() > 1` geprüft. Brennt Kartoffel 2 dann noch, tragen beide eine und keiner kann weitergeben (`:209`); die ältere Lunte entscheidet. Genau das soll der Kommentar bei `:241` verhindern. Abhilfe: `_drop_second()` auch nach dem Ausgeben aufrufen.
  - Doku `docs/minigames.md`, „Heiße Kartoffel“, widerspricht sich und dem Code: einmal 20 % schneller, 2 m, 13 bis 21 s (richtig), weiter unten 12 % schneller, 1,35 m, 9 bis 16 s (veraltet).

#### Woolblock (`woolblock`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`a0d89d55c`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Eine Farbe wird angesagt, alle anderen Blöcke verschwinden, der Countdown schrumpft von 8 auf 2,5 s, ab Runde 9 bleiben nur noch 12 bis 1 Block. Höchstens rund 130 s, nur solo, Feld 12×12 bis 18×18. Regeln sauber getrennt und getestet, Mutation „Falsche Farbe“. Fünf Labels, keine Musik, Ton nur Gong und Fallen. Bots laufen zum nächsten Block. 947 Zeilen.
- **Schwächen:**
  - Sieht nicht nach Wolle aus: glatte Quader im Material PLASTER (`woolblock.gd:347-375`) vor leerem Himmel.
  - Farben sind die einzige Information: Rot, Orange, Grün und Gelb sind bei Farbsehschwäche kaum zu trennen, kein Symbol auf Block oder Ansage (`woolblock_rules.gd:7-14`, `woolblock.gd:454-461`).
  - Kein Tempo hörbar: Ein Gong zu Rundenbeginn (`:284`), kein Ticken, keine Musik, die stoppt.
  - Runden 1 bis 5 fordern niemanden (8 bis 4,8 s bei Flächen von mindestens 4 Blöcken in 3 Vierteln), und es gibt keine Wechselwirkung zwischen Spielern.
- **Behalten:** Regeln, Verteilung, Countdown, Endphase, Siegregel (alles in `woolblock_rules.gd`), Mutation.
- **Vorschlag:**
  - Schauplatz „Großmutters Stube“ in `wolle_stube.gd`: Das Feld ist eine riesige Häkeldecke auf einem Tisch, dahinter ein Ohrensessel, Kamin, Stehlampe und eine strickende Oma (grob aus Quadern, Hände bewegen sich im Takt des Countdowns, sie hebt den Blick beim Verschwinden). Unter der Decke gähnt der Wäschekorb statt eines Abgrunds.
  - Woll-Shader `wolle.gdshader`: Maschenmuster aus der Position, weicher Rand, je Farbe ein großes, helles Strickmuster (Rot Herz, Hellblau Schneeflocke, Grün Blatt, Gelb Stern, Orange Kreis, Lila Raute). Dasselbe Zeichen steht neben dem Farbwort.
  - Verschwinden: Blöcke werden aufgetrennt, sie schrumpfen in 0,25 s zu einem Faden, der nach unten schnellt, statt als Quader zu fallen (Kollision geht wie bisher sofort aus).
  - Rhythmus: Stricknadel-Klackern im Takt, in den letzten 3 s doppelt so schnell und höher, bei null ein trockener Schnitt, dann Stille. Töne aus vorhandenen Klängen (`lampe_tick`) in anderer Tonhöhe.
  - Schubsen wie in Bodenlava (Stupser mit 5,5 m/s, höchstens alle 0,7 s je Opfer), erst ab der Endphase (Runde 9), angesagt mit „Jetzt wird geschubst!“. So entscheidet auf den letzten Blöcken mehr als die Laufstrecke, und die Runde mit einem Block endet selten mit vielen Siegern.
  - HUD `woll_hud.gd`: Ansage als Wollknäuel mit Farbe, Symbol und Wort, um das der Countdown als Faden abläuft; rechts Kopfreihe der Lebenden.
  - Bots: in der Endphase schubsen, wenn sie auf der Farbe stehen und jemand am Rand ist.
- **Aufwand:** S (rund 60 bis 80 min).
- **Risiko:** niedrig bis mittel. `tools/woolblock_test.gd` prüft nur `woolblock_rules.gd` (Zeilen 41-194) und bleibt grün, solange die Regeln unverändert sind. `tools/ladeclips_test.gd` nennt den Modus. Schubsen braucht den Serverschutz aus Bodenlava. Neues Material beim Laden anlegen und in `core/shader_warmup.gd` prüfen.
- **Nutzen:** 4
- **Fehler:**
  - Fest eingetragene Tasten: `woolblock/info.tres:18` („WASD laufen · Leertaste springen · … · Q/E zuschauen“) und `woolblock.gd:473` („Q / E: wechseln“). Ohne Platzhalter ersetzt `Keybinds.fill` nichts; wer die Tasten umbelegt hat, liest falsche.
  - `woolblock.gd:378-388` mit `:278`: Wieder auftauchende Blöcke haben 0,5 s lang keine Kollision, der Countdown der neuen Runde läuft aber schon und die Blöcke sind durch den Überschwinger (TRANS_BACK) schon vor Ablauf optisch fast oben. Wer in dieser halben Sekunde vom stehen gebliebenen Block läuft, tritt ins Leere. Am ehesten in der Endphase, wo man auf einem einzelnen Block steht (1,5 m bis zur Kante, bei 6,5 m/s rund 0,23 s). Die Stelle ist belegt, wie oft es passiert, ist nicht gespielt.
  - `woolblock.gd:124-125`: Geht jemand (auch ein schon Ausgeschiedener), während nach dem Verschwinden gerade alle gestürzt sind, endet das Spiel mit leerer Siegerliste und „Alle sind runtergefallen!“, statt die Siegregel „alle aus der letzten Runde gewinnen“ zu zeigen. Die Platzierung bleibt richtig, weil die Runde des Ausscheidens zählt. Fenster 3,2 s, selten.
  - `woolblock.gd:115`: Mausfang ohne `can_capture_mouse()`, siehe Abschnitt 7.

#### Malerei-Arena (`malerei`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`2a8d9d25d`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Laufen färbt den Boden (30×30, ab 9 Spielern 36×36 Felder), Farbbombe alle 3 s, Extra-Bomben aus Farbeimern, nur 38 s, Solo und Team, Rekord je Besetzung. Eine Karte, Mutation „Regen“. HUD mit Live-Prozentliste als farbiger Text, keine Musik. Bots laufen zufällige Felder an und werfen zufällig. 891 Zeilen.
- **Schwächen:**
  - Die Farbe besteht aus harten Quadraten (`floor.gdshader`, `filter_nearest`), Wände und Klötze bleiben sauber. Das Bild sieht nach Schachbrett aus, nicht nach Farbe.
  - Kein Finale: Gong und eine Textzeile (`malerei.gd:520-528`), dabei ist die Auszählung der beste Moment des Spiels.
  - Eine Aktion, ein Item: Der Bombenwurf nutzt die Jubelpose (`:551`), die Bombe erscheint sofort am Ziel, es fliegt nichts.
  - Karte ohne Eigenschaft: fünf Klötze (`:39-42`), gleich in jeder Runde.
- **Behalten:** Malen durch Laufen, kurze Runde, Schubser durch Bomben, Server bestimmt die Felder und schickt Änderungen gebündelt, Regen.
- **Vorschlag:**
  - Farbe mit Rand: Die Datentextur bleibt ein Pixel je Feld, der Shader liest vier Nachbarn und zieht mit Rauschen verlaufende Kanten, Tropfen und einen nassen Glanz, der in rund 2 s abtrocknet (zweite Textur mit dem Zeitpunkt). Die gewertete Fläche ändert sich nicht.
  - Bombe als Wurf: 0,3 s Flug eines Farbballons, danach Klecks, Spritzer als Flecken an den nächsten Klötzen; eigene Wurfpose.
  - Drei Eimer statt einem, weiter höchstens einer gleichzeitig: „Extra-Bombe“ (heute), „Rolle“ (5 s Pinselradius 1,7 statt 0,85), „Fass“ (Farbwelle: gerade Bahn von 12 × 2,5 m in Blickrichtung). Der Eimer zeigt, was drin ist.
  - Drei Arenen, durch die Saat gewählt: „Atelier“ (heutige Klötze als Staffelei, Farbtuben, Gipskopf), „Hinterhof“ (zwei Mauern mit Durchgängen, Container), „Museum“ (Säulenring, Mitte frei). Nur Hindernislisten und Deko, gleiche freie Fläche auf ±2 %.
  - Finale: Kamera fährt senkrecht über die Arena, Balken je Gruppe wachsen 2,5 s von hinten nach vorn, dann Konfetti in der Siegerfarbe. Dafür `finish()` um 4 s verzögern, `max_duration` 95 reicht.
  - HUD `mal_hud.gd`: oben ein einziger Balken, der die Fläche nach Farben aufteilt (bewegt sich live), rechts eigene Prozent mit Pfeil nach oben oder unten, Bombenring am Fadenkreuz. Letzte 10 s: „ENDSPURT“, Balken pulsiert.
  - Startmeldung „Lauf los und färb den Boden!“ (aus dem Konzept vom 14.12., bisher nicht umgesetzt).
  - Bots: nächstes großes Fremdgebiet statt Zufallsfeld, Bombe nur, wenn mindestens 8 fremde Felder oder ein Gegner im Kreis liegen.
- **Aufwand:** S (rund 70 bis 90 min).
- **Risiko:** niedrig bis mittel. Kein eigener Test; `tools/zwoelf_test.gd` und `tools/ui_schau.gd:43` benutzen den Modus. Stärkere Items ändern die Rekordwerte (Rekord je Besetzung), also entweder Rekorde mit neuem Schlüssel oder Items schwach halten. Shader mit vier Texturzugriffen ist unkritisch.
- **Nutzen:** 5
- **Fehler:**
  - `malerei/info.tres` (`record_max = 900`) mit `core/minigame.gd:111` und `malerei.gd:353-355`: Die Grenze passt zur 30×30-Arena. Ab 9 Spielern hat die Arena 1268 bemalbare Felder. Ein Team, das bei 10 oder 12 Spielern mehr als 900 davon hält (rund 71 %), bekommt keinen Rekord, das Log meldet „unmöglicher Wert“.
  - `malerei.gd:209-211` mit `:322-327`: Liegt die Mitte der Bombe außerhalb der Arena, malt `_paint_circle` gar nichts, auch nicht den Teil des Kreises, der noch auf dem Feld liegt. Wer näher als 2,8 m an der Bande steht und in ihre Richtung wirft (Wurfweite 2,8 m, Radius 2,6 m), sieht den Klecks und verbraucht die Bombe, färbt aber kein Feld.
  - `malerei.gd:309` gegen `:544-550`: Der Server lässt 0,3 s vor Ablauf schon wieder eine normale Bombe zu, der Client zieht in dieser Zeit eine Extra-Bombe ab und bekommt keine Korrektur. Die Anzeige zeigt dann eine zu wenig, bis die nächste Meldung kommt.
  - `malerei.gd:144`: Mausfang ohne `can_capture_mouse()`, siehe Abschnitt 7.

#### Kissenschlacht (`kissenschlacht`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`616cd26db`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Hochhausdach, Hieb und Kissenwurf, Zerzaust-Prozente vergrößern den Rückstoß, angekündigte Windböen ab 18 s, 2 bis 3 Durchgänge zu 80 s, Solo und Team. Eine Karte, die mit der Spielerzahl wächst, Mutation „Orkan“. Der jüngste und technisch beste Modus der Gruppe, zwei eigene Tests. HUD als Labels, keine Musik. Bots zielen mit Vorhalt und stemmen sich gegen den Wind. 1571 Zeilen.
- **Schwächen:**
  - Der Sturz ist verschenkt: Beim Ausscheiden (3 m unter der Dachkante) wechselt die Kamera sofort zum nächsten Spieler (`kissenschlacht.gd:914-932`), und die Figur wird 25 m unter dem Dach ausgeblendet (`player_avatar.gd:20`), obwohl die Straße 90 m tiefer liegt.
  - Zerzaust wird nicht erklärt: nur ein Farbring (`:1197-1231`), keine Zahl, kein Hinweis im HUD. Die drei Punkte aus dem Konzept (Startmeldung, „Windböe!“ in der Mitte, „Treffer! +12 %“) fehlen; die Böe wird allerdings, anders als dort behauptet, schon 1,5 s vorher angesagt (`:1386-1399`).
  - Dach grau und kahl (`:1006-1070`), Kissen sind glatte Ellipsoide (`:1174-1194`).
  - Hieb nutzt die allgemeine Schlagbewegung ohne Nachschwung (`:803-828`), es gibt kein Ausweichen und keinen Block.
- **Behalten:** Hieb, Wurf, Prozent-Rückstoß, Böen, Netzprüfung, Durchgänge und Punkte, Orkan, Extrapolation.
- **Vorschlag:**
  - Sturzkamera: 2 s der eigenen Figur folgen, die mit rudernden Armen fällt, unten eine Hüpfburg (rund 40 m unter dem Dach auf einem Nachbarhaus) mit Federwolke und dumpfem `landung`. Dafür die Ausblendhöhe je Avatar einstellbar machen (heute Konstante `HIDE_BELOW_Y`).
  - Dach als Pyjamaparty in `dach_deko.gd`: Lichterketten zwischen Masten, Matratzen und Sofas statt Klimageräten (gleiche Hindernismaße, damit Balance und Tests bleiben), Schornstein mit Rauch, der die Windrichtung zeigt, eine Windhose am Mast. Skyline mit Lichtern, die in jedem Durchgang später am Abend steht.
  - Kissen mit Zipfeln und Naht in Spielerfarbe; ab 100 % Zerzaust verliert die Figur beim Laufen Federn, ab 150 % qualmt sie leicht. Federn vom Vorrat, nicht je Treffer neu erzeugt.
  - Treffer mit Wucht: 60 ms Zeitlupe nur optisch beim Angreifer, Zahl „+12 %“ über dem Getroffenen (`GameHelp.float_text`), Tonhöhe steigt mit dem Zerzaust-Wert.
  - HUD `kissen_hud.gd`: unten Kopfkarten aller Spieler mit großer Prozentzahl in der Ringfarbe, Wurfladung als Kissen-Symbol, Windrose mit Richtung und Restzeit statt Pfeil im Text.
  - Startmeldung: „Hau sie vom Dach! Je zerzauster, desto weiter fliegt man.“ und `explain_once("wind", …)` bei der ersten Böe.
  - Keine neue Karte, keine neue Mutation, kein neues Angriffsmuster.
- **Aufwand:** S (rund 60 bis 80 min).
- **Risiko:** niedrig, wenn Zahlen und Hindernisse bleiben. `tools/kissenschlacht_test.gd` prüft Flugweiten, Hieb, Wurf und `_obstacles[0]` (Zeilen 126-196), `tools/kissenschlacht_netz_test.gd:30-59` liest `_pillows`, `_last_hit`, `_pillow_live`, `_state`, dazu `tools/zwoelf_test.gd:352-354` und `tools/net_sync_test.gd:19`.
- **Nutzen:** 3
- **Fehler:**
  - `kissenschlacht.gd:334-337` mit `:492-493`: Zwei Stürze im selben Serverbild ergeben verschiedene Plätze nach Listenreihenfolge, wie im Sumo-Ring.
  - `kissenschlacht.gd:204`: Mausfang ohne `can_capture_mouse()`, siehe Abschnitt 7.

### Gruppe: Schießen und Zielen

#### Scharfschützen (`scharfschuetzen`)
> **Überholt (23.12.2026):** umgesetzt mit #2808 (`6d5365fd8`).

- **Stand:** Ego-Sniper mit Kar98k, ein Treffer reicht, 3 Durchgänge à höchstens 90 s, ab 45 s schrumpfende Zone, solo und Team. Eine einzige, immer gleiche Karte (84 × 84 m, `sniper_map.gd`, 357 Zeilen). Gewehr, Repetieren, Hülsen und Schussklang sind hervorragend; Karte und Anzeige sind auf dem Stand der ersten Version. Bots stehen bis kurz vor der Zone still. 1550 Zeilen, keine Mutation, kein Rekord, kein eigener Test.
- **Schwächen:**
  - Karte aus einzelnen, meist einfarbigen Quadern ohne Thema: Bäume = Stamm + Würfel, Felsen = Kisten, Container ohne Rippen, Häuser ohne Fensterrahmen, Dach oder Möbel (`sniper_map.gd:32-116`, `311-338`). Jeder Block ist ein eigener Körper samt Mesh (`:282-300`).
  - Immer dieselbe Karte und dieselben 10 bzw. 12 Startpunkte (`sniper_map.gd:139-144`).
  - Anzeige nur aus Text-Labels, Fadenkreuz ist ein „+“, Munition sind Textblöcke, die Zone hat keine Karte und keinen Richtungspfeil (`scharfschuetzen.gd:1010-1097`).
  - Wer früh stirbt, schaut bis zu 85 s nur zu (`:811-834`).
  - Töne außer dem Gewehr fehlen: nichts bei Treffer, Tod, Zonenstart, Durchgangsende, dazu keine Musik oder Umgebung (nur zwei `Sfx`-Aufrufe, `:643`, `:792`).
- **Behalten:** Kar98k mit Repetieren und Einzelladen, Quickscope, ein Treffer, Zone, 5 s Schutz, Namen nur bei Teamkollegen, Servertreffer per Strahl.
- **Vorschlag:**
  1. Drei Karten, je Runde eine aus `GameManager.round_seed` (`--map` zum Testen), Größe 84 m wie heute, punktsymmetrisch: **Bauernhof** (heutiger Grundriss aufgewertet: Scheune mit Heuboden, Zaun, Maisfeld als Sichtschutz, Windrad), **Bergdorf im Schnee** (Kirche mit begehbarem Turm, Fachwerkhäuser mit Satteldach, zugefrorener Teich, Tannen, Schneefall), **Hafen in der Abenddämmerung** (Containergassen mit zwei Ebenen, Kran mit Kabine, Lagerhalle, Laternen). Je Karte zwei erhöhte Stellungen, die von mindestens zwei Seiten einsehbar sind.
  2. Aufteilen: `sniper_karten.gd` (Daten), `sniper_bau.gd` (Bausteine Haus, Dach, Zaun, Baum, Fels; Optik in gemeinsame Meshes je Material wie `laser_map.gd:432-449`, Kollision bleibt Quader), `sniper_hud.gd`.
  3. HUD im PartyTheme: oben Durchgang als drei Punkte, Zeit, Figurenköpfe der Lebenden; rechts unten Magazin als gezeichnete Patronen; links unten runde Übersichtskarte nur mit Zone, nächster Zone und eigener Position (keine Gegner). Treffer: goldenes X am Fadenkreuz, Entfernung in Metern („Treffer auf 63 m“).
  4. Finale je Durchgang: letzter Schuss 2 s als Kugelkamera vom Lauf zum Ziel (Start und Ende aus `_rpc_shot` reichen).
  5. Ton: Wind und Vögel leise je Karte, dumpfer Zonen-Gong bei 40 s, Trefferglocke, Siegerjubel.
  6. Bots laufen zwischen Deckungen (Punktliste je Karte, AStar), ducken nach dem Schuss 1-2 s.
- **Aufwand:** M (rund 1,5-2 h). Karten schreiben geht schnell, die Zeit brauchen Botläufe je Karte, Bilder und Tests.
- **Risiko:** mittel: Startplätze und Sichtlinien neuer Karten, Zone auf jeder Karte erreichbar. Regeln und Netz bleiben. Betroffen: `tools/zwoelf_test.gd:26` und `:353` (lädt `SniperMap`, `spawn_points`), `tools/net_sync_test.gd:319-332`. `kar98k*` und `scope_overlay.gd` teilt sich der Modus mit `runner_sniper`. Neuer Kartentest nötig (Startplätze frei, alles erreichbar).
- **Nutzen:** 5
- **Fehler:**
  - `scharfschuetzen.gd:170-177` und `:436-439`: Das Rundenende wird nur im Kampf und nur nach einem Ausscheiden geprüft (`_check_round_over`, Aufrufer `:177`, `:254`, `:487`). Verlässt jemand das Spiel in der Vorbereitung oder in der Pause und bleibt nur ein Spieler bzw. Team übrig, läuft jeder folgende Durchgang die vollen 90 s. Auch nach einem Verlassen im Kampf startet `_start_round` (`:376`) die restlichen Durchgänge ohne Gegner. Folge zu zweit: bis zu rund 4,5 Minuten allein auf der Karte.
  - `:699`: Wer nach Sekunde 45 die Verbindung verliert, steht in der Meldungsliste als „ist raus (Zone)“.

#### Lasertag (`lasertag`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`418205298`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Ego-Shooter im Neon-Labyrinth, 3 Leben, Wiederauftauchen nach 1,5 s, 2,5 Minuten, solo und Team. Arena wächst mit der Spielerzahl (48/60/72 m), Grundriss aber immer aus Saat 4711. Musik, Trefferklänge, Gong, Countdown und ordentliche Bots (Wegenetz, letzte bekannte Position). 1424 Zeilen, Mutation „Ein Treffer“.
- **Schwächen:**
  - Immer derselbe Grundriss je Größe (`laser_map.gd:16`, `:73`), überall gleiche Wände; die Viertel unterscheiden sich nur in der Neonfarbe (`:33`).
  - Figuren sind normale Spielfiguren ohne Weste oder Sensoren (`lasertag.gd:106-115`); im Team erkennt man Mitspieler nur an Stirnband und Pistolenfarbe, Namen sind für alle aus (`:112`).
  - Anzeige nur Labels, Herzen und Balken als Textzeichen (`:843-901`, `:904-922`); keine Trefferrichtung, kein Trefferzeichen am Fadenkreuz, nur ein kurzer Ton (`:478`).
  - Nichts zum Erobern: Die Mitte mit dem Podest (`laser_map.gd:388`) lohnt sich nicht mehr als jede Ecke.
- **Behalten:** Tempo, 3 Leben, kurze Pause, Startplatzwahl außer Sicht, Größenanpassung, Musik, ein Punkt je Ausgeschaltetem.
- **Vorschlag:**
  1. Laserweste mit vier leuchtenden Sensoren (Brust, Rücken, Schultern) in Spieler- bzw. Teamfarbe. Je verlorenem Leben erlischt ein Teil, beim Ausschalten blinkt sie dunkel. Im Team Name und Umriss über den eigenen Leuten.
  2. Arena je Runde: Saat aus `GameManager.round_seed` aus einer geprüften Liste von acht Saaten je Größe, dazu drei Themen: **Neonstadt** (heute, mit Leuchtreklamen), **Raumstation** (weiße Paneele, Bullaugen, blaue Lichtbänder), **Schwarzlicht-Dschungel** (leuchtende Pflanzen, grüner Bodennebel). Nur Farben, Wanddeko und Hindernisformen, dieselbe Kantenlogik.
  3. Energiekern auf dem Podest: erscheint nach 30 s und dann 25 s nach dem Einsammeln, 5 s Doppelschuss; alle hören einen Ton und sehen eine Lichtsäule. Bots laufen hin, wenn sie niemanden sehen.
  4. `laser_hud.gd` im PartyTheme: Herzen als Weste mit drei Segmenten, Energiezelle statt Balken, Bogen für die Trefferrichtung, Trefferkreuz, Rangliste als Karten mit eigener Zeile, Serienansagen („3 in Folge!“).
  5. Letzte 20 s: Neon pulsiert im Takt des Countdowns; am Ende 3 s Podest-Kamera auf die besten drei.
- **Aufwand:** S (rund 1-1,5 h).
- **Risiko:** niedrig bis mittel: Energiekern (Balance, Serverereignis), neue Saaten. Betroffen: `tools/lasertag_karte_test.gd` (Größen, Erreichbarkeit, überall gleich), `tools/zwoelf_test.gd:357`, `tools/highscore_test.gd:247-253`, `tools/net_sync_test.gd:444-458`. Rekorde „Punkte“ werden durch den Doppelschuss leichter, also Rekordkennung ändern.
- **Nutzen:** 4
- **Fehler:**
  - `lasertag.gd:145-155`: Verlässt bei zwei Spielern (oder zwei Teams mit nur noch einem besetzten) jemand die Runde schon im Ladescreen oder beim 3-2-1, ruft `on_player_left` sofort `_finish_game` auf. `finish()` setzt `_finished` (`core/minigame.gd:81-85`), der GameManager verwirft das Ergebnis, weil die Phase noch nicht läuft (`core/game_manager.gd:881-883`). Danach startet `start()` (`:135`) das Spiel trotzdem, jedes spätere `finish()` wird ignoriert. Folge: Der Übrige spielt allein bis zum Framework-Limit von 175 s, und die Runde endet mit leerer Rangliste ohne Punkte.

#### Sniper vs Runner (`runner_sniper`)
- **Stand:** Runner laufen gut 140 m über Markt, Güterbahnhof und Baustelle, Sniper schießen vom Turm; im Ziel bekommen Runner Gewehr und Weste. 3 Durchgänge à höchstens 130 s, eine Strecke mit drei Wegen, Sprungstrecken, Zug, Hubwänden, Drehtafeln, Windmühle, Kran. Zuletzt groß umgebaut (Version 2.13.0). Bots laufen alle Wege und schießen. 2908 Zeilen, gut getestet.
- **Schwächen:**
  - Kein Wegweiser: Die Startmeldung sagt nur „ab ins Ziel!“ (`runner_sniper.gd:843`), das Ziel hat kein Schild. Aus dem Konzept vom 14.12. (Nr. 14) ist weder Schild noch erweiterte Startmeldung umgesetzt.
  - Kein Fortschritt zu sehen: Wer wo auf den 140 m ist, zeigt nichts; oben steht nur „N Runner übrig“ (`:1493`).
  - Anzeige nur Labels (`:1431-1471`), Gewehrzustand, Weste und Laser als Text und ein Einheitsbalken (`:1526-1540`).
  - Bei 5 Spielern gibt es im dritten Durchgang nur einen Sniper, weil nur wählbar ist, wer am seltensten dran war (`:302-308`); Tabelle und Doku sagen 2.
- **Behalten:** alles am Kern: Strecke, drei Wege, Laser und Lampe, Rauch der Ausgeschiedenen, Weste, Blendlicht, Punkteregel, Serverprüfung.
- **Vorschlag:** kein Umbau, nur Verständlichkeit und Anzeige:
  1. `GameHelp` einbinden: Startkarte je Rolle, Wegweiser „ZIEL: Gewehr und Weste“ über dem Rohbau (nur für Runner, mit Randpfeil), einmalige Erklärung beim ersten Schlamm und beim ersten überhitzten Laser.
  2. `runner_hud.gd` im PartyTheme: oben Streckenleiste mit den drei Abschnitten und einem Kopf je Runner (Position aus `x`), Ausgeschiedene grau, Sniper als Turm-Symbol mit Zustand rot/grün. Für den Sniper zeigt die Leiste nur den Abschnitt, nicht die genaue Stelle.
  3. Gewehr unten rechts als Patronen, Weste als Symbol, das zerbricht; Dash als runde Uhr.
  4. Zieleinlauf: Hupe, Konfetti am Rohbau und Meldung „X ist bewaffnet!“ groß beim Sniper. Durchgangsende mit kleiner Tabelle statt einer Textzeile (`:416`).
  5. Snipertabelle: reichen die Seltensten nicht, mit den Nächstseltenen auffüllen.
- **Aufwand:** S (rund 45-60 min).
- **Risiko:** niedrig. `tools/runner_sniper_test.gd` (Gewehr, Weste, alle drei Wege) prüft nur Logik und Strecke; bei Punkt 5 einen Fall für 5 Spieler ergänzen.
- **Nutzen:** 2
- **Fehler:**
  - `runner_sniper.gd:173-177`: Verlässt der einzige Sniper das Spiel in den 4 s Vorbereitung, prüft niemand das Rundenende. „Freie Bahn“ mit 25 s Rest kommt erst, wenn ein Runner im Ziel ist (`:512`), sonst laufen die vollen 130 s ohne Gegner. Selten.
  - `:302-308`: siehe Schwächen, bei 5 Spielern widersprechen sich Code und Doku („ab 5 Spielern 2“).

#### Showdown (`showdown`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`bd6887489`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Western-Duelle als K.-o.-Turnier, Ego-Sicht für die zwei, Tribüne für alle anderen. „ZIEH!“ nach zufälligen 3-10 s, dann ziehen, zielen, schießen. Eine Westernstadt aus Code, Mutation „Zu Pferd“ mit sauberer Zeitrechnung. Einziger Ton im ganzen Modus ist der Schuss. Bots brauchbar. 1305 Zeilen.
- **Schwächen:**
  - Der wichtigste Moment ist stumm: `_on_signal` ändert nur Text und eine Bildschirmfarbe (`showdown.gd:467-476`). Im ganzen Modus gibt es genau einen `Sfx`-Aufruf (`:488`), und das Musikstück ist zentral abgeschaltet (`minigames/shared/minigame_music.gd:28`), die Zeile `:136` bewirkt also nichts.
  - Zu zwölft elf Duelle nacheinander: Zuschauer haben außer Hinsehen nichts zu tun, der Hinweis sagt „Du schaust von der Tribüne zu.“ (`:618`). Die Kamera steht fest 18 m weg (`:650-656`).
  - Turnierbaum ist ein rechtsbündiges Textfeld mit nur der laufenden Runde (`:352-359`, `:1026-1031`).
  - Kein Zeitlupen- oder Nahbild vom Treffer; der Verlierer kippt als starre Figur um (`:497-503`). Ansagen sind einfache Labels (`:1011-1020`).
  - Reaktionszeit und Reihenfolge zählen nach Ankunft beim Server (`:296`, `:319`): Hoher Ping verliert knappe Duelle zu Fuß.
- **Behalten:** Fehlstart verliert, zufällige Wartezeit, verdrehter Startblick, echtes Zielen, „Zu Pferd“, Turnierform, Westernstadt.
- **Vorschlag:**
  1. Spannung hörbar: im „Bereit“ Wind, knarrendes Schild und lauter werdender Herzschlag, bei „ZIEH!“ Kirchenglocke plus Bildstoß, Holster-Geräusch beim Ziehen, Trommelklick, Raunen und Jubel. Klänge aus vorhandenen Dateien oder selbst erzeugt; das abgeschaltete Stück bleibt aus.
  2. Tribüne spielt mit: Vor jedem Duell in der Ansage tippen Zuschauer mit {move_left}/{move_right} auf einen Duellanten. Richtige Tipps zählen nur als Anzeige („Bester Riecher: Lena, 6 von 8“) und entscheiden nichts. Figuren jubeln für ihren Tipp, dazu Emotes erlauben.
  3. Kamera für Zuschauer: Ansage mit Schwenk über beide Gesichter, im „Bereit“ tiefe Seitenansicht, beim Treffer 1,2 s Zeitlupe mit Schusslinie, danach der Sieger. Der Server wartet dafür nichts zusätzlich ab, es passt in `RESULT_TIME`.
  4. `duell_stadt.gd` (Kulisse, aus `showdown.gd:789-895` herausgelöst) reagiert: Fensterläden klappen im „Bereit“ zu, Steppenläufer rollt durch, Tauben fliegen beim Schuss auf, Abendrot ab Halbfinale, Fackeln im Finale. Hut fliegt beim Treffer weg.
  5. `duell_hud.gd` im PartyTheme: gezeichneter Turnierbaum mit Köpfen in der Pause, während des Duells nur zwei Steckbriefe („GESUCHT“) mit Name und bester Zeit; Ergebnis zeigt beide Reaktionszeiten.
  6. Nach zwei ergebnislosen Wiederholungen entscheidet, wer zuerst gezogen hat, sonst das Los.
  7. Fairness zu Fuß: Client meldet seine Zeit seit dem gesehenen Signal; bei zwei Treffern innerhalb von 0,25 s zählt die kleinere, vom Server gegen den gemessenen Ping begrenzt.
- **Aufwand:** M (rund 1,5 h; ohne Punkt 7 rund 1 h).
- **Risiko:** mittel: Punkt 7 ändert die Trefferentscheidung (Netz, Missbrauch). `tools/showdown_test.gd` hängt an `_next_duel`, `_fight`, `_end_duel`, `_ride`, `_next_round` und an der Blickrichtung von Tribüne und Sieger (`:189-333`), `tools/freilos_test.gd` an `_bracket`, `_tour_round`, `_next_duel`.
- **Nutzen:** 4
- **Fehler:**
  - `showdown.gd:195` mit `:197`: `_next_duel` wirft alle gegangenen Spieler aus `_bracket`, auch solche, deren Duell schon war, zählt `_pair_index` aber nicht zurück. Auslöser: Ein Spieler geht während seines Duells oder nach seinem Ausscheiden, solange in derselben Turnierrunde noch Paare offen sind. Beispiel A-B, C-D, E-F: B geht im ersten Duell, danach heißt es D gegen E, F hat ein Freilos, C kommt nie dran und landet bei den Verlierern der ersten Runde. Der Test deckt nur zwei Spieler ab (`tools/showdown_test.gd:293`). **Derselbe Fehler steht in `minigames/ritterturnier/ritterturnier.gd:228`.**
  - `:177-180`: Wiederholungen sind unbegrenzt. Zwei Abwesende im Duell (keiner zieht) blockieren das Turnier bis zum Framework-Limit von 360 s, alle späteren Duelle fallen aus.
  - `:216-217`: Die Meldung „X hat ein Freilos“ sieht niemand, weil im selben Aufruf das nächste Duell startet und `_on_duel` die Zeile überschreibt (`:455`). Nur im Turnierbaum steht es.

#### Mongo-Panzer (`mongo_panzer`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`6314623ea`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Kleine Panzer von oben, ein Treffer reicht, Geschosse prallen zweimal ab, Minen sprengen Kisten. 3 Durchgänge à höchstens 60 s, jede Karte frisch gewürfelt und in drei Größen, solo und Team, Mutation „Querschläger“. Bots sind stark (Bandenschüsse, Ausweichen). Netz und Regeln sauber getrennt. 2340 Zeilen, der bestgetestete Modus der Gruppe.
- **Schwächen:**
  - Immer dieselbe Kulisse: beige Mauern auf Sandschachbrett, Wiese, 46 Kegelbäume (`panzer_look.gd:11-17`, `27-66`). Nur der Grundriss wechselt.
  - Wer raus ist, schaut bis zu 60 s zu, ohne etwas tun zu können (`mongo_panzer.gd:1436`).
  - Kein Druck gegen Ende: Wer sich verschanzt, teilt bei Zeitablauf den ersten Platz (`:460-465`, „Zeit um! Unentschieden“ `:852`).
  - Zu zwölft (25 × 15 Zellen) ist der eigene Panzer klein und unmarkiert. Vom Konzept (Nr. 13) ist die Ziellinie da (`:1060-1094`), Startwarnung („Los!“, `:682`) und Markierung des eigenen Panzers fehlen.
  - Töne geliehen (Maschinengewehr, Pieps, Landung: `:715`, `:736`, `:909`), kein Motor, keine Musik, keine Kettenspuren. Anzeige nur Labels.
- **Behalten:** Flugbahnrechnung und Ziellinie, zwei Abpraller, Minen, 3 kurze Durchgänge, gewürfelte symmetrische Karten, Punkte, Bots.
- **Vorschlag:**
  1. Vier Themen, je Durchgang ein anderes (Reihenfolge aus der Rundensaat): **Sandkasten** (Holzbrett-Wände, Förmchen, Schaufel als Kulisse), **Küchentisch** (Bücher als Mauern, Zuckerwürfel als Kisten, riesige Tasse), **Schneehof** (Eisblöcke, Schneehaufen), **Spielzeugfabrik** (Metallwände, Lampen, Förderband nur als Kulisse). Gleiche Zellen, gleiche Kollision, `panzer_kulisse.gd` statt Bau in `panzer_look.gd`.
  2. Enger werdendes Feld: Ab 35 s fällt alle 4 s ein Ring Randzellen als Mauer herab (2 s vorher blinkt der Schatten), bis 9 × 7 Zellen frei sind. Wer darunter steht, ist raus. `Rules` bekommt `close_ring(k)`, der Server meldet jeden Ring, alle Rechner bauen gleich.
  3. Ausgeschiedene Panzer werden Geister mit Fernglas: einmal alle 12 s mit {primary} eine Holzkiste auf eine freie Zelle fallen lassen (2 s Schatten vorher, nie näher als 2 Zellen an einem Panzer).
  4. Gefühl: Kettenspuren, Staub, Motorbrummen nach Tempo, eigener Kanonenton (`flak_schuss` höher gestimmt), Turm fliegt beim Treffer weg, leichter Kamerastoß.
  5. HUD: eigener Panzer mit weißem Bodenring und 3 s Pfeil, Geschosse und Minen als gezeichnete Symbole direkt neben dem eigenen Panzer, Rangliste als Karten, „Los! Abpraller treffen auch dich!“.
  6. Bots meiden Schattenzellen und den fallenden Ring.
- **Aufwand:** M (rund 1,5 h).
- **Risiko:** mittel: Punkte 2 und 3 ändern Zellen während des Fluges (Reihenfolge zwischen Geschoss und Mauer muss überall gleich sein, sonst schlägt der Netztest an). Betroffen: `tools/mongo_panzer_test.gd` (`_test_map`, `_test_rounds`, `_test_bots`, `_test_twelve`), `tools/mongo_panzer_netz_test.gd` samt `mongo_panzer_lauf.sh` (vergleicht `event_counts`).
- **Nutzen:** 4
- **Fehler:** keine gefunden

#### Schleuder-Mongos (`schleuder_mongos`)
- **Stand:** Jeder schießt seine Figur auf der eigenen Bahn in wackelige Bauwerke mit Pokalen. Drei Karten mit je fünf Leveln, pro Runde drei Level à fünf Schüsse und höchstens 70 s, TNT mit Kettenreaktion, eigene Musik, Überblick am Ende, solo und Team. Bots zielen auf Pokale. 2027 Zeilen, Inhalt und Tests stark.
- **Schwächen:**
  - Treffer fühlen sich schwach an: Holz und Eis haben keinen Bruch, keine Splitter, keinen Staub; alles umgeworfene Material spielt denselben Ton `broeckeln` (`schleuder_mongos.gd:728-729`), Pokale verschwinden schlagartig (`:743-745`), TNT ist eine wachsende orange Kugel (`schleuder_look.gd:247-262`).
  - Im Team keine Teamstände: Liste und Ergebnis führen nur Einzelspieler (`schleuder_mongos.gd:1046-1052`, `:1070-1081`), obwohl die Teamsumme zählt.
  - Viel Text: Hinweiszeile mit sechs Punkten (`:1061`); was Holz, Eis und Stein wert sind, steht nirgends (Konzept vom 14.12. nicht umgesetzt).
  - Kein direkter Vergleich: Die anderen sieht man nur per Umschalten. Wer fertig ist, wartet bis zu 70 s je Level.
  - Landschaft karg: neun Kugelhügel, 14 Bäume, davor leere Fläche (`schleuder_look.gd:116-183`).
- **Behalten:** Schleudern und Zielpunkte, 15 Level, gleiche Bauwerke für alle, Bonus je gespartem Schuss, TNT, Kamera, Überblick, Musik.
- **Vorschlag:**
  1. Wucht (`schleuder_effekte.gd`): Je Material Splitter, Staub und eigener Klang (Holz knackt, Eis klirrt mit `eis_bricht`, Stein poltert), abhängig vom Tempo des Teils. Punktzahl springt am Teil auf („+20“). Pokal fliegt in Richtung Anzeige und reiht sich dort ein. TNT mit Blitz, Rauchpilz und Kamerastoß. Beim letzten Pokal 1 s Zeitlupe nur in der Darstellung.
  2. `schleuder_hud.gd` im PartyTheme: unten fünf kleine Figuren als Schüsse, daneben Pokalreihe (offen/geholt), Werte als vier Kästchen (Eis 5, Holz 10, Stein 20, TNT 30). Rechts Rangliste mit Pokalpunkten und übrigen Schüssen je Spieler, im Team gruppiert mit Summe. Hinweiszeile auf zwei Punkte kürzen, den Rest nur beim ersten Mal über `GameHelp`.
  3. Leben auf der Bahn: Figur in der Luft mit wedelnden Armen und Kosmetik, sitzt nach der Landung mit Sternchen da; bei allen Pokalen Konfetti auf der Bahn. Fertige Spieler sehen von selbst die knappste noch laufende Bahn.
  4. Kulisse je Karte: Wiese mit Windmühle, Heuballen und Zaun, Gletscher mit Eisbergen und Nordlicht, Wüste mit Tafelbergen und Karawane.
  5. Finale: Der Überblick zählt je Bahn die drei Level nacheinander hoch, die Siegerbahn leuchtet auf.
- **Aufwand:** M (rund 1,5 h; ein Schwierigkeitslauf entfällt, weil die Physik gleich bleibt).
- **Risiko:** niedrig, solange Bauteile, Reibung und Schusswerte bleiben. Partikel begrenzen (12 Bahnen gleichzeitig, nur die gezeigte Bahn und die eigene). Tests an Labels gebunden: `tools/schleuder_mongos_test.gd:143`, `:420`, `:510`, dazu `_check_overview` (`:129`).
- **Nutzen:** 3
- **Fehler:**
  - `info.tres`, `record_max = 6000`: Verdacht: Auf der Wiese liegt der Bonus bei 650/480/380/350/250 je Schuss (nachgerechnet). Die drei besten Level mit je einem Schuss geräumt ergeben schon ohne Trümmerpunkte 6790 Punkte. Ein solcher Rekord würde als „unmöglich“ verworfen (`core/minigame.gd:111`). In der Praxis sehr selten.
  - Kein Fehler, aber ungerecht: Der Rekord gilt für alle Karten gemeinsam (kein `record_variant()`), obwohl der Bonus auf dem Gletscher bis auf 200 sinkt.

#### Schwerkraft-Billard (`schwerkraft_billard`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`a6415ccfc`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Alle reiten auf Monden um eine Sonne und stoßen sich hinein, 90 s, Schuss alle 2,5 s, Flugbahn-Vorschau, solo und Team. Ein Sonnensystem, für 2 bis 4 Spieler verkleinert. Eigene Musik, sehr saubere Physik, Bots rechnen Schüsse voraus. 1335 Zeilen, keine Mutation, kein Rekord.
- **Schwächen:**
  - Immer dieselbe Arena: gleiche Sonne, gleiche drei Planeten mit gleichem Startwinkel (`billard_space.gd:53-57`).
  - Treffer und Verglühen sind klein: ein Partikelstoß der Figur und ein Zischen (`schwerkraft_billard.gd:396-397`), Stöße nur ein Ton (`:474-482`). Keine Spur hinter fliegenden Monden.
  - Der orange Sog-Ring wird nicht erklärt, im Sog kommt keine Warnung (Konzept vom 14.12. nicht umgesetzt; Hinweise `:705-714`).
  - Ende ohne Finale: „Zeit um!“ 3 s, kein Sieger genannt (`:447-454`). Im Team keine Teamsummen in der Liste (`:687-701`).
  - Kraft pendelt von selbst (`:227-229`), sonst sagt nur ein gelber Balken unten etwas darüber (`:639-648`), weit weg vom eigenen Mond.
- **Behalten:** Physik, Sog und Drift, Vorschau, 90 s, Punkteregel, kleine Arena für kleine Runden, Musik, Bots.
- **Vorschlag:**
  1. Vier Sonnensysteme aus der Rundensaat (`billard_systeme.gd`, `configure(count, system)`): **Sonnensystem** (heute), **Doppelstern** (zwei kleinere Sonnen auf enger Kreisbahn), **Schwarzes Loch** (kleiner Kern, stärkerer Sog, Lichtscheibe, ein Planet weniger), **Asteroidengürtel** (Ring aus 14 kleinen, festen Brocken mit zwei Lücken). Alle Kräfte weiter nur Funktion der Spielzeit.
  2. Wucht: Leuchtspur in Spielerfarbe, Funken und kurzer Ring bei Stößen, Kratersplitter, beim Verglühen Sonnenprotuberanz, Bildstoß und die Figur, die mit Fallschirm als Sternschnuppe davonfliegt.
  3. Verständlichkeit: Im Sog rot blinkender Ring um den eigenen Mond und „Sog! Schieß dich raus!“, Kraft als Bogen um den eigenen Mond statt Balken unten, Vorschaupunkte werden rot, wenn die Bahn in der Sonne endet. Fremde Monde im Sog mit Ausrufezeichen, das ist die Chance zum Nachstoßen.
  4. HUD im PartyTheme: Rangliste mit Mondsymbolen, Teamsummen, Ladezeit als Ring am Mond.
  5. Letzte 15 s: Sonne bläht sich sichtbar auf (Sog-Radius +15 %, vorher angekündigt); Ende mit Kamerafahrt zum Siegermond, Name groß, Verlierer verblassen.
- **Aufwand:** M (rund 1,5 h; Doppelstern und Schwarzes Loch brauchen Simulationsläufe zur Abschusszahl).
- **Risiko:** mittel: neue Kräfte ändern Balance und Bots (`score_shot`, `can_rest`, `respawn_spot` kennen heute nur eine Sonne bei 0,0). `tools/schwerkraft_billard_test.gd` prüft genau das (`_test_physics:136`, `_test_sun_everywhere:204`, `_test_spots:274`), also je System parametrieren. Netztest `schwerkraft_billard_lauf.sh` bleibt.
- **Nutzen:** 3
- **Fehler:**
  - `schwerkraft_billard.gd:364`: Jeder eigene Schuss löscht `touched_by`. Wer Richtung Sonne gestoßen wird, einen vergeblichen Rettungsschuss abgibt und verglüht, zählt als selbst hineingefallen (−1), und der Angreifer bekommt nichts. Die Doku verspricht den Punkt dem, der zuletzt angestoßen hat, bis 8 s danach (`docs/minigames.md`, „Wertung“). Vorschlag: Schuld nach eigenem Schuss noch 3 s gelten lassen.
  - `:154-158`: Das Spiel endet vorzeitig erst, wenn alle weg sind. Bleibt nur ein Spieler oder nur ein Team übrig, läuft es ohne Gegner bis zum Ende der 90 s weiter. Der Test prüft nur den Fall „alle weg“ (`tools/schwerkraft_billard_test.gd:481-491`).

### Gruppe: Fahrzeuge und Turnier

#### Flieger (`flieger`)
- **Stand:** Doppeldecker-Luftkampf aus dem Cockpit mit Maus-Zielen, echten Geschossen und Trefferzonen. Eine Karte (Hügel, Fluss, Burg, Viadukt, Felsnadeln, Bergring), immer dasselbe Mittagslicht. 2 Durchgänge à 150 s (ab 5 Spielern 1), solo oder Rot gegen Blau, Mutation „Flak“. Cockpit mit bewegten Instrumenten, Rauch nach Schaden, Trudeln bis zum Aufschlag; HUD sind nackte Textzeilen. Bots jagen den Nächsten mit Vorhalt. 2579 Zeilen, davon `flieger.gd` 1346 (Netz, Flug, HUD, Effekte in einer Datei).
- **Schwächen:**
  - Man findet niemanden: kein Radar, kein Randpfeil, Namen erst ab 180 m (`flieger.gd:73`, `:1051`). Bei 1240 m Durchmesser fliegt man lange leer.
  - Treffer sagen fast nichts: 0,15 s roter Kreis ohne Ton (`:693`, `:1195`); die Zone kommt als `_part` an und wird bis auf „flak“ nicht genutzt (`:687-695`). Wer selbst getroffen wird, erfährt weder Richtung noch Schützen.
  - Punkt und Kreis werden nicht erklärt; vom Konzept (Nr. 15) ist nichts umgesetzt, `GameHelp` fehlt. Team ist aus der Nähe nur an der Rumpffarbe zu sehen, Kosmetik verwischt sie.
  - Ab 5 Spielern ein Durchgang ohne Rückkehr: Wer nach 20 s abstürzt, schaut bis zu 130 s zu.
  - HUD nur Text (`:1119-1187`), keine Musik, kein Countdown-Ticken, kein Finale.
- **Behalten:** Flugmodell und Drehraten (Kaiju benutzt sie), Geschosse mit Vorhalt, Trefferzonen und Schaden, Cockpit, Durchflug am Viadukt, Kosmetik ohne Vorteil, Flak-Mutation.
- **Vorschlag:**
  1. `flieger_hud.gd`, gezeichnet im PartyTheme: unten links die Flugzeug-Silhouette, deren Zonen (Motor, Pilot, Rumpf, Flügel, Leitwerk) sich nach Treffern gelb/rot färben (Clients zählen aus `_rpc_damage` mit) plus Zustand als Balken; unten rechts 50 Patronen als Reihe und Nachlade-Bogen; oben Zeit, Durchgang und je Spieler/Team ein kleines Flugzeug-Symbol, das beim Abschuss durchgestrichen wird; Verlauf als Karten mit Farbbalken statt Labels.
  2. Runder Kompass-Radar oben rechts (Radius 500 m): Gegner als Punkte in Farbe mit Pfeil höher/tiefer, Spielgrenze als Ring. Dazu ein Randpfeil zum nächsten Gegner, wenn 6 s keiner im Bild war. Teamkameraden tragen auf jede Entfernung ein kleines Dreieck in Teamfarbe.
  3. Rückmeldung: Trefferkreuz mit „MOTOR!“/„PILOT!“/„Flügel“, heller Einschlagton (`flak_treffer` leise, höher), Funken am Gegner; eigener Treffer: roter Bogen in Richtung des Schützen, Wackeln, Loch in der Cockpit-Scheibe (höchstens 6, vorab angelegt).
  4. Vorhalt-Hilfe nur unter 250 m: dünner Ring dort, wo die Kugel den Gegner träfe. Standard an, nur Anzeige.
  5. Drei Wetterlagen aus `round_seed` auf derselben Landschaft: Mittag (heute), „Abendrot“ (tiefe Sonne, lange Schatten, Lichter in Burg und Zug), „Wolkendecke“ (8 bis 10 Wolkenbänke auf 120 bis 220 m als Versteck, reine Sicht, feste Saat). Keine neue Geometrie, damit Absturzprüfung und Bots gleich bleiben.
  6. Tempo: Ab 5 Spielern zwei Durchgänge à 90 s statt einem à 150 s; in den letzten 30 s schrumpft die Grenze von 620 auf 350 m (Ballonkette am Rand, die Grenze steht auch im Radar).
  7. Finale: Sieger fliegt eine Siegesrolle mit Farbrauch, Kamera seitlich, Name groß; `GameHelp.intro` „Grüner Punkt = wohin du fliegst · Kreis = wohin du schießt“, im Team mit Teamname.
  8. Bots: 30 % suchen ein Ziel, das gerade niemand jagt, und brechen bei Beschuss mit einer Rolle zur Seite aus; Zielfehler nach `BotLevel` (heute ohne).
- **Aufwand:** L (HUD, Radar und Rückmeldung 3 h; Wetter, Grenze, Bots, Finale 1,5 h; in zwei Aufträgen: 1-4 und 7, dann 5, 6, 8).
- **Risiko:** mittel. Grenze und Rundenzahl ändern die Balance; Netz bleibt gleich. `tools/flieger_abgleich_test`, `flieger_kosmetik_test` (Trefferzonen, Cockpit), `net_sync_test`, `zwoelf_test`. `shared/plane_flight.gd` lädt Konstanten aus `flieger.gd` (THROTTLE/PITCH/YAW/ROLL_RATE, MIN/MAX_SPEED): dort lassen. Autopilot und Flak rechnen mit `PLAY_RADIUS` bzw. `_alive`. Laut Konzept überwiegend Joshs Modus: absprechen.
- **Nutzen:** 4
- **Fehler:**
  - `flieger.gd:204-211`, `:338`: Geht jemand, solange nicht FIGHT ist (Ladescreen, 3 s Vorbereitung, 4 s Rundenende), prüft niemand mehr, ob nur noch eine Partei übrig ist; `_begin_fight` prüft es auch nicht. Folge: Bei zwei Spielern fliegt der Verbliebene den ganzen Durchgang (150 s) allein.
  - `flieger.gd:364-371` mit `:530` und `:544-556`: Stoßen im Team-Modus die Letzten beider Teams zusammen, werden sie nacheinander in `_out_order` eingetragen. Der zweite in der Liste gilt als länger überlebt und bekommt einen Punkt mehr; ab 5 Spielern (ein Durchgang) entscheidet so die Reihenfolge in `_alive` das Spiel statt Gleichstand. Dasselbe in `_flak_burst` (`:392-404`).

#### Flugzeuge abschießen (`flugabwehr`)
- **Stand:** Nachtgefecht im Team: 2-cm-Flak mit Kreisvisier und ein Scheinwerfer je Team gegen Wellen aus Bombern und Jägern, 150 s, davon 20 s Gerätewahl zu Fuß. Ein Gelände (Zonen nebeneinander, Mauern mit Wald), Flugplan aus der Saat. Starke Technik: volumetrischer Lichtkegel, Nachthimmel-Shader, Schein-Flak, Sirene, Motorbrummen. HUD nur Text. Bots schießen mit Vorhalt, Scheinwerfer folgt. 2934 Zeilen.
- **Schwächen:**
  - Das Bild ist fast durchgehend schwarz (siehe Bild); das Gerät verdeckt viel, vom Gelände und den Mitspielern sieht man am Geschütz nichts.
  - Es steht nichts auf dem Spiel: Bomber fliegen vorbei, werfen nichts ab, fehlen in der Wertung nicht. 11 bis 15,5 s zwischen den Wellen (`rules.gd:222`) passiert oft nichts.
  - Rückmeldung schwach: Treffer nur 0,12 s Blitz in der Ferne (`flugabwehr.gd:925-931`), eigener Treffer nicht von fremdem zu unterscheiden, kein Bombertreffer-Stand.
  - Lange Lesezeile am Visier (`:1315`); vom Konzept (Nr. 10) nichts umgesetzt, `GameHelp` fehlt.
  - Der Scheinwerfer ist nur Dienstleister: keine eigene Zahl, kein Fortschritt; am Ende steht „Feuer einstellen!“ ohne Sieger (`:261`).
- **Behalten:** Kreisvisier ohne Fadenkreuz, Kurbel-Richten, Licht hilft allen, ein Scheinwerfer je Team, letzter Treffer zählt, 25 Schuss, Aufstehen mit {interact}, Schein-Flak, Regeln der Punkte (Bomber 3, Jäger 4, Licht +2).
- **Vorschlag:**
  1. Das Dorf als Einsatz: hinter jeder Zone 6 Häuser mit warmen Fenstern (`flugabwehr_dorf.gd`, vor den Mauern sichtbar vom Geschütz). Erreicht ein Bomber die Mitte einer Zone, fallen 3 Bomben (Pfeifen, Blitz, Rauch, Haus brennt und wird Ruine). Reine Optik und Stimmung, keine Punkte: So bleibt die Balance, aber jeder Durchbruch ist sichtbar. Berechnung aus dem Flugplan, kein Netzverkehr.
  2. Licht: brennende Häuser, Mündungsfeuer und Mond hellen auf; Geräteumrisse mit schwachem Randlicht, Grundhelligkeit so, dass Mitspieler, Wald und Mauer als Schattenriss zu lesen sind. Flugzeuge ohne Licht bleiben dunkel.
  3. Drei Lagen aus der Saat: „Vollmond“ (heute), „Wolkendecke“ (ziehende Wolken, Flugzeuge tauchen auf und ab, Licht macht helle Flecken an der Wolke), „Dämmerung“ (Restlicht im Westen, dort Schattenrisse).
  4. HUD gezeichnet (`flugabwehr_hud.gd`): Magazin als 25 Patronen in Zweierreihe, Wechsel als Bogen um das Visier; Team-Leisten mit Punkten und kleinen Flugzeug-Silhouetten je Abschuss; oben Wellenanzeige „nächste Welle: 3 Bomber aus Osten, 6 s“ mit Kompasspfeil. Ring-Erklärung als Zeichnung (Bomber innen, Jäger außen) nur 10 s nach dem Hinsetzen.
  5. Rückmeldung: eigener Treffer = kleiner Haken am Visier und heller Ton, Flugzeug glimmt 0,4 s (Emission hochsetzen, Feature ist schon an); „noch 3 Treffer“ am eigenen Ziel. Scheinwerfer zählt „Ziele erfasst“ und „Abschüsse im Licht“ und bekommt beim Abschuss dieselbe Karte wie der Schütze.
  6. Letzte Welle bei 1:46 bis 1:56 angesagt („Großverband!“: 6 Bomber + 2 Jäger statt der normalen), danach Siegerbild: Kamera über die Stellungen, Scheinwerfer des Siegerteams kreuzen sich, Sirene Entwarnung.
  7. Bots: Zielfehler und Reaktion nach `BotLevel` (heute fest 0,012 rad, `:1149`).
- **Aufwand:** L (zwei Aufträge: HUD/Rückmeldung/Fehler, dann Dorf/Lagen/Finale).
- **Risiko:** mittel: Lichtmenge und Partikel auf schwachen Rechnern, Sichtbarkeit (Balance Flak gegen Licht), Flugplan ist auf allen Rechnern gleich zu halten. `tools/flugabwehr_test` nutzt `_role_label`, `_free_marks`, `_server_tick`, `_server_mag`, `_seated`. Ganz Joshs Modus: absprechen.
- **Nutzen:** 4
- **Fehler:**
  - `flugabwehr.gd:235-236`: Verlässt ein Spieler das Spiel, bleibt `stations[i]["id"]` auf seiner ID; `nearest_free` (`rules.gd:167`) überspringt das Gerät für immer. War es der einzige Scheinwerfer, spielt das Team den Rest fast blind, seine Figur bleibt sitzen.
  - `flugabwehr.gd:426-433`: Wer vor Ende der Vorbereitung geht, bleibt in `_players` und wird nach 20 s trotzdem an ein freies Gerät gesetzt; auch das ist dann blockiert.
  - `flugabwehr.gd:6`: Kopfkommentar sagt „Jäger 2“, `rules.gd:55` gibt 4 (Doku stimmt).

#### Kaiju-Alarm (`kaiju_alarm`)
- **Stand:** Einer als 28-m-Monster (Hieb, Strahl, Stampfen) gegen eine Armee mit Gewehr, Panzern, Flugzeugen und Mecha; Sieg bei halb zerstörter Stadt oder totem Monster, 150 bis 200 s. Eine Stadt aus der Saat (5×5 Blöcke), ein Tageslicht. Lebensbalken mit Nachlauf, Fahrzeuge leuchten grün, Bots spielen alles. HUD aus ColorRects und Textzeilen. 2575 Zeilen, `kaiju_alarm.gd` 1973.
- **Schwächen:**
  - Der Zusammensturz ist das Kernbild und bleibt klein: Haus versinkt mit einer Staubwolke (`kaiju_alarm.gd:1046-1068`), beschädigte Häuser neigen sich nur (`:1071-1077`), kein Feuer, keine Risse. Häuser sind Quader mit Bändern (`kaiju_look.gd:145-171`), keine Autos, Ampeln, Bewohner.
  - Das Monster ist eine vergrößerte Spielfigur mit Kegeln: Hieb, Strahl und Stampfen ohne Ausholen, der Strahl trifft sofort (`:300-340`), Soldaten können nicht ausweichen.
  - Die Armee sieht ihre Wirkung nicht: kein Trefferzeichen am Fadenkreuz („+“ als Label, `:1925`), kein eigener Schaden, obwohl er bei Niederlage die Platzierung bestimmt (Konzept Nr. 9, Punkte 2 und 3 offen; Punkt 1 ist erledigt).
  - Lange Textzeilen unten (`:1808-1833`), keine Musik, kein Countdown, das Ende ist eine Textzeile.
- **Behalten:** Rollenverteilung, Werte und Abklingzeiten, eigene Flugzeug- und Panzerkosmetik, client-autoritatives Fahren mit Prüfung am Server, Häuser als Deckung, Lebensbalken mit Nachlauf.
- **Vorschlag:**
  1. Stadt in eigener Datei `kaiju_stadt.gd` mit 4 Haustypen (Altbau mit Giebel, Laden mit Markise, Bürohaus, Hochhaus mit Reklame), dazu Autos, Ampeln, Bäume, Laternen als MultiMesh. Schaden in 3 Stufen: Risse und dunkle Fenster (66 %), Loch und Feuer (33 %), Einsturz in 3 gestaffelten Stockwerken mit Staubfront durch die Straße. Menschlein (MultiMesh, 60) laufen vom Monster weg, werden nie getroffen (verschwinden in Türen).
  2. Zwei Lagen zusätzlich aus der Saat: „Abend“ (beleuchtete Fenster, der Strahl leuchtet die Straßen aus) und „Hafen“ (südliche Blockreihe durch Kai, Kräne und Container ersetzt, gleiche Kästen und Lebenspunkte wie Häuser, damit `build_city` und Bots gleich rechnen).
  3. Angriffe lesbar: Strahl lädt 0,7 s (Rückenstacheln glühen von unten nach oben, Ton `laser_laden`), dann erst rechnet der Server; Stampfen zeigt 0,35 s einen Bodenring. Dafür Strahl-Abklingzeit 12 → 11 s. Monster-Schritte lassen die Kamera der Nahen wippen, ab 30 % Leben hinkt und dampft es.
  4. HUD (`kaiju_hud.gd`, PartyTheme): oben Duellleiste, links Monsterkopf mit Leben, rechts Skyline, deren Häuser nacheinander erlöschen (Stadtziel). Fähigkeiten als 3 runde Karten mit Abkling-Uhr und Taste; Armee: Einheitskarte mit Leben, Nachladen, Treibstoff. Eigenes Trefferkreuz (rot, Ton) und „Dein Schaden 420 · Platz 2“; rechts Armeeliste mit Symbol je Einheit und Rückkehr-Uhr.
  5. `GameHelp`: Rolle groß („Du bist das MONSTER“ / „Armee: Haltet es auf!“), Marker mit Randpfeil auf freie Fahrzeuge in den ersten 20 s.
  6. Dramaturgie: bei 40 % Stadt Sirene und „Noch 10 %!“, letzte 10 s Ticken; Finale 4 s: Monster fällt der Länge nach mit Staubwolke und Jubel der Armee, oder brüllt auf dem höchsten Trümmerhaufen, während die Lichter ausgehen.
  7. Bots: Armee weicht seitlich aus, sobald der Strahl lädt (Reaktion nach `BotLevel`); Monster-Bot nimmt die Straße mit der dichtesten Häuserreihe.
- **Aufwand:** L (zwei Aufträge: HUD, Rückmeldung, Ladezeit, Fehler; danach Stadt, Lagen, Finale).
- **Risiko:** hoch: Der 716-Zeilen-Test prüft Angriffe sofort (`_server_attack`, 13 Stellen), Häuser (`_srv_hp`, 21) und Einsteigen (`_server_interact`, 14); die Ladezeit bricht die Strahl-Prüfungen, neue Haustypen die Stadt-Prüfungen. Netztest `kaiju_alarm_lauf.sh` vergleicht Zähler. Leistung bei vielen Bränden (Partikel-Vorrat wie `_dust`).
- **Nutzen:** 5
- **Fehler:**
  - `kaiju_alarm.gd:232-243`: Verlässt das Monster (oder der einzige Soldat) das Spiel im Ladescreen oder Countdown, ruft `_end` schon `finish()` auf. Das Framework übergeht das, weil noch nicht PLAYING ist (`core/game_manager.gd:881-883`), das Minispiel gilt aber als beendet (`_game_over`, `_finished`). Folge: Die Runde steht 240 s still, bis das Framework abbricht, und niemand bekommt Punkte.
  - `kaiju_alarm.gd:463-501` mit `:455-458`: Ein- und Aussteigen hat keine Sperre, jeder Wechsel gibt 2 s Unverwundbarkeit und volle Lebenspunkte (Panzer 80). Wer im Panzer immer wieder {interact} drückt, ist dauerhaft unverwundbar und repariert sich kostenlos. Abhilfe: Lebenspunkte am Panzer merken, 1,5 s Sperre, Schutz nur beim Einsteigen und bei der Rückkehr.

#### Rocket Mongos (`rocket_mongos`)
- **Stand:** Raketenauto-Fußball, zwei Teams, 180 s plus 60 s Golden Goal, Arena wächst mit der Spielerzahl, 12 Boostfelder, Mutation „Flummi“. Netz mit Ballvorhersage und Rempler-Physik ist ausgereift, Physik eigenständig. Eine Arena-Optik, leere Tribünen, HUD Text plus Boost-Uhr. Bots mit Rollen (Angriff, Hilfe, Abwehr) ohne Stärke. 1983 Zeilen.
- **Schwächen:**
  - Kulisse tot: Tribünen ohne Publikum (`arena.gd:258-259`), kein Wechsel von Licht oder Ort, keine Musik; kein Jubel beim Fast-Tor.
  - Das Spiel lobt nur Tore: keine Paraden, Vorlagen, Schüsse; das Ende ist „Team Orange gewinnt!“ über stehendem Bild (`rocket_mongos.gd:840-847`).
  - Ist der Ball außer Sicht (Ballkamera aus, Rückblick), fehlt jeder Hinweis; der Schattenfleck ist klein, hohe Bälle sind schwer zu lesen.
  - Eigenes Team wird nicht genannt (Konzept offen): Der erste Anstoß hat keine Meldung (`:745`).
- **Behalten:** Fahr-, Ball- und Rammphysik, Netzmodell, Torgröße, Unterzahl-Regel, Tor-Explosion, Boost-Uhr, Flummi.
- **Vorschlag:**
  1. `stadion.gd` als Kulisse, die auf das Spiel reagiert: 300 bis 400 Blockfiguren als MultiMesh, je Hälfte in Teamfarbe, hüpfen über den Shader (Stimmung 0..1 nach Ballnähe zum Tor); La-Ola nach Toren; Videowürfel über der Mitte mit Stand, Zeit und Torschütze; Banner; Flutlichtkegel schwenken beim Tor.
  2. Drei Orte aus `round_seed`, gleiche Maße und Kollision: „Stadion“ (Tag), „Neonhafen“ (Nacht, leuchtende Banden, Containertürme), „Schneekuppel“ (Schneerand, Atemwolken, Rasen bleibt gleich griffig).
  3. HUD gezeichnet: Anzeigetafel mit Teamwappen, großen Zahlen (hüpft bei Tor), Zeit wird in den letzten 30 s rot mit Ticken; Randpfeil mit Entfernung zum Ball; Landering unter dem Ball (Vorhersage aus `BallPhysics.advance`, höchstens 1,5 s); Boostfelder mit Nachlade-Ring.
  4. Statistik am Server: Schuss (Ballrichtung aufs Tor innerhalb 2 s), Parade (Abwehr eines solchen Balls), Vorlage (vorletzter Berührer im selben Team, höchstens 6 s). Kurze Karte „PARADE! Lena“ mit Ton. Nur Anzeige und Endtafel, keine Änderung der Wertung.
  5. Tor: 2,5-s-Wiederholung aus dem Ballpuffer (letzte 3 s Positionen aller, auf jedem Rechner lokal) in der bestehenden Pause (3,5 → 4 s), Kamera hinter dem Tor. Finale: Siegerteam in Reihe vor der eigenen Kurve mit Konfetti, Karte „Spieler des Spiels“.
  6. `GameHelp.intro`: „Du bist Team ORANGE, schieß ins BLAUE Tor“. Bots mit `BotLevel`: Zielfehler und Reaktionszeit, ein fester Torwart ab 4 je Team.
- **Aufwand:** L (Kulisse, HUD, Statistik 3 h; Wiederholung und Orte 1,5 h; die Wiederholung ist abtrennbar).
- **Risiko:** mittel. `tools/rocket_mongos_test` (616 Zeilen: `_split`, `_phase`, `_time_left`, `_scores`, `_after_goal` über `GOAL_PAUSE`, Bot-Partien) und `rocket_mongos_lauf.sh`; `net_sync_test`. Physik nicht anfassen. Leistung des Publikums: ein MultiMesh, kein Skript je Figur.
- **Nutzen:** 4
- **Fehler:**
  - `rocket_mongos.gd:204-212`: In `Phase.WAIT` kehrt `on_player_left` sofort zurück, später prüft niemand mehr. Geht bei 1 gegen 1 einer im Ladescreen oder Countdown, spielt der andere allein, bei 0:0 volle 4 Minuten samt Verlängerung.

#### Kartrennen (`kartrennen`)
- **Stand:** 3 Runden Go-Kart mit Drift-Boost, Windschatten, Boostfeldern, Remplern und Aufholbonus, 210 s Grenze, danach 30 s bis das Ziel schließt. Drei flache Strecken (Wiese, Wüste, Schnee), Mutation „Verdreht“, Rekorde je Strecke, viele Auto-Skins. HUD Text, Rangliste, Minikarte. Bots folgen der Mittellinie. 2079 Zeilen.
- **Schwächen:**
  - Strecken sind flache Bänder auf einer Ebene (`track.gd:2`, `build` ab `:201`): keine Höhe, keine Brücken, keine Tribünen; Bäume sind Würfel auf Stielen (`:321`). Nach drei Rennen kennt man alles.
  - Start ohne Reiz: „Los!“, keine Ampel, kein Frühstart/Turbo (`kartrennen.gd:262-265`).
  - Unterwegs passiert neben Drift und Rempler wenig; keine Abkürzung, kein Risiko abseits der Ideallinie.
  - Bots driften nie (`:321`), kennen keine Boostfelder, kein `BotLevel`, fahren immer dieselbe Linie.
  - Im Ziel blickt man bis zu 30 s auf das eigene stehende Kart (`:885-917`). Im Team-Modus haben Karts, Rangliste und Minikarte Spielerfarben (`:201`, `:972`, `:1076`), das Team steht nur in der Farbe des Namensschilds.
- **Behalten:** Fahrgefühl mit allen Drift-Werten, Aufholbonus, Rempler, Sicherheitsnetz, Rundenmessung, die drei Grundrisse (Rekorde!), Kosmetik, Hupe.
- **Vorschlag:**
  1. Kulisse aus `track.gd` nach `strecken_kulisse.gd` ziehen und je Strecke 4 bis 5 echte Orte an die Bahn setzen: Wiesenring mit Tribüne, Windmühle, Heißluftballons und Kühen; Wüstencanyon mit Felsentor über der Bahn, Tankstelle, Güterzug am Horizont, Staubteufeln; Schneepass mit Holzbrücke-Optik, Seilbahn, Skihütte, Schneefall. Boden mit sanftem Relief außerhalb der Begrenzung (Fahrbahn bleibt y = 0). Zuschauer als MultiMesh, die bei Vorbeifahrt springen.
  2. Vierte Strecke „Nachthafen“ (ca. 800 m, 20 Kontrollpunkte): nasse Straße, Laternen, Neonpfeile vor Kehren, Containerschluchten, leuchtender Kran. Abstand der Streckenteile wie bisher mindestens 31 m.
  3. Startampel mit 3 Lichtern (letzte 1,5 s sperrt das Spiel, Ton `lampe_tick`, dann „Los!“): Wer {move_forward.1} in den letzten 0,35 s vor Grün drückt, startet mit 1,0 s Boost; wer durchgehend hält, bekommt nichts, aber keine Strafe.
  4. HUD gezeichnet (`kart_hud.gd`): Platz groß mit Hüpfer beim Überholen, Runde als 3 Flaggen, Tacho-Bogen mit Boost, Driftbalken mit den zwei Stufen (gelb/blau), Windschatten-Ladung, Abstand vor/hinter mir in Sekunden; Rangliste mit Gesichtern und gleitenden Zeilen; Minikarte in Glas. Reifenspuren und mehr Rauch beim Drift.
  5. Im Ziel: Zuschauer-Kamera auf den nächsten offenen Zweikampf, {spectate_next}/{spectate_prev} wechselt, eigenes Kart fährt automatisch weiter und blockiert nicht; Ende: Podest mit den ersten drei Karts. Team: farbiger Unterboden-Ring und Fähnchen in Teamfarbe, Teampunkte live in der Rangliste.
  6. Bots: eigene Linie je Bot (innen anfahren, Versatz wechselt je Kurve), driften in Kurven über 45°, steuern Boostfelder an, Tempo und Fehler nach `BotLevel`.
- **Aufwand:** L (zwei Aufträge: HUD, Start, Ziel, Team, Bots, Fehler; dann Kulissen und vierte Strecke).
- **Risiko:** mittel: `tools/kart_test` (Drift-Werte, Bestenliste, `_progress`, `_lap_record`), `kart_strecken_test` (Name, Abstand, 12 Startplätze, Bot-Runden, Szene unverändert), `kart_abgleich_test`, `boost_richtung_test`, `highscore_lauf.sh`. Ein Startboost ändert Rundenzeit 1 und Gesamtrekord; Rekorde bleiben gültig, werden aber leichter schlagbar. `rocket_mongos` benutzt `kart.gd`.
- **Nutzen:** 5
- **Fehler:**
  - `kartrennen.gd:842-850`: `_on_player_left` löscht `_progress`, nicht aber `_sv_progress`/`_sv_lap`. `_server_tick` (`:641-644`) trägt den Ausgeschiedenen sofort wieder ein und schickt ihn an alle. Geht der Führende, bekommen alle anderen, auch der neue Führende, bis zu 15 % Aufholbonus gegen einen Geist (`:470-476`), bis sie seinen Stand überholt haben, und `_sv_mark_comeback` (`:652-660`) streicht ihnen dafür Rekord und Rundenwertung.

#### Seifenkistenrennen (`seifenkiste`)
- **Stand:** Bergab ohne Motor: anschieben, lenken, ducken, bremsen, Schanzen, Hindernisse, Boost-Pfeile; ein Lauf von ca. 80 s, Grenze 180 s. Vier Strecken mit eigenem Thema, Gelände seit f75e38290 dicht, dazu Schneefall und Themenhimmel. HUD Text, Höhenprofil, Schubbalken. Bots weichen Hindernissen aus und ducken. 2059 Zeilen.
- **Schwächen (über das Gelände hinaus):**
  - Alle Kisten sind dieselbe Bretterkiste (`soapbox.gd:18-60`), der Fahrer sitzt starr: Ducken ist nur Text („geduckt“, `seifenkiste.gd:769`), kein Anlehnen, kein Anschieben zu Fuß; man drückt eine Taste und schaut zu.
  - Kisten berühren sich nur als Bremse: jedes Bild 2 % Tempo weg, solange sie sich berühren (`:361-369`), bei 60 Bildern/s rund 70 % je Sekunde. Kein Rempler, obwohl `ram_physics.gd` da ist.
  - In der Luft kann man nichts tun, jede Schanze ist gleich (`KICK_HEIGHT` 1,5, volle Breite).
  - Im Ziel bis zu 20 s Leerlauf, Restzeit unbekannt („Ziel schließt bald“, `:764`), kein Zieljubel; Team wie beim Kart nur im Namensschild.
- **Behalten:** Fahrphysik und Zeiten (Rekorde), vier Strecken, Hindernismuster, Ducken als Abwägung, Höhenprofil, Bot-Spurwahl, Klemmen an der Bande.
- **Vorschlag:**
  1. Sechs Kisten-Bauformen aus Code, fest je Spieler aus ID und Saat (nur Optik, gleiche Maße): Badezuber, Kommode, Obstkiste, Sarg-Schlitten, Kanu, Gartenbank auf Rädern; Startnummer = Platz in der Spielerliste.
  2. Figur lebt: läuft in den 3 s Anschieben hinter der Kiste (Tempo der Beine nach `_push`), springt bei „Los!“ auf, duckt sich sichtbar (Oberkörper vor, Kopf zwischen den Knien), lehnt sich in Kurven, reißt in der Luft die Arme hoch, wird beim Aufprall durchgerüttelt; Holz splittert, Heu fliegt. Ducken/Luft über den vorhandenen Zustand senden: neuntes Feld „geduckt“ (`_is_valid_state` von 8 auf 9).
  3. Rempler mit `RamPhysics` wie im Kart (Server, Radius 0,9), dafür das 0,98 je Bild entfernen: Wer schneller auffährt, schiebt an oder drängt zur Seite.
  4. Schanzen-Trick: In der Luft {jump} im Fenster bis 0,25 s vor der Landung = saubere Landung, +2 m/s und Funken; zu spät = nichts. Kein Muss, wirkt auf Rekorde (siehe Risiko).
  5. HUD gezeichnet: Schubanzeige als Muskelbalken mit Taktmarken, Platz mit Hüpfer, Tacho, Höhenprofil im Glasrahmen mit Schanzen- und Boost-Zeichen, Restzeit „Ziel schließt in 14 s“ (Restzeit mit `_rpc_finished` mitschicken).
  6. Ziel: Strohhaufen zum Hineinfahren, Dorfkapelle-Kulisse mit Zuschauern (MultiMesh) je Thema, danach Zuschauer-Kamera auf den nächsten Zweikampf, Podest.
- **Aufwand:** M (ohne Punkt 4: 2,5 h; mit Trick und Balance bis 3 h).
- **Risiko:** mittel: `tools/seifenkiste_strecken_test` (Geometrie, Bot bis ins Ziel, wilde Fahrten, `_grid_spot`, Versatz fremder Kisten) und `net_sync_test`; neues Zustandsfeld im Netz. Rempler und Trick machen neue Bestzeiten möglich: Rekorde entweder behalten (sie werden schlagbar) oder den Trick weglassen.
- **Nutzen:** 4
- **Fehler:**
  - `seifenkiste.gd:776`: Hinweis „A/D lenken · W ducken · S bremsen“ ist fest verdrahtet statt `Keybinds.fill`; wer Tasten umbelegt hat, bekommt falsche genannt. Zudem steht auf allen Strecken „Strohballen“, auch im Schnee und in der Wüste.
  - `docs/minigames.md` („Seifenkistenrennen“, Fahren) nennt 35 % weniger Luftwiderstand beim Ducken, der Code rechnet mit Faktor 0,55, also 45 % (`seifenkiste.gd:27`).

#### Ritterturnier (`ritterturnier`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`417193f54`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** K.-o.-Lanzenstechen, nur solo: Zeiger pendelt über das Schild, eine Taste, bis zu 3 Ritte plus Stechen, Probe-Ritt für Neulinge, Hilfen vollständig (GameHelp). Ein Turnierplatz, Musik „Turnier“, Bots nach `BotLevel`. Zuschauer sitzen als Figuren auf der Tribüne. 1236 Zeilen, `ritterturnier.gd` 1092 (Kulisse, HUD, Regeln in einem).
- **Schwächen:**
  - Wer nicht reitet, tut nichts: bei 12 Spielern 11 Duelle zu je ca. 10 bis 25 s, das sind 2 bis 5 Minuten aus einer starren Kamera (`ritterturnier.gd:772-777`).
  - Der Treffer ist schwach inszeniert: keine Zeitlupe, keine Nahaufnahme, der Abgeworfene kippt in 0,6 s zur Seite (`:667-680`); kein Hufgetrappel, kein Publikum außer den Mitspielern.
  - HUD: vier Textlabels und farbige Rechtecke (`:979-1030`), der „Turnierbaum“ ist eine Textliste (`:355-362`), nicht die Runden davor.
  - Eine Entscheidung je Ritt, immer dieselbe Bewegung; nach zwei Duellen ist alles gesehen.
- **Behalten:** eine Taste, Zeigerregel, Zonen, Punkte, Abwurf bei Volltreffer, Probe-Ritt, Zeitprüfung am Server, Freilos-Regel.
- **Vorschlag:**
  1. `turnierplatz.gd` als Kulisse, die mitfiebert: volle Holztribünen beidseits (300 Blockfiguren als MultiMesh mit Fähnchen in den Farben der beiden Ritter), Herold, wehende Banner, Königsloge; Stimmung steigt beim Anritt. Tageszeit nach Turnierrunde: Morgen, Mittag, das Finale bei Fackelschein und Abendrot.
  2. Zuschauer wetten mit: Vor jedem Duell wählen alle nicht Beteiligten in der Ansage (Ansage auf 4 s) mit {move_left}/{move_right} einen Ritter. Richtige Tipps zählen nur als Zweitwertung, um Spieler zu trennen, die in derselben Turnierrunde ausschieden (heute teilen sie den Platz). Anzeige: Münzen über der Figur, „7 : 4 Tipps“.
  3. Treffer-Regie: ab 0,35 s vor der Mitte Kamera seitlich an der Planke, beim Aufprall 0,5 s Zeitlupe nur in der Darstellung (`_now` für Pferde/Figuren lokal verlangsamt, Serverzeit läuft weiter, die Bremsphase holt auf), Splitter, Schild fliegt weg, Helm kullert; Abgeworfener fliegt im Bogen mit Überschlag in Heu. Danach 1 s Schildanzeige: beide Treffpunkte auf dem Schild.
  4. HUD gezeichnet: das Schild des Gegners groß unten in der Mitte, der Zeiger als Lanzenspitze darüber (Zonen als Ringe-Bänder, gleiche Breiten wie `Rules`), Stand als Rosen je Ritter, echter Turnierbaum mit Gesichtern links, eingeklappt während des Ritts.
  5. Töne: Hufe im Takt der Strecke, Fanfare zur Ansage, Raunen, Aufprall in 3 Stärken (vorhandene Töne, neue mit `tools/sounds_erzeugen.py`).
  6. Finale: Sieger auf dem Pferd, Runde vor der Tribüne, Lorbeerkranz, Konfetti. Bots tippen zufällig, Stärkere öfter auf den besseren Ritter.
  7. Ab 9 Spielern laufen in Runde 1 zwei Bahnen gleichzeitig: weglassen, solange Punkt 2 reicht (zu großer Eingriff in Server und Test).
- **Aufwand:** L (ohne Wetten M).
- **Risiko:** mittel: `tools/ritterturnier_test` (395 Zeilen: `_locks`, `_state`, `_timer`, `_sub_label`, `_meter`, `_horses`, ganzes Turnier) bricht bei Umbau von HUD und Ansagezeit; `freilos_test` und `ritterturnier_lauf.sh` (Log-Zeilen „Ritterturnier: Ritt …“ gleich halten). Wetten: neue Eingabe über das Netz und Wertung. Zeitgrenze 420 s: bei 12 Spielern vorher nachrechnen, längere Ansage kostet 11-mal.
- **Nutzen:** 4
- **Fehler:**
  - `ritterturnier.gd:308-323` mit `:567` und `:588`: Beim entscheidenden Ritt ruft der Server `_on_impact` und direkt danach `_end_duel` auf; „X gewinnt!“ überschreibt die Zeile „Treffer (2)“ im selben Bild. Wer was getroffen hat, sieht man in jedem letzten Ritt nie (die Wartezeit `PASS_RESULT_TIME` ist dafür schon eingerechnet, `:330`).
  - `ritterturnier.gd:241-249`: Die Meldung „… hat ein Freilos.“ wird im selben Aufruf durch `_start_pass` überschrieben (`:471-478`), sie ist nie zu lesen (nur in der Liste links).
  - Verdacht: Bei 12 Spielern und fast nur vollen Stechen dauert das Turnier rechnerisch bis ca. 450 s, `max_duration` ist 420 s; dann bricht das Framework ohne Turniersieger ab. In der Praxis unwahrscheinlich, weil Volltreffer früh entscheiden.

### Gruppe: Wissen, Tippen, Bühne, Karten

#### Wissensabfrage (`wissensabfrage`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`ae4dfd5fc`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Quiz im Sesselkreis: Auswahlfragen (15 s) und jede dritte Frage als Schätzfrage (20 s), 6 s Auflösung. Solo 3 Leben und höchstens 15 Fragen, im Team 8 Fragen. Dauert höchstens knapp 6 min (`max_duration` 480 s). 412 Fragen (294 Auswahl, 118 Schätzen). Kulisse: Teppich, Podest mit „?“, einfarbiger Hintergrund, starre Kamera. Töne: frage/antwort/einloggen/richtig/falsch/versinken, keine Musik. Bots kennen die Lösung nach Stärke. 1126 Zeilen.
- **Schwächen:**
  - Kein Studio: Die ganze Kulisse besteht aus vier Grundkörpern in der `.tscn` und reagiert nur mit „?“ → „!“ (`wissensabfrage.gd:362`, `:421`).
  - Die Kamera wird einmal gesetzt (`:554`) und bewegt sich nie, auch nicht beim Ausscheiden, bei der letzten Frage oder für den Sieger.
  - Schätzfragen, der witzigste Teil, enden in einer Textliste (`quiz_hud.gd:show_reveal`). Der Regler springt auf die Lösung, die eigene Schätzung ist dort nicht mehr zu sehen.
  - Eigene Farb- und Kastenstile statt PartyTheme (`quiz_hud.gd:_box`, `_style_choice`).
  - Die vier Antworten verdecken unten die eigene Figur (siehe Modusbild).
- **Behalten:** Fragenformat, Leben-Regel („alle falsch = keiner verliert“), Schätzfragen, Sesselkreis mit versinkendem Sessel, Teamwertung nach Durchschnitt.
- **Vorschlag:**
  - Neue Datei `quiz_studio.gd`: runde Showbühne mit leuchtendem Bodenring (12 Segmente als Zeituhr, laufen leer, letzte 5 s rot), LED-Rückwand, 4 Scheinwerferkegel, dunkles Publikum. `set_mood(frage/spannung/richtig/falsch)`. Das Podest zeigt je Kategorie ein einfaches Symbol aus Grundkörpern (Globus, Blatt, Rakete, Ball, Note, Buch, sonst „?“).
  - Auflösung in zwei Schritten innerhalb der 6 s: 1 s Trommelwirbel mit abgedunkeltem Licht, dann Lösung. Falsche Sessel kippeln, bei Herzverlust platzt ein Herz über dem Kopf. Beim Ausscheiden 1,2 s Kamerafahrt auf den versinkenden Sessel.
  - Schätzfrage: gezeichneter Zahlenstrahl über die volle Breite. Die Köpfe aller Spieler (Farbkreis mit Namen) fallen nacheinander auf ihren Wert, der Zeiger fährt zur Lösung, der Weiteste blinkt rot, der Nächste bekommt „Punktlandung“.
  - HUD gezeichnet im PartyTheme: Fragekarte, vier Antwortkarten mit Buchstabenmedaillon, nach der Auflösung Spielerfarben-Chips auf der gewählten Karte statt Namenstext. Karten 60 px tiefer, Kamera etwas höher.
  - Ab 2 Verbliebenen: Banner „DUELL“, die beiden Sessel fahren zur Mitte. Siegerbild 3,5 s, danach erst `finish()`.
  - Bots unverändert.
- **Aufwand:** M
- **Risiko:** niedrig. Regeln und Netz bleiben, nur das Ende wird um 3,5 s verzögert. Einen eigenen Szenentest gibt es nicht: `tools/fragen_pruefen.py` prüft nur die Fragen, dazu `tools/zwoelf_test.gd`. Ein kleiner Szenentest sollte mit entstehen.
- **Nutzen:** 4
- **Fehler:**
  - `wissensabfrage.gd:309-311`: `_finish_game()` zeigt „X gewinnt!“ samt Jubel und ruft im selben Moment `finish()`. Der Server geht sofort auf ROUND_RESULTS, die Ergebnistafel liegt darüber; Siegertext und Jubel sieht man praktisch nie.
  - `wissensabfrage.gd:561`: `_set_lamp` schaltet `emission_enabled` zur Laufzeit um (gegen AGENTS.md). Folge gering, weil `core/shader_warmup.gd` diese Variante vorwärmt.

#### Kritzel-Raten (`kritzel_raten`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`773a6c3f3`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Einer zeichnet, die anderen tippen im Chat. 80 s je Durchgang plus 5 s Auflösung, höchstens 5 Durchgänge, 324 Wörter. Werkzeuge: 12 Farben, 4 Stiftgrößen, Radierer, Löschen. Eine Wand mit Holzboden, Figuren als Reihe unter der Leinwand. Stiftgeräusch folgt den Strichen, dazu ein Ton fürs Erraten. Bots kritzeln Schleifen und raten passende Wörter. 878 Zeilen in einer einzigen Datei.
- **Schwächen:**
  - Alles steckt in `kritzel_raten.gd` (Regeln, Netz, Raum, HUD, Maler), der Aufbau des HUD allein `:615-771`.
  - Der Zeichner bekommt ein zugelostes Wort ohne Wahl (`:217-218`); wer es nicht zeichnen kann, verliert 80 s für alle.
  - Werkzeuge sind nackte Standardknöpfe, kein Rückgängig, kein Füllen (`:645-701`).
  - Falsche Tipps landen nur im Chat; kein „knapp daneben“ (`:260-264`).
  - Kein Abschluss: Nach dem letzten Durchgang ist sofort Schluss (`:279-284`), die Bilder sind weg.
- **Behalten:** Die festgelegten Regeln (der Erste, der es errät, beendet den Durchgang; +3/+1; nur 2er-Teams; keiner zeichnet doppelt; Unterstriche mit Aufdecken), zuverlässige Striche in Reihenfolge, Stiftgeräusch, das weiter bereite Ratefeld.
- **Vorschlag:**
  - Aufteilen: `kritzel_rules.gd` (Wörter, Maske, Vergleich, Punkte), `kritzel_leinwand.gd` (Maler, Rückgängig), `kritzel_hud.gd`, `kritzel_atelier.gd`.
  - Wortwahl: Der Zeichner sieht 6 s lang 3 Wortkarten, danach wählt der Server. Solange sehen die Rater „Nora sucht sich ein Wort aus …“.
  - Zeichenzeit auf 60 s, Wahl 6 s, Auflösung 5 s: 5 × 71 s = 355 s; dazu die Galerie. `max_duration` auf 400 s.
  - Werkzeugleiste als gezeichnete Farbpalette mit Tuben und Pinseln, Stiftvorschau am Mauszeiger, dazu **Rückgängig** (kein Füllwerkzeug: Flutfüllung liefe auf jedem Rechner leicht anders). Dafür merkt sich jeder Rechner die Striche des Durchgangs mit Nummer und zeichnet die Leinwand ohne den letzten neu.
  - Atelier: Leinwand auf einer Staffelei, Farbkleckse, Fenster mit Licht, Regal mit Farbdosen. Der Zeichner steht an der Staffelei mit Pinsel in der gewählten Farbe, der Arm folgt den Strichen. Falsche Tipps steigen als Sprechblase über dem Rater auf.
  - „Knapp!“ nur für den Rater selbst, wenn genau ein Buchstabe falsch ist (Levenshtein 1, ab 4 Buchstaben).
  - Finale: 8 s Galerie, alle Bilder gerahmt an der Wand mit Name, Wort und wer es erriet; Sieger jubelt davor.
  - Bots: 25 einfache Strichvorlagen (Haus, Sonne, Baum, Fisch …) als Punktlisten statt Schleifen; ein Bot-Zeichner wählt bevorzugt ein Wort mit Vorlage.
- **Aufwand:** L
- **Risiko:** mittel. Netz (Rückgängig muss in derselben Reihenfolge wie Striche laufen), Leinwand mit `CLEAR_MODE_NEVER`. `tools/kritzel_chat_test.gd` greift auf `_input`, `_chat`, `_drawers`, `_turns_total`, `_next_turn()`, `_on_turn(...)`, `_end_turn()` zu (Zeilen 25-103): die Wortwahl als neue Phase bricht `:87-103`.
- **Nutzen:** 5
- **Fehler:**
  - `kritzel_raten/info.tres` `max_duration = 300` gegen `kritzel_raten.gd:19-21`: 5 Durchgänge × (80 + 5) s = 425 s, bei 4 Durchgängen 340 s. Wird wenig erraten, bricht das Framework mitten im 4. Durchgang ab (`game_manager.gd:192-196`). Folge: Ausgeloste Zeichner kommen nicht dran, die Runde gilt als abgebrochen.
  - `kritzel_raten.gd:806`: Das Stiftsymbol „✎“ neben dem Zeichner erscheint nie von selbst. `_update_scores()` läuft nur beim Aufbau, am Ende eines Durchgangs und beim Abgang eines Spielers, `_on_turn` (`:483`) ruft es nicht auf; dann ist `_phase` nicht DRAW.
  - `kritzel_raten.gd:261-262`: Ein Tipp, der das Wort enthält („Eiszapfen“ bei „Eis“, beide stehen in der Wortliste), wird stumm verschluckt. Das Feld ist schon geleert (`:770`), der Rater bekommt keine Rückmeldung.
  - Kommentar `:154` („bis zu 3 verschiedene Spieler“) widerspricht `MAX_TURNS = 5`.

#### Spelling Bee (`spelling_bee`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`a6c906994`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Reihum hört man ein Wort und tippt es fehlerfrei, sonst ist man raus. 5 bis 8 Runden, 6 Stufen, 2774 Wörter mit Sprachausgabe. Ab 9 Lebenden tippen Paare. Drei Mutationen (gleichzeitig, Schwäbisch, Zeichensalat). Bühne mit Vorhang aus Kästen, Mikrofon, Bänke, Schultafel als HUD. Fall durch den Boden, Jubel. Bots mit Fehlerquote. 1422 Zeilen.
- **Schwächen:**
  - Warten: Bei 8 Spielern ist man nur alle 8 Züge dran; Zuschauer haben nichts zu tun (`rules.gd:turn_groups`, `spelling_bee.gd:666` „Schau zu, was passiert …“).
  - Tasten während des Vorlesens und der 0,4 s danach werden verworfen (`:511-512`, `word_audio.gd` `PAUSE`). Wer sofort lostippt, verliert den Anfangsbuchstaben.
  - Kulisse ist nur Kästen, ohne Licht oder Publikum (`:871-904`), und reagiert auf nichts.
  - Tafel ist ein statischer Text; Buchstaben erscheinen ohne Bewegung (`:686-696`).
- **Behalten:** Vorlesen, Groß- und Kleinschreibung, Ablauf und Stufen, Schutz gegen Einfügen, alle drei Mutationen, Umlautknöpfe.
- **Vorschlag:**
  - `bienen_buehne.gd`: Schulaula. Samtvorhang (Shader aus Lampenfieber), Wabenmuster in Gold, Wimpelkette, Jurytisch mit Glocke, Publikum. Ein Spot wandert zum Spieler am Mikrofon; je Stufe wird das Licht dunkler und wärmer, auf der letzten Stufe Herzschlag-Ton.
  - Getipptes als Buchstabenkacheln in Waben auf der Tafel: jede Kachel ploppt mit Klick auf. Auflösung Kachel für Kachel (60 ms Abstand) grün bzw. rot, darunter das richtige Wort.
  - Eine Biene (Kugel, Streifen, Flügel) fliegt als Zeitanzeige über die Tafel zur Glocke; bei 0 klingelt es.
  - Mitraten für Wartende und Ausgeschiedene: Vor der Auflösung „schafft er’s?“ ja/nein per Klick. Bringt keine Punkte, nur eine Trefferserie über dem Kopf und eine Zeile am Ende („Beste Spürnase: Mika, 9 richtig“).
  - Tippen ab Ende des Clips puffern: Tasten in der Phase SHOW merken und beim Freigeben eintragen, bei gezeigten Wörtern (Schwäbisch, Zeichensalat) nicht.
  - Bots tippen wie bisher, dazu zufälliges Mitraten.
- **Aufwand:** M
- **Risiko:** mittel. `tools/spelling_bee_szene_test.gd` prüft Labels und Zeiten direkt: `:49-50` (Server nimmt nichts zu früh an), `:55-63` (`_replay`, `_voice`), `:103`, `:118` (`_hint_label`), `:133` (Text der Tafel). `_big_label` als Merker für „mit Bild“ steckt in vielen Funktionen. `tools/spelling_bee_test.gd` (Regeln) bleibt unberührt.
- **Nutzen:** 3
- **Fehler:** keine gefunden. Die fest verdrahteten Tasten (Enter, Leertaste, Rücktaste) sind bei Tippspielen so gewollt (`docs/framework.md`, „Tastenbelegung“).

#### Fast Typers (`fast_typers`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`63845e59a`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Alle tippen denselben Text (140-170 Zeichen, 108 Texte, dazu 30 schwäbische), die Figuren laufen auf einer Tartanbahn. Höchstens 150 s, nach dem Ersten noch 30 s, 4 s Ausklang. Riesentastatur hinter der Bahn drückt die eigenen Tasten mit. Eigene Rangliste rechts, Rekord in Anschlägen pro Minute. Bots tippen mit Vertippern. 924 Zeilen.
- **Schwächen:**
  - Kulisse ist Wiese, Bahn, Tor (`fast_typers.gd:564-584`): kein Stadion, kein Publikum, Himmel leer.
  - Beim Tippen schaut man nur unten auf den Text; das Rennen passiert ungesehen. Es gibt keine Rückmeldung im Textfeld, wer neben einem liegt.
  - Kein Tempo- oder Serienanreiz: Die eigene Geschwindigkeit steht erst am Ende da (`:421-423`).
  - Wer fertig ist, wartet bis zu 30 s ohne Beschäftigung (`:22`, `:479`).
- **Behalten:** Ein Text für alle, sofort rote Fehler mit Rücktaste, Prüfung auf dem Server (`referee.gd`, `typist.gd`), 30-s-Regel, Riesentastatur, Zwangspause gegen Skripte.
- **Vorschlag:**
  - `tipp_stadion.gd`: Stadion mit Tribünen (Publikum als MultiMesh wie in `klavier_hero/stage.gd`), Flutlicht, Anzeigetafel im Hintergrund mit Platz 1-3, Konfetti am Ziel. Publikum wird mit dem Fortschritt des Führenden lauter.
  - Textfeld: Unter dem Text kleine Farbmarken der Gegner an ihrer Textstelle (nur die 3 nächsten, aus dem vorhandenen `progress`). Eigenes Tempo live als Tacho rechts im Feld.
  - Serie: Ab 25 fehlerfreien Zeichen Funken an den Füßen und eine leise, mit der Serie steigende Tonleiter, ab 60 Feuerspur. Nur Optik, keine Wertung. Vertippen: Figur stolpert.
  - Zieleinlauf: Zeitlupenbild 1 s nur für Fertige, danach dürfen Fertige Emotes machen; die Kamera schwenkt für sie auf die Verfolger.
  - HUD auf PartyTheme, 12 Zeilen wie heute.
  - Keine neue Mutation nötig.
- **Aufwand:** M
- **Risiko:** niedrig. `tools/fast_typers_test.gd` liest `_text_label` (Farbcodes, `:177`, `:184`), `_note_label` (`:178`, `:236`, `:243`), `_status_label` (`:213`, `:271`) und `_keycaps` (`:295-297`); diese Namen und Texte beibehalten. Emotes während des Spiels: Tasten T und 1-8 kollidieren mit dem Tippen, also erst nach dem eigenen Ziel zulassen.
- **Nutzen:** 3
- **Fehler:** keine gefunden. Zeiten passen (150 + 30 + 4 s gegen `max_duration` 200 s).

#### Klavier-Hero (`klavier_hero`)
- **Stand:** Rhythmusspiel mit vier Tasten, alle spielen dasselbe Stück. 10 Stücke (1 leicht, 3 mittel, 6 schwer), 55 bis 153 s. Akkorde, gehaltene Noten, Serien bis ×4. Bühne mit Band, Scheinwerfern, Publikum. Uhr folgt der Tonausgabe, Server rechnet Punkte nach. Bots treffen 80 %. 1590 Zeilen.
- **Schwächen:**
  - Ein Treffer ist schwach zu sehen: nur ein Aufleuchten eines Kastens (`klavier_hero.gd:286`, `:694-699`), keine Funken, keine fliegende Punktzahl.
  - Noten sind einfache Kästen (`:705-723`); gehaltene Noten glühen beim Halten nicht.
  - Die Bühne ist für alle Stücke gleich und nicht im Takt: Licht und Publikum schwingen mit fester Geschwindigkeit (`stage.gd:42-49`).
  - HUD aus Einzellabels ohne PartyTheme, die Liste zeigt nur Zahlen (`:777-856`).
- **Behalten:** Stücke und ihr Timing, Trefferfenster, Uhr und Ton-Versatz, `judge.gd`, stumme Melodie bei Fehlern, Band aus Spielerfiguren, Zeilen „zu früh/zu spät“.
- **Vorschlag (nur Optik und HUD):**
  - Trefferlinie: je Spur ein Funkenstoß (Vorrat an fertigen Partikeln, `emitting=false` vor `add_child`), Lichtsäule bei „Perfekt“, Ring bei „Gut“. Gehaltene Noten: Schweif leuchtet und sprüht bis zum Loslassen. Noten mit abgerundeter Form und heller Oberkante.
  - Ab ×2/×3/×4 färbt sich die Notenbahn (blau, orange, gold) und ihr Rand pulsiert; Serienverlust: kurzes Flackern.
  - `stage.gd` im Takt: aus den Notenzeiten je 0,5 s eine Notendichte berechnen; Scheinwerfer blitzen auf Akkorde, das Publikum hüpft bei dichten Stellen.
  - Drei Bühnenbilder nach Stück: Konzertsaal mit Kronleuchter (Elise, Bagatellen, Ode), Berghöhle mit glühenden Kristallen (Bergkönig), Gewitterbühne mit Blitzen (Fünfte, Neunte, Appassionata). Türkischer Marsch: Saal mit Fahnen.
  - HUD im PartyTheme: großer Punktezähler, Serienring mit Füllstand bis zum nächsten Faktor, rechts Rangliste mit wandernden Zeilen und Flamme bei ×4.
  - Schluss: Rangpodest auf der Bühne, eigene Bilanz (Perfekt/Gut/Verpasst) als Balken; die Ton-Versatz-Empfehlung bleibt.
  - Bots unverändert.
- **Aufwand:** M
- **Risiko:** niedrig bis mittel. `judge.gd`, Uhr und Meldungen nicht anfassen. Bildrate zählt hier besonders: Partikel vorrätig bauen, Leuchten nur über Werte. Tests: `tools/klavier_test.gd` (Wertung, Stücke), `tools/klavier_pruefen.py`, `tools/highscore_test.gd`.
- **Nutzen:** 3
- **Fehler:** keine gefunden. Die festen Tasten D F J K sind dokumentiert (`docs/framework.md`, „Tastenbelegung“).

#### Pointen-Battle (`pointen_battle`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`f5e300b8a`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Jeder schreibt zwei Pointen (70 s), dann Duelle mit Abstimmung (12 s) und Auflösung (5 s). Bis 6 Spieler zwei Runden, darüber eine; höchstens knapp 6 min. 72 Lückentexte, Mutation „Kurz und knapp“. Bühne mit Vorhang, zwei Mikrofone, zwei Spots. HUD ist ein Kasten im oberen Bilddrittel. Bots antworten zufällig. 1026 Zeilen.
- **Schwächen:**
  - Kein Vortrag: Beide Pointen stehen sofort als Knöpfe da (`pointen_battle.gd:352-365`), der Witz hat keine Pause und keine Pointe.
  - Figuren springen ohne Bewegung ans Mikrofon (`:522`), im Duell stehen alle nur in der Reihe.
  - Wer nicht abstimmt oder wessen Duell läuft, kann nicht reagieren; das Publikum fehlt.
  - Mit 3 Spielern gibt es je Duell nur eine Stimme, also immer „ABRÄUMER“ mit Bonus (`rules.gd:score_duel`).
  - Kein Abschluss: `_server_end` (`:279-286`) zeigt weder Sieger noch beste Pointe.
- **Behalten:** Ablauf im Ring (jeder schreibt zwei, trifft auf zwei Gegner), Anonymität bis zur Auflösung, Ersatzpointen ohne Punkte, jugendfreie Lückentexte, Punkte.
- **Vorschlag:**
  - Vortrag: Lückentext fährt als Leuchtschild ein (1,2 s), dann Pointe links Wort für Wort (Trommelwirbel, „Badum-tss“), 0,8 s später rechts. Zusammen 4 s vor den 12 s Abstimmung; Klick erst danach frei.
  - `comedy_club.gd`: Backsteinwand mit Neonschild „POINTEN-BATTLE“, runde Tische mit Lampen, dunkles Publikum, Vorhang aus dem Samt-Shader. Publikum lacht nach Stimmenverteilung (drei Lachstärken, per `tools/sounds_erzeugen.py`), bei Ersatzpointen Grillenzirpen.
  - Zwei maskierte Schattenfiguren am Mikrofon während der Abstimmung (verrät nichts); bei der Auflösung geht der Spot an, und der Autor läuft in 0,4 s ans Mikro. Verlierer: Tomate fliegt, Abräumer: Konfetti.
  - Stimmen als Chips in Spielerfarbe, die bei der Auflösung nacheinander auf die Karten fallen.
  - Abräumer-Bonus erst ab 2 Stimmen.
  - Finale 7 s: „Pointe des Abends“ (meiste Stimmen, anteilig) mit Lückentext und Autor, daneben die Top 3 auf dem Podest.
  - 60 weitere Lückentexte; nicht abgeschickter Text zählt bei Zeitablauf.
  - Bots: je Lückentext-Art 3-4 passende Antworten (Name, Grund „weil …“, Ding) statt einer Liste für alles.
- **Aufwand:** M
- **Risiko:** mittel. Zeit: 12 Spieler 70 + 12 × 21 + 7 = 329 s, 6 Spieler zwei Runden 2 × (70 + 6 × 21) + 7 = 399 s; `max_duration` von 420 auf 460 s. `tools/pointen_battle_test.gd` steuert über `_server_next()`, `_stage`, `hud._field`, `hud._status`, `hud._prompt` (`:153-211`); eine neue Vortragsphase bricht diese Schrittfolge. `rules.gd`-Tests für den Bonus anpassen.
- **Nutzen:** 5
- **Fehler:**
  - `pointen_battle.gd:210-216` und `:357`: Läuft die Zeit ab, wird Text im Eingabefeld, der noch nicht mit Enter abgeschickt ist, verworfen und durch eine Ersatzpointe ohne Punkte ersetzt. Eine fertige Pointe ohne Enter bringt 0 Punkte (Spelling Bee wertet in diesem Fall den Stand).
  - `pointen_battle.gd:150`: Runde 2 lost mit `players` statt `_active`. Wer in Runde 1 gegangen ist, bekommt weiter Duelle; sein Gegner tritt gegen eine Ersatzpointe an. Sind beide weg, laufen 17 s Duell ohne Autor.
  - `pointen_battle.gd:284-286`: `_on_done` und `finish()` im selben Moment, das Schlussbild („Schluss!“, Jubel) verschwindet sofort hinter der Ergebnistafel.

#### Mongo-Börse (`mongo_boerse`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`86fe0d0c0`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** 90 s, eine Aktie, ein Knopf (alles kaufen/alles verkaufen), farbige Gerüchte alle 4,5-6,5 s, die in 85 % stimmen. Großer Kursgraph, Gerüchteliste, eigenes Geld. Figuren als Händlerreihe hinter dem Tresen. Hilfen aus dem Verständlichkeits-Konzept sind umgesetzt (Startmeldung, Karte, Erklärung je Farbe, Handelsbestätigung). Rekord in Talern. Bots folgen den Gerüchten. 808 Zeilen.
- **Schwächen:**
  - Alle bekommen dasselbe Signal und tun dasselbe; es entscheidet fast nur die Reaktionszeit (`market.gd:make_rumor`).
  - Man sieht nicht, wie die anderen stehen: nur Jubeln oder Ducken (`mongo_boerse.gd:309-314`), kein Platz, kein Betrag. Dadurch kein Wettkampf.
  - Gerüchte unterscheiden sich nur durch Rot/Grün (`market.gd:37`), bei Rot-Grün-Schwäche unlesbar.
  - Kulisse fehlt: leerer Hintergrund und ein Tresen.
- **Behalten:** Ein Knopf, ein Graph, Farben statt Zahlen, all in, 90 s. Das ist Niklas' ausdrücklicher Wunsch; keine zweite Aktie, keine weiteren Knöpfe.
- **Vorschlag:**
  - `boersensaal.gd`: Saal mit großer LED-Wand (der Graph hängt als Tafel darin), Laufband mit Kurs, Säulen, Bulle und Bär aus Grundkörpern. Kurs steigt: grünes Licht, Bulle schnaubt; fällt er: rot, Bär brummt; Papierschnipsel bei Sprüngen über 15 %.
  - Vor jeder Figur ein Münzstapel, dessen Höhe das Vermögen zeigt; ein Schild „DRIN“/„DRAUSSEN“, damit man sieht, wer gerade investiert ist. Führender trägt eine Krone. Alles aus dem vorhandenen `books`.
  - HUD im PartyTheme: Graph mit Farbverlauf, Knopf mit Druckgefühl, Gerüchte als Karten mit Symbol ▲ / ▼ / ? zusätzlich zur Farbe, eigener Platz („3. von 8“) neben dem Geld.
  - Rückmeldung beim Verkauf: „+18 %“ groß, Kassenklang bzw. dumpfer Ton, Münzen fliegen zum Stapel.
  - Letzte 10 s „Schlussrallye“: Gerüchteabstand 2,5 s, Schwankung ×1,5, Glocke und schnellere Musik.
  - Schluss 4 s: Licht aus, Stapel werden verglichen, Sieger im Spot.
  - Bots unverändert.
- **Aufwand:** M
- **Risiko:** mittel (Balance der Schlussrallye). `tools/mongo_boerse_test.gd` prüft genau einen Knopf (`:149`), `hud.button`, `_history.size() == 2` (`:162`), Gerüchtewirkung über 900 Märkte und die Bildaufteilung mit 12 Spielern (`:203-215`). `tools/ladeclips_test.gd` nennt den Modus ebenfalls.
- **Nutzen:** 3
- **Fehler:**
  - `mongo_boerse.gd:201` und `:212-213`: Der Kurs kommt unzuverlässig (`unreliable_ordered`), der Client hängt je Paket einen Punkt an. Jedes verlorene Paket verkürzt den Graphen; bei 5 % Verlust endet er bei 95 % der Breite, und bei verspätetem Einstieg fehlt der Anfang ganz. Abhilfe: Platz aus `elapsed / TICK` bestimmen.
  - `mongo_boerse.gd:162-164`: „Handelsschluss! Dein Geld“, Gong und Jubel fallen mit `finish()` zusammen und verschwinden sofort hinter der Ergebnistafel.
  - `mongo_boerse.gd:101` mit `game_help.gd` `CARD_TIME = 12`: Wer den Modus zum ersten Mal spielt, hat bis zu 12 s der 90 s eine Karte über dem Bild, während der Handel (erstes Gerücht nach 2,5 s) schon läuft.

#### Mongo Date (`mongo_date`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`bc9695dcc`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Jeder hat gleichzeitig sein eigenes Date: 6 Fragen mit 4 Antworten (15 s), 6 s Reaktion, Begrüßung und Abschied; höchstens 138 s. 17 Figuren mit je 8 Fragen. Tische nebeneinander, Kamera fest über der Schulter. Figuren aus Grundkörpern, die hüpfen, nicken oder zusammensacken. Töne nur frage/richtig/falsch/gong. Bots klicken zufällig. 2576 Zeilen, davon 1548 Texte.
- **Schwächen:**
  - Jeder spielt für sich: Die besten Witze der anderen sieht niemand (`mongo_date.gd:357-395`), rechts wandern nur Zahlen.
  - Die nette Antwort ist fast immer die 3-Herzen-Antwort; viele Gleichstände, kein Stichentscheid (`:145`).
  - Die Figur bewegt nur den ganzen Körper (`date_figure.gd:57-82`): kein Mund, keine Augenbewegung, keine Stimme.
  - Alle 12 Tische sehen gleich aus (`mongo_date.gd:462-526`), egal ob Toaster oder Leuchtturm.
  - Text erscheint auf einmal statt getippt (`date_hud.gd:161-180`).
- **Behalten:** Texte und Ton (albern, jugendfrei), Herzen 3/2/1/0, eigenes Date je Spieler, Gleichtakt, Plan aus der Rundensaat.
- **Vorschlag:**
  - Gemeinsamer Höhepunkt: Nach Frage 3 und 6 je 6 s „Blick zum Nachbartisch“. Alle sehen dasselbe Date: Frage, gewählte Antwort und Reaktion mit den wenigsten Herzen der letzten drei Fragen („Autsch des Abends“). Der Server wählt aus, die Kamera fährt an den Tisch.
  - Figuren: Augen folgen der Maus bzw. blinzeln, Mund (Kasten/Kugel) bewegt sich beim Sprechen, Herzchen-, Schweiß- und Wutsymbole über dem Kopf. Brabbelstimme je Figur: kurze Töne pro Silbe, Tonhöhe je Figur in `dates.gd` (`"voice": 0.6-1.6`).
  - Text tippt mit 45 Zeichen/s, ein Klick zeigt alles.
  - 5 Kulissen nach Figur: Küche (Toasti, Dr. Ananas), Dachterrasse bei Nacht (Mondi, Gurrlinde), Garten (Gerlinde, Sir Schnecko), Hafen (Leopold), sonst das heutige Restaurant. Feld `"place"` in `dates.gd`, gebaut in neuer Datei `date_orte.gd`; nur der eigene und die am Nachbartisch gezeigten Tische voll ausbauen.
  - Herz-Thermometer neben der Figur statt der Zahl; steigt mit Glockenton, bei 14 (Schwelle des besten Schlusssatzes) glüht es.
  - Stichentscheid: gleiche Herzen → mehr 3-Herzen-Antworten, sonst weiter geteilter Platz.
  - HUD im PartyTheme-Rosa, Rangliste mit Porträtfarbe statt Textblock.
  - Bots wählen nach Stärke: mittel in 45 % die beste Antwort (`BotLevel.hits`).
- **Aufwand:** L
- **Risiko:** mittel. `tools/mongo_date_test.gd` zählt die Schritte über `_server_next_step()` (`:134-174`), prüft `_hearts`, `_hud._scores.text` mit „(weg)“ (`:219`), die Kameraposition (`:237`) und die Höhe des Textfelds (`:249-274`). Die Nachbartisch-Phase ändert die Schrittfolge; Dauer steigt auf rund 150 s, `max_duration` 200 s reicht. `DateBook.validate` um die neuen Felder erweitern.
- **Nutzen:** 4
- **Fehler:** keine im Ablauf gefunden. Zur Klärung durch Niklas (kein Programmfehler): „Agnes Tachyon“ (`dates.gd:982`) trägt Namen und Merkmale einer Figur aus einem bestehenden Spiel.

#### Stichfest (`stichfest`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`8e233967b`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Stichkartenspiel mit Ansage an einem Tisch auf dem Schiffsdeck. Drei Runden (2/4/6, 2/3/4 oder 1/2/3 Karten), Ansage 12 s, 15 s je Karte. 74 Karten mit 8 Arten von Sonderkarten. Hilfen aus dem Verständlichkeits-Konzept sind umgesetzt (Legende, Wertung, Töne, Tooltips, Leuchten der gewinnenden Karte). Bots spielen brauchbar. 1455 Zeilen.
- **Schwächen:**
  - Karten sind einfarbige Rechtecke mit Kürzeln wie „MJ“, „TK“, „Kr“ (`stichfest.gd:929-998`); auf dem Tisch nur Text auf einem Kasten (`:690-703`).
  - Keine Bewegung: Karten erscheinen auf dem Tisch und verschwinden wieder (`:679-709`). Kein Austeilen, kein Einsammeln des Stichs.
  - Sonderkarten haben keinen Auftritt; Kraken, Wal und Totenkopf-König klingen und wirken wie eine 7.
  - Wichtiges steht als Fließtext oben links (`_last_result`, `:269`, `:371`), bei 12 Spielern mehrere Zeilen.
  - Lange Wartezeit mit vielen Spielern: bei 12 bis zu 11 fremde Züge je Karte.
- **Behalten:** Alle Regeln, Karten, Punkte und Zeiten je Zug, Bedienhilfen, geheime Ansagen, Nicos Urheberhinweis. Keine neue Karte.
- **Vorschlag (nur Darstellung):**
  - `karten_bild.gd`: gezeichnete Karten als `Control._draw`, in ein SubViewport gerendert und auch als Textur auf dem Tisch benutzt. Zahlenkarten mit Farbsymbol (gelb Münze, violett Edelstein, grün Palme, schwarz Totenkopfflagge) und großer Zahl in beiden Ecken. Neun Bilder für Pirat, Meerjungfrau, Totenkopf-König, Wal, Kraken, Fahne, Meuterei, Papagei und Rückseite. Farbsymbole helfen auch bei Farbschwäche.
  - Bewegung: Austeilen vom Stapel (0,08 s je Karte), gespielte Karte fliegt in 0,3 s vom Platz auf den Tisch, gewonnener Stich rutscht zum Gewinner und bleibt dort als kleiner Stapel liegen. Ansage liegt als Holzmünzen vor jedem Platz; gefüllte Münze = gewonnener Stich.
  - Auftritte (je 1 s, innerhalb von `TRICK_PAUSE` 1,8 s bzw. ohne Sperre für den Nächsten): Kraken-Arme über der Reling, Walfontäne, Totenkopf-König mit Donner, Meuterei dreht den Tischrand, Papagei krächzt die kopierte Karte.
  - `schiffsdeck.gd`: Segel, Steuerrad, Fässer, Laternen, Möwen, leichtes Schaukeln der Kulisse (nicht der Kamera). Runde 1 Tag, 2 Abendrot, 3 Nacht mit Laternen.
  - HUD im PartyTheme: Rangliste mit Stich-Münzen statt „(2/3)“, Ansage-Knöpfe als Münzen mit Punktevorschau („2 Stiche → 20“), Rundenabrechnung als Tafel, Zeile für Zeile, statt Fließtext.
  - Bots unverändert.
- **Aufwand:** L
- **Risiko:** mittel. `tools/stichfest_test.gd` klickt über `_card_box`/`_bid_box`-Kinder (`:333-334`, `:350`, `:363-365`), zählt `_table_cards`-Kinder (`:384`) und prüft Leuchten und Tooltips; der Knoten „Glow“ und die Reihenfolge der Knöpfe müssen bleiben, fliegende Karten außerhalb von `_table_cards` führen. `card_deck.gd` nicht anfassen. Auch `tools/hilfen_test.gd` und `tools/ladeclips_test.gd` nennen den Modus.
- **Nutzen:** 4
- **Fehler:**
  - `stichfest.gd:139-147` mit `BID_TIME = 12` (`:39`) und `game_help.gd` `CARD_TIME = 12`: Beim allerersten Spiel steht die Erklärkarte genauso lange da, wie die erste Ansage dauert. Wer sie zu Ende liest, verpasst die Ansage; der Server sagt für ihn an und setzt `_afk` (`:256-259`), damit hat er für seine erste Karte nur 5 statt 15 s. Abhilfe: Runde 1 mit 22 s Ansage.
  - `stichfest.gd:157`: Das Spiel endet erst, wenn niemand mehr da ist. Bleibt nach Abgängen ein Einziger übrig, muss er alle restlichen Runden allein gegen niemanden spielen und gewinnt jeden Stich.
  - `info.tres` `max_duration = 900`: Schöpfen alle ihre 15 s aus, dauern 12 Spieler rund 1140 s (6 Stiche × 12 × 15 s plus Pausen), 8 Spieler ähnlich lang. Dann bricht das Framework ab und wertet die laufende Runde nicht (`_finish_game`, `:376`). Nur bei sehr langsamen Runden, Fall rechnerisch, nicht beobachtet.

### Gruppe: Die großen Modi

#### Mongo Royale (`battle_royale`)
- **Stand:** Absprung vom Flugzeug, Kisten, 6 Waffen mit Seltenheiten, Schild/Heilung, Zone in 4 Stufen, Wiederbeleben im Team; eine feste Insel (256 x 256 m) mit 5 Gebieten, Mutation Turbo, höchstens 6 min. Technik und Kampf sind stark (Server prüft Bewegung, Feuerrate, Treffer). Oberfläche: schwarze Kästen und Standard-Labels, eigene Waffenbilder. Ton: Waffen, Wind, Kistensummen, aber keine Musik und kein Ton zur Zone. Bots plündern, kämpfen, heilen, helfen auf. 5719 Zeilen. Ab Werk ausgeschaltet.
- **Schwächen:**
  - Zu leer bei kleiner Runde: Startkreis immer 125 m Radius, erstes Schrumpfen erst nach 90 s, unabhängig von der Spielerzahl (`br_zone.gd:6`, `:8-13`). Zu zweit läuft man minutenlang allein.
  - Kein GameHelp eingebaut. Die Steuerungszeile hat rund 12 Punkte (`info.tres`, `controls`); beide Maßnahmen aus dem Konzept (Zeile kürzen, Hinweis nach der Landung) fehlen noch.
  - Wichtiges ist kaum zu merken: kein Ton und keine Ansage, wenn die Zone schrumpft (`battle_royale.gd:964-986`, nur Text oben), keine Anzeige, woher ein Treffer kam (`br_hud.gd:48`, nur roter Schirm), Abschuss nur als Zeile links (`battle_royale.gd:845`).
  - Karte wirkt grob: Häuser innen nur Regal und Tisch (`br_map.gd`, `_build_house`), keine Ortsnamen, Minikarte 200 px und nicht vergrößerbar (`br_minimap.gd:4`).
  - Kein Finale: „X gewinnt!“ kommt im selben Moment wie die Ergebnistafel (`battle_royale.gd:671-679`), die 2,5 s davor (`END_DELAY`) sind stumm.
- **Behalten:** Seltenheiten samt Farben und Werten, Waffenwerte, Messer auf eigener Taste, Inventar mit Ziehen, Wiederbeleben, Flugzeug mit Emotes, Lootdrops, Bewegungsprüfung, Sichtschutz (`COVER`).
- **Vorschlag:**
  1. **Tempo nach Spielerzahl** (`br_zone.gd`): 2-4 Spieler: Startkreis 75 m um ein ausgelostes Gebiet, Stufen 45-75 s auf 40 m, 95-120 s auf 20 m, 140-160 s auf 8 m, 175-205 s auf 0; 5-8 Spieler: Startkreis 100 m, alle Zeiten x 0,8; ab 9 wie heute. Flugroute durch den Startkreis legen, `DROP_TIMES` im selben Verhältnis stauchen. Kisten bleiben, wo sie sind.
  2. **HUD neu** in `br_hud.gd` (PartyTheme, gezeichnet): links unten Leben und Schild als zwei dicke Balken mit Zahl und Nachlauf, rechts unten 6 Plätze als Karten mit Rahmen in Seltenheitsfarbe, oben Mitte eine Zonen-Uhr (Ring läuft ab, blinkt die letzten 10 s) mit „N übrig“, oben links Abschussleiste mit Waffenbild aus `br_icons.gd`. Neu: roter Bogen um das Fadenkreuz in Richtung des Schützen, Fadenkreuz-Kreuz rot beim Ausschalten, Schildbruch-Splitter.
  3. **Ansagen und Ton:** `sirene` leise und „Zone schrumpft!“ beim Beginn jeder Stufe, Countdown die letzten 5 s, „Noch 3!“ und „Duell!“ (nur noch zwei Einheiten) mit `gong`, eigener Herzschlag unter 25 Leben, Ton beim Trinken und Verbinden.
  4. **Karte als Orte:** 8 Namen (Marktplatz, Kirche, Sägewerk, Skihütte, Eissee, Westerndorf, Containerhafen, Frachter); Name kurz einblenden beim Betreten, groß auf der Karte. Karte auf Taste vergrößern (neue Aktion `map`, Standard M, in `core/keybinds.gd`). Je Ort ein Blickfang nur als Optik: Kirchenglocke, Sägeblatt, Kranhaken am Seil, Leuchtfeuer auf dem Frachter, Lagerfeuer im Westerndorf. Häuser: Bett, Teppich, Lampe, Bilder ohne Kollision.
  5. **Hilfe:** GameHelp mit Ziel und 3 Schritten, nach der Landung 8 s „Kisten öffnen ({interact})“, `explain_once` für Schild, Zone, Aufhelfen. Steuerungszeile auf 5 Punkte.
  6. **Finale:** in den 2,5 s Zeitlupe auf den letzten Treffer, Kamera kreist um den Sieger, Konfetti, goldener Lichtkegel, `sieg`; Banner vor der Ergebnistafel.
  - Bots: nur den Startkreis als Landeziel nehmen (`_bot_goal`, heute zufällig in ±110 m, `battle_royale.gd:171`).
- **Aufwand:** M (etwa 1,5-2 h). Zuerst: 1, 2, 3, 5 (merkt man in jeder Runde), danach 6, zuletzt 4.
- **Risiko:** mittel. `tools/battle_royale_test.gd` (1555 Zeilen) prüft 40 Kisten und 60 Fundstellen (`:396-397`), Sichtweiten und Erreichbarkeit (`:421-437`), Lootdrops im nächsten Kreis (`:524-531`) und HUD-Felder (`:739`, `:779`, `:868`, `:1321-1362`: `prompt`, `slots`, `team`, `down_text` behalten). Neue Möbel mit Kollision würden Sicht und Beuteplätze verschieben, deshalb nur Optik. Dazu `tools/battle_royale_lauf.sh`, `tools/royale_inventar_lauf.sh`, `tools/zwoelf_test.gd`.
- **Nutzen:** 4
- **Fehler:**
  - `battle_royale.gd:982`: Hinweis „WASD: lenken“ steht fest im Text. Auslöser: Laufen umbelegt, dann freier Fall. Folge: falsche Taste. Richtig: `Keybinds.fill("{move}: lenken")`.
  - Tab (`br_inventory.gd:86`, `br_hud.gd:94`) und 1-5 (`br_combat.gd:751`) sind fest verdrahtet, stehen aber so als reservierte Tasten in `core/keybinds.gd` (`RESERVED_KEYS`): kein Fehler.

#### Piratenschiffe (`piratenschiffe`)
- **Stand:** Große Schiffe, auf denen man frei läuft; Steuer, Ausguck, 6 Kanonen, Entern mit Haken, Schwertkampf, Erobern, Inseln, Mutation Überläufer, 3 min, 2-12 Spieler. Schiffe, Palmen, Leuchtturm sehen gut aus, eigene Musik, GameHelp ist drin (Startmeldung, Schritte, Erklärungen; Maßnahme 1 aus dem Konzept ist erledigt, 2 und 3 betrafen Bucht und Truhen, die es nicht mehr gibt). Bots steuern, zielen mit Vorhalt, entern und fechten. 4175 Zeilen.
- **Schwächen:**
  - HUD nur aus Labels mit Zeichen wie „■□♥“ (`piratenschiffe.gd:2601-2644`, `:2702-2794`), Hinweiszeile mit bis zu 5 Punkten hintereinander (`:2750-2761`).
  - Anfang zieht sich: 2 Schiffe starten rund 250 m auseinander, vom Deck erkennt man Gegner nur bis 95 m (`schiff_rules.gd:13-15`, `:79`). Kein Kompass, keine Seekarte; wer nicht im Ausguck sitzt, weiß nicht, wohin.
  - Je Schiffszahl immer genau dieselbe Karte (`schiff_rules.gd:183`, feste Saat ohne Rundensaat), immer gleiches Wetter.
  - Insel ist eine Sackgasse: nichts zu tun, weg kommt man nur, wenn ein Schiff anlegt (`piratenschiffe.gd:765-801`). Man ist dort vor dem Sinken sicher und zählt beim Zeitende voll als lebend (Aussitzen lohnt sich).
  - Kaum Klang vom Schiff selbst: kein Wind, kein Knarren, kein Meeresrauschen.
- **Behalten:** Laufen auf fahrenden Schiffen, Stationen, Ballistik und Zielring, Entern, Erobern, Schwert, Wertung je Mannschaft, Hilfetexte, Musik. Regeln und Werte nicht anfassen.
- **Vorschlag:**
  1. **HUD als eigene Datei `schiff_hud.gd`** (PartyTheme, gezeichnet): unten links Schiff als Umriss von oben mit Rumpf-Füllung, 8 Stationen als Punkte (frei/besetzt in Spielerfarbe/lädt als Ring) und 3 Herzen; oben rechts je Mannschaft eine Flagge mit Köpfen (lebend/tot) und Rumpfbalken; an der Kanone ein großer Ladering um den Zielpunkt; am Steuer Segel und Ruder als kleines Steuerrad. Hinweiszeile höchstens 2 Punkte.
  2. **Kompassband** oben Mitte: Himmelsrichtungen, Inseln, und Pfeile für gesichtete Schiffe mit Entfernung. Nicht gesichtete Gegner: alle 20 s ein grober Pfeil („Segel in Nordost“), damit niemand sucht.
  3. **Vier Seegebiete** über die Rundensaat (`GameManager.round_seed`, auf allen Rechnern gleich): Palmenbucht (heute), Nebelbank am Abend (Laternen an den Schiffen, Sicht 70 m), Eismeer (Eisberge statt Inseln, Schneetreiben), Gewitter (hohe Wellen nur als Optik, Blitze erhellen alles). Dabei die Saat der Inseln an die Runde hängen; Prüfungen in `_test_map` gelten weiter für jede Saat.
  4. **Insel mit Zweck:** auf jeder kleinen Insel eine feste Strandkanone (Station wie an Bord, gleiche Werte) und ein Ruderboot-Steg: 2 s {interact} halten rudert einen zum nächsten eigenen Schiff in 60 m. Damit ist niemand gestrandet.
  5. **Wucht:** Splitter fliegen beim Treffer an der Einschlagstelle, Löcher und Rauch ab 50 %, Feuer an Deck und schiefe Rah ab 25 % (nur Optik), Mast bricht beim Sinken; Meeresrauschen, Knarren, Segelknattern leise in Schleife; Finale: Siegerschiff fährt mit Feuerwerk an der Kamera vorbei (nutzt `END_TIME` 3,5 s).
  - Bots: Strandkanone und Steg kennen (sonst stehen sie an Land wie heute, `piratenschiffe.gd:2299-2304`).
- **Aufwand:** S (etwa 1-1,5 h) für 1, 2, 3, 5; mit 4 M. Zuerst: Fehler unten, dann 1 und 2.
- **Risiko:** mittel bei Punkt 4 (neue Stationen, Netz), sonst niedrig. `tools/piratenschiffe_test.gd` (1091 Zeilen): `_role_label` wird direkt geprüft (`:566-567`), Karte (`:162-180`, mindestens 5 Inseln, Startabstand über 120 m), 12 Spieler, Bots; `tools/piratenschiffe_netz_test.gd` vergleicht `event_counts`.
- **Nutzen:** 3 (Spiel ist schon gut, es fehlt Übersicht und Abwechslung)
- **Fehler:**
  - Falscher Sieger bei „Überläufer“ und ungleichen Teams (`piratenschiffe.gd:623-628`): Dort geht `make_ranking` je Spieler, und das Framework **summiert** je Team (`core/minigame.gd:244-249`). Beispiel 5 Spieler, 3 gegen 2, Zeit um, alle leben, niemand ist übergelaufen: Rumpf 50 % gegen 100 % ergibt 3 x 101050 = 303150 gegen 2 x 101100 = 202200. Die größere Mannschaft bekommt Platz 1, die Schlussmeldung (`:637-651`) nennt die andere. Durch die Teamgröße teilen behebt es.
  - Überläufer auf ein leeres Schiff gilt als tot (`piratenschiffe.gd:1245-1254`, `:1371-1380`): Mannschaft A ist raus (letzter Mann übergelaufen oder gefallen), ihr Schiff schwimmt leer weiter und gehört noch A. Springt jemand aus B darauf, kommt er zu A, aber `out` wird nie zurückgesetzt. Folge: Er lebt, zählt aber als ausgeschieden (`rank_value`), und der Kampf kann enden, obwohl noch zwei Mannschaften leben (`_crews_left`, `:578`).
  - Schubser ruckt (`piratenschiffe.gd:1287` mit `:1862`): Die Flugzeit wird auf 60 % gesetzt, der Fortschritt aber gegen die volle `HOP_TIME` gerechnet, beginnt also bei 0,4. Die Figur springt im ersten Bild gut 1,1 m hoch und 40 % des Wegs. Nur Optik.
  - Doku: `docs/minigames.md` nennt beim Entern 0,4 m Spalt, `HOOK_GAP` ist 1,2 m zwischen den Kollisionskreisen (laut Kommentar gut 0,5 m sichtbar).

#### Liga der Mongos (`liga_der_mongos`)
- **Stand:** Kleines MOBA, zwei Teams, eine Bahn, 5 Champions mit je 4 Fähigkeiten, Vasallen, Turm, Kern, Stufen, Heilpakete; Wahl 15 s, Spiel 3 min, 4-12 Spieler. Regeln, Netz und Tests sind gründlich. Karte: grüne Fläche mit grauen Quadern. Effekte: aufgehende Kugeln. Ton: geliehen (`laser`, `item`, `sprint`), keine Musik. Bots spielen alle Champions brauchbar. 4278 Zeilen. Ab Werk ausgeschaltet.
- **Schwächen:**
  - Sieht am unfertigsten aus von den vieren: Boden, Rand und Blöcke sind glatte Quader (`liga_map.gd:75-111`), Türme verschwinden beim Fall einfach (`moba_arena.gd:1091-1093`).
  - Alle Fähigkeiten sehen gleich aus: `_spawn_burst`/`_spawn_projectile` sind Kugeln in Champion-Farbe (`moba_arena.gd:1366-1416`). Meteor, Lawine und Heilung unterscheiden sich kaum.
  - Fähigkeitsleiste ohne Bilder: Kasten, Buchstabe, 12-px-Name (`moba_hud.gd:258-271`). Champion-Wahl: Textkarten mit Farbstreifen, keine Figur zu sehen (`moba_pick.gd:55-93`).
  - Eigenes Team wird nirgends genannt (`liga_der_mongos.gd:118`), kein GameHelp; alle drei Konzept-Maßnahmen (Team in der Startmeldung, erste 15 s Hinweis, WASD-Hinweis) sind offen.
  - Kein Schluss: Der Kern platzt und im selben Moment kommt die Ergebnistafel (`liga_der_mongos.gd:183-193`). Kein Abschuss-Verlauf.
- **Behalten:** Klick-Steuerung, 5 Champions mit Werten, Regeln (Turm schützt Kern, Vasallen, Stufen, Pakete), Champion-Wahl mit Sperre im Team, Bewegungsprüfung, Bot-Logik nach Zielart.
- **Vorschlag:**
  1. **Karte „Sonne gegen Mond“** in eigener Datei `liga_kulisse.gd` (nur Optik, Hindernisse und Maße bleiben): linke Hälfte Sonnentempel (warmer Sandstein, Sonnenblumen, Fackeln, goldene Fahnen), rechte Hälfte Mondgarten (blauer Stein, Pilze, Laternen, Glühwürmchen), in der Mitte ein flacher Bach mit Trittsteinen, Bahn als Pflaster mit Karrenspuren, Blöcke als Ruinen und Hecken, Rand als Klippe mit Wolken darunter. Licht wandert mit dem Stand: Das führende Team färbt den Himmel leicht.
  2. **Bauwerke mit Zuständen:** Turm mit Rissen ab 66 %, Rauch ab 33 %, Einsturz in Brocken (1,2 s); Kern dreht sich, Schutzschild als sichtbare Kuppel, zerspringt beim Turmfall mit Ansage „Der Kern von Team Mond ist offen!“.
  3. **Je Fähigkeit eine eigene Form** (`moba_fx.gd`, Schlüssel = Champion + Taste, prozedural): z. B. Zunder: Feuerball mit Schweif, Glutfeld als brennender Boden, Meteor als Brocken mit Schatten von oben; Brocken: fliegender Schild, Steinhaut-Platten um die Figur, Staubring, Felsen aus dem Boden; Säbel: Klingenkreis, rote Fäden beim Lebensraub, Sprungbogen, fallendes Riesenschwert; Schleuder: Lichtstrahl, Hülsen, Abrollen, rollender Riesenkiesel; Pflaster: grüne Welle mit Herzen, Kuppel, Ranken an den Füßen, Notenband. Materialien beim Laden anlegen, Varianten in `core/shader_warmup.gd` eintragen.
  4. **HUD in PartyTheme:** 4 gezeichnete Fähigkeitskarten mit Bild (Symbol je Zielart und Wirkung), Tastenkappe, Ladering; links Porträt mit Stufe und Erfahrungsring; oben Kopfleiste mit zwei Kern-Balken, Turm-Symbol, Uhr und „DEIN TEAM“ an der richtigen Seite; rechts Abschuss-Verlauf.
  5. **Champion-Wahl mit Bühne:** Figuren der eigenen Spielerfarbe mit Ausrüstung (`moba_gear.gd`) auf drehendem Podest, Rolle als Wappen, Fähigkeiten mit Bild; das Team steht unten in einer Reihe.
  6. **Hilfe und Schluss:** GameHelp „Du bist Team Sonne (links). Zerstört den Kern rechts!“, 15 s „Rechtsklick: laufen/angreifen, folge deinen Vasallen“, Pfeil auf das nächste Ziel, bei WASD „Laufen mit Rechtsklick“. Beim Kernfall 3 s Schluss: Kamera fährt zum Kern, Explosion, Sieger jubeln, per RPC auf allen Rechnern.
  7. **Spannung zum Ende** (Etappe war geplant): ab 2:30 „Endspurt“: Vasallenwellen alle 9 s, Wiederbeleben 7 s. Mehr Regeln nicht.
- **Aufwand:** M (etwa 1,5-2 h). Zuerst: 6, 4, 1, 2; danach 3 und 5. Punkt 3 lässt sich gut als zweiter Auftrag abtrennen.
- **Risiko:** mittel. `tools/liga_der_mongos_test.gd` (1038 Zeilen): Karte gespiegelt und Hindernisse (`:158-200`), Ende der Runde (`:317-346`; ein verzögerter Schluss bricht die Erwartung, dass sofort fertig ist), Kopfzeile leer während der Wahl (`:899`), Fähigkeiten und Statuswerte (`:564-840`). `tools/liga_der_mongos_lauf.sh` vergleicht Niederlagen im Protokoll. Balance nur durch Punkt 7 berührt.
- **Nutzen:** 4 (heute schwach und deshalb ausgeschaltet; nach dem Umbau für die normale Auswahl denkbar)
- **Fehler:**
  - Siegmeldung kommt bei Clients nie an (`liga_der_mongos.gd:183-193`): `_finish_with` läuft nur auf dem Server (`_on_unit_died` hängt an einem Server-Signal, `on_player_left` und Zeitende auch), es gibt keinen RPC. Folge: Auf dem dedizierten Server sieht niemand „Team Sonne gewinnt!“, `_playing` und `running` bleiben beim Client an.
  - Alle Tasten fest: Aktionen werden mit KEY_Q/W/E/R/S/Leertaste und Rechtsklick eingetragen (`moba_actions.gd:12`, `:29-34`) und fehlen in `core/keybinds.gd`; Texte nennen sie fest (`info.tres` `controls`, `tipps.json`). Folge: nicht umbelegbar. In der Doku als offen vermerkt, braucht `Keybinds.conflicts()` mit eigener Gruppe.
  - Doku: `docs/minigames.md` sagt, Bots greifen den Turm ab 2 eigenen Vasallen an, der Code nimmt 1 (`moba_bot.gd:18`).

#### Mongo Fighters (`mongo_fighters`)
- **Stand:** 1 gegen 1 von der Seite, K.-o.-Turnier mit gleichzeitigen Kämpfen in bis zu 6 Arenen, 4 Helden, je 3 Angriffe, Blocken, Ducken, Kombo-Grenze, Gamepad. Rund 1,5 bis 4 min je nach Spielerzahl. Kampf und Netz sind sauber, Helden sind reine Datendateien. Hinweiszeile ist gekürzt (Konzept 1 erledigt), Heldenbeschreibung steht auf den Karten (2 erledigt), „Spezial bereit!“ fehlt (3 offen). Keine Musik. Bots ordentlich. 3261 Zeilen.
- **Schwächen:**
  - Sechsmal dieselbe Bühne, nur andere Farben (`arena.gd:17-24`, `:39-81`): Bretterboden, Rückwand, 7 Fahnen, 3 Kugellampen. Nichts reagiert auf den Kampf.
  - Haltungen haben nur zwei Stellungen, Ausholen und Treffer (`fighter_view.gd`, `attack_pose`), kein Innehalten beim Treffer, K.o. ohne Zeitlupe (`mongo_fighters.gd:877-905`).
  - HUD aus Farbrechtecken und Labels (`fighter_hud.gd:82-113`), Turnierstand als Textliste (`mongo_fighters.gd:1241-1255`), Spezial-Abklingzeit klein unten links als Text (`:1214-1215`).
  - Lange Bank: Wer bei 12 Spielern in Runde 1 verliert, schaut noch drei Runden zu und kann nichts tun.
  - Klang geliehen (`rempler`, `druck`, `tung_schlag`), kein Publikum.
- **Behalten:** Turnierform mit gleichzeitigen Kämpfen, 4 Helden und ihre Werte, Kombo-Grenze, einfache Bedienung (wildes Drücken trägt), Helden als Datei, Zeitlimits.
- **Vorschlag:**
  1. **Sechs echte Bühnen** (`fighter_kulisse.gd`, eine je Arena-Nummer, Maße und Bankplätze bleiben): Boxring in der Halle, Dorffest mit Bierbänken und Lichterketten, Hafenmole mit Schiff und Möwen, Dach bei Nacht mit Leuchtreklame, Burghof mit Fackeln und Bannern, Vulkanhöhle mit Lavaschein. Publikum aus Blockfiguren (MultiMesh wie im Theater) hüpft bei schweren Treffern, Licht flackert beim Spezial. Finale immer in einer siebten, goldenen Bühne mit Scheinwerfern.
  2. **Wucht:** Treffer hält beide Figuren im Bild kurz an (leicht 0,05 s, schwer 0,1 s, K.o. 0,25 s, nur Darstellung, Simulation läuft weiter), danach Zeitlupe der Kamera beim K.o. mit Heranfahren, Trefferstern und Lautwort („WUMMS!“, „ZACK!“), Staub bei Landung und Vorstoß, Farbschweif an Faust, Schwert und Fuß. Haltungen um Zwischenstellung und Nachschwung ergänzen, eigene Siegerpose je Held.
  3. **HUD in PartyTheme:** schräge Lebensbalken mit Heldenkopf und Nachlauf, Uhr im Schild, Kombozähler „3 Treffer!“, Spezial als runder Ladeknopf unter dem Balken, der bei „bereit“ aufblitzt und klingt; Turnierbaum gezeichnet statt Textliste, zwischen den Runden groß in der Mitte.
  4. **Heldenauswahl mit Figuren:** die vier Helden stehen als Figur in der eigenen Farbe nebeneinander auf Podesten und zeigen beim Anwählen ihren Spezialangriff; darunter ein Satz und drei Balken (Leben, Tempo, Reichweite).
  5. **Bank mit Aufgabe:** Ausgeschiedene tippen vor jeder Runde auf einen Sieger (nur Ehre, Trefferquote am Ende), jubeln mit {primary} und werfen mit {aim} Tomaten oder Blumen auf die Bühne (nur Optik, höchstens alle 2 s, landet vor den Kämpfern).
  6. **Zwei neue Helden** als Datei: „Oma Hilde“ (Handtasche mit großer Reichweite, langsam, Spezial: Kochtopf-Wurf im flachen Bogen als Geschoss) und „Blechbert“ (Blechroboter, kein Rückstoß im Angriff, Spezial: Magnetstoß als Vorstoß). Erfundene Figuren, Werte zwischen den vorhandenen.
  - Bots brauchen nichts, sie lesen Art und Reichweite aus den Heldendaten.
- **Aufwand:** M (etwa 1,5 h). Zuerst: Fehler unten, dann 2, 3, 1; danach 4 und 5, zuletzt 6.
- **Risiko:** niedrig bis mittel. `tools/mongo_fighters_test.gd` (518 Zeilen) prüft Helden unterscheidbar (`:69-87`), Bewegung und Wände (`:109-165`), keine Endloskombo für alle Helden (`:252`, neue Helden laufen mit), Turniere 2-12 mit Arenenzahl (`:329-396`; die Finalbühne darf `_arenas.size()` nicht ändern, also als Umbau der Arena 1 lösen), Hinweiszeile (`:513`). `tools/mongo_fighters_lauf.sh` vergleicht Ausgänge. Trefferpausen dürfen nur die Darstellung betreffen, sonst laufen Client und Server auseinander.
- **Nutzen:** 4
- **Fehler:**
  - „SIEG!“/„K.O.“ wird sofort überschrieben (`mongo_fighters.gd:309-317`, `:899-903`, `:913-916`): Endet der letzte Kampf einer Runde, folgt auf `_on_fight_over` im selben Aufruf `_on_round_over`, und das ersetzt die Meldung durch „Runde vorbei“. Betroffen: immer der zuletzt beendete Kampf, bei 3 Spielern (ein Kampf plus Freilos) jede Vorrunde, beim Zeitablauf alle Kämpfer. Sie sehen weder Sieg noch Grund („mehr Leben übrig“). Das Finale ist nicht betroffen (leerer Text).
  - Mausrad über einer Heldenkarte bestätigt endgültig (`fighter_hud.gd:237`): Jede gedrückte Maustaste zählt, auch das Rad; die Wahl ist dann gesperrt (`mongo_fighters.gd:679-681`, `:703`). Auf `MOUSE_BUTTON_LEFT` prüfen.

### Gruppe: Verstecken, Boote, Küche, Golf

#### Verstecken (`verstecken`)
- **Stand:** Prop Hunt mit genau 1 Sucher, 3 Durchgänge (3 s Vorbereitung, 20 s verstecken, 90 s suchen, 4 s Ende; zusammen höchstens 351 s bei `max_duration` 400). Drei feste Karten zu je 64 x 64 m (Bauernhof 220, Wald 190, Stadt 180 Objekte), man kann sich auch in Häuser und Autos verwandeln. HUD aus fünf schlichten Labels, Töne nur aus vorhandenen Effekten, keine Musik. Bots kennen die Verstecke (bekannt, so gewollt). 1690 Zeilen.
- **Schwächen:**
  - HUD ohne PartyTheme und ohne Bild: Fließtext-Statuszeile, Punkteliste mit „(sucht)“, Fadenkreuz ist ein „+“ (`verstecken.gd:807-857`, `:860-904`).
  - Der Sucher bekommt kaum Material: Ein Pfiff ist ein Ton und 8 kleine Partikel (`:510-532`). Gegen 200 Objekte auf 64 x 64 m bleibt meist Durchprobieren, 2 s Strafe je Fehlgriff (`:37`).
  - Strafe und Auto-Pfiff kommen unangekündigt. Das empfahl schon `docs/konzept-verstaendlichkeit.md:367`, umgesetzt ist es nicht (`:636` sagt nur „Daneben – nur ein Objekt!“).
  - Karten sind Quader auf flachem Boden, nichts bewegt sich, also fällt jedes Zucken sofort auf und es gibt keine Höhe (`maps.gd:87-126`, `:230-307`).
  - Wer gefunden wird, wird einfach zurückgetauscht (`:486-507`); die Auflösung am Ende (wo saß wer als was?) fehlt (`:550-569`).
- **Behalten:** 1 Sucher, ab 4 Spielern, nur solo; Verwandeln durch Anschauen; Gefundene suchen mit; freiwilliger Pfiff als Risiko gegen Punkt; feste Saat je Karte.
- **Vorschlag:**
  1. **HUD** neu in `verstecken_hud.gd`, gezeichnet wie `bruecken_hud.gd`: oben Phasenbalken mit Zeit, darunter je Spieler ein Kopf-Symbol in Spielerfarbe (versteckt = Fragezeichen, gefunden = Lupe). Für Versteckte unten eine Karte mit Bild und Name des Objekts, Pfiff-Ring mit Abklingzeit und „Auto-Pfiff in N s“. Für den Sucher statt des „+“ ein Lupenkreis, der bei Reichweite aufleuchtet und die 2 s Strafe als Ring abläuft.
  2. **Auflösung** je Durchgang: In den 4 s Ende (auf 6 s verlängern) springt die Kamera nacheinander zu höchstens 3 Überlebenden; das Objekt wackelt, ploppt auf, die Figur jubelt. Beim Fund: Objekt hüpft, Rauch, Figur fliegt heraus.
  3. **Leben auf den Karten**, damit kleine Bewegungen tarnen können: Hof mit 4 Hühnern und drehendem Windrad, Wald mit schwankenden Farnen und Vögeln, Stadt mit Ampel und flatternden Planen. Dazu 6 bis 8 echte Objekte je Karte, die alle 10 bis 20 s aus der Saat kurz wackeln.
  4. **Spürsinn für den Sucher:** Bleibt er 1,5 s stehen, zeigt der Lupenrand für 1 s die grobe Richtung (90°-Sektor) des letzten Pfiffs. Keine neue Taste.
  5. **Vierte Karte „Jahrmarkt“** (gleiche Größe): Buden, Karussell (dreht sich, betretbar), Losbude, 8 neue Objektarten (Zuckerwattewagen, Lostrommel, Plüschbär, Popcorneimer, Dosenpyramide, Luftballonstand, Hau-den-Lukas, Bierbank). Erst nach 1 bis 4.
  6. **Bots:** nur in Objekte verwandeln, die auf der Karte wirklich verteilt sind; Sucher-Bots alle 3 bis 5 s auf ein echtes Objekt tippen lassen.
- **Aufwand:** S (rund 1 h; ohne Punkt 5 rund 45 min).
- **Risiko:** niedrig bis mittel (Kartenbau muss überall gleich bleiben). `tools/verstecken_karten_test.gd` (Auswahl, gleiches Layout, Startplätze, Ränder) prüft drei Karten und muss für eine vierte erweitert werden, ebenso `verstecken_wand_test.gd`; `END_TIME` verlängern passt noch in 400 s (357 s). HUD-Texte prüft kein Test.
- **Nutzen:** 4
- **Fehler:**
  - `verstecken.gd:296` gegen `:626-631`: Der Client prüft den Abstand zur Oberfläche (3,2 m), der Server aber den Abstand zur Mitte der Figur (höchstens 5,7 m). Bei großen Verkleidungen (Scheune 12 x 6 x 9, Wohnblock 14 x 8 x 8, Hochhaus 10 x 16 x 10; `maps.gd:97`, `:259`, `:262`) lehnt der Server Treffer von den Schmalseiten und Ecken ab. Folge: Der Sucher tippt richtig und bekommt gar keine Rückmeldung, weil der Client keinen Fehlgriff erkennt. Abhilfe: im Server den Abstand zur Trefferbox (`_hitbox`) nehmen.
  - `verstecken.gd:885`: „drück E“ fest verdrahtet, bei geänderter Belegung falsch (die Zeilen daneben nutzen `Keybinds.fill`).
  - `verstecken.gd:693` und `:702`: Bots wählen `randi() % Props.count()` über alle Arten, auch solche anderer Karten (Hydrant auf dem Hof) und ganze Häuser. Folge: Bot-Verstecke fallen sofort auf.

#### Tung Tung Tung Sahur (`tung_sahur`)
- **Stand:** 1 Jäger mit Schläger gegen alle auf einem Bahnsteig (64 x 12 m plus Gleise). Zeit 10 s + 10 s je Spieler (30 bis 130 s, Limit 220). Jäger: Schlag, Trommel, Schlägerwurf; Gejagte: Boost, Fangnetz und Bärenfalle aus versteckten Kisten. Weggeschlagene fliegen in hohem Bogen davon (bester Moment). Eine Karte, HUD aus Labels, eigene Töne, keine Musik. Bots spielen mit Sichtprüfung ordentlich. 2174 Zeilen.
- **Schwächen:**
  - Nur eine Runde mit einem zufälligen Jäger (`tung_sahur.gd:199-211`): Bei 12 Spielern ist einer Jäger, die Übrigen erleben die Rolle nie. Wer früh getroffen wird, schaut bis zu 2 Minuten zu.
  - Karte ist eine gerade Fläche ohne Schleifen, Verstecke oder Höhe, der Zug steht nur da (`tung_map.gd:142-175`).
  - HUD: eine lange Textzeile mit Abklingzeiten (`:1604-1621`), keine Symbole, keine Anzeige, wie nah der Jäger ist.
  - Kein Spannungston: weder Herzschlag bei Nähe noch Musik; in den letzten 10 s passiert nichts.
  - Der Schlag prüft keine Wand (`:344-353`) und trifft durch Säulen und Kiosk, während Wurf und Netz dort abprallen.
- **Behalten:** Verwandlung in den Holzklotz, Flug der Weggeschlagenen, Trommel und Wurf, Fallen als Gegenwehr, Serverentscheidung, Zeitformel je Durchgang.
- **Vorschlag:**
  1. **Der Zug fährt.** Gleis 2 (leer) bekommt alle 25 s eine Durchfahrt: 3 s vorher Gong, Ansage „Zug fährt durch!“, blinkende Bahnsteigkante; dann rast 2 s ein Zug durch. Wer im Gleis steht, wird auf den Bahnsteig geschleudert (Gejagte nur Rückstoß, Jäger zusätzlich 2 s betäubt). Rechnung aus Uhr und Saat, Treffer prüft der Server.
  2. **Zweites Leben als Geist:** Wer raus ist, darf nach der Flugkamera alle 12 s einmal mit `primary` eine Durchsage auslösen: Laterne an der angeschauten Säule flackert, der Jäger hört dort ein Scheppern. Reine Ablenkung, keine Wertung.
  3. **HUD** `tung_hud.gd`: drei runde Fähigkeitssymbole mit ablaufendem Ring (Schläger, Trommel, Wurf) bzw. für Gejagte Boost und getragene Falle; oben eine Reihe Köpfe, die beim Treffer aus dem Bild fliegen; roter Bildrand mit Herzschlag, je näher der Jäger ist (ab 14 m).
  4. **Finale:** letzte 10 s „SAHUR DREHT DURCH“: Jäger 15 % schneller, Trommel im Takt, Licht flackert. Beim Ende Kamera auf den Jäger (Wutanfall oder Siegestanz).
  5. **Zweite Karte „Nachtmarkt“:** Rundweg um einen Brunnen (Schleife statt Gerade), 10 Stände mit Durchschlupf, zwei Dächer über Kisten erreichbar, 8 eigene Kistenplätze. Auswahl per `round_seed`; `tung_map.gd` bekommt dafür eine gemeinsame Schnittstelle (`spawn_points`, `CRATE_SPOTS`, `ground_height`).
  6. Sichtprüfung beim Schlag (Strahl wie in `_tick_bat`).
- **Aufwand:** S (rund 1 h 10 min; ohne Karte 2 rund 45 min).
- **Risiko:** mittel (Balance Jäger gegen Gejagte, Netz). `tools/tung_sahur_test.gd` prüft Schlag, Kegel, Flug, Zeit, Kisten, Netze, Minen und Boost mit festen Positionen auf der heutigen Karte (`_test_swing` ab Zeile 186, `_test_nets` 513, `_test_mines` 580) und bricht bei Kartenwechsel per Zufall: Karte im Test erzwingen. `tools/tung_sahur_lauf.sh` vergleicht Ereigniszähler.
- **Nutzen:** 4
- **Fehler:**
  - `tung_sahur.gd:202-203`: Verlässt jemand das Spiel im Ladescreen oder Countdown, steht er weiter in `players` (GameManager streicht dort niemanden), und `pick_random()` kann ihn zum Jäger machen. Folge: kein Jäger auf der Karte, die Runde läuft leer ab, alle gewinnen. Auch das Zeitlimit zählt ihn mit (`:204`).
  - `tung_sahur.gd:1309-1315`: `MOUSE_BUTTON_LEFT`, `MOUSE_BUTTON_RIGHT` und `KEY_Q` fest abgefragt, die Tastenbelegung wirkt für den Jäger nicht. Für die Trommel gibt es noch keine passende Aktion in `core/keybinds.gd` (z. B. `reload` mitnutzen, Wurf auf `aim`).
  - Feste Tastennamen in Texten: `:1605`, `:1612` („Q/E“), `:1621` („WASD … Leertaste“) und `info.tres` (`controls`).
  - `tung_sahur.gd:961` setzt die Farbe des Bildblitzes auf Blau, `:556` ändert danach nur noch die Deckkraft. Folge: Nach der ersten Betäubung blitzt auch die Trommel blau statt orange.
  - `tung_sahur.gd:728`: Die Bärenfalle entsteht an der Figurenposition ohne Bodenbezug. Wer beim Springen legt, lässt sie in der Luft hängen (`Map.ground_height` läge bereit).

#### Leck im U-Boot (`uboot_flut`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`1c97b33d1`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Alle wählen vor Ablauf eines Countdowns (20 s, dann 15, 12, 10) einen von vier Räumen, dann läuft zufällig einer voll, jede zweite Runde zwei. Der Letzte gewinnt. Nachgerechnet mit zufälliger Raumwahl: bei 12 Spielern im Mittel 5 Runden und rund 110 s, bei 4 Spielern 3 Runden und rund 67 s. Schönes Boot aus Code, eigene Musik, Sirene; Bots wählen zufällig. 1116 Zeilen.
- **Schwächen:**
  - Reiner Zufall ohne jeden Hinweis (`uboot_rules.gd:98-111`): Laufen, Beobachten und Können ändern nichts. `konzept-verstaendlichkeit.md:123` nennt genau das als Haken.
  - Viel Warten: erster Countdown weiter 20 s (`uboot_rules.gd:24`; empfohlen waren 12, nicht umgesetzt), Raumwechsel dauert nur wenige Sekunden.
  - Kein Miteinander: Man kann niemanden beeinflussen, die Zahl je Raum in der Leiste ist folgenlos (`uboot_flut.gd:490-507`).
  - Fluten ist ein steigender Quader, Ertrinkende werden nach 1,8 s unsichtbar (`:343-378`); kein Strahl, kein Schwimmen, keine Blasen.
  - HUD aus Labels und vier grauen Kästen (`:405-448`), Ausgeschiedene schauen nur zu.
- **Behalten:** Sofort verständlich (Raum wählen, Luke zu, Wasser), vier Räume in einer Reihe, letzter Überlebender, gemeinsamer Sieg bei gleichzeitigem Aus, Musik und Alarm.
- **Vorschlag:** Aus dem Würfeln wird Spuren lesen und Bluffen.
  1. **Druck je Raum 0 bis 3**, vom Server je Runde gelost. Die Auslosung bleibt Zufall, aber gewichtet (Gewicht 1, 2, 4, 8). Den Druck erkennt man nur im Raum selbst: Manometer mit Zeiger an der Stirnwand, bei 1 Tropfen, bei 2 Rinnsal und Knarzen, bei 3 Strahl aus der Wand und zitterndes Licht. Unten im HUD steht für jeden Raum nur, was man selbst zuletzt gesehen hat („vor 6 s: Druck 2“).
  2. **Ventil je Raum:** `interact` 2,5 s halten senkt den Druck um 1 und erhöht ihn in einem Nachbarraum um 1 (angesagt nur durch Zischen dort). Je Raum und Runde einmal. Damit gibt es Absprachen und Verrat.
  3. **Tempo:** Countdown 14 s in Runde 1, dann 12, 10, ab Runde 7 8 s. `FLOOD_HOLD` 1,8 bleibt.
  4. **Fluten zeigen:** Wasserstrahl aus dem Leck, Schaumkante, Figuren treiben nach oben und strampeln (Animation „fall“), Blasen; Überlebende sehen es durch ein Bullauge in der Luke. Kurze Totenstille vor dem Einschlag, dann Knall in genau dem Raum.
  5. **HUD** `flut_hud.gd`: gezeichneter Längsschnitt des Boots mit vier Kammern, Köpfen in Spielerfarbe darin, eigene Kammer golden, Wasserstand live; Countdown als Manometer. Ersetzt Leiste, Raumzeile und Statuszeile.
  6. **Finale** ab 3 Übrigen: Licht aus, nur Notlampen, die Musik zieht an.
  7. **Bots:** laufen erst in einen Raum, lesen dessen Druck, wechseln bei Druck 2 oder mehr mit 70 % einmal weiter; 20 % drehen das Ventil.
- **Aufwand:** S (rund 1 h 10 min).
- **Risiko:** mittel (neue Regel, Balance der Gewichte, neuer Zustand im Netz). `tools/uboot_flut_test.gd` bricht bei `_test_countdown` (133), `_test_flood_pick` (141) und `_test_bot` (358); `_test_round` (249) setzt `_timer` direkt. `uboot_flut_lauf.sh` vergleicht geflutete Räume. Gewichtung vor dem Bau simulieren: Informierte Spieler dürfen nicht über 300 s kommen.
- **Nutzen:** 5
- **Fehler:**
  - `uboot_flut.gd:126-127` mit `:216-228`: Geht bei 2 Spielern einer schon im Ladescreen, ruft der Server nach 2,5 s `finish()`. Der GameManager verwirft das außerhalb von PLAYING (`game_manager.gd`, `_on_minigame_finished`), `_ending` bleibt gesetzt, und auch `force_finish` (`:131-134`) tut dann nichts mehr. Folge: Der Übrige sitzt die vollen 300 s in einem stehenden Spiel.
  - `uboot_flut.gd:346`: `_timer` läuft nur auf dem Server (`:152-164`), auf Clients bleibt er bei 2,5. Folge: Beim Abpumpen gehen die Luken dort nicht 0,45 s vor Rundenbeginn auf, sondern erst danach.
  - `uboot_flut.gd:292` und `:509`: „Wasser im Kommandozentrale!“, „Du bist im Kommandozentrale“ (richtig: in der). Trifft einen von vier Räumen, also ständig zu sehen.

#### U-Boot im Dunkeln (`uboot_sonar`)
- **Stand:** Torpedo-Duell im Dunkeln, 150 s, Sonar-Ping zeigt Felsen und Boote und verrät einen selbst. Becken wächst mit der Spielerzahl (Radius 29 bis 74 m). Klänge aus Code, räumlich, sehr stimmig. Brauchbare Bots, Rekord. HUD aus Labels. 1766 Zeilen. Niklas' eigenes Vorbild für Verständlichkeit.
- **Schwächen:**
  - Das Becken besteht nur aus gleichartigen Felssäulen (`sonar_rules.gd:96-119`), jede Runde sieht gleich aus.
  - HUD: drei Textzeilen links unten für Rumpf, Sonar, Torpedo (`uboot_sonar.gd:968-972`), obwohl ein Sonarschirm naheliegt.
  - Die Punkteliste zeigt nur die ersten 8 (`:961`): Mit 9 bis 12 Spielern fehlt womöglich die eigene Zeile.
  - Kein Finale: Nach 150 s „Auftauchen!“ als Text (`:535-542`), kein Bild davon.
- **Behalten:** Alles am Kern: Dunkelheit, Ping-Risiko, Zeiten (4,5 s Ping, 2,2 s Torpedo), zwei Treffer, Wiederauftauchen, Klänge, Steuerung mit zwei Tasten. Keine zusätzlichen Waffen.
- **Vorschlag:** Nur Feinschliff.
  1. **Sonar-HUD** `sonar_hud.gd`: runder grüner Schirm unten links mit laufendem Strahl, eigene Echos als Punkte, die in `ECHO_TIME` verblassen, fremde Pings als Farbkeil am Rand; nur, was der Spieler ohnehin gesehen hat. Ping und Torpedo als Ringe darum, Rumpf als zwei Bootssegmente. Punkteliste bis 12 mit eigener Zeile immer sichtbar.
  2. **Drei Beckenarten** aus der Saat, nur Optik und Lage der vorhandenen Fels-Kreise: „Säulen“ (heute), „Wrack“ (gesunkener Frachter aus 6 Kreisen in einer Linie, erscheint im Ping als Schiffsumriss), „Graben“ (Felsen in zwei Bögen mit drei Durchlässen). Kollision bleibt Kreis gegen Kapsel.
  3. **Auftauchen** als Finale: In den 3 s Ende hellt sich das Becken auf, alle Boote steigen, der Sieger bekommt eine Fontäne.
  4. **Treffer spüren:** Beim eigenen Treffer Riss in der Glaskuppel, Alarmlicht, dumpfer Schlag.
- **Aufwand:** S (rund 40 min).
- **Risiko:** niedrig bis mittel. `tools/uboot_sonar_test.gd` prüft Becken und Felsen für viele Saaten (`_test_arena`, 132) und misst Fels-Meshes gegen die Kollision (`_test_rock_hitbox`, 345); beide greifen bei neuen Beckenarten. HUD ist ungetestet.
- **Nutzen:** 2
- **Fehler:**
  - `uboot_sonar.gd:575` und `:827-830`: Zuschauer schalten durch `_order` ohne `left` zu prüfen. Folge: Die Kamera bleibt an einem unsichtbaren, stehenden Boot eines Spielers, der gegangen ist („Du schaust zu: X“).

#### Mongo-Imbiss (`mongo_imbiss`)
- **Stand:** Am 15.12. schon komplett umgebaut: 60 s lang per Klick Kunden bedienen (Wurst, Pommes, Limo), Trinkgeld für Tempo, Ratten klauen beim Reichsten. Echte Schlangen, Marktplatz, Hilfen, Mutation Rattenplage, gute Bots, Regeln getrennt und in der Bilanz geprüft. 2141 Zeilen.
- **Schwächen:**
  - HUD ist noch der alte braune Kasten statt PartyTheme (`imbiss_hud.gd:419-430`), die Knöpfe bauen eigene Stile (`:382-405`).
  - Nur mit der Maus spielbar: Weg zwischen drei Knöpfen statt Reaktion (`imbiss_hud.gd:227-241`).
  - Die Figur hinter der Theke tut beim Bedienen nichts, sie steht und jubelt 0,5 s (`mongo_imbiss.gd:462-466`).
  - Der Schluss ist ein Gong und eine Zeile links oben (`:389-404`).
- **Behalten:** Regeln, 60 s, Preise, Geduld, Ratten samt Klauen und Schonzeit, Kundenwahl, Rekordvariante „1 Minute“.
- **Vorschlag:** Kein zweiter Umbau, nur Oberfläche und Gefühl.
  1. **HUD in PartyTheme:** Bestellung als Kassenbon, der bei jedem Haken abgerissen wird und nach dem Bezahlen in die Kasse fliegt; Rangliste mit gleitenden Zeilen beim Überholen; Rattenknopf mit gezeichneter Ratte und Zielkopf.
  2. **Tasten zusätzlich zur Maus:** `move_left`, `move_back`, `move_right` für Wurst, Pommes, Limo, `interact` für Ratten verjagen, Beschriftung über `Keybinds.fill`. Die Rate bleibt durch `ACTIONS_PER_SECOND` begrenzt.
  3. **Figur arbeitet:** greift nach links, Mitte oder rechts und reicht das Gericht über die Theke (0,2 s); bei Ratten schlägt sie mit dem Lappen.
  4. **Serie:** Ab 3 grün bedienten Kunden nacheinander leuchtet die Bude und die Töne steigen an. Nur Anzeige, kein Geld, damit die Bilanz bleibt.
  5. **Kassensturz** als Finale (3 s): Vor jeder Bude wächst ein Münzstapel, der höchste bekommt Konfetti; in Teams erst einzeln, dann zusammengeschoben.
- **Aufwand:** S (rund 45 min).
- **Risiko:** niedrig, solange die Regeln unberührt bleiben. `tools/mongo_imbiss_test.gd` prüft Regeln, Bilanz (264), Klicks (314), Teams (414) und Layout mit 12 (430); Knopfnamen `serve_buttons`, `chase_button`, `rat_button` behalten.
- **Nutzen:** 2
- **Fehler:**
  - `mongo_imbiss.gd:394-399`: Am Ende jubelt, wer die vollste eigene Kasse hat. In Teams gewinnt aber die Summe (`make_ranking`). Folge: Im Teamspiel kann die Figur aus dem Verliererteam jubeln, während die Sieger stillstehen.

#### Mongo-Küche (`mongo_kueche`)
- **Stand:** Zwei Küchen kochen 150 s dieselben Bestellungen (5 Rezepte, 5 Zutaten), die Küche fährt auf dem Laster, treibt auf Schollen oder Sahur rennt durch. Hilfen sind inzwischen sehr gut (Hand-Schild, Tastenhinweis, blaue Rahmen, Pfannenampel); die im Konzept genannten Fehler sind behoben. Bots kochen ganze Gerichte. 2428 Zeilen.
- **Schwächen:**
  - Kein Kochgefühl: Schneiden und Braten sind stumm und ohne Bewegung der Figur. Alle Töne sind Ereignistöne (`mongo_kueche.gd:543-648`, `:1201`), kein Hacken, Brutzeln, Dampf oder Klingel.
  - Balken ruckeln bei Clients: Fortschritt setzt `_dirty` nicht (`:277`, `:289`), er kommt also nur alle 0,5 s (`:37`, `:312-314`). Das Schneiden (2,4 s) zeigt etwa 5 Stufen.
  - Den Gegner sieht man nicht: Die Küchen stehen 26 m auseinander (`kueche_rules.gd:57`), der Wettkampf ist nur eine Zahl oben.
  - Alle drei Varianten haben denselben Grundriss (`kueche_rules.gd:322-340`).
  - Viel Text: Bestellungen als Zutatenliste in Schrift 15 (`:1463-1501`), dazu bis zu vier Textzeilen unten und mittig.
- **Behalten:** Teller, Rezepte und Punkte, bewegte Küche, zwei Küchen ab 4 Spielern, Ausgleich bei ungleichen Teams, alle Hilfen, Nachschub an Bestellungen.
- **Vorschlag:**
  1. **Kochgefühl:** Messer-Animation am Arm und Hackton im Takt, Schnipsel in Zutatfarbe; Brutzeln als Schleife je belegtem Herd, Dampf ab gar, schwarzer Rauch ab verbrannt (Partikel beim Bau anlegen, `emitting` erst am Platz); Klingel und hochfliegender Teller an der Ausgabe. Töne aus Code wie `sonar_sounds.gd`.
  2. **Glatte Balken:** Clients rechnen den Fortschritt weiter (Herd immer, Brett solange der Server „wird geschnitten“ mitschickt), alle 0,5 s angleichen.
  3. **Bestellungen als Bons** im gezeichneten `kueche_hud.gd`: Gericht groß als Symbol, darunter Zutatensymbole mit Zeichen für Messer oder Pfanne; Bon wackelt und wird rot, beim Servieren aufgespießt. Unten nur noch eine Zeile (Hand und nächster Schritt).
  4. **Gegner sichtbar machen:** oben ein Tauziehen-Balken in Teamfarben und ein kleines Bild der anderen Küche mit den Köpfen und dem letzten servierten Gericht (gezeichnet, kein zweites Kamerabild).
  5. **Eigener Grundriss je Variante:** Laster schmal und lang mit Durchreiche in der Mitte, Schollen wie heute, Sahur mit L-förmiger Insel als Deckung. Stationsarten und Anzahl gleich lassen, `layout(variant)`.
  6. **Finale:** letzte 20 s Stoßzeit mit kürzerem Bestellabstand und schnellerem Ticken; am Schluss Restaurantkritiker (Blockfigur), der Sterne vor beiden Küchen hochhält.
- **Aufwand:** S (rund 1 h 15 min; ohne Punkt 5 rund 50 min).
- **Risiko:** mittel (Grundriss trifft Bots und Laufwege, Netzzustand). `tools/mongo_kueche_test.gd` prüft Stationen, Rahmen, Schilder und Bestellkarten direkt: `_orders_box.get_child(0)` samt Meta `style` (347, 352) bricht beim neuen HUD, `_test_floes` (550) und `_test_bot_cooks` (717) beim Grundriss. `R.layout()` rufen Spiel (`mongo_kueche.gd:144`) und Test (`:219`) ohne Variante auf; die Umwege der Bots um die Insel sind feste Zahlen (`mongo_kueche.gd:936-967`).
- **Nutzen:** 4
- **Fehler:** keine gefunden (kleine Unschönheit: `_update_sahurs` spielt die Trommel je Küche einmal, bei 3 Küchen also dreifach übereinander, `:1189-1201`).

#### Chaos-Minigolf (`chaos_minigolf`)
> **Überholt (23.12.2026):** Josh hat den Modus erneuert (`e76ed754f`), seine Fassung gilt. Was bleibt, steht oben in Tabelle A.

- **Stand:** Alle putten gleichzeitig, drei Bahnen zu höchstens 50 s, Bälle stoßen sich. Drei Karten (Wiese mit 3, Reichstag und Drachenschloss mit je 6 Bahnen), sehr viel Kulisse, saubere eigene Physik mit Vorausrechnung, Bots lösen alle Bahnen. HUD aus Labels, keine Musik. 3084 Zeilen.
- **Schwächen:**
  - Das Chaos ist stumm: Weder Bande noch Pfosten noch Ball gegen Ball machen einen Ton oder Funken. Töne gibt es nur für Schlag, Loch, Lava, Looping und Gong (`chaos_minigolf.gd:417`, `:437`, `:464`, `:487`, `:509`).
  - Die Bahn wird nie gezeigt: Man startet hinter dem Ball und sieht Loch und Hindernisse erst beim Spielen (`:258-261`).
  - Die Figuren der anderen zielen nicht dorthin, wohin der Spieler zielt, sondern auf den Bot-Weg (`:660-664`); Aufladen sieht man bei anderen gar nicht.
  - Punktestand ist ein Textblock mit Schrägstrichen (`:831-850`), der Zwischenstand nur „Bahn 1 geschafft“ (`:497-510`).
  - Abschläge sind fest nach Spielerreihenfolge (`golf_course.gd:476-484`): Bei 12 Spielern stehen dieselben vier auf allen drei Bahnen 2,6 m weiter vorn.
- **Behalten:** Gleichzeitig spielen, Physikwerte, Kraftpendel, 10 Schläge, 12 Punkte ohne Einlochen, alle 15 Bahnen, beide großen Kulissen.
- **Vorschlag:**
  1. **Zusammenstöße hör- und sichtbar:** `Course.step` meldet zusätzlich Stöße (Art, Ort, Tempo) in eine eigene Liste, auf jedem Rechner lokal: Holzklack an der Bande, heller Klick bei Ball gegen Ball mit Funken, Gong am Pfosten; ab 6 m/s kleiner Kamerastoß. Wer einen anderen in die Lava schubst, bekommt „X hat Y versenkt!“ (Server merkt sich den letzten Berührer 3 s).
  2. **Kamerafahrt** je Bahn: 2,5 s vom Loch zurück zum Abschlag mit Bahnname, Par und gezeichneter Draufsicht; die Bahnzeit läuft erst danach. Rechnung: 163 + 7,5 = 170,5 s, passt in 190.
  3. **HUD** `golf_hud.gd`: Scorekarte (Zeile je Spieler, Spalte je Bahn, Ass golden, Fehlversuch rot), Kraft als Bogen um den Ball, Draufsicht der Bahn mit allen Bällen, Zwischenstand mit rutschenden Plätzen.
  4. **Echtes Zielen der anderen:** Clients schicken 5-mal je Sekunde Blickrichtung und Kraft (unzuverlässig), die Figuren drehen sich und holen sichtbar aus. Das ersetzt auch die Bot-Rechnung je Bild.
  5. **Wiese mit sechs Bahnen** statt immer derselben drei: neu „Froschteich“ (Seerosen als Stege, Wasser wie Lava), „Maulwurf“ (drei Hügel heben sich im Takt, Regel des Stampfblocks), „Kuhweide“ (zwei Kühe laufen quer, Regel des Drehbalkens als Schieber). Auswahl 3 von 6 wie auf den anderen Karten.
  6. Abschlagreihen je Bahn um 4 Plätze weiterschieben. **Bots:** auf Stampfblock und Feuerbalken warten (Zeit bis frei aus `stomper_height`).
- **Aufwand:** S (rund 1 h 10 min; ohne Punkt 5 rund 50 min).
- **Risiko:** mittel. `tools/chaos_minigolf_test.gd` prüft Ereignisse aus `step` (188), Abschläge (265), `round_plan` und Karten (295), alle Bahnen auf Lösbarkeit (328) und ganze Partien (534): Stöße deshalb nicht in die Regelereignisse mischen; Zeitabläufe ändern sich durch die Kamerafahrt. Der Netzlauf vergleicht die Schläge.
- **Nutzen:** 3
- **Fehler:**
  - Keine Regelfehler gefunden.
  - Verdacht: `chaos_minigolf.gd:690-713` ruft über `_stance_of` und `_stance_turn` je Bild und fremder Figur zweimal `Course.bot_shot` auf (Sichtlinien in 0,25-m-Schritten gegen Banden, Lava, Pfosten). Mit 12 Spielern sind das bis zu 22 Aufrufe je Bild; ob das spürbar bremst, ist nicht gemessen.
