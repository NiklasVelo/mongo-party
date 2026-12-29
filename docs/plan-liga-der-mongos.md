# Plan: „Liga der Mongos“ (MOBA-Minispiel) und gemeinsame MOBA-Steuerung

Stand: 11.12.2026, Ticket #2088 (nur Plan, noch kein Code). Grundlage ist `upstream/dev`
(978e118). Niedrige Priorität: kommt, wenn Zeit ist.

**Stand 28.12.2026 (Ticket #3462):** ab Werk an, `off_by_default` ist raus. Die Stellen dazu weiter unten sind der alte Plan.

**Umsetzung Etappe 3 (Ticket #2088, 12.12.2026):** die vier weiteren Champions (Brocken, Säbel, Schleuder,
Pflaster) mit allen Fähigkeiten, Statuseffekte (Betäubung, Festhalten, Schild, Tempo, Heilung über Zeit, Rückstoß),
neue Zielarten (`SELF`, `DASH`, `UNIT`), Zufallsverteilung wie im ARAM, Ausrüstungsteile, Bots für alle Zielarten.
Siehe docs/minigames.md, „Liga der Mongos“.

**Umsetzung Etappe 2 (Ticket #2088, 12.12.2026):** Bahn mit Turm und Kern, Vasallenwellen (`StateBuffer`), Heilpakete, Stufen, Bewegungsprüfung (`check`); Sieg durch den Kern, Zeitlimit nach Kern-Leben. Siehe docs/minigames.md, „Liga der Mongos“.

**Umsetzung Etappe 1 (Ticket #2088, 12.12.2026):** Gebaut ist die Variante **ohne Kernumbau**: alles
in `minigames/liga_der_mongos/` (die Steuerung getrennt unter `moba/`, später nach `core/moba/`
verschiebbar), Klick-Bewegung nach Variante A (`bot_brain`), Tasten per Code, `off_by_default`, bei
ungerader Spielerzahl Variante 2 aus 5.1 (eigene Teilung, kleineres Team +20 % Leben). Es gibt einen
Champion (Zunder) und eine Testkarte. Siehe docs/minigames.md, „Liga der Mongos“.

Wunsch von Niklas, kurz: ein kurzes MOBA-Minispiel wie ein kleines ARAM, erst einmal mit
5 Champions (später mehr). Die MOBA-Steuerung soll **zentral** gebaut werden, damit spätere
Minispiele sie mitbenutzen können. Gespielt wird nur in **2 Teams**, also mit einer
**geraden Spielerzahl ab 4**.

Punkte, die die **Kernarchitektur** betreffen und vorher **mit Josh abgestimmt** werden
sollten, sind mit **⚠ KERN** markiert. Zu jedem steht eine Variante, die ohne Kernumbau
auskommt.

---

## 0. Was es schon gibt (und was wir wiederverwenden)

| Baustein | Wo | Bedeutung für das MOBA |
|---|---|---|
| Rundenablauf, Wertung | `core/game_manager.gd`, `Minigame.finish()` | Minispiel liefert nur die Rangliste, Punkte vergibt das Framework (Teams: jedes Mitglied bekommt die Punkte seines Teams). |
| Teams | `core/teams.gd`, `MinigameInfo.supports_teams/max_teams/team_sizes`, `Minigame.teams`, `make_team_ranking()` | 2 Teams mit `max_teams = 2` gehen schon. Eigene Teamnamen/-farben über `team_names/team_colors` in der `info.tres`. |
| Netzmodell | `Minigame.rpc_server()` / `rpc_clients()` | Client schickt Wünsche, Server entscheidet, Server verteilt Ereignisse. Genau so sollen Fähigkeiten laufen. |
| Bewegung | `AvatarSync` + `PlayerAvatar` (client-autoritativ, 20 Hz, Server leitet gebündelt weiter, Empfänger puffern) | Champions sind normale `PlayerAvatar`. |
| Bewegung mit Prüfung | `minigames/battle_royale/br_avatar_sync.gd` (`check`-Callable, `position_of`, `force_position`) | Muster für „Server nimmt Position nur an, wenn plausibel“ (Betäubung, Tempo). |
| Kampf mit Server-Autorität | `minigames/battle_royale/br_combat.gd` | Muster für Wunsch-RPC → Server prüft Abklingzeit/Reichweite → Ereignis an alle; Geschosse werden auf Clients aus Startwerten nachgerechnet (`_rpc_launched`). |
| Glättung fremder Objekte | `core/state_buffer.gd` | Für Vasallen (Minions) und Geschosse, die der Server simuliert. |
| Grafik | `SurfaceMaterial`, `VisualStyle`, `core/shader_warmup.gd` | Neue Material-Varianten (Reichweitenkreise, Teamringe) **beim Laden** anlegen und in `shader_warmup.gd` eintragen, nie zur Laufzeit Features einschalten. |
| Bots | `PlayerAvatar.bot`, `bot_brain` | Bots müssen das Spiel grob spielen können (Vorgabe aus AGENTS.md). |
| Tastenbelegung | Branch `aris/2068-tastenbelegung` (**noch nicht auf dev**), `core/keybinds.gd` | Q/W/E/R und Klicks sollen als InputMap-Aktionen dort erscheinen. |
| 12 Spieler | Branch `aris/2064-zwoelf-spieler` (**noch nicht auf dev**) | Mit 12 Spielern wären es 2 × 6; mit 5 Champions gibt es dann Doppelte im Team (siehe 3.4). |

Wichtig: Es gibt bisher **kein** Minispiel, das nur im Team spielbar ist. Genau da hakt das
Framework (siehe 5.1).

---

## 1. (a) Zentrale, wiederverwendbare MOBA-Steuerung

### 1.1 Ziel und Ort

Ein Baukasten „MOBA“, den jedes Minispiel einhängen kann: Klick-Bewegung mit Wegsuche,
Fähigkeiten auf Tasten mit Abklingzeiten, Zielen (Richtung, Ort, Einheit), Treffer, Schaden,
Heilung, Kontrolleffekte, Lebensbalken und eine Schrägansicht-Kamera. Alles Spielspezifische
(Karte, Türme, Siegbedingung) bleibt im Minispiel.

**Ort ⚠ KERN (Strukturentscheidung, aber rein additiv):**
- Empfehlung: neuer Ordner `core/moba/`. Es werden dabei **keine bestehenden Kerndateien
  geändert**, nur neue hinzugefügt. Der Ordner `core/` ist aber Joshs Framework-Bereich, darum
  kurz abstimmen.
- Variante ohne Berührung von `core/`: zuerst `minigames/liga_der_mongos/moba/` und erst beim
  zweiten Nutzer nach `core/moba/` verschieben (nur Pfade in `preload` ändern sich).

### 1.2 Bausteine (geplante Dateien)

| Datei | Aufgabe |
|---|---|
| `moba_arena.gd` | Wurzel-Knoten, den ein Minispiel in seine Szene hängt. Verdrahtet alles, hält Teams, Einheitenliste, Server-Zeit. Öffentliche Schnittstelle fürs Minispiel (Signale `unit_died`, `structure_destroyed`, Funktionen `spawn_champions()`, `add_unit()`, `server_damage()`). |
| `moba_unit.gd` | Alles, was Leben hat und getroffen werden kann: Champion, Vasall, Turm, Nexus. Team, Leben, Rüstung, Tempo, Statuseffekte, Trefferradius (Kreis auf der XZ-Ebene). Läuft auf dem Server als Wahrheit, auf Clients als Anzeige. |
| `moba_champion.gd` | Verbindet eine `MobaUnit` mit dem `PlayerAvatar` des Spielers (Figur in Spielerfarbe, Name über dem Kopf, Ausrüstungsteil des Champions). Stufe, Erfahrung, Abklingzeiten. |
| `moba_input.gd` | Nur lokal: Maus auf den Boden (Strahl gegen die Ebene `y = 0`, keine Physik nötig), Rechtsklick = laufen/angreifen, Q/W/E/R = Fähigkeit, S = stehen bleiben, Leertaste = Kamera auf sich. Schickt nur **Wünsche** an den Server. |
| `moba_pathing.gd` | Wegsuche auf einem Raster (`AStarGrid2D`, Zellen ~0,5 m) aus der festen Kartengeometrie, danach Weg glätten (Sichtlinie auf dem Raster). Gleich auf allen Rechnern, weil die Karte mit fester Saat gebaut wird. |
| `moba_mover.gd` | Steuert den lokalen `PlayerAvatar` entlang des Weges (liefert die Laufrichtung, siehe 1.4). Auch für Bots. |
| `moba_abilities.gd` | Server: prüft Wunsch (lebt? betäubt? Abklingzeit? Reichweite?), führt die Fähigkeit aus. Clients: spielen Effekte ab. |
| `moba_projectiles.gd` | Geschosse: Server rechnet Treffer (Kreis gegen Kreis auf der XZ-Ebene), Clients fliegen sie aus Startwerten selbst nach (Muster aus `br_combat._rpc_launched`). |
| `moba_effects.gd` | Statuseffekte: Verlangsamung, Betäubung, Festhalten (Root), Schild, Tempo-Schub, Rückstoß, Sprint/Sprung (Dash). |
| `moba_camera.gd` | Schräg von oben (~55°), folgt der eigenen Figur, Mausrad zoomt in Grenzen. Zuschauer folgen einem Spieler (`show_spectating`). |
| `moba_hud.gd` | Fähigkeitsleiste mit Abklingzeit-Uhr, Lebensbalken über allen Einheiten (Teamfarbe), Reichweitenanzeige beim Halten der Taste, Todes-Countdown, kleine Spielstandsleiste. |
| `moba_bot.gd` | Einfache Bot-Logik, die jeder Champion-Definition folgt (siehe 1.8). |
| `champion_def.gd`, `ability_def.gd`, `effect_def.gd` | Ressourcen-Klassen für Champions (siehe 3.5). |
| `ability_script.gd` | Basisklasse für Sonderfähigkeiten, die sich nicht per Ressource beschreiben lassen. |

Alle Spiellogik läuft **zweidimensional auf der XZ-Ebene** (Kreise, Linien, Kegel). Das ist
schnell, auf dem kopflosen Server ohne Physik-Engine verlässlich und auf allen Rechnern gleich.
Springen ist im MOBA aus (`jump_factor = 0`).

### 1.3 Netzsynchronisation (passend zum bestehenden Modell)

| Was | Wer entscheidet | Wie übertragen |
|---|---|---|
| Laufen der Champions | Client (wie überall), Server prüft | `AvatarSync`-Unterklasse mit `check` wie im Battle Royale: zu schnell, während Betäubung bewegt, durch Wände → abgelehnt. |
| Laufziel/Wegsuche | Client | Nur lokal; der Server braucht das Ziel nicht (nur bei Bots auf dem Server). |
| Fähigkeit benutzen | **Server** | Client → `rpc_server("_rpc_cast", slot, zielpunkt, ziel_id)`. Server prüft und führt aus, dann `rpc_clients("_rpc_cast_done", caster, slot, startwerte, server_zeit)` **zuverlässig**. |
| Normaler Angriff | **Server** | Client wünscht „greife Einheit X an“, Server prüft Reichweite und Angriffstempo und wiederholt den Angriff selbst, solange das Ziel gültig bleibt. |
| Geschosse | Server rechnet Treffer | Startwerte einmal zuverlässig; Clients fliegen selbst nach; Treffer kommt als Ereignis. |
| Schaden, Heilung, Tod | **Server** | Ereignisse gebündelt alle 0,05–0,1 s (wie `br_combat`), Tod/Wiederbelebung zuverlässig. |
| Leben aller Einheiten | **Server** | Leben ist Teil der Ereignisse; zusätzlich alle 0,5 s ein Abgleich (verlorenes Paket heilt sich). |
| Bewegungseffekte am eigenen Champion (Sprung, Rückstoß, Betäubung, Verlangsamung) | **Server** | Server schickt dem Besitzer „Effekt X ab Zeit T“, der Client führt ihn aus (`knockback()`, `teleport()`, `speed_factor`, `controls_enabled`), die `check`-Prüfung erlaubt dafür Spielraum. |
| Vasallen, Türme, Nexus | **Server** simuliert | Vasallen-Positionen gebündelt 10–20 Hz, auf Clients mit `StateBuffer` geglättet. Türme/Nexus stehen still, nur Leben. |

Begründung, warum die Bewegung client-autoritativ bleibt: Klick-Bewegung fühlt sich sonst bei
Verzögerung zäh an, und das bestehende Modell (inkl. Puffer gegen Windows-Hintergrund-Ruckeln)
ist erprobt. Die Server-Prüfung reicht für ein Partyspiel.

Treffer gegen Champions rechnet der Server mit den **zuletzt gemeldeten** Positionen
(`position_of` wie im Battle Royale). Wer ausweicht, sieht sich selbst schon weg, der Server
hat ihn ~0,05–0,1 s früher. Für Geschosse mit Flugzeit ist das unkritisch; bei sofortigen
Treffern (Strahl) den Trefferradius etwas großzügiger wählen.

### 1.4 Klick-Bewegung am `PlayerAvatar` ⚠ KERN (klein)

`PlayerAvatar._local_physics` liest die Richtung entweder von WASD oder – bei Bots – von
`bot_brain`. Für Klick-Bewegung braucht der **lokale Spieler** eine Richtung aus der Wegsuche.

- **Variante A, ohne Kernänderung (Empfehlung für den Anfang):** Das MOBA setzt beim eigenen
  Champion `bot = true` und `bot_brain = mover.direction`. Damit läuft die Figur genau wie ein
  Bot entlang des Weges, WASD ist aus (praktisch, denn W ist im MOBA eine Fähigkeit).
  Nachteil: zweckentfremdetes Feld; `bot` schaltet auch das Ducken ab (im MOBA egal).
  Geprüft (dev, 978e118): `avatar.bot` wird außerhalb von `player_avatar.gd` nur in einzelnen
  Minispielen gelesen, nicht im Framework. Das MOBA muss sich „ist wirklich ein Bot“ dann
  selbst merken (aus `--bot`), statt `avatar.bot` zu fragen.
- **Variante B, kleine additive Kernänderung:** `PlayerAvatar` bekommt
  `var steer: Callable` – ist es gesetzt, ersetzt es die Tastatur-Eingabe. 3–5 Zeilen,
  rückwärtskompatibel, sauberer für spätere Klick-Spiele. Mit Josh abstimmen.
- Variante C (eigene Figurenklasse ohne `PlayerAvatar`) wird **nicht** empfohlen: verdoppelt
  Animation, Synchronisation und Kosmetik.

### 1.5 Eingabe und Tasten ⚠ KERN (Projektdatei)

- Neue InputMap-Aktionen in `project.godot`: `moba_move` (Rechtsklick), `moba_select`
  (Linksklick), `ability_1` … `ability_4` (Q, W, E, R), `moba_stop` (S),
  `moba_center` (Leertaste). Das ist eine Änderung an einer gemeinsamen Datei, aber additiv.
- Sobald `aris/2068-tastenbelegung` auf dev ist, die Aktionen dort in die Liste eintragen,
  damit man sie umlegen kann. Vorher ins MOBA-Bauticket eine Notiz.
- Konflikt W = `move_forward` ist mit Variante A/B aus 1.4 egal, weil die Tastatur-Bewegung
  im MOBA aus ist.
- Wirkung „Schnellzauber“: Taste drücken wirkt sofort Richtung Maus. Taste **halten** zeigt
  vorher die Reichweite/Fläche, loslassen wirkt (eine Option in den Einstellungen ist später
  möglich). Für Party-Spieler ohne MOBA-Erfahrung am einfachsten.
- Maus bleibt sichtbar (keine `ThirdPersonCamera`, also kein Einfangen). Emotes im Spiel aus
  (`emotes_while_playing = false`, Tasten 1–8/T bleiben frei).

### 1.6 Fähigkeiten-Modell

Jede Fähigkeit hat eine **Zielart**:

| Zielart | Beispiel |
|---|---|
| `SELF` | Schild auf sich |
| `DIRECTION` (Geschoss/Linie/Kegel) | Feuerball in Mausrichtung |
| `GROUND` (Fläche an einem Ort, optional mit Verzögerung) | Meteor |
| `UNIT` (Einheit anklicken bzw. nächste zur Maus) | Heilung auf Verbündeten |
| `DASH` / `BLINK` (Bewegung zum Ort) | Sprung, Teleport |
| `AURA` (Fläche um sich, optional über Zeit) | Hymne |

Und eine Liste von **Wirkungen** (`EffectDef`), die auf getroffene Einheiten angewendet
werden: Schaden, Heilung, Schild, Verlangsamung, Betäubung, Festhalten, Rückstoß, Tempo-Schub,
Angriffstempo-Schub. Filter: Gegner / Verbündete / sich selbst / Bauwerke ja-nein.
Werte können mit der Stufe wachsen (Grundwert + Zuwachs je Stufe).

Abklingzeiten zählt der **Server**; der Client zeigt eine Vorhersage und korrigiert mit der
Server-Antwort. Kein Mana (Vereinfachung, siehe 5.6).

### 1.7 Schaden

Eine Formel, bewusst einfach: `schaden = roh * 100 / (100 + rüstung)`. Champions haben
wenig Rüstung, Türme viel Leben. Kein kritischer Treffer, keine Magieresistenz in Version 1.
Alles läuft durch `MobaArena.server_damage(ziel, menge, von)`; dort Schild, Tod, Erfahrung und
Statistik (Kills/Tode/Hilfen für Anzeige und Rekord).

### 1.8 Bots

`moba_bot.gd` (auf dem Rechner des Bots wie bei allen Bots):
- Geht mit den eigenen Vasallen die Bahn entlang, bleibt hinter dem vordersten Vasallen.
- Greift die nächste gegnerische Einheit in Reichweite an (Champions vor Vasallen, Turm nur,
  wenn eigene Vasallen drunter stehen).
- Wirkt Fähigkeiten, sobald bereit und ein passendes Ziel in Reichweite ist (Zielart aus der
  Ressource, also automatisch für jeden neuen Champion).
- Zieht sich unter 30 % Leben zum eigenen Turm zurück.
Reicht für Tests, keine kluge KI.

---

## 2. (b) Das Minispiel „Liga der Mongos“

### 2.1 Eckdaten (`info.tres`)

| Feld | Wert |
|---|---|
| `id` | `liga_der_mongos` |
| `title` | „Liga der Mongos“ |
| `description` | „Zwei Teams, eine Bahn: Schiebt mit euren Vasallen vor, zerstört den Turm und dann den Kern der Gegner.“ (1–2 Sätze) |
| `controls` | „Rechtsklick laufen/angreifen · Q W E R Fähigkeiten (halten = zielen) · S stehen · Leertaste Kamera“ |
| `supports_solo` | `false` |
| `supports_teams` | `true` |
| `max_teams` | `2` |
| `min_players` | `4` |
| `max_players` | `8` (bzw. 12 mit dem 12-Spieler-Branch) |
| `max_duration` | `480` (8 min Absicherung; Ziel ist 4–6 min) |
| `off_by_default` | Vorschlag: zuerst `true`, bis es gut getestet ist |
| `team_names/team_colors` | z. B. „Team Sonne“ (gold) und „Team Mond“ (türkis) oder Standard |
| `record` | optional: meiste Kills in einer Runde (`HIGHEST`, „Kills“) |

Ungerade Spielerzahlen (5, 7) führen heute trotzdem zu einer Solo-Runde – siehe 5.1.

### 2.2 Karte

- Eine gerade **Bahn** (~70 m lang, ~14 m breit) auf einer schwebenden Insel oder Brücke im
  bekannten Low-Poly-Stil, prozedural mit fester Saat (Seitenwände, ein paar Felsen/Büsche als
  Deckung, Lava oder Abgrund außen als Optik, nicht begehbar).
- Je Team von hinten nach vorn: **Basis** (Wiederbelebungsplatz, heilt schnell, schießt
  Gegner weg) → **Kern** (Nexus) → **ein Turm** ~20 m vor dem Kern. Dazwischen die Bahn.
- **Heilpakete**: zwei Stellen seitlich in der Mitte, alle 30 s ein Paket (ARAM-Element, hält
  das Spiel in Bewegung).
- Kein Shop, keine Rückkehr in die Basis außer durch Tod (ARAM-artig).

### 2.3 Ablauf

- Start: alle Champions in ihrer Basis, nach 5 s die erste Vasallenwelle.
- **Vasallen**: alle 20 s je Team 3 Nahkampf + 1 Fernkampf, laufen die Bahn entlang,
  greifen das Nächste an. Ab Minute 3 werden sie stärker (+ Leben, + Schaden), damit das
  Spiel zu Ende kommt.
- **Turm**: schießt auf Vasallen, auf Champions erst, wenn diese einen Champion in Reichweite
  angreifen oder keine Vasallen da sind (bekannte MOBA-Regel, im HUD erklärt).
- **Kern** ist erst angreifbar, wenn der Turm davor gefallen ist, und schießt schwach zurück.
- **Tod**: Wiederbelebung nach `4 s + 1 s je Minute Spielzeit` (gedeckelt bei 10 s) in der
  Basis. Zuschauen in der Zwischenzeit wie gewohnt.
- **Stufen**: Erfahrung durch Vasallen in der Nähe, Kills, Hilfen; Stufe 1–9, Start auf
  Stufe 3 mit Q/W/E sofort, R ab Stufe 5. Jede Stufe erhöht Leben/Schaden aus der
  Champion-Ressource. Keine Gegenstände in Version 1.

### 2.4 Siegbedingung und Wertung

- Sieg: der gegnerische **Kern** ist zerstört → `finish(make_team_ranking([sieger=1, verlierer=0]))`,
  also Sieger-Team Platz 1 (10 Punkte), Verlierer Platz 2 (7 Punkte), Punkte vergibt das
  Framework wie bei jedem Teamspiel.
- **Zeitlimit** (`force_finish()` bei `max_duration`): Wertung nach Kern-Leben in Prozent,
  dann Turm-Leben, dann Kills. Bei echtem Gleichstand teilen sich beide Platz 1
  (Framework-Regel).
- Damit es meist vor dem Limit endet: ab Minute 5 „Plötzlicher Tod“ – Türme und Kerne nehmen
  doppelten Schaden, Vasallen werden deutlich stärker. Ansage im HUD.
- **Verbindungsabbruch** (`on_player_left`): Champion verschwindet; ist ein Team leer, gewinnt
  das andere sofort. Das Team mit weniger Spielern bekommt keinen Ausgleich (Partyspiel).
- Optional `report_record()` für die meisten Kills.

### 2.5 Zuschauer und Kamera

- Eigene Kamera: schräg von oben, folgt dem eigenen Champion. Tot: Kamera bleibt auf der
  eigenen Figur bzw. Basis. Zuschauer (nicht Teilnehmer) folgen reihum einem Spieler
  (`spectate_prev/next`, `show_spectating`).

### 2.6 Darstellung (Vorgabe „Spielfigur in jedem Minispiel“)

- Jeder Champion **ist** die Blockfigur des Spielers in Spielerfarbe mit Name über dem Kopf und
  Kosmetik, dazu ein prozedural gebautes **Champion-Teil** (Schild, Schwert, Stab, Schleuder,
  Glocke) und ein **Ring unter den Füßen in Teamfarbe** (Freund/Feind sofort erkennbar),
  Lebensbalken über dem Namen.
- Vasallen: kleine, einfache Blockwesen in Teamfarbe (keine Spielfiguren nötig).
- Türme/Kern: Low-Poly-Bauwerke mit leuchtendem Kristall in Teamfarbe (Glow aus `VisualStyle`).
- Alle Effekt-Materialien beim Laden erzeugen und neue Varianten in `core/shader_warmup.gd`
  ergänzen (⚠ KERN, aber dort ausdrücklich vorgesehen).

---

## 3. (c) Fünf Start-Champions

Namen und Aussehen sind eigene Erfindungen (keine Nachbauten bestehender Spiele). Werte sind
Startwerte zum Ausbalancieren.

### 3.1 Brocken – Tank (Nahkampf)
Großer Schild am Arm. Viel Leben, langsam.
- **Q Schildwurf** (Richtung, Geschoss): Schaden + 40 % Verlangsamung 1,5 s. Abkl. 7 s.
- **W Steinhaut** (selbst): Schild über 15 % des max. Lebens für 3 s. Abkl. 12 s.
- **E Stampfer** (Fläche um sich, 3 m): kleiner Schaden + Betäubung 0,75 s. Abkl. 11 s.
- **R Lawine** (Sprung zum Ort, 8 m): beim Aufprall Schaden und Rückstoß im Umkreis 3,5 m.
  Abkl. 60 s.

### 3.2 Säbel – Kämpfer (Nahkampf)
Breites Schwert. Mittleres Leben, hält lange durch, wenn er trifft.
- **Q Wirbel** (Fläche um sich, 2,5 m): Schaden. Abkl. 6 s.
- **W Blutdurst** (selbst): 4 s lang heilen normale Angriffe um 50 % des Schadens. Abkl. 14 s.
- **E Satz** (Sprung, 6 m): kurzer Sprung zum Ort, Schaden am Ziel. Abkl. 10 s.
- **R Richtspruch** (Einheit, 4 m): großer Schaden, +50 % gegen Ziele unter 40 % Leben.
  Abkl. 50 s.

### 3.3 Zunder – Magier (Fernkampf)
Stab mit glühender Spitze. Wenig Leben, viel Flächenschaden.
- **Q Feuerball** (Richtung, Geschoss, trifft das Erste): Schaden. Abkl. 4 s.
- **W Glutfeld** (Ort, 9 m, Fläche 3 m, 0,8 s Verzögerung): Schaden + Verlangsamung.
  Abkl. 9 s.
- **E Funkensprung** (Blink, 5 m): sofortiger Teleport. Abkl. 14 s.
- **R Meteor** (Ort, 14 m, Fläche 4 m, 1,2 s Verzögerung mit Warnkreis): sehr großer Schaden.
  Abkl. 55 s.

### 3.4 Schleuder – Schütze (Fernkampf)
Große Steinschleuder. Stärkster normaler Angriff auf Distanz, zerbrechlich.
- **Q Durchschlag** (Richtung, Linie 10 m, durchdringt): Schaden an allen in der Linie.
  Abkl. 7 s.
- **W Dauerfeuer** (selbst): +60 % Angriffstempo für 4 s. Abkl. 13 s.
- **E Hechtrolle** (Sprung, 4 m): Abkl. 9 s.
- **R Riesenkiesel** (Richtung, sehr langes Geschoss 30 m): Schaden + Betäubung 1 s.
  Abkl. 60 s.

### 3.5 Pflaster – Unterstützer (Fernkampf)
Glocke an einem Stab. Heilt und schützt.
- **Q Heilwelle** (Einheit, Verbündeter oder sich, 7 m): Heilung. Abkl. 8 s.
- **W Schutzkuppel** (Ort, Fläche 3,5 m): Schild für alle Verbündeten darin. Abkl. 14 s.
- **E Fessel** (Richtung, Geschoss): Festhalten (Root) 1,25 s. Abkl. 12 s.
- **R Hymne** (Aura 8 m, 4 s): Verbündete +30 % Tempo und Heilung über Zeit. Abkl. 70 s.

### 3.6 Champion-Vergabe

- ARAM-artig **zufällig**: Der Server würfelt pro Team ohne Doppelte (Saat aus der Runde),
  sodass jedes Team möglichst eine Mischung hat. Mit mehr Spielern pro Team als Champions
  (2 × 6 mit 12 Spielern) gibt es Doppelte.
- Vorstellung: Die ersten 5 s der Runde zeigt das HUD „Du bist **Zunder** (Magier)“ mit den
  vier Fähigkeiten groß. Eine **Wahlphase** (wie in echten MOBAs) wäre länger und braucht
  zusätzliche Zeit vor dem Countdown → offen (5.7).
- Im Ladescreen (Intro, 5–7 s) steht nur die allgemeine Steuerung; die Champion-Zuteilung steht
  zu dem Zeitpunkt schon fest und könnte dort angezeigt werden, wenn `setup()` sie vor dem
  Ladescreen-Ende an die Clients schickt.

### 3.7 Weitere Champions hinzufügen (auch ohne Programmieren)

Champions sind **Ressourcen** (`.tres`), im Godot-Editor über den Inspector ausfüllbar:

```
minigames/liga_der_mongos/champions/
    zunder.tres            # ChampionDef
    zunder_q.tres ...      # AbilityDef (oder direkt eingebettet)
core/moba/champions.gd     # Liste, wie MinigameRegistry: eine Zeile pro Champion
```

`ChampionDef` (Felder):
- `id`, `name`, `role` (Tank, Kämpfer, Magier, Schütze, Unterstützer), `description`
- `accessory` (Auswahl aus vorhandenen prozeduralen Teilen: Schild, Schwert, Stab, Schleuder,
  Glocke … – neue Teile brauchen einmal Code), `accent_color`
- Grundwerte und Zuwachs je Stufe: `health`, `health_per_level`, `armor`,
  `attack_damage`, `attack_damage_per_level`, `attack_range`, `attacks_per_second`,
  `move_speed`
- `attack_projectile` (Nahkampf oder Geschoss mit Tempo/Farbe)
- `abilities`: genau vier `AbilityDef` (Q, W, E, R)

`AbilityDef` (Felder):
- `name`, `description` (für HUD und Tooltip), `symbol` (Zeichen/Farbe fürs Icon,
  prozedural gezeichnet), `cooldown`, `range`, `unlock_level`
- `targeting` (siehe 1.6), `radius`/`width`, `delay`, `duration`
- `projectile_speed`, `pierce`
- `effects`: Liste von `EffectDef` (`kind`, `amount`, `amount_per_level`, `duration`,
  `affects` = Gegner/Verbündete/selbst/Bauwerke)
- `script_override` (optional): eigene Klasse (`ability_script.gd`) für Sonderfälle, die das
  Baukastensystem nicht abdeckt. Dann ist doch Code nötig.

Dokumentiert wird das in einem README-Abschnitt „Liga der Mongos: neuen Champion
anlegen“ (Schritt für Schritt: Ressource duplizieren, Werte ändern, in die Liste eintragen,
mit Bots testen). Ein kleines Prüfwerkzeug (`tools/moba_check.gd`) meldet beim Start
unvollständige Champions (fehlende Fähigkeit, Abklingzeit 0, unbekanntes Teil).

---

## 4. (d) Bauschritte (je ein späteres Ticket)

Reihenfolge = empfohlene Abfolge. „Abh.“ = muss vorher fertig sein.

| # | Ticket | Inhalt | Abh. | Größe |
|---|---|---|---|---|
| 1 | **Abstimmung mit Josh** | Entscheidungen zu 5.1 (Team-only), 1.1 (Ort `core/moba`), 1.4 (Variante A/B), 1.5 (InputMap). Kein Code. | – | klein |
| 2 | Framework: Team-only-Minispiele | Registry/GameManager wählen ein Spiel mit `supports_solo = false` nur, wenn eine gültige Team-Aufteilung existiert (5.1). Test mit 4/5/6/7/8 Spielern. | 1 | klein |
| 3 | MOBA-Grundgerüst + Klick-Bewegung | `moba_arena`, `moba_input`, `moba_pathing` (AStarGrid2D), `moba_mover`, `moba_camera`; Testkarte als Test-Minispiel (`TEST_MINIGAMES`). Figuren laufen per Rechtsklick um Hindernisse. | 1 | mittel |
| 4 | Einheiten, Leben, normaler Angriff | `moba_unit`, `server_damage`, Lebensbalken, Angriff per Rechtsklick auf Gegner, Tod/Wiederbelebung, `AvatarSync` mit `check`. | 3 | mittel |
| 5 | Fähigkeiten-Baukasten | `ability_def`/`effect_def`, Zielarten, Abklingzeiten, Geschosse, Statuseffekte, Reichweitenanzeige, HUD-Leiste. Ein Test-Champion. | 4 | groß |
| 6 | Champion-Ressourcen + 5 Champions | `champion_def`, Liste, Zubehör-Meshes, die fünf Champions aus Kapitel 3, Zufallsvergabe, Vorstellung im HUD. | 5 | mittel |
| 7 | Karte, Türme, Kern, Vasallen | Bahn prozedural, Basis, Turm-/Kern-Logik, Vasallenwellen mit `StateBuffer`, Heilpakete. | 4 (5 für Turmgeschosse) | groß |
| 8 | Minispiel „Liga der Mongos“ | `info.tres`, Siegbedingung, Zeitlimit, Plötzlicher Tod, Stufen/Erfahrung, Wertung, `on_player_left`, Zuschauen, Eintrag in `MINIGAMES` (`off_by_default`). | 2, 6, 7 | mittel |
| 9 | Bots | `moba_bot.gd`; Botlauf 4 und 8 Spieler (`tools/test_run.sh`). | 6, 7 | mittel |
| 10 | Feinschliff + Doku | Sounds (`Sfx`), Effekte, `shader_warmup.gd`, Ausbalancieren, README-Abschnitte (Spiel + „neuen Champion anlegen“), Modus-Bild `assets/modi/liga_der_mongos.webp`, Patchnotes. | 8, 9 | mittel |
| 11 | Tastenbelegung einbinden | MOBA-Aktionen in `core/keybinds.gd` eintragen. | 3 und Merge von `aris/2068` | klein |
| 12 | (später) 12 Spieler | Prüfen mit 2 × 6, Doppelte Champions, Bandbreite. | 8 und Merge von `aris/2064` | klein |

Parallel möglich: 6 und 7 (nach 5 bzw. 4), 11 jederzeit nach 3.
Schritt 2 ist unabhängig vom Rest und könnte als Erstes kommen.

---

## 5. (e) Risiken und offene Fragen

### 5.1 ⚠ KERN: Spiele nur im Team, ungerade Spielerzahlen
Heute filtert `MinigameRegistry._fitting()` nur nach `min_players/max_players`. Findet
`GameManager._choose_team_count()` keine gültige Aufteilung, wird **solo** gespielt – auch
wenn `supports_solo = false`. Mit 5 oder 7 Spielern käme „Liga der Mongos“ also als
Solo-Runde (ohne Teams), was das Spiel nicht kann.
- **Variante 1 (Empfehlung, kleine Kernänderung):** `_fitting()` nimmt ein Minispiel mit
  `supports_solo = false` nur, wenn `Teams.valid_team_counts(spielerzahl)` mit `max_teams`,
  `team_size` und `team_sizes` mindestens eine Aufteilung liefert. ~10 Zeilen, nützt jedem
  späteren Team-only-Spiel. Das gleiche gilt für `any_playable()` und das Menü „Modi &
  Mutationen“ (Anzeige „passt nicht zur Spielerzahl“).
- **Variante 2 (ohne Kernumbau):** `off_by_default = true`, und das Minispiel teilt bei leeren
  `teams` selbst in zwei ungleiche Teams (z. B. 3 gegen 2, das kleinere bekommt +20 % Leben)
  und liefert die Rangliste direkt als `[[sieger_ids], [verlierer_ids]]`. Funktioniert, aber
  die Ansage/Auslosung zeigt „Solo“ und widerspricht dem Wunsch „immer gerade Zahl“.
- **Variante 3 (ohne Kernumbau, minimal):** Bei leeren Teams sofort `finish([players])`
  (alle Platz 1) mit Hinweis. Nur als Notbremse.

### 5.2 ⚠ KERN (klein): Klick-Bewegung im `PlayerAvatar`
Siehe 1.4. Variante A (bot_brain) ohne Änderung, Variante B (`steer`-Callable) additiv.

### 5.3 ⚠ KERN (additiv): Neuer Ordner `core/moba/`, Aktionen in `project.godot`,
Einträge in `core/shader_warmup.gd`
Keine bestehende Logik ändert sich, aber gemeinsame Dateien/Ordner. Variante ohne Kern: alles
zunächst unter `minigames/liga_der_mongos/`.

### 5.4 Rundendauer im Party-Rahmen
Alle anderen Minispiele dauern 1–3 Minuten; ein MOBA braucht realistisch 4–6. Bei gleicher
Punktzahl (10/7) dominiert es eine Partie zeitlich. Vorschläge: Ziel 4–5 min mit Plötzlichem
Tod ab Minute 4–5, `max_duration` 480 s; ggf. nur einschalten, wenn der Spielleiter will
(`off_by_default`). **Frage an Niklas:** Welche Dauer ist gewünscht?

### 5.5 Netz und Server-Last
- Vasallen: bis ~30 Einheiten gleichzeitig, 10–20 Hz, Position als 2 × float16-artig
  gerundete Werte → wenige kB/s je Client, unkritisch. Grenze im Code (Höchstzahl Vasallen).
- Treffer mit leicht veralteten Positionen (5–10 cm bei 20 Hz) – für ein Partyspiel ok.
- Pfadsuche auf dem Server nur für Vasallen und Server-Bots; Raster klein halten.
- Risiko: zu viele zuverlässige RPCs bei Teamkämpfen → Ereignisse bündeln (wie `br_combat`).

### 5.6 Umfang
Bewusst weggelassen in Version 1: Mana, Gegenstände/Shop, Gold, Beschwörerzauber (Flash),
Nebel des Krieges, Unsichtbarkeit, mehrere Bahnen, Dschungel. Jeder Punkt wäre ein eigenes
späteres Ticket. **Frage an Niklas:** Fehlt davon etwas, das für das „MOBA-Gefühl“ nötig ist
(am ehesten ein Sprint-/Flash-Zauber auf D oder F)?

### 5.7 Champion-Vergabe
Zufall (ARAM) vs. Wahlphase. **Frage an Niklas:** Zufall reicht, oder kurze Wahl
(z. B. 10 s, erst im Spiel, kostet Spielzeit) bzw. ein „Neu würfeln“ pro Spieler?
**Entschieden (Niklas, 15.12.):** Man soll seinen Champion vorher wählen können. Umgesetzt: 15 s
Wahl vor der Runde, die Spielzeit läuft erst danach, wer nicht wählt, bekommt einen zufälligen
(siehe `docs/minigames.md`, „Liga der Mongos“).

### 5.8 Steuerung für Gelegenheitsspieler
MOBA-Steuerung ist für Party-Mitspieler ohne Vorwissen ungewohnt. Gegenmittel: Schnellzauber
mit Reichweitenanzeige, große Fähigkeits-Symbole mit Taste, Turm-Regel im HUD, Linksklick
als zweite Lauftaste? **Frage an Niklas/Josh:** Rechtsklick-Laufen wie im Vorbild, oder
zusätzlich/statt dessen WASD-Laufen (wäre technisch einfacher, Maus nur zum Zielen)?
Der Baukasten kann beides; Einstellungsschalter möglich.

### 5.9 Abhängige offene Branches
`aris/2064-zwoelf-spieler` und `aris/2068-tastenbelegung` sind nicht auf dev. Der Plan
funktioniert ohne beide; nach ihrem Merge sind Schritte 11 und 12 nötig. Konflikte sind in
`project.godot` (Aktionen) und `minigame_info.gd` (Bereich 1–12) möglich, aber klein.

### 5.10 Godot-Werkzeuge
Auf dem Server ohne Grafikkarte nur kopflose Bot-Läufe und Software-Screenshots
(`tools/software_grafik.sh` falls vorhanden). `AStarGrid2D` statt `NavigationServer3D` auch
deshalb, weil es ohne Backen und ohne Threads auf dem dedizierten Server sicher gleich läuft.

---

## Zusammenfassung der Fragen

An **Josh** (Architektur):
1. Team-only-Minispiele: Darf `_fitting()`/`any_playable()` Spiele mit `supports_solo = false`
   ohne gültige Teamaufteilung ausfiltern (5.1, Variante 1)?
2. Gemeinsamer Baukasten in `core/moba/` oder vorerst im Minispiel-Ordner (1.1)?
3. Klick-Bewegung: `bot_brain`-Trick (keine Änderung) oder kleines `steer`-Callable im
   `PlayerAvatar` (1.4)?
4. Neue InputMap-Aktionen in `project.godot` in Ordnung (1.5)?

An **Niklas** (Spiel):
1. Rundendauer: 4–5 min ok, oder kürzer (5.4)? Anfangs `off_by_default`?
2. Zufällige Champions (ARAM) oder Wahl/Neu würfeln (5.7)?
3. Rechtsklick-Laufen wie im Vorbild oder WASD (5.8)?
4. Fehlt für Version 1 etwas aus der Weglass-Liste, z. B. ein Flash-Zauber (5.6)?
5. Passen die fünf Champions (Namen, Rollen) als Start?
