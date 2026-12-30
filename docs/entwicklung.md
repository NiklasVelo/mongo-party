# Entwicklung

Starten, lokal testen, Kommandozeile und ein neues Minispiel anlegen. Framework (Runden, Rekorde, Mutationen …): [framework.md](framework.md); Bauen und Release: [release.md](release.md).

## Ordnerstruktur

```
core/        Autoloads (NetworkManager, GameManager), Hauptszene, Minispiel-Basisklasse,
             Registry und Hilfsskripte
core/character/  Spielfigur (Character), steuerbare Figur (PlayerAvatar),
             Bewegungs-Sync (AvatarSync) und Third-Person-Kamera
core/props/  wiederverwendbare Modelle (z. B. Sessel)
assets/fragen/   Fragen der Wissensabfrage (JSON) mit Formatbeschreibung
assets/kosmetik/ Hüte, Haare, Masken, Bärte, Kleidung, Schuhe und Autos (je eine JSON-Datei, siehe docs/kosmetik.md)
assets/emotes/   Emotes (je eine JSON-Datei, siehe docs/emotes.md)
locale/      Übersetzungen (je Sprache ein Ordner mit JSON-Dateien, siehe docs/sprachen.md)
assets/klavier/  Stücke für Klavier-Hero (je ein Ordner, siehe docs/klavier.md)
docs/tests.md   Test-Suite: Standardlauf und langer Lauf (`tools/tests.sh`)
docs/bots.md    Testbots: Stärke (`--bot-staerke`), Verhalten je Minispiel, offene Punkte
tools/       Hilfsskripte (z. B. Fragen prüfen)
lobby/       Lobby-Screen
ui/          Hauptmenü und Runden-Overlay (Intro, Countdown, Ergebnisse, Endstand)
minigames/   ein Unterordner pro Minispiel
```

## Starten

Godot muss im `PATH` liegen (Befehl `godot`). Alle Befehle werden im Projektordner ausgeführt.
Nach dem ersten Auschecken einmal importieren, d. h. das Projekt im Editor öffnen oder
`godot --headless --import` ausführen.

Argumente für das Spiel stehen **nach `--`**. So kommen sie nicht mit Godots eigenen
Argumenten in Konflikt.

### Dedizierter Server (der Normalfall)

```bash
godot --headless --path . -- --server              # Port 7777
godot --headless --path . -- --server --port 9000  # anderer Port
```

Der Server hat kein Fenster und gibt nur Log-Zeilen aus. Beenden mit `Strg+C`.

Wie man den Server auf einem eigenen Rechner dauerhaft betreibt, steht unter
[Bauen und Release](release.md).

### Client

```bash
godot --path .
```

Im Hauptmenü Name, Server-IP und Port eintragen und auf **Beitreten** klicken.
Name, IP und Port werden für das nächste Mal gespeichert.

### Host (Spieler ist gleichzeitig Server – zum lokalen Testen)

Im Hauptmenü auf **Hosten** klicken. Andere treten mit deiner IP bei.
Verlässt der Host das Spiel, landen alle anderen mit einer Meldung im Hauptmenü.

## Tests

`tools/tests.sh` startet alle Tests parallel, der Standardlauf dauert wenige Minuten (jedes Minispiel
mit bis zu 12 Spielern, Kernlogik, Kosmetik, Speicherstände, Patchnotes). `tools/tests.sh --lang`
nimmt die Netztests über das echte Netz und alle Spielerzahlen dazu. Neue Tests landen von selbst im
Standardlauf; Einzelheiten und Markierung als „lang“: [`docs/tests.md`](tests.md).

## Lokal mit mehreren Instanzen testen

Einfach mehrere Godot-Prozesse auf einem PC starten. Alle verbinden sich mit `127.0.0.1`.
Für schnelleres Testen gibt es Entwickler-Argumente:

| Argument            | Wirkung                                                        |
|---------------------|----------------------------------------------------------------|
| `--name NAME`       | Name vorausfüllen                                              |
| `--join [IP]`       | sofort beitreten (ohne IP: 127.0.0.1)                          |
| `--host`            | sofort hosten                                                  |
| `--address HOST`    | Serveradresse vorausfüllen, ohne beizutreten (nutzt der Launcher) |
| `--port N`          | Port (Server, Host und Client)                                 |
| `--auto-ready`      | in der Lobby automatisch „Bereit“ drücken                      |
| `--auto-start [N]`  | als Spielleiter automatisch starten, sobald alle bereit sind (und mindestens N Spieler da sind) |
| `--autoquit SEK`    | Instanz nach SEK Sekunden beenden (für automatische Tests)     |
| `--bot`             | Client spielt automatisch (Minispiele, die das unterstützen), als Gast ohne Konto |
| `--bot-staerke S`   | zu `--bot`: `leicht`, `mittel` (Standard) oder `schwer`; Reaktion, Treffer-/Fehlerquote, Zielfehler, Tempo (siehe docs/bots.md) |
| `--probe`           | gilt überall als Neuling: Modi mit Probephase beginnen mit der Probe (auch mit `--bot`, siehe docs/framework.md, „Probephase“) |
| `--open-wardrobe`   | Reiter „Spind“ im Hauptmenü gleich öffnen                      |
| `--open-battle-pass` | Reiter „Battle Pass“ im Hauptmenü gleich öffnen                |
| `--lobby-tab ID`    | in der Lobby gleich den Reiter `spind`, `shop` oder `pass` öffnen |
| `--unlock-all`      | alle Kosmetiks frei (nur Editor/Debug-Build, z. B. experimenteller Build; zum Tragen auch beim Server angeben) |
| `--auto-emote [ID]` | alle 2 s ein (zufälliges) Emote machen und empfangene ins Log schreiben |
| `--screenshots DIR` | jede Sekunde einen Screenshot nach DIR speichern               |

Nur für den Server (bzw. Host):

| Argument            | Wirkung                                                        |
|---------------------|----------------------------------------------------------------|
| `--server-lang ID`  | Serversprache: Sprache der gemeinsamen Wörter und Stimmen, Standard `de` (docs/sprachen.md) |
| `--rounds N`        | Standard-Rundenzahl in der Lobby                               |
| `--records DATEI`   | Rekorde in dieser Datei führen (voller Pfad), z. B. für Testläufe |
| `--quick`           | Intro, Ergebnis usw. dauern nur 1 Sekunde                      |
| `--course N`        | Jump and Run: Strecke 0, 1 oder 2 erzwingen; Seifenkistenrennen: 0 bis 3 |
| `--track ID`        | Klavier-Hero: dieses Stück erzwingen (Server und alle Clients)  |
| `--map ID`          | Verstecken: diese Karte erzwingen, `hof`, `wald` oder `stadt`; Chaos-Minigolf: `wiese`, `reichstag` oder `schloss` (Server und alle Clients) |
| `--chase-cam`       | Flieger: eigenes Flugzeug von außen zeigen                      |
| `--lang ID`         | eigene Sprache, z. B. `--lang en`, auch unfertige (docs/sprachen.md); nicht zu verwechseln mit `tools/tests.sh --lang` |
| `--no-intro`        | Einleitung (Logo, Kamerafahrt, Titel) beim Start überspringen   |
| `--accounts-url URL` | anderen Konto-Dienst nehmen (Standard `https://konten.halluzinator.de`), z. B. den Testdienst aus `tools/konten_dev.sh` |
| `--test-account NAME` | Nur Testläufe mit Konten: legt im Testdienst ein Konto „NAME <Zahl>“ an (nur im Speicher) und tritt damit bei; auch für `--bot`. |
| `--open-shop`       | Reiter „Shop“ im Hauptmenü gleich öffnen |
| `--create-round` / `--join-round CODE` | private Runde erstellen (Code steht im Log) bzw. mit Code beitreten, z. B. mit `--test-account` (docs/private-runden.md) |
| `--join-server ID` | über die Server-ID beitreten; sie steht im Log eines fremden Servers (docs/plan-konten.md, „Server-ID“) |
| `--allow-bots`      | Server mit Konten: Gäste ohne Konto (Testbots) zulassen. Nie auf dem echten Server. |
| `--server-key-file PFAD` | Server mit Konten: Schlüssel eines offiziellen Servers (`mongo-konten server-neu NAME ADRESSE…`). Ein Schlüssel aus der Serverliste (`mongo-server-…`, docs/serverliste.md) macht ihn zu einem selbst betriebenen. Ohne ihn ist der Server inoffiziell und meldet sich selbst beim Konto-Dienst an (aus dem Editor nur mit `--accounts-url`). |
| `--server-config DATEI` | Einstellungsdatei eines selbst betriebenen Servers, mit `--server` (docs/server-hosten.md); `--port` und `--server-key-file` gehen vor |
| `--stop-file DATEI` | mit `--server`: beendet sich sauber, sobald diese Datei erscheint (docs/serverliste.md, „Serverpaket“) |
| `--test-minigames`  | auch Test-Minispiele aus `TEST_MINIGAMES` auswählen (derzeit keine) |
| `--mutation ID`     | diese Mutation erzwingen, z. B. `--minigame tasten_duell --mutation zufallstasten`; `--mutation aus` = nie eine |
| `--vote an` / `--vote aus` | vor jeder Runde bzw. nie über das Minispiel abstimmen (sonst 50 %; mit `--quick` oder `--minigame` nie) |
| `--bauzeit S` | Brückenbauer: kürzere Bauzeit zum Testen; `--map wald` wählt die Karte |
| `--modes ID,ID`     | nur diese Minispiele sind eingeschaltet (wie im Menü „Modi & Mutationen“) |
| `--minigame ID`     | immer dieses Minispiel spielen, z. B. `--minigame wissensabfrage` |
| `--mode solo` / `--mode team` | Solo bzw. Team erzwingen statt auszulosen (Team geht dann schon ab 2 Spielern). Ohne den Schalter ist die letzte Runde immer solo, bei `--rounds 1` also jede |
| `--team-size N`     | nur Teams dieser Größe, z. B. `--mode team --team-size 3`       |
| `--team-match N`    | Team-Modus mit N Teams von Anfang an; Bots gehen von selbst ins kleinste Team (docs/framework.md, „Team-Modus“) |
| `--net-sync MODUS`  | Netz-Sync: alle Minispiele mit Vorhersage in diesem Modus (`aus`, `interpolation`, `extrapolation`, `hybrid`; `standard` = Standard je Minispiel) |
| `--net-sync-debug`  | Netz-Sync: Messwerte und Geister an (auch im Log der Clients) |
| `--potato-raw`      | Heiße Kartoffel: Server prüft Berührungen mit Rohwerten |

Beispiel: 1 Server, 1 Fenster für dich und 2 Bots ohne Fenster:

```bash
godot --headless --path . -- --server &
godot --headless --path . -- --join --name Bot1 --auto-ready --bot &
godot --headless --path . -- --join --name Bot2 --auto-ready --bot &
godot --path . -- --join --name Josh
```

Alle Hintergrundprozesse beenden: `pkill -f "godot --headless"`.

Im Editor geht das auch: Menü *Debug → Customize Run Instances…*. Dort mehrere Instanzen
aktivieren, z. B. 3. Beim Starten (F5) öffnen sich dann 3 Fenster: in einem hosten, in den
anderen beitreten. Pro Instanz lassen sich dort auch Argumente wie `--join --name Bot1` eintragen.

## Ein neues Minispiel hinzufügen

Das Framework selbst musst du nicht anfassen. Vorlage: `minigames/tasten_duell/`.

1. **Ordner anlegen:** `minigames/mein_spiel/`
2. **Skript** `mein_spiel.gd` anlegen, das von `Minigame` erbt:

   ```gdscript
   extends Minigame

   func setup(players: Array[int], teams: Array) -> void:
       # Level und Spielfiguren aufbauen (läuft während des Intros auf allen Rechnern).
       pass

   func start() -> void:
       # Countdown ist vorbei, das Spiel läuft.
       pass

   func on_player_left(id: int) -> void:
       # Nur Server: Spieler hat die Verbindung verloren -> z. B. ausscheiden lassen.
       # Kommt nie vor start(): Wer im Ladescreen oder Countdown geht, wird gleich nach start() gemeldet.
       # is_last_party() sagt, ob nur noch ein Spieler bzw. Team da ist: dann möglichst selbst enden.
       # Sonst beendet das Framework die Runde nach GameManager.ALONE_TIME (12 s), außer min_players ist 1.
       pass

   # Irgendwann auf dem Server: Rangliste übergeben, das Framework vergibt die Punkte.
   #   finish([[sieger_id], [zweiter_id], [dritter_a, dritter_b]])
   # oder aus Punktzahlen (funktioniert auch im Team-Modus automatisch):
   #   finish(make_ranking({ id_a: 12, id_b: 7 }))
   # Mit eigenem Siegerbild stattdessen finish_after(...): Die Ergebnistafel kommt dann 3 s später (docs/framework.md).
   ```

3. **Szene** `mein_spiel.tscn` anlegen. Der Wurzelknoten ist ein `Node3D` mit dem Skript.
   **Die Spielfiguren gehören immer dazu** (siehe „Die Spielfigur“): entweder
   `AvatarSync` für Lauf-Spiele oder einzelne `Character`-Instanzen.
   Die Szene bringt alles selbst mit: Kamera, Licht, `WorldEnvironment` und ein HUD als
   `CanvasLayer`. Dadurch kann jedes Minispiel seine eigene Kamera haben
   (Third-Person, First-Person, fest, …).
4. **Info-Ressource** `info.tres` anlegen (im Editor: Rechtsklick → Neu → Ressource →
   `MinigameInfo`) und ausfüllen: `id`, `title`, `description`, `controls`, `scene_path`,
   `supports_solo`, `supports_teams`, `min_players`, `max_players` und
   `max_duration`, optional `max_teams`, `team_size` (feste Teamgröße, z. B. 2),
   `team_sizes` (mehrere erlaubte Größen, z. B. 2 und 3; geht keine auf, wird solo gespielt),
   `uneven_teams` (Teams dürfen sich um einen Spieler unterscheiden, das Spiel gleicht selbst aus),
   `uneven_team_match` (dasselbe, aber nur im Team-Modus der Partie), `team_match_variant` (Solo-Minispiel mit eigenen
   Team-Regeln im Team-Modus, siehe `docs/framework.md`, „Team-Modus“).
   Reine Team-Minispiele (`supports_solo = false`) wählt die Auswahl (`MinigameRegistry.pick`) nur, wenn sich die
   Spielerzahl gleichmäßig auf ihre Teams aufteilen lässt (`MinigameInfo.is_team_blocked`); bleibt sonst nichts übrig, gilt die Sperre nicht.
   Im Team-Modus der Partie entscheiden dieselben Felder, ob es zu den festen Teams passt (`docs/framework.md`, „Team-Modus“).
   `emotes_while_playing` (siehe „Emotes“) und `off_by_default` (anfangs ausgeschaltet, kommt
   erst dran, wenn der Spielleiter es im Menü „Modi & Mutationen“ einschaltet; zurzeit nutzt es kein Modus).
   Tippen, hören oder raten alle gemeinsam Wörter, gehört `content_languages` dazu ([sprachen.md](sprachen.md#minispiele-mit-sprachinhalt)).
   In der Regel gilt `max_players = 12` (so viele lässt der Server zu); mit 2 bis 12 Spielern prüft es
   `godot --headless --path . res://tools/zwoelf_test.tscn`, über das echte Netz `tools/zwoelf_lauf.sh`.
   `max_duration` ist eine Absicherung: Danach beendet das Framework das
   Minispiel zwangsweise.
5. **Registrieren:** den Pfad der `info.tres` in `MINIGAMES` in
   `core/minigame_registry.gd` eintragen.
6. **Bild fürs Menü** nach `assets/modi/<id>.webp` legen (siehe „Bilder im Menü“).
7. **Ladescreen:** Kurztext (ein, zwei Sätze, Ziel mit `*…*` markiert) in `assets/ladeclips/tipps.json`
   eintragen, auch je Mutation, und den Clip aufnehmen: Zeile in der Liste von `tools/lade_clips.sh`,
   dann `tools/lade_clips.sh <id>` (`docs/framework.md`, „Lade-Clips“). Ohne Text ist
   `tools/ladeclips_test.tscn` rot; ohne Clip zeigt der Ladescreen das Menübild. Fertig.

**Prüfliste: in 10 Sekunden verstanden** (Maßstab U-Boot im Dunkeln, `docs/konzept-verstaendlichkeit.md`):
ein Ziel und eine sichtbare Zahl, höchstens drei Tasten in der Hinweiszeile, eine neue Idee statt fünf,
was man in den ersten Sekunden braucht, steht **im Spiel** (nicht nur im Ladescreen), jede Regel wird
in dem Moment erklärt, in dem sie zum ersten Mal zuschlägt, und Fehler kosten wenig Zeit. Für mehr als
eine Handvoll Regeln die Bausteine aus `minigames/shared/game_help.gd` nehmen (`docs/framework.md`,
„Hilfen im Spiel“).

**Netzwerk-Hilfen in `Minigame`:**

| Funktion                        | Zweck                                                      |
|---------------------------------|------------------------------------------------------------|
| `is_server()`                   | Läuft dieser Code auf dem Server?                          |
| `is_participant(id)`            | Spielt der Spieler (Standard: man selbst) diese Runde mit? |
| `rpc_server(&"methode", ...)`   | Client → Server (z. B. Eingaben); klappt auch als Host     |
| `get_sender_id()`               | Absender in einer per `rpc_server` aufgerufenen Methode    |
| `rpc_clients(&"methode", ...)`  | Server → alle Clients, die die Runde sehen                 |
| `make_ranking(werte)`           | Rangliste aus Punktzahlen pro Spieler (im Team-Modus summiert) |
| `make_team_ranking([a, b])`     | Rangliste aus einem Wert pro Team                          |
| `is_team_mode()`                | Wird diese Runde im Team gespielt?                         |
| `report_record([id], wert)`     | Wert für den ewigen Rekord melden (siehe „Rekorde“)        |
| `report_board(id, wert)`        | Wert für die Bestenliste melden (siehe „Rekorde“)          |
| `get_team_of(id)`               | Team-Index eines Spielers (-1 = kein Team)                 |
| `can_capture_mouse()`           | Darf die Maus gefangen werden (Spiel läuft, kein Menü)?    |

Methoden, die per RPC aufgerufen werden, brauchen eine Annotation, z. B.
`@rpc("any_peer", "call_remote", "reliable")` für Client → Server und
`@rpc("authority", "call_remote", "reliable")` für Server → Clients.
Für häufige Positionsupdates nimmst du `"unreliable"`.

**Wichtig:** Der Server ändert seinen eigenen Zustand direkt und benachrichtigt mit
`rpc_clients` nur die anderen. Im Host-Modus ist der Server gleichzeitig ein Spieler und
sieht die Änderung damit sofort.

**Zuschauer:** Spieler, die nicht in `players` stehen, schauen zu. Das sind Spieler, die
während des Intros beigetreten sind. Wer später kommt, sieht bis zur nächsten Runde
einen Wartebildschirm.
