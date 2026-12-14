# Mongo Party

3D-Low-Poly-Multiplayer-Partyspiel für 1–12 Spieler, gebaut mit **Godot 4.7** und GDScript.
Das Spiel läuft auf einem **zentralen Server**, mit dem sich alle Spieler verbinden.

> Stand: Lobby, Netzwerk, Runden-Framework mit Solo/Team-Auslosung, Spielfigur, Intro,
> Siegerehrung und die Minispiele „Plattform-Fallen“, „Wissensabfrage“, „Lampenfieber“,
> „Scharfschützen“, „Jump and Run“, „Flieger“, „Sumo-Ring“, „Verstecken“,
> „Malerei-Arena“, „Kartrennen“, „Bodenlava“, „Heiße Kartoffel“, „Kritzel-Raten“, „Spelling Bee“,
> „Showdown“, „Seifenkistenrennen“, „Lasertag“, „Klavier-Hero“, „Fast Typers“, „Sniper vs Runner“,
> „Tasten-Duell“, „Mongo Date“, „Pferderennen“, „Mongo Royale“, „Tung Tung Tung Sahur“, „Woolblock“, „Mongo Fighters“, „Kaiju-Alarm“, „Kissenschlacht“, „Mongo-Panzer“, „Ritterturnier“, „Liga der Mongos“ (anfangs ausgeschaltet), „Rocket Mongos“, „Flugzeuge abschießen“, „Piratenschiffe“, „Mongo-Mechs“, „Stichfest“, „Mongo-Börse“, „Leck im U-Boot“, „Brückenbauer“, „Pointen-Battle“, „Mongo-Imbiss“, „Mongo-Küche“, „Schleuder-Mongos“, „Mongo-Taktik“, „Chaos-Minigolf“, „U-Boot im Dunkeln“ und „Schwerkraft-Billard“.

## Ordnerstruktur

```
core/        Autoloads (NetworkManager, GameManager), Hauptszene, Minispiel-Basisklasse,
             Registry und Hilfsskripte
core/character/  Spielfigur (Character), steuerbare Figur (PlayerAvatar),
             Bewegungs-Sync (AvatarSync) und Third-Person-Kamera
core/props/  wiederverwendbare Modelle (z. B. Sessel)
assets/fragen/   Fragen der Wissensabfrage (JSON) mit Formatbeschreibung
assets/kosmetik/ Hüte, Haare, Masken, Bärte, Schuhe und Autos (je eine JSON-Datei, siehe docs/kosmetik.md)
assets/emotes/   Emotes (je eine JSON-Datei, siehe docs/emotes.md)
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
[Bauen und Deployen](#bauen-und-deployen).

### Client

```bash
godot --path .
```

Im Hauptmenü Name, Server-IP und Port eintragen und auf **Beitreten** klicken.
Name, IP und Port werden für das nächste Mal gespeichert.

### Host (Spieler ist gleichzeitig Server – zum lokalen Testen)

Im Hauptmenü auf **Hosten** klicken. Andere treten mit deiner IP bei.
Verlässt der Host das Spiel, landen alle anderen mit einer Meldung im Hauptmenü.

## Bauen und Deployen

### Voraussetzungen

- Godot **4.7.2** (genau diese Version, Client und Server müssen gleich sein).
- Die passenden **Export-Vorlagen** („Export Templates“) einmalig installieren:
  im Editor unter *Editor → Export-Vorlagen verwalten → Herunterladen und installieren*.
  Ohne Editor: `Godot_v4.7.2-stable_export_templates.tpz` von godotengine.org laden, entpacken
  und den Inhalt des Ordners `templates/` nach
  `~/.local/share/godot/export_templates/4.7.2.stable/` kopieren
  (Windows: `%APPDATA%\Godot\export_templates\4.7.2.stable\`).

Die Exporteinstellungen liegen in `export_presets.cfg` (Presets „Linux“ und „Windows“).
Linux: Die Spieldaten sind in die Datei eingebettet (**eine Datei**). Windows: `MongoParty.exe`
plus `MongoParty.pck` daneben. Grund: Eine Exe mit eingebetteten Daten melden Chrome und
Windows Defender oft fälschlich als Virus; so ist die Exe die offizielle Godot-Vorlage, in der
nur Icon und Versionsangaben ersetzt sind. Zum Weitergeben beide Dateien zippen:

```bash
cd build && python3 -c "import zipfile; z = zipfile.ZipFile('MongoParty-Windows.zip', 'w', zipfile.ZIP_DEFLATED); [z.write('windows/' + f, 'MongoParty/' + f) for f in ('MongoParty.exe', 'MongoParty.pck')]"
```
Die Fragen und die Kosmetik (`assets/fragen/*.json`, `assets/kosmetik/*.json`) werden automatisch mit exportiert.

### Bauen für Linux und Windows

```bash
godot --headless --import                     # einmalig nach dem Auschecken
mkdir -p build/linux build/windows
godot --headless --export-release "Linux"   build/linux/MongoParty.x86_64
godot --headless --export-release "Windows" build/windows/MongoParty.exe
```

Beides geht von Linux aus; für Windows ist kein Windows-Rechner nötig. Der Ordner `build/`
steht in `.gitignore`. Die fertigen Dateien an die Mitspieler weitergeben; sie starten sie
einfach per Doppelklick (Linux: vorher `chmod +x MongoParty.x86_64`).

### Icon

`icon.svg` ist das Icon für Editor und Linux-Fenster, `icon.ico` das für Windows (Fenster,
Taskleiste und `MongoParty.exe`). Der Launcher benutzt dieselben beiden Dateien. Für 16 bis 32 px
gibt es eine einfachere Zeichnung (`assets/icon/icon_klein.svg`). Nach einer Änderung an den SVGs
`tools/icon_erzeugen.py` ausführen (baut ICO, PNGs und `assets/icon/vorschau.png`). Ob die Exe das
Icon wirklich trägt, prüft `tools/icon_pruefen.py` bei jedem Release.

### Branches, Version und Release

Aktiv entwickelt wird **immer nur auf `dev`**, nie direkt auf `main`. Jeder Push auf **`main`** ist ein Release: GitHub
(`.github/workflows/release.yml`) baut und signiert das Spiel und veröffentlicht es, der
[Launcher](https://github.com/devjosh8/mongo-party-launcher) installiert es dann. Reine
Änderungen an `*.md` lösen kein Release aus.

```bash
git switch main && git merge --ff-only dev && git push   # veröffentlichen
git switch dev                                           # weiterentwickeln
```

Die **Versionsnummer** (`MAJOR.MINOR.PATCH`) muss zum Umfang passen. Die größte Änderung seit dem
letzten Release entscheidet:

| Stufe | Wann | Beispiel |
|---|---|---|
| Major | Inkompatibler Bruch: alte Spielstände oder Rekorde unbrauchbar, Launcher muss von Hand neu installiert werden; oder Komplettumbau des Spiels | 1.4.2 → 2.0.0 |
| Minor | Neues Minispiel, neuer Modus, andere größere neue Funktion | 1.0.4 → 1.1.0 |
| Patch | Nur Fehlerbehebungen, Feinschliff, einzelne Kosmetik | 1.1.0 → 1.1.1 |

Dass Server und Clients dieselbe Version brauchen, gilt bei jedem Release und ist allein kein
Grund für Major.

Von selbst zählt der Workflow **nur Patch** hoch, ausgehend vom letzten Release-Tag. Für Minor
oder Major vor dem Release auf `dev` in `project.godot` z. B. `config/version="1.1.0-dev"`
eintragen und committen; `tools/release.sh --next-version` zeigt, welche Nummer herauskommt.
Im Repo endet die Version immer auf `-dev`.

**Änderungsnotizen** stehen in `docs/patchnotes/<Version>.md`: nur das Wichtigste, grob
zusammengefasst, als einfache `- `-Liste ohne weiteres Markdown (der Launcher zeigt reinen Text).
**Keine Namen von Minispielen oder Mutationen nennen** (das verrät Überraschungen), nur allgemein:
„ein neues Minispiel“, „neue Mutationen“. Das prüft `tools/patchnotes_pruefen.py`, auch bei
GitHub für jeden Pull Request und jeden Push auf `dev`. Schon veröffentlichte Versionen prüft es
nicht; Fehlalarme kommen in `docs/patchnotes/ausnahmen.txt`. Fehlt die Datei zur Version, steht im
Release nur ein allgemeiner Satz.

Im Spiel steht die Version im Hauptmenü unten rechts. **Nur gleiche Versionen spielen
zusammen:** Server und Client vergleichen sie beim Verbinden, bevor der erste RPC läuft
(`core/network_manager.gd`, „Versionsprüfung“). Nach jedem Release braucht also auch der Server
die neue Version. Zwei Entwicklungsstände mit gleicher `-dev`-Nummer gelten als gleich.

Lokal prüfen: `tools/release.sh --dry-run` (baut und signiert, lädt nichts hoch). Der private
Signierschlüssel liegt in `~/.config/mongo-party/release_key.pem` und bei GitHub als Secret
`RELEASE_KEY` im Environment `release` (nur Branch `main`). **Sichern und nie ins Repo legen:**
Ohne ihn bekommen verteilte Launcher keine Updates mehr.

### Experimenteller Build

Jeder Push auf **`dev`** baut zusätzlich einen **experimentellen Build** für Linux und Windows
(`.github/workflows/experimental.yml`, Skript `tools/experimental_build.sh`). Herunterladen:

- **Pre-Release „Experimental (dev) <Commit>“** unter
  [Releases](https://github.com/devjosh8/mongo-party/releases/tag/dev-experimental), Tag
  `dev-experimental`; jeder Lauf ersetzt es. Dateien: `MongoParty-experimental-<Commit>-linux.zip`
  und `…-windows.zip`.
- Oder als **Artefakt** des Laufs (Actions → „Experimenteller Build“ → Lauf → Artifacts, 14 Tage).
  Von Hand starten: „Run workflow“; auf anderen Branches als `dev` gibt es nur das Artefakt.

Was drin ist:

- **Debug-Export** (`--export-debug`, Presets „Linux/Windows Experimental“, Feature-Tag
  `experimental`, abfragbar mit `GameVersion.is_experimental()`): `OS.is_debug_build()` ist an,
  damit wirkt `--unlock-all`, Godot schreibt Fehler mit Skript-Zeilen ins Log, und der Remote-Debugger
  bzw. `--debug-collisions` usw. gehen. Windows: `MongoParty.console.exe` startet mit Konsole.
- Alle Entwickler-Argumente aus „Lokal mit mehreren Instanzen testen“ (`--host`, `--minigame`,
  `--mutation`, `--mode`, `--quick`, `--bot` …); die gehen allerdings auch im normalen Spiel.
- **Bots per Knopf:** Als Host zeigt die Lobby „Bot hinzufügen“ und „Bot entfernen“ (nur im
  experimentellen Build, Debug-Build und Editor; im normalen Release gibt es die Knöpfe nie). Jeder
  Bot ist ein eigener Prozess (`--headless -- --join 127.0.0.1 --port <Port> --name BotN --auto-ready
  --bot --no-intro`), Namen `Bot1`, `Bot2` … (kleinste freie Nummer). Bei voller Lobby
  (`NetworkManager.MAX_PLAYERS`) ist „Bot hinzufügen“ ausgegraut. „Bot entfernen“ beendet den
  zuletzt gestarteten; beim Verlassen der Lobby oder Schließen des Spiels werden alle beendet
  (`core/dev_bots.gd`). `--add-bots N` startet als Host gleich N Bots (zum Testen).
- Version `<X.Y.Z>-experimental.<Commit>` (Hauptmenü unten rechts, orange): Er spielt **nur mit genau
  demselben Build** zusammen, nie mit dem veröffentlichten Server. Eigener Datenordner
  „Mongo Party Experimental“ (Einstellungen, Spieler-ID, Rekorde), das installierte Spiel bleibt
  unberührt.

Der Build ist **nicht signiert** und hat kein `manifest.json`; der Launcher lädt nur
`releases/latest`, und das ist nie ein Pre-Release. Er installiert ihn also nie. Lokal bauen:
`tools/experimental_build.sh` (braucht Godot 4.7.2 mit Debug-Export-Vorlagen).

### Server deployen (Linux-Server, z. B. ein kleiner VPS)

**Empfohlen, automatisch:** `tools/server_update.sh` auf dem Server einmal mit `--install`
starten. Es richtet den Dienst `mongo-party` ein und prüft alle 5 Minuten auf ein neues Release
(Signatur und SHA-256 wie der Launcher). Ist jemand verbunden, wartet das Update.

```bash
curl -fsSLO https://raw.githubusercontent.com/devjosh8/mongo-party/dev/tools/server_update.sh
sudo bash server_update.sh --install
```

Danach: `sudo mongo-party-update` (sofort prüfen, `--force` auch während gespielt wird).

**Von Hand:** Der Server ist dieselbe Linux-Datei, nur ohne Fenster gestartet:

```bash
# auf dem eigenen Rechner bauen und hochladen
scp build/linux/MongoParty.x86_64 user@server:/opt/mongo-party/

# auf dem Server testweise starten
chmod +x /opt/mongo-party/MongoParty.x86_64
/opt/mongo-party/MongoParty.x86_64 --headless -- --server --port 7777
```

Dauerhaft als Dienst mit systemd (`/etc/systemd/system/mongo-party.service`):

```ini
[Unit]
Description=Mongo Party Server
After=network-online.target

[Service]
ExecStart=/opt/mongo-party/MongoParty.x86_64 --headless -- --server --port 7777
Restart=on-failure
User=mongoparty
StateDirectory=mongo-party
Environment=HOME=/var/lib/mongo-party

[Install]
WantedBy=multi-user.target
```

```bash
sudo useradd --system --no-create-home mongoparty
sudo systemctl daemon-reload
sudo systemctl enable --now mongo-party
journalctl -u mongo-party -f                  # Log ansehen
```

- `StateDirectory` und `HOME` geben dem Server einen Datenordner. Ohne ihn gehen die ewigen
  Rekorde (siehe „Rekorde“) und die Freischaltungen der Spieler bei jedem Neustart verloren.
- Spieler verwalten (Stücke freischalten, neuer PC): `tools/server_spieler.sh`, siehe
  [`docs/kosmetik.md`](docs/kosmetik.md#spieler-id-und-fortschritt-auf-dem-server).
- Port **7777/UDP** in der Firewall öffnen (z. B. `sudo ufw allow 7777/udp`). Steht der
  Server zu Hause hinter einem Router, dort eine Portweiterleitung für UDP 7777 einrichten.
- **Update:** neue Datei bauen, hochladen, `sudo systemctl restart mongo-party`. Die
  Mitspieler brauchen dann ebenfalls die neue Version, sonst passen die Netzwerkaufrufe
  nicht zusammen.
- Ohne Export geht es auch: Repo auf dem Server klonen, Godot 4.7.2 installieren und
  `godot --headless --path /pfad/zum/repo -- --server` als `ExecStart` verwenden.

Die Spieler tragen im Hauptmenü die IP oder den Hostnamen des Servers und den Port ein.

## Tests

`tools/tests.sh` startet alle Tests parallel, der Standardlauf dauert wenige Minuten (jedes Minispiel
mit bis zu 12 Spielern, Kernlogik, Kosmetik, Speicherstände, Patchnotes). `tools/tests.sh --lang`
nimmt die Netztests über das echte Netz und alle Spielerzahlen dazu. Neue Tests landen von selbst im
Standardlauf; Einzelheiten und Markierung als „lang“: [`docs/tests.md`](docs/tests.md).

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
| `--bot`             | Client spielt automatisch (Minispiele, die das unterstützen), als Gast ohne Spieler-ID |
| `--with-uid`        | zu `--bot`: doch mit Spieler-ID, sammelt also Fortschritt       |
| `--bot-staerke S`   | zu `--bot`: `leicht`, `mittel` (Standard) oder `schwer`; Reaktion, Treffer-/Fehlerquote, Zielfehler, Tempo (siehe docs/bots.md) |
| `--open-wardrobe`   | Kosmetik-Fenster im Hauptmenü gleich öffnen                    |
| `--unlock-all`      | alle Kosmetiks frei (nur Editor/Debug-Build, z. B. experimenteller Build; zum Tragen auch beim Server angeben) |
| `--auto-emote [ID]` | alle 2 s ein (zufälliges) Emote machen und empfangene ins Log schreiben |
| `--screenshots DIR` | jede Sekunde einen Screenshot nach DIR speichern               |

Nur für den Server (bzw. Host):

| Argument            | Wirkung                                                        |
|---------------------|----------------------------------------------------------------|
| `--rounds N`        | Standard-Rundenzahl in der Lobby                               |
| `--records DATEI`   | Rekorde in dieser Datei führen (voller Pfad), z. B. für Testläufe |
| `--profiles DATEI`  | Spieler und Freischaltungen in dieser Datei führen (voller Pfad) |
| `--admin BEFEHL`    | Spieler verwalten statt einen Server zu starten (`tools/server_spieler.sh`) |
| `--quick`           | Intro, Ergebnis usw. dauern nur 1 Sekunde                      |
| `--course N`        | Jump and Run: Strecke 0, 1 oder 2 erzwingen; Seifenkistenrennen: 0 bis 3 |
| `--track ID`        | Klavier-Hero: dieses Stück erzwingen (Server und alle Clients)  |
| `--map ID`          | Verstecken: diese Karte erzwingen, `hof`, `wald` oder `stadt` (Server und alle Clients) |
| `--chase-cam`       | Flieger: eigenes Flugzeug von außen zeigen                      |
| `--no-intro`        | Einleitung (Logo, Kamerafahrt, Titel) beim Start überspringen   |
| `--test-minigames`  | auch Test-Minispiele aus `TEST_MINIGAMES` auswählen (derzeit keine) |
| `--mutation ID`     | diese Mutation erzwingen, z. B. `--minigame tasten_duell --mutation zufallstasten`; `--mutation aus` = nie eine |
| `--modes ID,ID`     | nur diese Minispiele sind eingeschaltet (wie im Menü „Modi & Mutationen“) |
| `--minigame ID`     | immer dieses Minispiel spielen, z. B. `--minigame wissensabfrage` |
| `--mode solo` / `--mode team` | Solo bzw. Team erzwingen statt auszulosen (Team geht dann schon ab 2 Spielern) |
| `--team-size N`     | nur Teams dieser Größe, z. B. `--mode team --team-size 3`       |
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

## Lobby-Regeln

- Der zuerst verbundene Spieler ist **Spielleiter**. Wenn er geht, übernimmt der Nächste.
- Nur der Spielleiter stellt die Rundenzahl ein (Standard 10) und startet das Spiel.
  Starten geht erst, wenn **alle** bereit sind. Ein einzelner Spieler reicht.
- Unter **„Modi & Mutationen“** schaltet der Spielleiter einzelne Minispiele und Mutationen an
  und aus und stellt ein, wie oft eine Mutation kommt (oben „Alle Chancen“ setzt alle Mutationen
  auf einmal auf einen Wert, „–“ = unterschiedlich); die anderen können zusehen. Mindestens
  ein Modus bleibt an. Mongo Royale ist anfangs aus. Passt keiner zur Spielerzahl, lässt sich
  die Partie nicht starten (gehen erst während der Partie Spieler, endet sie mit der
  Siegerehrung). Die Einstellungen bleiben auf dem Server, bis er neu startet.
- Jeder bekommt zufällig eine freie Farbe und kann eine andere freie Farbe wählen.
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
[Auslosung] -> [Mutation] -> Intro (5–7 s) -> Countdown 3-2-1 -> Minispiel -> Ergebnis (4 s) -> Zwischenstand (5 s)
```

Startbildschirm, Lobby, Ladescreen und Zwischenstand zeigen eine lebendige 3D-Partybühne
(`ui/party_background.gd`, eigener SubViewport): Figuren jubeln, hüpfen und laufen, ein
Doppeldecker fliegt eine Acht, Ballons schwanken, Konfetti rieselt, die Plattformen wogen,
die Kamera schwebt und die Bühnenlichter wechseln die Farbe. Unsichtbar wird nicht gerendert.

Nach der letzten Runde entfällt der Zwischenstand: Auf das Ergebnis folgt direkt die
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
jedes Team mindestens 2, `Teams.team_counts`). Bisher nur „Flugzeuge abschießen“.

Kann ein Minispiel beides, lost der Server vor der Runde aus: erst Solo oder Team (50:50),
dann eine der möglichen Aufteilungen. Die Spieler werden zufällig verteilt. Die Auslosung
ist animiert: Ein Schriftzug springt zwischen SOLO und TEAMS hin und her und bleibt
stehen. Bei Teams erscheinen danach die Namen nacheinander in den Team-Spalten.
Die Teams heißen „Team Gold“, „Team Türkis“, „Team Violett“ und „Team Limette“
(`core/teams.gd`). Im Spiel tragen die Figuren ein Stirnband in Teamfarbe, und ihr Name
ist in der Teamfarbe eingefärbt.
Die Zeiten stehen in `PHASE_DURATIONS` in `core/game_manager.gd`.

**Punkte** vergibt das Framework zentral (`PLACE_POINTS` in `core/game_manager.gd`):
1. Platz 10, 2. Platz 7, 3. Platz 5, dann 3, 2, 1, danach 0.
Ab 9 Teilnehmern bekommen zehn Plätze Punkte (`CROWD_PLACE_POINTS`): 15, 12, 10, 8, 6, 5, 4, 3, 2, 1.
Bei Gleichstand bekommen alle Beteiligten denselben Platz, der nächste Platz folgt direkt
(1., 2., 2., 3.). Im Team-Modus bekommt jedes Teammitglied die Punkte seines Teams.
Wer während einer Runde die Verbindung verliert, wird in dieser Runde nicht gewertet.

**Netzwerk:** Der Server ist die einzige Instanz, die den Spielzustand ändert. Er schickt bei
jeder Änderung den kompletten Zustand an alle. Jede Instanz lädt das aktuelle Minispiel
unter `Main/World/Minigame`, also unter demselben Pfad auf allen Rechnern. Dadurch
funktionieren RPCs innerhalb der Minispiel-Szene. Auch der dedizierte Server lädt das
Minispiel, ohne Bild, und simuliert es.

## Rekorde

Der Server merkt sich je Minispiel den besten Wert aller Zeiten mit Name und Datum. Der
Ladescreen zeigt ihn vor der Runde, das Ergebnis meldet groß, wenn er gebrochen wurde.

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
| Piratenschiffe | meiste Kanonentreffer eines Spielers in einer Partie (nur eindeutige Bestwerte) | Besetzung bzw. Schiffszahl |
| Brückenbauer | meistes übriges Holz eines Lasters, der drüben ankommt | – |
| Mongo-Imbiss | meiste Taler in der Kasse eines Spielers | – |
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
Namen der Strecke oder `lineup()` (Besetzung) zurückgeben. Der Wert muss vom Server kommen,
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
   des Minispiels gilt gar nicht mehr) und `min_players`. Mehrere Mutationen: mehrere
   `sub_resource` in der Liste, mit Komma getrennt. `load_steps` oben darf fehlen.
2. **Im Skript des Minispiels abfragen**, ab `setup()` und auf allen Rechnern gleich:

   ```gdscript
   if has_mutation("zu_pferd"):
   ```
3. **Testen:** Server mit `--minigame showdown --mutation zu_pferd` starten.

**Bilder im Menü:** `assets/modi/<id>.webp`, für eine Mutation `assets/modi/<id>-<Kennung>.webp`
(16:9, 640×360, um die 30 KB). Das Menü findet sie über die Kennung, einzutragen ist nichts; ohne
Bild zeigt die Karte eine bunte Kachel mit den Anfangsbuchstaben. Der Text daneben ist die
`description` aus der `info.tres`. So entsteht ein neues Bild:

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
(zwei normale Karten plus Abstand), daneben stehen zwei normale untereinander. Das ergibt sich aus
der `info.tres`; braucht eine Karte mehr Platz, werden alle Felder höher.

**Tasten-Duell „Zufallstasten“ (30 %):** Statt der Leertaste gilt immer die angezeigte Taste
(W, A, S, D oder Leertaste), für alle dieselbe Folge. Wer sich verdrückt, ist 1,5 s gesperrt und
bekommt danach die nächste Taste. Der Server prüft Taste und Sperre.

**Tasten-Duell „Jede Taste“ (15 %):** Jeder neue Tastendruck zählt, egal welche Taste (nicht
Esc, kein Echo beim Gedrückthalten). Der Weg zum Server ist derselbe wie im Normalfall
(`_rpc_press`, höchstens `MAX_PRESS_RATE` pro Sekunde); die Säule wächst wie sonst. Bots drücken
wie im Normalfall. Eigener Rekord wie bei jeder Mutation.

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

Hüte, Haare, Masken, Bärte und Schuhe für die Spielfigur, auszusuchen im Hauptmenü und in der Lobby
(sechs Plätze: Haare/Hut, Gesicht, Bart, Schuhe, das Auto fürs Kartrennen und das Flugzeug für Flieger; High Heels kürzen die Beine um den Absatz). Die meisten schaltet man durch Erfolge frei, z. B. ein
bestimmtes Minispiel gewinnen oder dreimal Letzter werden.
Im Fenster steht oben farbig, was man hat (Angezogenes mit Rahmen und Häkchen), darunter
grau mit Schloss, Bedingung und Fortschritt, was noch fehlt. In der Lobby stehen die Mitspieler mit
ihrer Kosmetik links und rechts auf der Bühne.
Test des Fensters: `godot --headless --path . res://tools/kosmetik_menue_test.tscn`.

Erfolge und Freischaltungen führt der **Server** je Spieler (`user://spieler.json`). Er erkennt ihn
an einer festen Spieler-ID, die an den Rechner gebunden ist. Neuer PC, Freischalten von Hand und wie
das funktioniert: [`docs/kosmetik.md`](docs/kosmetik.md#spieler-id-und-fortschritt-auf-dem-server).

Ein neues Stück ist eine JSON-Datei in `assets/kosmetik/`. Anleitung, auch für Ideen ohne
Programmieren: [`docs/kosmetik.md`](docs/kosmetik.md). Prüfen: `tools/kosmetik_pruefen.py`,
Tests: `godot --headless --path . --script tools/kosmetik_test.gd`, für die Autos auch
`tools/kart_test.tscn` und `tools/kart_abgleich_lauf.sh` (Server und zwei Clients), für die Flugzeuge
`tools/flieger_kosmetik_test.tscn` und `tools/flieger_abgleich_lauf.sh`.

## Emotes

**T** halten öffnet das Emote-Rad (mit der Maus zeigen, T loslassen), **1 bis 8** lösen ein Emote direkt aus (Winken, Tanzen, Jubeln, Lachen,
Weinen, Helikopter, Umfallen, Kopfstand; Six Seven auf der zweiten Seite des Rads). Alle sehen es an der Figur: in der Lobby, beim
Rundenergebnis, in der Siegerehrung und in Minispielen mit `emotes_while_playing` in der `info.tres`.

Ein neues Emote ist eine JSON-Datei in `assets/emotes/`. Anleitung, auch für Ideen ohne
Programmieren: [`docs/emotes.md`](docs/emotes.md). Prüfen: `tools/emotes_pruefen.py`,
Tests: `godot --headless --path . --script tools/emote_test.gd`.

## Plattform-Fallen

- Drei Schichten aus Plattformen übereinander (blau, grün, lila) über einem Abgrund.
  Wer durch ein Loch fällt, landet auf der nächsten Schicht.
- Die Größe jeder Schicht wächst mit der Spielerzahl: 6×6 bei 1–2 Spielern, dann eine
  Reihe mehr je Spieler bis 12×12 bei 8 Spielern, danach 18 Felder je Spieler (15×15 bei 12).
- Betretene Plattformen werden orange, wackeln 1 s und fallen dann.
- Ab 45 s fallen zusätzlich zufällige Plattformen, anfangs alle 1,5 s, am Ende alle 0,4 s.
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

## Wissensabfrage

- Alle sitzen in Sesseln im Kreis, Teams nebeneinander. Die Kamera schaut von hinter dem
  eigenen Sessel über die Mitte auf die anderen.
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

## Lampenfieber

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
  Sind alle im Ziel oder ist die Zeit um, fliegen alle außer dem Sieger in die Luft; der
  Sieger jubelt noch 2 s.
  Rechts oben steht die Live-Rangliste.
- Für Tests: `--course 0/1/2` erzwingt eine Strecke (auf Server und Clients angeben).

## Flieger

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
  [`docs/kosmetik.md`](docs/kosmetik.md#flugzeuge-für-flieger)): Statt des Doppeldeckers fliegt man
  z. B. einen Eindecker, Dreidecker, ein Wasserflugzeug, einen Düsen-Look, einen Papierflieger oder eine Bastelkiste, in der eigenen bzw.
  Teamfarbe. Nur Optik: Trefferzonen, MGs, Pilot und Cockpit bleiben gleich (`biplane.gd`,
  `set_cosmetics`). Tests: `tools/flieger_kosmetik_test.tscn`, `tools/flieger_abgleich_lauf.sh`.
- Neu im Framework: `MinigameInfo.max_teams`, `team_names`, `team_colors`
  (z. B. „Team Rot“/„Team Blau“ nur für dieses Minispiel).
- Cockpit: Instrumentenbrett mit Holzmaserung, Messingringe und Glasscheiben vor den
  Instrumenten, leuchtende Zeigerspitzen, Nieten und ein kleiner Kompass.
- Mutation **„Flak“** (20 %, `minigames/flieger/flak.gd`): drei 8,8-cm-Flakgeschütze am Boden
  (Kreuzlafette, Schild, langes Rohr, Sandsackring) schießen alle 3 bis 4,5 s auf ein zufälliges
  Flugzeug in 650 m Umkreis, ab 6 s nach dem Start. Der Server zielt mit Vorhalt auf den aktuellen
  Kurs und stellt den Zünder auf die Flugzeit (Granate 300 m/s): Die Granate platzt dort, wo das
  Flugzeug geradeaus wäre, gestreut um 7 m + 0,3 × Tempo und in der Höhe (kann auch darunter
  platzen). Wer langsam und geradeaus fliegt, wird erwischt; Kurven und Tempo helfen. Schaden
  höchstens 14 direkt an der Wolke, bis 24 m weniger (Störfeuer), für alle Teams. Alle sehen das
  Rohr schwenken, Mündungsfeuer, Rückstoß, und die Sprengwolke: Blitz, dann schwarze Wolke, die
  im Wind zerfasert. Wer daran stirbt oder kurz danach abstürzt, steht im Verlauf als „Von der
  Flak abgeschossen“. Test: Server mit `--minigame flieger --mutation flak`.

## Sumo-Ring

- Alle stehen auf einer runden, rutschigen Eisscholle im Polarmeer und rempeln sich ins
  Wasser. Wer reinfällt, ist für den Durchgang raus. Solo und Team.
- Fremde Figuren werden standardmäßig vorausgerechnet (Netz-Sync, Extrapolation, siehe „Netz-Sync“);
  Rempler und Rauswurf entscheidet weiter der Server.
- Rempeln: Linksklick oder Shift = kurzer Sprint (Abklingzeit 1,5 s). Wer dabei berührt
  wird, fliegt weg. Ohne Sprint schiebt man sich nur leicht.
- Die Scholle besteht aus einem festen Kern und Ringen aus Randstücken (mehr Ringe bei
  mehr Spielern). Ab 8 s brechen Stücke ab, immer vom äußersten Ring; vorher blinken sie
  1,5 s rot. Spätestens 12 s vor Schluss ist nur noch der Kern übrig.
- 3 Durchgänge (ab 4 Spielern 2) à max. 75 s, Punkte nach Platz wie bei den Scharfschützen.
- Netzwerk: Der Rempelnde erkennt den Treffer und meldet ihn; der Server prüft (Sprint
  gerade gestartet, Abstand plausibel) und schickt den Stoß an alle. Die getroffene Figur
  stößt sich selbst weg, weil Bewegung client-autoritativ ist.
- Eis-Shader `minigames/sumo_ring/ice.gdshader`: Vertex-Farben, feine Voronoi-Risslinien,
  Glanz und heller Rand; `tint` färbt ein Stück (rotes Blinken vor dem Abbrechen).
- **Mutation „Schneebälle“ (20 %):** Schneebälle fallen vom Himmel, im Lauf des Durchgangs immer
  mehr (`SNOW_RATE…` in `sumo_ring.gd`). 1,4 s vorher erscheint am Boden ein Schatten mit
  violettem Rand: Das ist genau die Trefferfläche. Wer beim Einschlag darin steht, fliegt rund 4 m
  weg, in der Mitte weiter als am Rand, und ist danach 0,8 s geschützt. Die Hälfte zielt in die
  Nähe eines Spielers, der Rest fällt irgendwohin; steht der Sieger fest, fällt nichts mehr.
  - Der Server wirft (`_rpc_snowball`), alle zeigen denselben Ball (`snowballs.gd`). Den Treffer
    meldet wie beim Rempeln, wer ihn auf seinem Rechner sieht, hier der Getroffene; der Server
    prüft (Ball, Zeitpunkt, Abstand) und verteilt den Stoß.
  - Tests: `godot --headless --path . res://tools/sumo_schnee_test.tscn`, über das Netz
    `tools/sumo_schnee_lauf.sh AUSGABEORDNER`.
- Neu in `PlayerAvatar`: `accel_factor` (< 1 = rutschig). Der Wasser-Shader des Fliegers
  hat jetzt `wave_scale` für kleinere Szenen.

## Kissenschlacht

- Alle stehen auf dem Flachdach eines Hochhauses und hauen sich mit Kissen herunter. Wer vom Dach
  fällt, ist für den Durchgang raus. Solo und Team, 2 bis 12 Spieler (das Dach wächst mit).
- Linksklick: Hieb mit dem Kissen vor sich (2,3 m, Abklingzeit 0,6 s, trifft alle Gegner im Bogen).
  Rechtsklick: Kissen in Blickrichtung werfen (fliegt 18 m/s mit leichtem Absinken, Abklingzeit
  1,8 s). Klimageräte und Lüftungsrohre auf dem Dach halten Kissen auf und geben Deckung.
- Damit Leute sicher hinausfliegen:
  - **Zerzaust (Prozent wie in Prügelspielen):** Jeder Hieb +12 %, jedes Kissen +8 %. Der Stoß wächst
    mit den Prozenten (weiter und höher): aus der Dachmitte bei 0 % rund 2,5 m, bei 60 % fast bis
    zum Rand, ab gut 100 % vom Dach. Danach rutscht man kurz (wenig Halt). Die Prozente stehen über
    dem Kopf (weiß, gelb, rot) und unten links für die eigene Figur; neu in jedem Durchgang.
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

## Verstecken

- Prop Hunt auf einer von drei Karten, je 64 x 64 m (`minigames/verstecken/`, Karten in `maps.gd`).
  Welche drankommt, entscheidet pro Runde der Zufall: `Maps.pick(GameManager.round_seed)`, den
  Zufallswert lost der Server beim Rundenstart aus und schickt ihn an alle Clients (auch an später
  Verbundene). Jeder Rechner baut daraus dieselbe Karte mit fester Saat, die Layouts sind überall
  gleich. Erzwingen: `--map hof|wald|stadt` (Server und alle Clients). Die Karte steht in der
  ersten Ansage und im Log.
  - **Bauernhof** (`hof`, Zaun 1,2 m): zwei Scheunen, Wohnhaus, Schuppen, Stall, Hühnerstall,
    Geräteschuppen, Werkstatt, Silo, 14 Bäume und 220 Objekte aus 14 Arten (Kiste, Fass,
    Heuballen, Kürbis, Sack, Eimer, Busch, Milchkanne, Holzstapel, Gießkanne, Reifen, Rundballen,
    Kohlkopf, Hundehütte; `props.gd`).
  - **Wald** (`wald`, Wildzaun 1,4 m): Lichtung in der Mitte, Waldwege, 52 Laub- und Nadelbäume
    (Tanne mit Krone als Hüllbox), Försterhütte, Holzschuppen, Hochsitz, Teich, Felsbrocken,
    umgestürzte Stämme und 190 Objekte (Baumstumpf, Felsen, Pilz, Farn, Laubhaufen, Busch,
    Holzstapel). Etwas dichterer, grünlicher Nebel.
  - **Stadt** (`stadt`, Backsteinmauer 2,5 m): Kreuzung mit Zebrastreifen in der Mitte, elf
    Häuser mit Fensterreihen (Hochhaus 16 m, Kiosk), Park mit Brunnen und Bäumen, parkende Autos,
    Parkplatz, Baustelle und 180 Objekte (Mülltonne, Hydrant, Briefkasten, Parkbank,
    Verkehrshütchen, Litfaßsäule, Blumenkübel, Müllcontainer, Kiste, Fass, Sack, Busch, Reifen).
    Auch in die Autos kann man sich verwandeln.
- Rund um jede Karte steht knapp außerhalb von Zaun bzw. Mauer eine unsichtbare Wand
  (`Maps.build_boundary`, vier `StaticBody3D` ohne Mesh, 40 m hoch, Ecken überlappen), damit
  niemand über den Rand springt oder fliegt; nichts auf den Karten ist höher als 25 m.
  Tests: `godot --headless --path . res://tools/verstecken_wand_test.tscn` (Wand je Karte) und
  `res://tools/verstecken_karten_test.tscn` (Startplätze für 12, Objekte innerhalb, Figuren am Rand
  laufen/springen/fallen/fliegen nach außen und bleiben drin, zufällige Auswahl und gleiches Layout).
- Ab 4 Spielern, nur solo. Pro Durchgang sucht genau 1 Spieler, der Sucher wechselt
  reihum (3 Durchgänge, niemand sucht doppelt).
- Ablauf: 3 s Vorbereitung, 20 s Verstecken (Sucher sehen nur Schwarz), 90 s Suchen.
- Versteckte schauen ein Objekt an und drücken E: Sie verwandeln sich in diese Objektart
  (beliebig oft). Auch in einen der Bäume (Stamm und Krone sind fest) oder in den Hühnerstall, das
  kleinste Haus (`Props.HUT`, steht als Objekt auf dem Hof; als Haus rückt die Kamera weiter weg).
  Verwandelt laufen sie etwas langsamer.
- Sucher (rotes Stirnband) tippen mit Linksklick aus der Nähe (3,2 m) an. Treffer auf einen
  Versteckten = gefunden, er sucht ab dann mit. Ein echtes Objekt antippen = 2 s Pause.
- Alle 20 s pfeift jeder Versteckte (hörbar aus seiner Richtung, dazu ein kleines
  Wölkchen) und bekommt dafür +1.
- Sucher hören Pfiffe lauter, weiter und mit stärkerer Trennung zwischen links und rechts.
- Mit F pfeifen Versteckte in der Suchphase selbst, höchstens alle 10 s: +1, aber viel lauter und
  mit viel Rauch.
- Punkte: bis zum Ende versteckt +4, je Pfiff +1, gefunden +1 je angefangene 30 s Suchzeit, jeder Fund +2.
- Nur Solo. Testbots schummeln: Sucher-Bots wissen, wo die Versteckten sind.

## Malerei-Arena

- Arena aus 30 x 30 Feldern (1 m; ab 9 Spielern 36 x 36) mit fünf Blöcken (`minigames/malerei/`). Wer am Boden
  läuft, färbt die Felder unter sich (Radius 0,85 m) in seiner Farbe, im Team-Modus in der
  Teamfarbe. Wer in der Luft ist, malt nicht.
- Linksklick: Farbbombe 2,8 m vor sich, färbt einen Kreis (Radius 2,6 m) und schubst
  Gegner weg. Abklingzeit 3 s.
- 38 s, dann gewinnt die größte Fläche. Rechts oben steht die Live-Wertung in Prozent.
- Der Server bestimmt aus den synchronisierten Positionen, wer welches Feld färbt, und
  schickt Änderungen gebündelt alle 0,1 s. Der Boden ist eine Textur mit einem Pixel je Feld und
  Shader (`floor.gdshader`).

- Item: Alle 3–5,5 s erscheint ein schwebender Farbeimer mit Lichtsäule auf einem freien
  Feld (höchstens einer gleichzeitig). Wer ihn einsammelt, bekommt eine Extra-Farbbombe
  (Vorrat bis 3), die auch während der Abklingzeit geworfen werden kann.

## Kartrennen

- Drei Rundkurse (`minigames/kartrennen/track.gd`, `LAYOUTS`), jede Runde zufällig einer: Der
  Index ist `Track.pick(GameManager.round_seed)`, die Rundensaat kennen Server und alle Clients,
  also fahren alle dieselbe Strecke. Zum Testen erzwingt `--course 0/1/2` eine (auf Server und
  Clients angeben). Der Name steht zu Beginn groß im Bild und bei Zuschauern oben.
  - **Wiesenring** (0): 23 Kontrollpunkte, ca. 760 m, enge Kehren und Schikanen, Wiese, 110 Bäume.
  - **Wüstencanyon** (1): 22 Kontrollpunkte, ca. 855 m, lange Gerade, weite Bögen; Sand, Dünen,
    Kakteen, Felsbrocken, Tafelberge am Horizont, Sandstein-Begrenzung, orange Randsteine.
  - **Schneepass** (2): 18 Kontrollpunkte, ca. 735 m, fließende Kurven mit Haarnadel; Schnee,
    verschneite Tannen, Schneemänner, Berge mit Schneekappe, Schneewall, blaue Randsteine.
- Jede Strecke ist eine geschlossene Catmull-Rom-Kurve, flach, alle 2 m ein Stützpunkt
  (Mittellinie). Getrennte Streckenteile liegen mindestens 31 m auseinander (2 · Begrenzung + 6 m),
  sonst fände die Suche nach dem nächsten Stützpunkt den falschen Teil. Daraus entstehen Asphalt,
  Randsteine, Mittellinie, die Begrenzung (6 m neben der Fahrbahn), das Start/Ziel-Tor,
  4 leuchtende Boost-Felder und die Deko (feste Saat je Strecke, nie innerhalb der Begrenzung).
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
  vorn/hinten aufs Tempo (Auffahren schiebt an, frontal bremst), zur Seite als Rutschen, das sich
  langsam abbaut, nach oben als kleiner Hüpfer. Wer im Ziel ist, fährt außer Konkurrenz. Der
  Server schreibt am Ende „Kartrennen: Rempler N“ ins Log.
- Driften: Leertaste beim Lenken ab ca. 45 km/h. Das Heck rutscht nach außen, ohne Lenken fährt
  man einen weiteren Bogen als normal (Radius ca. 20 m statt 13 m). Einlenken macht ihn eng
  (ca. 12 m), Gegenlenken weit bis geradeaus. Im Drift 5 % weniger Höchsttempo. Beim Loslassen
  nach 0,7 s gibt es 0,8 s Boost, nach 1,6 s (blaue Funken) 1,9 s Boost; wer gegenlenkt, lädt
  langsamer oder gar nicht. Boost-Felder 1,4 s. Alle Werte stehen als `DRIFT_…` oben in
  `kartrennen.gd`; was sie bewirken, misst `godot --headless --path . res://tools/kart_test.tscn`.
- Windschatten: bis 14 m hinter einem anderen Kart (schmaler Kegel in Fahrtrichtung) steigt
  das Höchsttempo um 12 %; nach 1,2 s im Windschatten gibt es 0,9 s Boost.
- Der Server bestimmt Fortschritt und Runden aus den gemeldeten Positionen (nächster
  Stützpunkt, nur in der Nähe des letzten gesucht). 3 Runden; nach dem ersten Zieleinlauf
  haben die anderen noch 30 s (Anzeige oben), insgesamt höchstens 210 s. Danach zählt kein
  Zieleinlauf mehr.
- Schnellste Runde: Der Server misst jede Runde von Ziellinie zu Ziellinie (`lap_timer.gd`). Es
  zählt nur, wer alle acht Abschnitte der Reihe nach und innerhalb der Begrenzung durchfährt. Die
  erste Runde beginnt an der Linie, nicht am Startplatz. Eigene Zeiten und der Rundenrekord stehen
  oben, die Bestenliste im Ladescreen und im Ergebnis (siehe „Rekorde“).
- Mausrad gedrückt halten: Kamera schaut nach hinten (springt sofort um).
- E: Hupe, die alle hören. Ohne Abklingzeit; jedes Hupen fängt neu an.
- Wertung: Zieleinlauf, danach nach Fortschritt. Team: Platzpunkte der Mitglieder summiert.
- HUD: Runde, Zeit, Platz, Tempo, Rangliste und Minikarte. Bots fahren der Mittellinie nach.
- Mutation **„Verdrehte Steuerung“** (20 %, `MIXED_UP`): nur eine Runde, dafür sind Gas/Bremse und
  links/rechts vertauscht (nur beim Menschen, Bots fahren normal). Rekord und Bestenliste
  „Schnellste Runde“ zählen dann nicht. Test: Server mit `--minigame kartrennen --mutation verdreht`.

## Bodenlava

- Vulkankrater (`minigames/bodenlava/`) mit Kraterboden, Felswand und bis zu 34 Ebenen
  schwebender Basaltblöcke (1,05 m Abstand, Sprunghöhe hier ×1,15). Feste Saat, also
  überall gleich.
- Blöcke in vier Größen (klein, mittel, groß, langer Steg) und drei Arten:
  fest (Basalt), bewegt (bläulich, pendelt 0,8–1,4 m hin und her, `AnimatableBody3D`) und
  bröckelnd (orange mit Glutrissen: betreten → 0,7 s wackeln → fällt weg → nach 5 s wieder da;
  der Server erkennt das Betreten).
- Erzeugung (`_generate_blocks`): Ebene 1 ist ein Ring aus 8 Einstiegen, jeder ist der Anfang
  eines eigenen Weges. Jeder Weg bekommt pro Ebene einen eigenen Block in Sprungweite
  (Kantenabstand höchstens 2 m inklusive Bewegung) und klettert grob im Kreis um die Mitte.
  Nur wenn kein Platz ist, schließt er an einen anderen Weg an. Fallen weniger als 4 Wege
  übrig, zweigen neue ab. Zum Schluss werden Sackgassen entfernt (`_prune_dead_ends`), also
  führt jeder Block nach oben. Das Server-Log nennt die Zahl der Wege je Ebene (meist 4–8).
  Blöcke überlappen nur mit mehr als 4,2 m Höhenunterschied (Kopffreiheit).
- Schubsen: Läuft man (ab 2 m/s) in einen anderen Spieler hinein, meldet der eigene Client
  einen Stupser; der Server prüft den Abstand und stößt das Opfer mit 5,5 m/s zur Seite
  (plus etwas nach oben). Reicht, um jemanden von einer Kante zu schubsen. Pro Opfer
  höchstens alle 0,7 s, Teammitglieder nicht.
- Die Lava (gemeinsamer Lava-Shader) steigt nach 8 s Vorlauf immer schneller. Ihre Höhe ist
  eine feste Funktion der Spielzeit (`lava_height`), jeder Rechner berechnet sie selbst.
- Der Server prüft, wer unter der Lavaoberfläche ist; wer sie berührt, ist raus und schaut
  zu (Q/E wechseln). Ende, wenn nur noch einer (bzw. ein Team) übrig ist, spätestens nach
  100 s. Wertung nach Ausscheidezeit; im Team zählt das Mitglied, das am längsten hält.
- HUD: Höhenleiste links mit Lava und allen Spielern. Bots suchen den nächsten etwas
  höheren Block, springen kurz vor der Kante und suchen bei Feststecken ein neues Ziel.

## Heiße Kartoffel

- Nur solo, ab 5 Spielern (`minigames/hot_potato/`). Runder Sandplatz (Radius 18 m) mit Zaun
  (unsichtbar erhöht, damit niemand hinausspringt), Lagerfeuer in der Mitte, Baumstämme,
  drei Zelte, Holzstapel, Felsgruppen und Kistenstapel.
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

## Showdown

- Western-Duelle im K.-o.-Turnier (`minigames/showdown/`), nur solo, 2–12 Spieler. Die
  Paarungen lost der Server; bei ungerader Zahl gibt es ein Freilos. Der Turnierbaum steht
  rechts oben.
- Zwei stehen sich auf der Hauptstraße einer Westernstadt gegenüber (14 m), alle anderen
  sitzen auf der Holztribüne; ihre Kamera schaut von hinter der Tribüne auf das Duell.
- Ablauf: Ansage (3 s), „Bereit …“ für zufällig 3–10 s, dann „ZIEH!“. Erst ziehen
  (Leertaste oder Rechtsklick, 0,25 s), dann zielen und schießen (Linksklick). Wer vor
  dem Signal zieht, verliert (Fehlstart). Vor dem Ziehen ist der Blick leicht verdreht
  (für beide gleich), man muss also erst auf den Gegner zielen. Trifft 7 s lang niemand,
  wird das Duell wiederholt. Ab 9 Spielern geht es schneller: Ansage 2 s, Warten 3–7 s.
- Der Server prüft Schüsse als Strahl gegen die Körperbox des Gegners. Duellanten sehen
  in Ego-Sicht ihren Revolver; die anderen sehen Figuren mit Hut, Holster und Revolver.
- Wertung: wer weiter kommt, ist besser; Verlierer derselben Turnierrunde teilen sich den
  Platz. Bots reagieren nach 0,3–0,7 s und zielen mit kleinem Fehler.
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
- **Niemand fällt heraus:** `Track.clamp_to_track` hält jede Kiste seitlich in der Bande und
  längs zwischen den Querbanden an Anfang und Ende (auch rückwärts, in der Luft, bei jedem
  Tempo); eine Kiste weit neben der Strecke oder mit kaputten Werten (NaN) kommt sofort an die
  nächste Stelle der Strecke zurück. Test: `godot --headless --path . res://tools/seifenkiste_strecken_test.tscn`
  (Geometrie aller Strecken, Auswahl aus der Saat, wilde Fahrten, Bot bis ans Ende, Versatz).
- Hindernisse (`_place_obstacles`, feste Saat je Strecke, alle 26–40 m, nicht nahe Start, Ziel
  und Schanzen): einzelne Strohballen, Zweiergruppen mit Lücke in der Mitte, Strohballen-Wand
  mit einer Lücke, Reifen-Schikanen, Schlammpfützen (bremsen stark, rutschig) und
  Boost-Pfeile (+7 m/s). Auf den anderen Strecken sehen sie passend aus (Schneemann, Baumstumpf,
  Kaktus …), wirken aber gleich.
- Start: 3 s anschieben – jeder Druck auf die Leertaste gibt mehr Starttempo.
- Fahren (client-autoritativ wie im Kartrennen): Tempo aus Hangabtrieb minus Luft- und
  Rollwiderstand. W duckt (35 % weniger Luftwiderstand, Lenkung träger), S bremst, neben der
  Fahrspur (weiße Linie) bremst der Randstreifen. An der Bande schleift man entlang (wenig
  Tempoverlust); nur harte Einschläge kosten mehr. Schanzen: Abheben fest an der Kante
  (Streckenposition, nicht Höhensprung), Aufwärtstempo = 20 % des Tempos.
- Unter etwa 10 m/s beschleunigt das Gefälle 30 % stärker (`LOW_SPEED_BOOST`), bis 18 m/s läuft
  das aus. Mausrad gedrückt halten: nach hinten schauen.
- Kiste (`soapbox.gd`): Holzkiste mit Speichenrädern, bemalter Nase in Spielerfarbe und
  Fähnchen; Figur sitzt drin. HUD: Platz, Tempo, Rangliste und Höhenprofil mit allen Kisten.
- Wertung: Zieleinlauf, danach Fortschritt; nach dem ersten Zieleinlauf noch 20 s,
  höchstens 180 s. Bots wählen die freie Spur mit dem geringsten Lenkaufwand und ducken
  auf freier Strecke (Bot-Zeit ca. 1:20).

## Kritzel-Raten

- Einer zeichnet, alle anderen raten im Chat (`minigames/kritzel_raten/`). Ab 4 Spielern, höchstens 5
  Durchgänge; niemand zeichnet zweimal, im Team zeichnet jedes Team höchstens einmal.
- Team-Modus nur mit 2er-Teams: `team_size = 2` in der `info.tres` (neues Feld in
  `MinigameInfo`; `GameManager` lässt dann nur passende Aufteilungen zu).
- Wörter: `assets/woerter/kritzel_raten.txt` (ein Nomen pro Zeile, 324 Stück, beliebig
  erweiterbar; beim Export über den `include_filter` dabei). Kein Wort kommt in einer Runde doppelt.
- Rater sehen das Wort als Unterstriche (mit Buchstabenzahl). Nach 30/50/65/80 % der Zeit
  (80 s) deckt der Server je einen Buchstaben auf, höchstens die Hälfte. Nur der Zeichner
  bekommt das Wort (`rpc_id`).
- Raten: Groß-/Kleinschreibung, Leerzeichen und ä/ae, ö/oe, ü/ue, ß/ss sind egal. Der erste
  richtige Rater beendet den Durchgang: +3 für ihn, +1 für den Zeichner. Falsche Versuche
  sieht jeder im Chat (Versuche, die das Wort enthalten, werden nicht gezeigt).
- Zeichnen: 12 Farben, 4 Stiftgrößen, Radierer, „Alles löschen“. Die Striche gehen gebündelt
  (alle 0,05 s) zuverlässig und in fester Reihenfolge über den Server an alle; ein ruhender
  Stift schickt nichts. Gemalt wird in ein `SubViewport` mit
  `CLEAR_MODE_NEVER`: Pro Frame kommen nur neue Striche dazu.
- Unter der Leinwand steht die Figurenreihe; der Zeichner steht etwas vorne, wer errät
  (und der Zeichner) jubelt.
- Nach Enter bleibt das Ratefeld zum Weitertippen bereit, bis der Durchgang endet. Test:
  `godot --headless --path . res://tools/kritzel_chat_test.tscn`.
- Bots kritzeln Schleifen bzw. raten Wörter, die zu Länge und aufgedeckten Buchstaben passen.

## Spelling Bee

- Die Spieler stehen auf einer Bühne und sind nacheinander dran (`minigames/spelling_bee/`), nur
  solo, 1–12 Spieler. Das Wort wird **vorgelesen** (nicht angezeigt) und
  muss danach eingetippt werden (3 s + 0,4 s je Buchstabe). Falsch oder zu langsam = raus. Groß- und
  Kleinschreibung zählt („Hund“ richtig, „hund“ falsch; Idee aus dem Discord), ebenso Umlaute
  und ß; nur ein großes ẞ gilt als ß. Die Ansage sagt das, und wer nur an Groß/klein scheitert,
  bekommt das als Hinweis. Was bei Zeitablauf dasteht, gilt auch ohne Enter.
- Kurze Wörter: Wird vorgelesen (Sprachdatei da, nicht Schwäbisch/Zeichensalat), zieht `WordList.pick(level, MIN_SPOKEN_LENGTH)`
  nur Wörter mit mindestens 4 Buchstaben (die Stimme spricht kürzere schlecht aus). Die Liste bleibt unverändert;
  nur Stufe 1 hat 37 kurze Wörter, jede Stufe behält >200. Wäre eine Stufe leer, zählen wieder alle.
- Sprachausgabe: Alle Wörter liegen als Ogg-Clips in **einer** Datei, `assets/woerter/spelling_bee.bin`
  (zlib-gepackt, rund 8 MB, Stimme „thorsten“ von Piper, CC0; Aufbau und Laden in
  `minigames/spelling_bee/word_audio.gd`). Jeder Rechner spielt die Clips selbst ab, so hören auch
  Clients das Wort, ohne dass eine Systemstimme (Godot-TTS) nötig wäre: Die fehlt unter Linux oft
  und klingt überall anders. Wer dran ist, kann das Wort mit der **Leertaste** oder dem Knopf
  „Nochmal hören“ erneut abspielen (Wörter haben kein Leerzeichen, die Taste ist also frei). Server
  und Clients lesen die Länge aus demselben Clip, die Tippzeit beginnt nach dem Vorlesen + 0,4 s.
  Fehlt zu einem Wort der Clip (Datei nicht neu erzeugt), wird es wie früher kurz angezeigt.
  Nach dem Ändern von `spelling_bee.txt` die Datei neu erzeugen (bleibt für alte Wörter gleich):
  `python3 -m venv V && V/bin/pip install piper-tts soundfile`, Stimme laden (Pfad im Skriptkopf), dann
  `V/bin/python tools/spelling_bee_sprache.py --stimme …onnx`; `--pruefen` prüft ohne Piper, dass
  Liste und Datei zusammenpassen.
- Alle sehen mit, was der Spieler tippt. Für Tastaturen ohne Umlaute gibt es Knöpfe für ä, ö, ü,
  ß, Ä, Ö und Ü.
- Sechs Stufen, jede Runde wird schwieriger; die schwierigste läuft dreimal, dann gewinnen alle,
  die noch leben. Bis 4 Spieler kommen alle Stufen dran, ab 5 fehlt Stufe 2, ab 7 geht es über
  die Stufen 2 und 4 gleich zur schwierigsten (sonst wird es zäh). Solange mehr als 8 dabei sind,
  tippen immer zwei zusammen dasselbe Wort, jeder für sich; die anderen sehen beide.
- Eine Runde wird immer zu Ende gespielt. Fliegen dabei alle Verbliebenen raus, teilen sie sich
  den Sieg. Wer später rausfliegt, ist besser; dieselbe Runde = derselbe Platz.
- Der Server prüft Wort, Reihenfolge und Zeit. Es gibt absichtlich kein Eingabefeld, nur
  einzelne Tasten: So lässt sich nichts einfügen (Strg+V).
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
  (`Rules.SYMBOLS`, ohne tote Tasten und eckige Klammern), je Stufe 4 bis 13 Zeichen
  (`SYMBOL_LENGTHS`), vom Server ausgewürfelt. Gezeigt statt vorgelesen (2 s länger), Tippzeit x1,6.
  Sonderzeichen gelten überall als tippbar (`is_letter`); in normalen Runden sind sie einfach falsch.

## Klavier-Hero

- Noten laufen auf vier Klaviertasten zu (D, F, J, K oder die Pfeiltasten), alle spielen gleichzeitig dasselbe
  Stück (per Zufall, aus `assets/klavier/`). Solo oder im
  Team, dann zählt der Durchschnitt der Punkte im Team. Eigene Stücke: [`docs/klavier.md`](docs/klavier.md).
- Punkte je Note: perfekt (±50 ms) 100, gut (±110 ms) 50. Ab 10 Treffern in Folge zählt alles doppelt, ab 25
  dreifach, ab 50 vierfach. Verpasst oder daneben: Die Serie ist weg (Punkte behält man).
- Jedes Stück wird schwerer: in den ersten 20 s nur Viertel, dann auch Achtel, im letzten Viertel
  Doppelgriffe (zwei Tasten zugleich).
- Noten mit Schweif hält man: Wer bis auf 110 ms genau an ihrem Ende loslässt, bekommt die Punkte des
  Anschlags noch einmal. Falsch losgelassen kostet nur diese Punkte, nicht die Serie.
- Wer verpasst, hört die Melodie nicht mehr, bis er wieder trifft; die Begleitung läuft weiter.
- Eine falsche Taste klingt schief. Wer die Musik stumm gestellt hat, bekommt einen Hinweis.
- Testbots treffen rund 80 % der Noten.
- Rechts steht der Punktestand aller. Die Figuren stehen als Band auf der Bühne (`stage.gd`): Wer trifft,
  rockt, wer verpasst, stolpert. Ab einer Serie von 25 jubelt die Figur, und alle 25 Treffer das Publikum.
- **Zeit:** Maßgeblich ist, was gerade aus dem Lautsprecher kommt (Wiedergabestelle samt
  Ausgabeverzögerung). Den Versatz von Funkkopfhörern kennt das System oft nicht: „Ton-Versatz“ in den
  Einstellungen oder im Spiel Bild auf/ab. Am Ende steht da, ob man im Schnitt zu früh oder spät ist.
- **Netzwerk:** Ob ein Anschlag trifft, rechnet der eigene Rechner sofort, der Ping ist egal. Zehnmal pro
  Sekunde gehen Anschläge und Loslassen mit ihren Zeiten an den Server. Der prüft sie (Reihenfolge, Uhrzeit,
  Anzahl, Taste) und rechnet mit demselben Code (`judge.gd`) die Punkte selbst aus; nur die zählen. Nicht
  zu erkennen ist ein Programm, das im richtigen Moment drückt.
- Der Start ist bei allen gleichzeitig: Jeder zieht die halbe Paketlaufzeit vom Vorlauf ab.
- Tests: `godot --headless --path . --script tools/klavier_test.gd`, Stücke: `tools/klavier_pruefen.py`.
- Spielkarten der Beethoven-Stücke: `tools/klavier_karten_neu.py` (Anleitung „Weg 4“ in `docs/klavier.md`).

## Fast Typers

- Alle tippen denselben zufälligen deutschen Text ab, ihre Figuren laufen dabei um die Wette. Wer
  zuerst fertig ist, gewinnt. Nur solo, 1 bis 12 Spieler.
- Ist der Erste fertig, läuft für die anderen ein Countdown von 30 Sekunden. Wer dann nicht fertig
  ist, wird nach Fortschritt gewertet. Wird niemand fertig, ist nach 150 Sekunden Schluss; sind alle
  fertig, sofort.
- Tippfehler sind sofort rot. Erst nach dem Löschen (Rücktaste, mit Strg alles Falsche auf einmal)
  geht es weiter; richtig Getipptes kann man nicht versehentlich löschen. Groß- und Kleinschreibung zählt.
- Texte: `assets/woerter/fast_typers.txt`, einer pro Zeile, 140 bis 170 Zeichen. Erlaubt sind nur
  Buchstaben (auch Umlaute und ß), Leerzeichen und `. , ! ? : ; -`. Ungültige Zeilen werden übersprungen.
- **Netzwerk:** Jede Taste wirkt beim Spieler sofort und geht an den Server. Der tippt sie selbst nach
  (`typist.gd`) und misst die Zeit. Es gibt kein Textfeld, Einfügen geht also nicht. Mehr als 18 Zeichen
  pro Sekunde (mit etwas Reserve für Netzwerk-Hänger) lehnt er ab, setzt den Spieler auf seinen letzten
  anerkannten Stand zurück und lässt ihn zwei Sekunden pausieren (`referee.gd`). Nicht zu erkennen ist ein Programm, das langsamer tippt.
- Test (auch der Texte): `godot --headless --path . res://tools/fast_typers_test.tscn`.
- Bots tippen verschieden schnell, vertun sich manchmal und bessern es aus.

- **Mutation „Schwäbisch“ (20 %):** Texte aus `assets/woerter/fast_typers_schwaebisch.txt`
  (gleiche Regeln wie die normalen Texte, geprüft im `fast_typers_test`), eigener Rekord.

## Woolblock

- Alle stehen auf einer großen quadratischen Plattform aus bunten Wollblöcken (3 m je Block,
  12 x 12 bis 18 x 18 Blöcke, je nach Spielerzahl; reicht auch für 12 Spieler). Oben in der Mitte
  steht die angesagte Farbe in dieser Farbe (z. B. „HELLBLAU“ in Hellblau, mit Umriss), darunter
  der Countdown. Läuft er ab, verschwinden alle andersfarbigen Blöcke gleichzeitig; wer nicht auf
  der Farbe steht, fällt und ist raus. Dann kommt die Plattform neu verteilt zurück, die nächste
  Farbe wird angesagt (nie zweimal dieselbe).
- Countdown: 8 s in der ersten Runde, jede Runde 0,8 s kürzer, mindestens 2,5 s. In der letzten
  Sekunde zittern die Blöcke, die gleich verschwinden.
- Sieg: Der Letzte gewinnt. Fallen in einer Runde alle runter, gewinnen alle, die vor dieser
  Runde noch dabei waren. Wer in derselben Runde ausscheidet, teilt den Platz. Nur solo,
  1 bis 12 Spieler (so viele erlaubt der Server); allein spielt man, bis man fällt.
- Verteilung (`woolblock_rules.gd`): Die Plattform besteht aus zusammenhängenden Farbflächen
  unterschiedlicher Größe. Jede der 6 Farben kommt in mindestens 2 getrennten Flächen von je
  mindestens 4 Blöcken (6 x 6 m) vor, nie als Einzelblock, und liegt in mindestens 3 der 4
  Arena-Viertel. Nachbarflächen haben nie dieselbe Farbe. Die Verteilung kommt aus einer Saat,
  die der Server mitschickt; so sieht sie überall gleich aus. Taugt der Zufall nicht, gilt eine
  feste Notverteilung.
- **Netzwerk:** Der Server sagt Runde, Farbe, Saat und Countdown an, löst das Verschwinden aus
  und zählt Stürze (Figur tiefer als 9 m unter der Plattform). Die Bewegung ist wie überall
  client-autoritativ (AvatarSync).
- Test (Verteilung, Countdown, Siegregel): `godot --headless --path . --script tools/woolblock_test.gd`.
- Bots laufen nach der Ansage zum nächsten Block der Farbe, bevorzugt mitten in einer Fläche.
## Pferderennen

Kennung `pferderennen`. Glücksspiel, alle gegen alle (nur solo, 1 bis 12 Spieler, kein Rekord).

- **Ablauf:** 15 Sekunden Zeit, heimlich auf eines von fünf Pferden zu tippen (Tasten 1 bis 5 oder
  Mausklick; mehrere dürfen dasselbe Pferd wählen). Der Tipp gilt sofort und endgültig; sind alle
  fertig, geht es früher weiter. Dann läuft das Rennen rund 15 Sekunden mit Führungswechseln und
  knappem Zieleinlauf (Kamera fährt mit, rechts der Zwischenstand). Danach löst eine Tafel auf, wer
  auf welches Pferd gesetzt hat.
- **Wertung:** Ein zufälliges Pferd gewinnt. Alle, die auf es getippt haben, teilen sich Platz 1
  (10 Punkte, mehrere Sieger möglich), alle anderen sind dahinter. Wer nicht tippt, hat kein Pferd
  und verliert. Hat niemand oder haben alle richtig getippt, teilen sich alle Platz 1.
- **Pferde:** Rice Shower, Grasswonder, Agnes Tachyon, Special Week, Oguri Cap
  (`race_course.gd`, `HORSES`).
- **Netzwerk:** Der Server sammelt die Tipps und verrät sie erst bei der Auflösung (vorher sehen alle
  nur, *wer* schon getippt hat, nicht *worauf*). Er würfelt Sieger und Saat des Rennens und schickt
  nur diese zwei Zahlen; `race_course.gd` baut daraus auf jedem Rechner denselben Lauf. Wer zu spät
  tippt, wird abgewiesen.
- **Tests:** `godot --headless --path . res://tools/pferderennen_test.tscn` (Verlauf, Wahl, mehrere
  Sieger, Dauer, Auflösung) und über das Netz `tools/pferderennen_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.
  Bots tippen nach einer kleinen Weile zufällig.

## Ritterturnier

Kennung `ritterturnier`. Lanzenstechen im K.-o.-Turnier wie beim Showdown (nur solo, 2 bis 12
Spieler, kein Rekord). Paarungen lost der Server, bei ungerader Zahl gibt es ein Freilos; der
Turnierbaum steht links oben, der Punktestand des Duells oben in der Mitte.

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
  Genauigkeit (Summe der Abweichungen), bei völligem Gleichstand das Los. Jeder Ritt macht den
  Zeiger schneller (0,7 → 0,85 → 1,0 … höchstens 1,3 Pendel je Sekunde).
- **Turnier:** Wer weiter kommt, ist besser; Verlierer derselben Runde teilen sich den Platz.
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

- Visual Novel mit absurden Dates: Jeder hat gleichzeitig sein eigenes Date mit einer anderen
  seltsamen Gestalt (ein Toaster, eine Taube mit Lebenskrise, ein Kaktus, der Mond, ein Leuchtturm, eine Forscherin mit Pferdeohren …). Nur solo,
  1 bis 12 Spieler, jede Figur kommt pro Runde höchstens einmal vor. Inhalt immer jugendfrei: albern und ein bisschen romantisch, nie anzüglich.
- Ablauf im Gleichtakt für alle: Begrüßung (6 s), dann 6 Fragen mit je 4 Antworten (15 s zum
  Anklicken, danach 6 s Reaktion der Figur), zum Schluss ein Abschiedssatz je nach Herzen (6 s).
  Haben alle geantwortet, geht es sofort weiter. Höchstens gut 2 Minuten.
- Jede Antwort hat feste Herzen: 3 (beste), 2 (gute), 1 (mittlere), 0 (Troll-Antwort); keine
  Antwort 0. Die meisten Herzen gewinnen, Gleichstand teilt den Platz. Rechts oben stehen die
  Herzen aller.
- Figuren und Texte: `minigames/mongo_date/dates.gd` (14 Figuren mit je 7 Fragen plus einer
  Abschiedsfrage; pro Runde kommen 5 zufällige und die Abschiedsfrage). Aufbau oben in der Datei.
  Die Figuren sind Platzhalter aus einfachen Formen (`date_figure.gd`), eine Liste von Bauteilen
  pro Figur. Neue Figur: Eintrag in `DATES` ergänzen, der Test prüft Vollständigkeit, Herzen
  und Längen.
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
für Mongo Party angepasst.

- **Spieler:** 2 bis 12, nur solo. Alle sitzen in Sesseln um den Tisch (Sitzordnung nach ID, auf
  allen Rechnern gleich); die Kamera schaut von hinter dem eigenen Platz steil auf den Tisch,
  Zuschauer vom Platz des ersten Spielers.
- **Ablauf:** drei Runden; die Kartenzahl wächst (bis 4 Spieler 2/4/6, bis 8 Spieler 2/3/4,
  sonst 1/2/3; `round_plan`). Jede Runde: alle sagen gleichzeitig an, wie viele Stiche sie machen
  (12 s; die Ansagen der anderen sind erst sichtbar, wenn alle angesagt haben). Dann wird reihum
  gespielt, 15 s pro Zug; wer den Stich gewinnt, spielt den nächsten an. Die erste Runde beginnt der
  erste Platz, jede weitere der nächste.
- **Karten** (`card_deck.gd`, 76 Stück, `COUNTS`): Gelb, Violett, Grün und Schwarz je 1–14,
  Schwarz ist Trumpf. Bedienpflicht für Zahlen; Sonderkarten gehen immer. Sonderkarten:
  Pirat (5×) schlägt jede Zahl und die Meerjungfrau, der erste gewinnt. Meerjungfrau (2×)
  schlägt jede Zahl und den Skull King, verliert gegen den Piraten (liegen alle drei im Stich,
  gewinnt sie). Skull King (1×) schlägt Piraten und Zahlen. Weißer Wal (1×): Sonderkarten zählen
  wie Fahnen, die höchste Zahl gewinnt (egal welche Farbe), liegt keine Zahl da, zählt der Stich
  nicht. Kraken (1×): der Stich zählt für niemanden, wer ihn gewonnen hätte, spielt an. Wal und
  Kraken: Die zuletzt gespielte der beiden gilt. Weiße Fahne (4×) verliert immer. Meuterei (2×)
  dreht den Stich um: Fahnen vorn, kleine Zahlen und Abwürfe schlagen große, Skull King und Piraten
  hinten; sie selbst gewinnt nie. Papagei (2×) wiederholt die Karte davor (als erste Karte:
  Fahne). Pulverfass (2×) lässt den Stich doppelt zählen, außer ein Pirat liegt darin; es gewinnt
  selbst nie. Bei Gleichstand gewinnt die zuerst gespielte Karte.
  Früher fehlten Meerjungfrau, Skull King, Wal und Kraken im Deck ganz; es gab nur „Kapitäne“
  (jetzt Pirat, intern `PIRATE`).
- **Punkte je Runde:** Ansage getroffen 10 + 5 je Stich, daneben −5 je Stich Abweichung. Wer
  **0 ansagt**, bekommt bei 0 Stichen +10 je Handkarte der Runde, sonst −10 je Handkarte.
  **Bonus** (`evaluate`, nur wenn die Ansage stimmt, sonst verfällt er): erbeutete 14 in Gelb,
  Violett, Grün +10, Schwarze 14 +20; Pirat fängt Meerjungfrau +20; Skull King fängt Pirat +30
  (je Pirat); Meerjungfrau fängt Skull King +40. Bei Meuterei und Wal zählen die Fang-Boni nicht
  (die Rangfolge ist aufgehoben), die 14er schon. Die meisten Punkte nach drei Runden gewinnen.
- **Zeit:** 15 s pro Karte. Wer die ganze Zeit verstreichen lässt, bekommt eine Ansage bzw. Karte
  vom Server (wie ein Bot) und danach nur noch 5 s pro Zug, bis er wieder selbst spielt.
  `max_duration` 900 s.
- **Netz:** Der Server mischt mit der Saat der Runde, schickt jedem nur seine eigene Hand
  (`_rpc_hand`), prüft Ansage (Runde, Bereich, nur einmal) und Karte (dran, auf der Hand,
  Bedienpflicht) und wertet die Stiche aus. Clients schicken nur Ansage bzw. Kartenkennung; den
  Rest (Stich, Stiche, Punkte, wer dran ist) bekommen alle per `_rpc_state`. Abgänge: Der
  Gegangene behält seine Punkte, die übrigen spielen weiter.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/stichfest_test.tscn` (Regeln, Punkte, ganzer
  Ablauf, ungültige Eingaben, Abgänge, Zeitablauf, Bild mit 12 Spielern), über das Netz
  `tools/stichfest_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.

## Leck im U-Boot

- Idee eines Mitspielers aus der Discord-Runde. Alle stecken in einem sinkenden U-Boot mit vier Räumen
  hintereinander, vom Bug zum Heck: Torpedoraum, Mannschaftsquartier, Kommandozentrale,
  Maschinenraum (je 9 x 8 m, Möbel nur an den Wänden). Zwischen zwei Räumen liegt ein kurzer Gang
  (2,4 m) mit je einer Luke an beiden Enden. Schilder an den Stirnwänden und eine Leiste unten
  zeigen, welcher Raum wo ist und wie viele Spieler gerade drinstehen.
- Jede Runde: Sirene, rot flackerndes Licht und ein Countdown (1. Runde 20 s, dann 15 s, ab Runde 6
  12 s, ab Runde 9 10 s). Bei null fahren alle Luken zu und zufällig läuft ein Raum voll, jede
  zweite Runde zwei (nie alle vier); die Gänge laufen immer voll. Raus ist, wer in einem
  gefluteten Raum oder in keinem Raum steht. Danach pumpen die Lenzpumpen ab, die Luken gehen auf,
  die nächste Runde beginnt. Schubsen gibt es nicht.
- Sieg: Der Letzte gewinnt. Erwischt es alle Übrigen zugleich, gewinnen alle, die vor dieser
  Runde noch dabei waren (wie Woolblock). Wer in derselben Runde ausscheidet, teilt den Platz. Nur
  solo, 2 bis 12 Spieler; Zeitlimit 300 s, danach gewinnen alle Übrigen gemeinsam.
- Regeln ohne Szene in `uboot_rules.gd` (Grundriss, wer wo steht, Countdown, Auslosung, Siegregel),
  Aussehen in `uboot_look.gd` (alles aus Code; das Wasser ist immer sichtbar und liegt trocken unter
  dem Boden, damit sein Shader schon beim Laden kompiliert).
- **Netzwerk:** Der Server sagt die Runde an, liest beim Schließen der Luken die zuletzt gemeldeten
  Positionen (`AvatarSync.get_raw_position`), lost die Räume aus und schickt geflutete Räume und
  Ausgeschiedene an alle. Die Bewegung ist wie überall client-autoritativ (AvatarSync).
- Test: `godot --headless --path . res://tools/uboot_flut_test.tscn` (Regeln, Level, eine ganze
  Partie, alle zugleich raus, Verlassen, Zeitablauf, Bot). Über das echte Netz mit Bots:
  `tools/uboot_flut_lauf.sh AUSGABEORDNER [PORT [BOTS]]` (alle Rechner sehen dieselben Räume und
  dasselbe Ende).
- Bots wählen nach einer kurzen Bedenkzeit einen zufälligen Raum (oder bleiben manchmal, wo sie
  sind), laufen über die Mittellinie durch die Gänge hin und bleiben im freien Mittelstreifen stehen.
- Das Menübild ist gezeichnet (Schnitt durch das Boot), kein Bildschirmfoto.
## Mongo-Börse

Kurzes, chaotisches Börsenspiel (Kennung `mongo_boerse`, `minigames/mongo_boerse/`). Spielspaß vor
Realismus.

- **Spieler:** 2 bis 12, nur solo. Alle stehen als Händler hinter einem langen Tresen, die Kamera
  ist fest; darüber liegt der Handelsbildschirm (`boerse_hud.gd`): eigenes Depot, Kursverlauf aller
  Aktien, Rangliste, Handelstisch, Gerüchte und Eilmeldungen. Bedienung nur mit der Maus.
- **Ablauf:** 90 s Handel, jeder startet mit 1.000 Talern. Fünf Aktien (Tung-Tung-AG,
  Agnes-Tachyon-Labs, Kartoffel-Kraftwerke, Lava-Immobilien, Kissen & Söhne) schwanken live mit
  Zufall und wechselndem Trend; in den letzten 20 s stärker. Knöpfe je Aktie: +1, +10, Max, −1, Alle.
- **Kurswirkung:** Jeder Handel bewegt den Kurs vor der Abrechnung (4 % je 1.000 Taler). Wer kauft,
  zahlt also schon mehr, wer verkauft, bekommt weniger; schnelles Hin und Her lohnt nie, gemeinsames
  Kaufen treibt aber den Kurs.
- **Eilmeldungen und Gerüchte:** Alle 6–9 s kommt eine Eilmeldung (+20 bis +50 % oder −20 bis −40 %,
  teure Aktien fallen eher). 5–7 s vorher bekommt jeder mit 75 % heimlich ein Gerücht dazu („Oma
  Gertrud: ‚Lava-Immobilien geht gleich baden!‘“); es stimmt in 65 % der Fälle, sonst nennt es die
  falsche Richtung oder die falsche Aktie.
- **Crash:** Jeder darf einmal pro Runde bei einer Aktie „Crash“ drücken. 5 s später fällt sie auf
  45 %; die anderen sehen die Warnung erst 3 s vorher, danach verrät die Eilmeldung, wer es war.
- **Wertung:** Vermögen (Bargeld + Aktien zum Schlusskurs), das meiste gewinnt. Rekord: höchstes
  Vermögen in Talern.
- **Netz:** Den Markt führt nur der Server (`market.gd`). Clients schicken Aufträge (`_rpc_trade`,
  höchstens 8 pro Sekunde) und den Crash (`_rpc_crash`), der Server schickt alle 0,25 s Kurse und
  Kontostände (`_rpc_state`), Gerüchte nur an den jeweiligen Spieler. Die Startkurse folgen aus der
  Saat der Runde. Abgänge werden nicht mehr gewertet.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/mongo_boerse_test.tscn` (Marktregeln, Runde mit
  Handel, Gerücht, Crash, Abgang und Wertung, Bild mit 12 Spielern), über das Netz
  `tools/mongo_boerse_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.

## Brückenbauer

- Jeder baut seine eigene Brücke über dieselbe Schlucht (Kennung `brueckenbauer`,
  `minigames/brueckenbauer/`). 60 s Bauzeit, 20 Holz. Die Brücke ist ein Raster aus 8 Feldern
  (je 1,5 m) über 3 Reihen (je 1,4 m); die Kamera steht seitlich in der Schlucht, gebaut wird mit
  der Maus. Die eigene Figur steht an der Felskante und hämmert bei jedem Bauteil.
  - Fahrbahn (oberste Reihe): Brett (1 Holz), ein zweiter Klick macht einen Balken daraus (+1).
  - Darunter nur Balken (2 Holz). Unter der Fahrbahn ist ein Balken eine **Strebe**, sind alle
    Reihen einer Spalte bis zum Grund belegt, ist es ein **Pfeiler**.
  - Rechtsklick (`aim`) reißt ab und gibt das Holz zurück (angesägte Teile: nichts).
- Statik (`bruecken_rules.gd`): Ein Feld ist die Fahrbahn zwischen zwei Stützen (Felskante oder
  Pfeiler). Belastung = Länge / (schwächstes Fahrbahnteil × 2 + Streben × 1,5), Brett 1, Balken 2,
  angesägt × 0,4. Über 1 bricht das Feld, sobald der Laster drauffährt. Beim Bauen färbt sich das
  Holz: gelb hält gerade so, rot bricht. Tragfähig sind z. B. zwei Pfeiler mit Brettern (16 Holz),
  Bretter mit vier Streben (16) oder ein Pfeiler mit Balken als Fahrbahn (20).
- **Sabotage:** Mit Q/E (`spectate_prev`/`spectate_next`) schaut man sich die anderen Brücken an
  und sägt dort mit Linksklick ein Teil an, drei Sägen pro Spieler. Wer angesägt wurde, bekommt
  eine Meldung; Reparieren kostet 1 Holz. Ein angesägter Pfeiler- oder Strebenbalken zählt gar
  nicht mehr. In den letzten 8 s ist Sägen gesperrt, damit man noch reparieren kann.
- Danach steigen alle Figuren in ihren Laster (Spielerfarbe) und fahren gleichzeitig los; die
  Kamera zeigt alle Brücken von oben, Q/E schaltet auf eine einzelne. Fehlt ein Brett, fällt der
  Laster durchs Loch, hält ein Feld nicht, stürzt es mit dem Laster in den Fluss. Wer drüben
  ankommt, steigt aus und jubelt.
- Wertung: erst wie weit der Laster kam (Felder), bei Gleichstand gewinnt, wer mehr Holz übrig
  hat. Gleich weit und gleich sparsam teilt den Platz. Nur solo, 2 bis 12 Spieler. Rekord: am
  meisten Holz übrig bei einer Ankunft.
- **Mutation „Termiten“ (20 %):** Alle 15 s nagen Termiten an jeder Brücke ein heiles Teil an
  (wie eine Säge, nicht in den letzten 8 s), dafür gibt es 26 statt 20 Holz.
- **Netzwerk:** Jeder Klick geht per `rpc_server` an den Server, der Holz, Sägen und Zeit prüft
  und das Feld an alle schickt. Nach der Bauzeit schickt er alle Raster noch einmal; die Fahrt
  ergibt sich daraus auf jedem Rechner gleich (reine Rechnung, keine Physik).
- Aussehen in `bruecken_look.gd` (Schlucht, Fluss, Bäume, Bauteile, Laster; alles aus Code, alle
  Materialien beim Laden).
- Bots bauen eine der drei tragfähigen Bauweisen, reparieren danach Angesägtes und sägen ab 15 s
  Spielzeit ab und zu bei einem zufälligen Gegner.
- Test: `godot --headless --path . res://tools/brueckenbauer_test.tscn` (Kosten, Statik, Bauweisen,
  Mausfeld, Holz- und Sägegrenzen, ganze Partie mit Rangliste, Termiten, Verlassen, Zeitablauf,
  Bot, 12 Spieler). Über das echte Netz mit Bots:
  `tools/brueckenbauer_lauf.sh AUSGABEORDNER [PORT [BOTS [MUTATION]]]` (alle Rechner sehen
  dieselben Brücken und dasselbe Ende).
## Pointen-Battle

Lückentexte mit der lustigsten Pointe füllen (Kennung `pointen_battle`, `minigames/pointen_battle/`).
Passt gut zu Mongo Date: albern, nie anzüglich.

- **Spieler:** 3 bis 12, nur solo. Alle stehen auf einer Bühne vor einem roten Vorhang, die Kamera ist
  fest; darüber liegt die Anzeige (`pointen_hud.gd`) mit Lückentext, Eingabefeld bzw. den beiden
  Pointen und rechts dem Punktestand.
- **Ablauf:** Bis 6 Spieler zwei Runden, darüber eine (sonst dauert es zu lange). Jede Runde bekommt
  jeder zwei Lückentexte („Das Schlimmste, was man beim ersten Date sagen kann: ___“) und hat 70 s
  für beide Pointen (tippen + Enter, höchstens 60 Zeichen). Jeder Lückentext geht an genau zwei
  Spieler (Ring über die gemischte Reihenfolge, also zwei verschiedene Gegner). Danach treten die
  Pointen Duell für Duell **anonym** gegeneinander an; alle anderen stimmen per Klick ab (12 s,
  vorbei, sobald alle abgestimmt haben). Erst bei der Auflösung treten die beiden Autoren ans
  Mikrofon, und man sieht, von wem was war.
- **Punkte:** 100 je Stimme, Abräumer (alle Stimmen) +100; die zweite Runde zählt doppelt. Wer
  nichts schreibt, bekommt eine Ersatzpointe vom Spiel („Ähm … Kartoffel?“), die nie Punkte bringt.
  Schreiben beide dasselbe (ohne Groß/klein und Satzzeichen am Ende), gibt es für keinen etwas. Die
  meisten Punkte gewinnen, Gleichstand teilt den Platz.
- **Mutation „Kurz und knapp“ (20 %):** Jede Pointe hat höchstens drei Wörter, der Rest wird
  abgeschnitten (auch vom Server).
- **Lückentexte:** `PROMPTS` in `rules.gd` (über 70; innerhalb eines Spiels kommt keiner
  doppelt). Neue einfach ergänzen: genau eine Lücke `___`, höchstens 110 Zeichen, jugendfrei; der
  Test prüft das.
- **Netz:** Den Ablauf führt nur der Server. Er lost die Duelle mit der Saat der Runde aus, schickt
  jedem nur seine eigenen Lückentexte (`_rpc_prompts`), prüft Pointen (`_rpc_answer`: eigenes Duell,
  nur einmal, gesäubert) und Stimmen (`_rpc_vote`: kein Autor, nur einmal), schickt das Duell ohne
  Namen (`_rpc_duel`, je Empfänger mit „darfst abstimmen“) und dann die Auflösung mit Punkten
  (`_rpc_reveal`). Abgänge: Ihre Pointen bleiben im Duell, sie selbst werden nicht mehr gewertet.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/pointen_battle_test.tscn` (Texte, Duell-Auslosung,
  Säubern, Punkte, zwei ganze Runden mit ungültigen Eingaben, Ersatz- und gleichen Pointen, Abgang,
  Mutation, Bild mit 12 Spielern), über das Netz `tools/pointen_battle_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.

## Mongo-Imbiss

Kleines Tycoon-Spiel auf dem Marktplatz (Kennung `mongo_imbiss`, `minigames/mongo_imbiss/`).

- **Spieler:** 2 bis 12, solo oder in Teams (Teams zählen ihre Kassen zusammen, Ratten nur an
  Gegner). Jeder hat eine eigene Bude mit gestreiftem Vordach in seiner Farbe und einem zufälligen
  Gericht (Mongo-Burger, Lava-Pommes, Donner-Döner …), die Figur steht hinter dem Tresen. Die Buden
  stehen im Bogen um den Platz, die Kamera ist fest. Bedienung nur mit der Maus (`imbiss_hud.gd`):
  unten die eigene Bude, rechts die Rangliste mit einem Rattenknopf je Konkurrent.
- **Ablauf:** 2 Minuten 15 Sekunden Markt. Start mit 100 Talern und 10 Portionen. Kunden kommen laufend
  (0,5 + 0,4 je Bude pro Sekunde), bei 40–55 s und 100–115 s ist Mittagsansturm (×2,2).
- **Kundenwahl** (`imbiss_rules.gd`): Logit-Wahl über alle Buden mit Vorrat nach Preis, Ruf,
  Werbung und Ratten, dazu immer die Möglichkeit, nichts zu kaufen (so viel wert wie ein Preis von
  7,5 T). Wer zu teuer ist, verkauft also kaum, und wenn alle teuer sind, gehen Kunden heim.
- **Aktionen:** Preis 1–12 T; Zutaten in Paketen (+10 Portionen für 15 T, höchstens 60 im Lager,
  Rest ist am Ende nichts wert); Werbung (30 T, 20 s, bis 40 s im Voraus); Ratten an einen
  Konkurrenten (35 T, danach 12 s Wartezeit): 20 s lang meiden ihn fast alle Kunden, die Ratten
  fressen alle 3 s eine Portion, und wer trotzdem kauft, ruiniert den Ruf. Der Kammerjäger (25 T)
  vertreibt sie sofort und macht die Küche 15 s rattensicher.
- **Ruf:** steigt bei Preisen bis 5 T, sinkt bei Wucher, leerem Vorrat und Ratten; wirkt auf die
  Kundenwahl.
- **Mutation „Rattenplage“** (20 %): Ratten kosten 15 T, und alle 15 s läuft von selbst eine in eine
  zufällige ungeschützte Küche.
- **Wertung:** Geld in der Kasse, das meiste gewinnt. Rekord: meiste Taler eines Spielers.
- **Netz:** Den Markt führt nur der Server (`imbiss_rules.gd`). Clients schicken Klicks
  (`_rpc_action`, höchstens 6 pro Sekunde), der Server schickt alle 0,25 s den Stand aller Buden
  (`_rpc_state`) und Meldungen (`_rpc_news`). Gerichte folgen aus der Saat der Runde. Kunden sind
  nur Bild: Jeder Rechner lässt für jeden neuen Verkauf einen Kunden zur Bude laufen. Abgänge
  werden nicht mehr gewertet.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/mongo_imbiss_test.tscn` (Regeln, Runde mit Klicks,
  Mutation, Teams, Abgang und Wertung, Bild mit 12 Spielern), über das Netz
  `tools/mongo_imbiss_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.

## Mongo-Küche

Zwei Küchen kochen um die Wette dieselben Bestellungen (Kennung `mongo_kueche`,
`minigames/mongo_kueche/`), Idee 20 der Ideenliste vom 13.12.2026.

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
  verfallene Bestellung kostet 10. Links stehen die offenen Bestellungen mit Geduldsbalken.
- **Bestellungen:** Ein Plan aus der Saat der Runde, für alle Küchen gleich: zwei leichte zum Start,
  dann alle 11–26 s eine (je mehr Köche in der größten Küche, desto schneller), höchstens 3 + Köche/3
  gleichzeitig offen. Die Geduld ist 45 s + 15 s je Zutat. 150 s Spielzeit.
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
  Rechnung aus Saat und Uhr, auf allen Rechnern gleich. Kurven schubst jeder Rechner selbst bei
  seiner Figur, Sahurs Treffer prüft der Server.
- **Bots:** siehe `docs/bots.md`.
- Aussehen in `kueche_look.gd` (Stationen, Zutaten, Teller, Laster, Straße; alles aus Code, alle
  Materialien beim Laden). Regeln ohne Autoloads in `kueche_rules.gd`.
- Tests: `godot --headless --path . res://tools/mongo_kueche_test.tscn` (Zutaten, Stationen, Rezepte,
  Bestellplan, Schollen/Laster/Sahur, ganze Gerichte über den Server, Reichweite, Verfallen,
  ungleiche Teams, solo, Verlassen, Bot-Entscheidungen, ein Bot kocht wirklich, 12 Spieler), über
  das Netz `tools/mongo_kueche_lauf.sh AUSGABEORDNER [PORT [BOTS]]` (alle sehen dasselbe Ergebnis,
  es wird serviert).

## Mongo-Taktik

Kleiner Auto-Battler mit den Helden aus der Liga der Mongos (Kennung `mongo_taktik`,
`minigames/mongo_taktik/`). Man kauft Helden, stellt sie auf und schaut zu, wie sie von selbst kämpfen.

- **Spieler:** 2 bis 12, nur solo. Feste Kamera auf ein Brett aus 7 × 6 Feldern: unten die eigene
  Hälfte (3 Reihen) und die Bank (7 Plätze), oben die Hälfte des Gegners, dahinter stehen alle
  Spieler (ihre Figuren) auf einer Tribüne und jubeln oder ducken sich nach jedem Kampf.
- **Ablauf:** 3 Runden, jede mit **Einkaufen** (30/25/25 s, vorbei, sobald alle „Bereit“ gedrückt
  haben) und einem **Kampf** (höchstens 25 s, meist 8–15 s), danach 4 s Ergebnis. Die Paarungen lost
  der Server so, dass sich möglichst keine wiederholt; bei ungerader Zahl kämpft einer gegen die
  „Wilden Mongos“ (Computer-Mannschaft).
- **Laden:** Gold 10/9/11 je Runde (Rest bleibt), 5 Karten, „Neu würfeln“ kostet 1. Helden: Rekrut
  (1 Gold, ein grauer Mongo mit Kopfnuss), Säbel und Pflaster (2), Brocken, Schleuder und Zunder (3).
  Aufs Brett dürfen 3/4/5 Helden; vor dem Kampf füllt der Server freie Plätze von der Bank auf
  (Nahkämpfer vorn). **Drei gleiche** Helden mit gleich vielen Sternen werden einer mit einem
  Stern mehr (★★ ×1,8, ★★★ ×3,2 auf Leben und Schaden); bei voller Bank geht ein Kauf nur, wenn
  er so verschmilzt. Verkaufen bringt den vollen Preis zurück (★★ dreifach).
- **Kampf** (`taktik_battle.gd`, nur Server, in Schritten von 0,1 s, ohne Zufall): Jeder Held läuft
  zum nächsten Gegner, greift in Reichweite an und sammelt Mana (Angriff +10, Treffer +5). Bei 100
  wirkt er statt des Angriffs die **R-Fähigkeit seines Liga-Champions** (Werte aus
  `minigames/liga_der_mongos/moba/champions/`, nur gelesen und auf das Brett umgerechnet: Leben und
  Fähigkeiten ×0,6, Reichweiten und Radien kleiner). Wer nach 25 s noch steht, gewinnt nach
  anteilig übrigem Leben.
- **Punkte:** Ein Sieg bringt in Runde 1/2/3 2/3/4 Siegpunkte, unentschieden die Hälfte (mit leerem
  Brett nichts). Bei gleichen Siegpunkten entscheidet der ausgeteilte Schaden.
- **Bedienung:** Karte anklicken = kaufen. Helden mit der Maus von der Bank aufs Brett (oder
  zurück) ziehen; auf einen besetzten Platz ziehen tauscht. Anklicken wählt aus (zeigt Rolle und
  Fähigkeit) und schaltet „Verkaufen“ frei; danach ein Feld anklicken setzt den Helden dorthin.
  Rechte Maustaste („Zielen“) hebt die Auswahl auf.
- **Netz:** Regeln (`taktik_rules.gd`) und Kämpfe führt nur der Server. Clients schicken Klicks
  (`_rpc_buy`, `_rpc_reroll`, `_rpc_move`, `_rpc_sell`, `_rpc_ready`) und bekommen ihren Stand privat
  (`_rpc_own`), den Ablauf (`_rpc_stage`), die Paarungen samt Aufstellung (`_rpc_battles`) und im Kampf
  alle 0,1 s die Einheiten aller Kämpfe (`_rpc_tick`, unzuverlässig). Jeder sieht seinen eigenen
  Kampf, die eigene Seite unten; Zuschauer den ersten. Abgänge werden nicht mehr gewertet (letzter Platz).
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/mongo_taktik_test.tscn` (Laden, Verschmelzen, Brett,
  Kampf, eine ganze Partie mit drei Spielern, Abgang, Bild und Klicks mit 12 Spielern), über das
  Netz `tools/mongo_taktik_lauf.sh AUSGABEORDNER [PORT [BOTS]]`.

## Schleuder-Mongos

Sich selbst per Schleuder in wackelige Bauwerke schießen (Kennung `schleuder_mongos`,
`minigames/schleuder_mongos/`). Idee von Niklas („man schießt seinen Charakter“).

- **Bahnen:** Jeder Spieler hat eine eigene Bahn (Abstand 9 m in z) mit Holzschleuder und Fähnchen in
  Spielerfarbe; alle Bahnen bekommen dasselbe Bauwerk (aus `GameManager.round_seed`, also fair):
  2–3 Türme mit 2–3 Stockwerken aus Holz, Stein oder Eis (Pfeiler 0,45 m breit), manchmal ein
  Steinsockel, oben Pokal oder Giebel, mindestens drei goldene Pokale. Die Kamera schaut seitlich auf die eigene Bahn (Bahnen davor
  werden ausgeblendet), folgt der fliegenden Figur und wechselt mit Q/E (`spectate_prev`/`spectate_next`)
  zu den anderen.
- **Schießen:** Die eigene Figur sitzt klein in der Schleuder. `primary` halten, nach hinten ziehen
  (höchstens 2,4 m, das Band dehnt sich mit), weiße Punkte zeigen die Flugbahn; loslassen schießt,
  `aim` bricht ab. Drei Schüsse, 75 s Zeit. Ein Schuss ist vorbei, wenn die Figur 0,6 s fast ruht,
  nach 6 s oder wenn sie davonfliegt; dann sitzt sie wieder in der Schleuder (ohne Schüsse steht sie
  daneben und jubelt, wenn alle Pokale liegen).
- **Punkte:** Ein Teil zählt als umgeworfen, sobald es 0,5 m verrutscht oder sich um 0,4 rad dreht
  (Pokale bei 0,5 m bzw. 0,7 rad): Eis 5, Holz 10, Stein 20, Pokal 50. Liegen alle Pokale,
  gibt es 40 je übrigem Schuss, und man ist fertig. Auch spätes Nachrutschen zählt noch, bis alle fertig
  sind (danach 2 s Nachwackeln, 6 s Auswertung). Meiste Punkte gewinnen; im Team werden sie summiert.
  Solo und Team, 2 bis 12 Spieler. Rekord: meiste Punkte in einer Runde.
- **Stabilität:** Figur 5 (Bauteile wiegen um 1–1,5), Reibung 1,0. Abgestimmt mit Bots (gezielt, Stärke
  mittel, 144 Bahnen aus 12 Saaten): alle Pokale nach 1/2/3 Schüssen auf 32/58/77 % der Bahnen (vorher
  49/86/94 %); ganz daneben (0 Punkte) gehen gut 10 % der ersten Schüsse.
- **Auswertung mit Überblick:** Am Ende schaut die Kamera schräg von vorn oben auf alle Bahnen
  nebeneinander (Abstand je nach Bahnzahl, damit Schleuder und Bauwerk jeder Bahn im Bild sind), die
  Ergebnisliste mit Punkten und Pokalen steht oben rechts statt der Punkteliste. Q/E schalten wie im
  Brückenbauer zwischen den einzelnen Bahnen und dem Überblick um.
- **Mutation „Mondschwerkraft“ (20 %):** Schwerkraft × 0,4 für Figuren und Bauteile (die Zielhilfe
  rechnet mit).
- **Netzwerk:** Nur der Server rechnet Physik (Jolt; `RigidBody3D` mit gesperrtem z und nur Drehung um
  z, je Bahn eine Ebene). Clients schicken nur Winkel und Kraft (`_rpc_fire`, der Server prüft Bereich,
  Schusszahl, Zeit). Der Server schickt 20-mal pro Sekunde die Lage (x, y, Drehung) aller Teile, die
  sich bewegt haben, und der fliegenden Figuren (`_rpc_states`, unzuverlässig), alle 1,5 s und vor der
  Auswertung alles zuverlässig (`_rpc_states_full`); Clients ziehen die Teile weich nach. Umgeworfene
  Teile, Punkte und Bonus kommen zuverlässig (`_rpc_knocked`).
- **Bots:** zielen auf einen zufälligen stehenden Pokal: Winkel zufällig, Kraft aus der Wurfparabel,
  Fehler nach `--bot-staerke` (siehe `docs/bots.md`).
- Aussehen in `schleuder_look.gd`, Regeln (Bauwerke, Punkte, Flugbahn, Bot-Rechnung) in
  `schleuder_rules.gd`.
- Tests: `godot --headless --path . res://tools/schleuder_mongos_test.tscn` (Bauwerke für 60 Saaten,
  Zielhilfe, Bauwerke stehen von selbst, Schussgrenzen, Treffer und Punkte, Bonus, Client-Abgleich,
  ganze Partie mit Bots, Mondschwerkraft, Verlassen, Zeitablauf, 12 Spieler, Überblick mit 3 und 12
  Bahnen ganz im Bild). Über das echte Netz:
  `tools/schleuder_mongos_lauf.sh AUSGABEORDNER [PORT [BOTS [MUTATION]]]` (alle Rechner sehen denselben
  Punktestand und dieselbe Lage der Teile).

## Chaos-Minigolf

Alle putten gleichzeitig auf derselben Bahn, und die Bälle stoßen sich gegenseitig weg (Kennung
`chaos_minigolf`, `minigames/chaos_minigolf/`). Idee 19 aus der Ideenliste vom 13.12.2026.

- **Spieler:** 2 bis 12, solo und im Team (die Schläge eines Teams zählen zusammen). Jeder hat einen
  Ball in seiner Farbe; die eigene Figur steht mit Schläger daneben, läuft dem Ball nach und jubelt
  am Rand, wenn er drin ist. Third-Person-Kamera hinter dem eigenen Ball.
- **Steuerung:** Maus zielt (Kamera), `primary` halten lädt die Kraft (die Anzeige pendelt in 2,2 s
  hoch und wieder runter), loslassen schlägt, `aim` bricht ab. Schlagen darf nur, wessen Ball still
  liegt. Wer eingelocht hat, schaut mit Q/E (`spectate_prev`/`spectate_next`) den anderen zu.
- **Drei Bahnen nacheinander** (liegen nebeneinander, `golf_course.gd`), je höchstens 50 s und
  10 Schläge:
  1. **Windmühle:** Der einzige Weg führt durch den Durchgang unter der Mühle; steht ein Flügel unten
     (etwa ein Drittel der Zeit), prallt der Ball ab und wird zurückgehauen. Dahinter Pfosten.
  2. **Looping:** Eine Wand mit schmalem Kanal, im Kanal der Looping. Ab 6 m/s am Einstieg kommt der
     Ball herum (danach mit 75 % des Tempos), sonst rollt er zurück.
  3. **Lava:** Zwei schmale Brücken über ein Lavabecken, vor dem Loch ein Drehbalken. Ein Ball in der
     Lava schmilzt: zurück zum Ort des letzten Schlags und ein Strafschlag.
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
  ohne Regeln voraus und gleichen sanft an; Ereignisse (`_rpc_holed`, `_rpc_lava`, `_rpc_loop`,
  `_rpc_hole_end`, `_rpc_hole_start`) kommen zuverlässig. Ältere Zustände über einem neueren
  Schlag (weniger Schläge), einem Einlochen oder einem laufenden Looping werden verworfen.
- **Aussehen** (`golf_look.gd`): Kunstrasen auf Sockel, Holzbanden mit weißer Kante, Mühle mit
  Ziegeldach und drehenden Flügeln, roter Looping, Lava mit dem Lava-Shader, gelber Drehbalken,
  Loch mit Fahne, Schild hinter dem Loch, Bäume (feste Saat). Alle Materialien beim Laden.
- **Bots:** siehe `docs/bots.md`.
- Tests: `godot --headless --path . res://tools/chaos_minigolf_test.tscn` (Ausrollen, Banden,
  Pfosten, Bälle stoßen sich, Loch, Lava, Looping mit und ohne Schwung, Windmühle, Drehbalken,
  Abschläge für 2 bis 12, Kraftanzeige, Schlagprüfung, alte Zustände, ganze Partien mit 2 und 12
  Spielern, Teams, Verlassen, Zeitablauf), über das Netz
  `tools/chaos_minigolf_lauf.sh AUSGABEORDNER [PORT [BOTS]]` (alle sehen dieselben Schläge).

## U-Boot im Dunkeln

Torpedo-Duell in einem stockdunklen Unterwasser-Becken, das man vor allem mit den Ohren spielt
(Kennung `uboot_sonar`, `minigames/uboot_sonar/`). Idee von Niklas: „Man sieht fast nichts und hört nur
Sonar-Pings. Jeder Ping zeigt einem kurz die Karte, verrät aber auch die eigene Position.“ Hat mit
„Leck im U-Boot“ nur das Wort U-Boot gemein: dort läuft man zu Fuß durch ein sinkendes Boot, hier
fährt jeder sein eigenes.

- **Becken:** rund, Radius 34 m + 3 m je Spieler, mit 6 + Spielerzahl Felssäulen (aus einer Saat der
  Spieler-IDs, auf allen Rechnern gleich; nie auf Start- oder Wiederauftauch-Plätzen). Der Rand ist
  ein schwach rot glimmender Bojen-Ring. Umgebung fast schwarz, dichter Nebel; nur das eigene Boot hat
  einen Scheinwerfer (ca. 16 m) und ein schwaches Licht rundum. Schwebeteilchen („Meeresschnee“)
  zeigen die eigene Bewegung.
- **Boot:** kleines U-Boot in Spielerfarbe mit Glaskuppel, darin sitzt die eigene Figur (mit Kosmetik).
  `move_*` steuern (vor/zurück, drehen), Höchsttempo 7 m/s, rückwärts langsamer. Kamera schräg
  hinter und über dem Boot.
- **Sonar-Ping** (`jump`, Abklingzeit 3,5 s): Eine Welle läuft mit 30 m/s bis 46 m hinaus. Was sie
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
  versenkt wurde (sonst geteilter Platz). Nur solo, 2 bis 12 Spieler. Rekord: meiste Versenkte in einer
  Runde.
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
  `sonar_look.gd`.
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
- **Arena** (`billard_space.gd`, ohne Autoloads): Sonne in der Mitte (Radius 2,2), Bande als Ring
  (Radius 18, Abprall 0,8), drei Planeten auf festen Kreisbahnen (Radius 5, 10,4 und 15,2; der
  äußere andersherum), die mit der Spielzeit wandern, Monde abprallen lassen (auch liegende anschubsen)
  und selbst etwas anziehen.
- **Kleine Runden** (`SMALL_ROUNDS`, `Space.configure(Spielerzahl)` in `setup`): Mit 2 bis 4 Spielern
  schrumpft das Sonnensystem, sonst treffen sich die wenigen Monde zu selten. Maßstab 0,75/0,78/0,85
  für Planetenbahnen und -größen und den Startring, Bande entsprechend (2 Spieler: Radius 13,9), Sonne
  0,72/0,74/0,8-mal so stark (der Sog-Ring nimmt trotzdem etwas mehr der Arena ein). Mond, Sonnengröße und
  Schusstempo bleiben, die Kamera rückt mit. Ab 5 Spielern unverändert. Bot-Simulation (90 s, ohne Netz)
  vorher/nachher, Abschüsse je Runde: 2 Spieler 2,3 → 3,7, 3 Spieler 4,5 → 6,6, 4 Spieler 7,7 → 9,7
  (5 Spieler: 10,9).
- **Physik:** alles flach in der XZ-Ebene, 4 Unterschritte je Physik-Tick. Anziehung der Sonne 110/r²,
  der Planeten schwächer. Sternenstaub bremst (1,4 m/s² fest + 0,45 × Tempo), ein Schuss (3–16 m/s)
  rollt ohne Schwerkraft rund 23 m. Ein langsamer Mond bleibt liegen, aber nur außerhalb des **Sogs**
  (Radius √(110/1,4) ≈ 8,9 m, orange Linie): Dort zieht die Sonne stärker, als der Staub bremst, und der
  Mond fällt hinein, wenn er nicht herausgeschossen wird. Monde stoßen sich (gleiche Masse, 0,95).
- **Wertung:** Verglüht ein Mond, bekommt einen Punkt, wer ihn zuletzt angestoßen hat (höchstens 8 s
  her; angestoßen hat, wer schneller auf den anderen zuflog). Ohne fremde Hilfe hineingefallen: −1 für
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

## Einstellungen

- Knopf „Einstellungen“ im Hauptmenü, in der Lobby (auch ESC) und im Spiel im Pausenmenü (ESC).
- Grafik: Vollbild (auch F11), VSync, Qualität Hoch / Mittel (ohne SSAO) / Niedrig (ohne
  SSAO und Leuchten, 3D-Auflösung 75 %). Audio: Gesamtlautstärke (Bus „Master“; das Spiel
  hat bisher keine Sounds). Gespeichert in den Abschnitten `graphics` und `audio`,
  angewendet beim Start (`Settings.apply_all`). `--open-settings` öffnet das Fenster sofort
  (nur zum Testen).
- Mausempfindlichkeit getrennt
  für Lauf-Spiele (Third-Person), Ego-Sicht (Scharfschützen), Flugspiel und Autospiel
  (Umschauen), je Faktor 0,2–3,0. Gespeichert in `user://settings.cfg`, Abschnitt `mouse`.
- Code: `core/settings.gd` (`Settings.mouse("flight")` usw.), Fenster `ui/settings_panel.gd`.
  Neue Minispiele mit Maussteuerung multiplizieren ihre Empfindlichkeit mit dem passenden Faktor.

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
  `interact` (E), `reload` (R), `drop` (G), `whistle` (F), `look_back` (Mausrad drücken),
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

## Zuschauen

- Wer ausgeschieden ist und jemandem folgt, sieht oben „Du schaust zu: <Name>“ in dessen
  Farbe. Minispiele rufen dazu in jedem Frame `Minigame.show_spectating(id)` auf
  (`core/spectate_banner.gd`, blendet sich ohne Auffrischung selbst aus). Eingebaut in
  Bodenlava, Flieger, Heiße Kartoffel, Plattform-Fallen, Scharfschützen, Sumo-Ring,
  Tung Tung Tung Sahur, Mongo Fighters (dem Kämpfer mit mehr Leben in der gezeigten Arena) und
  Kartrennen (dort folgt man dem Führenden).

## Figuren-Synchronisation (AvatarSync)

- Jeder Zustand (Position, Blickrichtung, Animation) trägt die Simulationszeit des Absenders.
  Der Server leitet alle Zwischenstände weiter (nicht nur den letzten), die Empfänger puffern
  sie und spielen fremde Figuren leicht verzögert (mind. 0,1 s, mehr bei unregelmäßigen
  Paketen) zwischen zwei Zuständen ab (`PlayerAvatar._play_snapshots`).
- Grund: Ist das Fenster eines Spielers im Hintergrund, bremst Windows es aus, und seine
  Pakete kommen in Schüben. Ohne Puffer ruckelte seine Figur bei allen anderen.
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

- **Nur die Darstellung:** Vorhergesagt wird, wo fremde Spieler *gezeigt* werden. Was der Server
  prüft, bleibt unverändert. Sumo-Ring, Mongo-Panzer, Lasertag, Mongo Royale, Liga der Mongos, Scharfschützen und Mongo-Mechs binden die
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

## Ladescreen zwischen den Minispielen

- Die Intro-Phase ist zugleich der Ladescreen: Partyhintergrund, Titel, Beschreibung,
  Steuerung, Teams und ein Ladebalken. Dahinter wird das Minispiel aufgebaut. Sie dauert 5 s;
  wer dann noch lädt, auf den wartet der Server höchstens bis 7 s (`INTRO_MAX`). Jeder Client
  meldet per `_rpc_loaded`, dass sein Minispiel steht. Wer auch nach 7 s nicht fertig ist,
  steigt verspätet ein.
- Clients laden die Szene im Hintergrund-Thread (`ResourceLoader.load_threaded_request`,
  bei der Team-Auslosung schon vorab). Solange sie laden, ist `multiplayer_poll` aus:
  Nachrichten des Servers an das noch fehlende Minispiel werden von ENet gepuffert und
  danach in der richtigen Reihenfolge verarbeitet. Der Server lädt sofort.

## Sound

Effekte spielt `core/sfx.gd` ab (`Sfx.play`, `Sfx.play_at`, `Sfx.attach_loop`), die Dateien und
ihre Quellen liegen in `assets/sounds/`. Es gibt die Kanäle „Musik“ und „Effekte“
(`default_bus_layout.tres`) mit Reglern in den Einstellungen. Zum Anhören im Spiel:
`tools/sound_test.sh MINISPIEL_ID [ANZAHL_BOTS]`.

Gewinnt jemand ein Minispiel, hören alle beim Rundenergebnis `sieg` (`ui/round_overlay.gd`, gilt
von selbst für jedes Minispiel). Bei völligem Gleichstand oder ohne Wertung bleibt es still. Die
Siegerehrung am Ende der Partie hat ihren eigenen Klang (`jubel`, in `ui/victory_screen.gd`).

## Einleitung und Siegerehrung

- Beim Start läuft eine Einleitung: 4 s Logo mit „Claude + Josh präsentieren“, danach
  Kamerafahrt über die Scharfschützen-Karte mit herumlaufenden Figuren. Nach 4 s erscheint
  der Titel „Mongo Party“ (Schrift: Luckiest Guy, Apache-Lizenz, `assets/fonts/`).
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

## Scharfschützen

- Ego-Perspektive mit Scharfschützengewehr: 5 Schuss, dann 2,5 s nachladen (automatisch
  oder mit R). Etwa 1 s zwischen zwei Schüssen. Ein Treffer reicht.
- Rechtsklick (halten): Zielfernrohr, starker Zoom, langsamer laufen, Maus feiner.
  Ohne Zielfernrohr streut der Schuss.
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
- Karte (`minigames/scharfschuetzen/sniper_map.gd`): 84 × 84 m, punktsymmetrisch, mit
  Häusern (Fenster auf Augenhöhe, Tür), zwei Aussichtstürmen mit Rampe, Mauern, Hecken,
  Kistenstapeln, Felsen, Bäumen und einem Brunnenplatz in der Mitte. 10 Startpunkte (ab 11
  Spielern 12).
  Neue Objekte trägt man in `HALF` ein, sie werden automatisch gespiegelt.
- Zwei kleine, gespiegelte Teiche (um (18, 20) und (−18, −20)) mit Sandrand, Schilf, zwei
  Steinen und dem Wellen-Shader des Fliegers. Sie sind flach, man kann durchwaten.
- Dazu kommen Container, ein Autowrack, ein Schuppen, Heuballen, Fässer und weitere Kisten,
  Hecken und Bäume.
- In der Hand sieht man ein Scharfschützengewehr (mit Rückstoß, Wackeln beim Laufen und
  Nachlade-Bewegung). Mit Zielfernrohr wird es ausgeblendet.
- Der Server prüft jeden Schuss mit einem Strahl gegen Karte und Trefferzonen der Figuren.

**Allgemein bei Team-Spielen:** Das Framework platziert immer ganze Teams. Alle Spieler
eines Teams bekommen deshalb dieselben Punkte.

- Gewehr: brüniertes Metall, Holzschaft mit eigener Maserung (`gun_wood.gdshader`, im
  Objektraum, damit sie beim Bewegen nicht schwimmt), Linsen, Fernrohrringe,
  Mündungsbremse, Backenauflage und Kammerknopf aus Messing.

## Lasertag

- Ego-Perspektive, solo oder Team (kein Eigenbeschuss, Strahlen gehen durch Teamkollegen),
  ab 2 Spielern. Ein Durchgang von 2,5 Minuten. Jeder hat 3 Leben ohne Regeneration;
  der dritte Treffer schaltet aus und gibt dem Schützen einen Punkt.
- Laserpistole: 15 Schuss, 0,2 s zwischen zwei Schüssen (Maustaste halten = Dauerfeuer),
  2 s Nachladen (automatisch oder mit R).
- Wer ausgeschaltet wird, taucht nach 1,5 s mit vollen Leben wieder auf und ist 0,5 s geschützt (leuchtet, hat keine
  Trefferzone). Den Platz wählt der Server (`_choose_spawn`): der Startpunkt, dessen nächster
  anderer Spieler am weitesten weg ist und auf den niemand freie Sicht hat (Strahlen von
  Augenhöhe, Blickrichtung egal). Gilt auch für den Start der Runde.
- Arena (`minigames/lasertag/laser_map.gd`): 72 × 72 m, 12 × 12 Zellen, punktsymmetrisch, aus
  fester Saat (`SEED`). Zwischen je zwei Zellen steht eine Wand, Wand mit Fenstern, Wand mit
  Tür, halbe oder niedrige Wand oder nichts (Anteile in `_random_edge`). Jede Zelle hat
  mindestens zwei Ausgänge, alle sind erreichbar. In der Mitte ein Podest mit zwei Rampen.

## Sniper vs Runner

- Ab 3 Spielern, nur solo. 3 Durchgänge à max. 75 s; je Durchgang 1 Sniper (ab 5 Spielern 2, ab 11 drei),
  ausgelost. Niemand ist zweimal Sniper, solange andere noch nicht dran waren.
- **Runner** (Third Person, 1 Leben): vom Start über Markt und Baustelle in den Rohbau laufen,
  springen, ducken, **Shift = Dash** (alle 5 s). Wer den Rohbau erreicht, bekommt ein Gewehr,
  wechselt in die Ego-Sicht und kann die Sniper erschießen.
- **Vorteil im Rohbau:** vorn nur drei schmale Schießscharten (1 m breit, 1,3 bis 1,85 m hoch,
  `Course.SLITS`); geduckt ist man hinter der Brüstung sicher. Eine Schutzwand verdeckt den vorderen
  Eingang vom Turm aus. Das Gewehr der Runner ist stärker (`Rules.RUNNER_*`: 5 Schuss, Laser nach
  0,25 s, alle 0,5 s ein Schuss, 2 s Nachladen). Solange ein Runner dort bewaffnet ist, leuchten
  Scheinwerfer über den Scharten und blenden den Sniper, der durchs Zielfernrohr darauf schaut
  (je genauer, desto heller, höchstens 82 %; nur Optik, `_update_glare`).
- **Sniper** (Ego-Sicht auf dem Turm, 1 Leben): Rechtsklick halten = zielen, Linksklick =
  schießen, R = nachladen. Der Laser muss 0,6 s an sein, bevor ein Schuss geht, und geht nach
  6 s am Stück kurz aus. 3 Schuss, dann 3 s Nachladen. Die Lampe über dem Sniper zeigt es den
  Runnern: rot = zielt, grün = lädt nach. In den ersten 5 s darf er nicht schießen.
- Zeitfenster für die Runner: Nachladen, Laser, Rauchwolken (Schüsse gehen hindurch) und der
  fahrende Container vor der Baustelle. Wer raus ist, schaut zu und wirft mit der Leertaste
  Rauch vor den beobachteten Runner (alle zusammen einmal in 10 s).
- Sind alle Sniper raus, haben die Runner noch 12 s freie Bahn; sind alle übrigen Runner im
  Ziel, dauert das Duell höchstens 20 s.
- Punkte je Durchgang: Runner je 1 für Markt, Baustelle und Ziel, dazu 2 für einen
  erschossenen Sniper. Sniper 5 × Anteil der erwischten Runner (wer bei Zeitablauf nicht im
  Ziel ist, zählt halb). Am Ende entscheidet die Summe.
- Alle Werte stehen in `rules.gd`, Strecke und Deckungen in `course.gd`. Keine offene Stelle
  ist länger als etwa 1,5 s. Der Server entscheidet alles und prüft die gemeldete Bewegung auf
  Tempo, Wände und Spielfeld; Unplausibles zählt nicht und wird zurückgesetzt.
- Test (Dash): `godot --headless --path . res://tools/runner_sniper_test.tscn`.

## Mongo Royale

Battle Royale, Kennung `battle_royale`. Anfangs ausgeschaltet (`off_by_default`): Es kommt erst in die Auslosung, wenn der Spielleiter es
unter „Modi & Mutationen“ einschaltet. Zum Testen `--minigame battle_royale` am Server.
2 bis 12 Spieler, solo oder in Teams zu 2 (bei 4, 6, 8 Spielern) oder 3 (bei 6, 9, 12), sonst solo. Kein
Rekord. Mutation „Turbo“ (20 %): doppeltes Lauftempo am Boden (`TURBO_FACTOR`, auch in der
Server-Prüfung der Meldungen); Fall und Fallschirm bleiben gleich.

- **Ablauf:** Ein dreimotoriges Flugzeug der 1930er quert die Insel in 20 s auf 120 m Höhe, alle
  sitzen auf den Tragflächen. Leertaste springt ab, wer sitzen bleibt, fällt am Ende raus. Der freie
  Fall ist lenkbar (21 m/s), 30 m über dem Boden (oder Dach) öffnet der Fallschirm von selbst und
  gleitet langsam (1,4 m/s, rund 21 s) mit Partikelspur an den Schirmkanten. Kein Fallschaden.
- **Emotes im Flugzeug:** Vor dem Absprung gehen das Emote-Rad (T) und 1–8 wie sonst im Spiel
  (`docs/emotes.md`, gleiche Logik und Netzwerkwege). Dafür `emotes_while_playing = true` in der
  `info.tres` und `emotes_allowed_now()` im Minispiel: nur in `Phase.PLANE`. Nach dem Absprung sind
  die Tasten wieder für Inventar und Kampf frei, ein laufendes Emote endet dann sofort. Nur Optik.
- **Zone** (`br_zone.gd`, Tabelle `STAGES`): schrumpft ab 1:30 in vier Stufen auf null (5:45). Der
  nächste Kreis steht vorher auf der Minikarte. Schluss ist spätestens nach 6 Minuten.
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
  den langen Sichtlinien (`COVER`) und wenige Fenster (`_has_window`). Wer an der Karte etwas ändert,
  misst mit `godot --headless --path . res://tools/battle_royale_sicht.tscn` nach.
  Alles wird je 64-m-Kachel und Material zu einem Mesh zusammengefasst (zusammen knapp 100),
  der dedizierte Server baut nur die Kollision. Im Log steht eine Prüfsumme: Sie muss bei Server und
  Clients gleich sein.
- **Server** entscheidet über Flugphase, Zone, Leben und Ausscheiden. Gemeldete Positionen nimmt er
  nur an, wenn sie möglich sind (`_check_report`, `_check_ground`: Tempo, Kartenrand, Wände, Schweben),
  sonst setzt er die Figur zurück. Was schneller als normal bewegt (z. B. ein Rückstoß), muss dort
  berücksichtigt werden.
- **Waffen** (`br_rules.gd`, dort stehen alle Werte): Pistole, Maschinenpistole, Sturmgewehr,
  Schrotflinte, Sniper (mit Zielfernrohr) und Raketenwerfer. Jede gibt es in **Seltenheitsstufen**:
  grau −10 % Schaden, grün −5 %, blau wie in der Tabelle, lila +5 %, gold +10 %. Pistole nur bis blau,
  Sniper nur lila und gold, Raketenwerfer immer gold. Erst wird die Waffe gewürfelt (`chance`), dann
  die Stufe (`RARITY_WEIGHTS`). Die Sniper (4 %) und der Raketenwerfer (2 % der Waffen) sind selten, die Sniper feuert höchstens alle 2,2 s. Die Farbe der Stufe leuchtet an der Waffe, am Boden und im Inventar.
- **Inventar:** Platz 1 ist das Messer, dazu 5 Plätze für alles (Tasten 2–6). Munition ist unbegrenzt
  (Raketenwerfer: 5 Raketen). Ist es voll, tauscht Aufheben den gewählten Platz; mit dem Messer in der
  Hand bleibt der Gegenstand liegen. Hält man das Messer, kommt Aufgehobenes gleich in die Hand. Wer
  ausscheidet oder geht, lässt alles fallen, nur das Messer nicht. **Aufheben-Sperre:** Was jemand
  selbst ablegt (G oder beim Tauschen), hebt er `PICKUP_LOCK` (1,5 s) lang nicht wieder auf: der Server
  lehnt es ab (`_locks` in `br_loot.gd`), der Rechner des Spielers bietet es nicht an (`_rpc_lock`), so
  geht anderes in Reichweite vor. Alle anderen dürfen es sofort nehmen.
- **Messer** (`Rules.KNIFE`, Art `knife`, immer grau): hat jeder ab dem Absprung fest auf Platz 1. Nicht
  ablegbar, nicht verschiebbar, nie in Kisten, am Boden oder in Lootdrops. Linksklick (gedrückt halten
  geht auch) sticht: 20 Schaden, alle 0,6 s. Der Server trifft den nächsten Gegner, dessen Trefferzone
  (dieselbe Kapsel wie für Schüsse) höchstens 1,6 m vor der Brust liegt, in einem Kegel von ±60° zur
  Blickrichtung und ohne Wand dazwischen (`_server_stab`). Animation: `Character.strike()` (ausholen
  über die Schulter, diagonal durchziehen, Rumpf dreht mit), dazu ein Lichtbogen und ein Zischen. Bots
  nehmen es ohne Schusswaffe oder wenn ein Gegner direkt vor ihnen steht.
- **Umsortieren** (`br_inventory.gd`): Tab öffnet das Inventar, Tab, ESC oder ein Klick daneben schließt
  es (wer Tab hält, schließt mit dem Loslassen). Ziehen tauscht zwei Plätze, ein Klick nimmt den Platz in
  die Hand, 2–6 über einem Gegenstand legt ihn auf diesen Platz (das Messer bleibt auf Platz 1). Laufen geht weiter, Schießen und Kamera
  ruhen. Den Tausch prüft der Server (`server_swap`); was man hält, bleibt in der Hand, Nachladen und
  Heilen laufen weiter. Beim Umfallen, Ausscheiden, Aufhelfen und Rundenende geht es von selbst zu.
- **Vorschaubilder** (`br_icons.gd`): entstehen beim Laden einmal aus den Modellen in `br_models.gd`,
  für jede Art in `Rules.KINDS` und jede Stufe. Ein neuer Gegenstand braucht also kein eigenes Bild.
- **Gegenstände:** Granate (2,5 s Zünder), Verband, Verbandskasten, Schildtrank (mit 40 % der häufigste Fund); beim Heilen ist man
  langsam. Der Schild fängt Schaden zuerst ab, nur die Zone geht an ihm vorbei.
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
  Clients: `tools/royale_inventar_lauf.sh AUSGABEORDNER`.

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
  Abklingzeit ab der Rückkehr). Der Jäger ist 10 % schneller, glüht rot und blickt immer in
  Kamerarichtung.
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
  - **Bärenfalle** (zum Auslegen): liegt sichtbar für alle am Boden, ist nach 1 s scharf und schnappt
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
- **Karte** (`tung_map.gd`): Bahnsteig 64 × 12 m mit zwei Gleisen (Sprung hinunter und
  wieder hinauf, rund 1 m), einem stehenden Zug auf dem einen Gleis (Lücken zwischen den Wagen
  zum Durchschlüpfen), 14 Säulen in zwei Reihen, Dachstücken, Bänken, Automaten, Mülleimern,
  Gepäckwagen, Kiosk und Aufzugschächten. Alles aus Quadern, ohne Zufall. Hinter den Mauern liegt
  Boden, damit die Weggeschlagenen landen können. Spielerzahl-unabhängige Startplätze in einer
  Reihe über den Bahnsteig.
- **Verwandlung:** Der Jäger wird für alle sichtbar zu Tung Tung Tung Sahur (`tung_look.gd`): Holzklotz
  mit Rindenstreifen als Rumpf, dünne Stockarme und -beine, das Holzgesicht der Kosmetik „Triple-T“
  (`assets/kosmetik/triple_t.json`) statt Kopf und Hut. Jeder Rechner baut es selbst aus der
  Jäger-Angabe, die schon über `_rpc_begin` kommt; ein dedizierter Server zeigt nichts. Beim
  Verlassen der Szene wird zurückverwandelt (`TungLook.revert`).
- **Erfolg „Triple-T“:** Jeder Treffer des Jägers (Schlag oder Wurf) zählt der Spieler-ID als
  `tung_hits` (`PlayerProfiles.server_count`, gespeichert wie die anderen Zähler in `user://spieler.json`).
  Gäste und Treffer gegen das eigene zweite Fenster zählen nicht. Bei 25 Treffern insgesamt schaltet
  das Gesicht „Triple-T“ frei (`{"type": "tung_hits", "count": 25}`).
- Bots: Gejagte laufen vom Jäger weg und weichen seitlich aus, der Jäger läuft zum Nächsten,
  schlägt in Reichweite, wirft auf 6–16 m und trommelt.
  Gejagte Bots holen sich bei Abstand eine Kiste auf dem Bahnsteig (nicht im Gleisbett), werfen das Netz
  bei freier Sicht auf 3–18 m, legen die Bärenfalle bei 3,5–12 m Abstand und zünden bei unter 5,5 m den Boost.
- Töne: `tung_trommel`, `tung_schlag`, `tung_wurf` (mit `tools/sounds_erzeugen.py` erzeugt).
  Das Menübild ist ein gezeichneter Platzhalter.
- Tests: `godot --headless --path . res://tools/tung_sahur_test.tscn` (Regeln mit 12 Spielern:
  Schlag, Kegel, Abklingzeiten, Flug, Trommel, Wurf, Ende, Zeit, Weggehen, Verwandlung, Treffer-Zähler, Kisten,
  Fangnetz, Bärenfalle, Betäubung und Schonzeit, Boost) und über das Netz
  `tools/tung_sahur_lauf.sh AUSGABEORDNER [PORT [BOTS]]` (Server und Bots: derselbe Jäger,
  dieselben Flüge, Trommeln und Würfe sowie gleich viele Kisten, Netze, Fallen, Festsetzungen und Boosts auf jedem Rechner, dasselbe Ende).

## Kaiju-Alarm

- Nur solo, 2 bis 12 Spieler (`minigames/kaiju_alarm/`): **einer gegen alle.** Ein Spieler ist das
  Monster, seine Figur ist 14-mal so groß (rund 28 m) und trägt Rückenstacheln, Schwanz, Krallen und
  glühende Augen. Alle anderen sind die Armee. Wer das Monster ist, entscheidet die Rundensaat
  (`GameManager.round_seed`), deshalb weiß es jeder Rechner schon in `setup()`.
- **Stadt** (`kaiju_rules.gd`, auf jedem Rechner aus derselben Saat): 5×5 Blöcke mit je bis zu vier
  Häusern (6 bis 26 m hoch, in der Mitte höher), Straßen dazwischen, in der Mitte ein Platz mit
  Brunnen. Lebenspunkte je Haus 40 + 5 je Meter Höhe. Häuser haben einen Kollisionskasten auf Ebene 3
  (Wert 4): Soldaten und Panzer laufen dagegen, Monster und Mecha laufen hindurch. Ein Haus mit 0
  Lebenspunkten versinkt mit Staubwolke, Trümmer bleiben liegen und halten nicht mehr auf.
- **Monster:** Linksklick Prankenhieb (15 m, 60° zu jeder Seite, 1 s), Rechtsklick Atomstrahl (80 m, quer
  durch alles bis zum Boden, 12 s), Leertaste Stampfen (Fußsoldaten bis 10 m, Fahrzeuge und Häuser bis
  16 m, 6 s). Durchs Haus laufen zerstört es langsam (12 je Sekunde). Lebenspunkte 400 + 300 je Soldat.
- **Armee:** Soldaten schießen mit dem Gewehr (4 Schaden, 0,4 s, 70 m; Häuser halten Schüsse auf).
  E (Benutzen) steigt in einen **Panzer** (Basis im Süden, 2, ab 6 Soldaten 3; 80 Lebenspunkte,
  Kanone 20 Schaden alle 1,6 s) oder einen **Jet** (Flugfeld im Südwesten, 2; fliegt in 30 m Höhe immer
  vorwärts, die Maus lenkt, Raketen 12 Schaden suchen sich das Monster, wenn es vorn liegt; 22 s
  Treibstoff, dann landet er von selbst). Der **Mecha** auf der Plattform im Südosten startet, wenn
  bis zu drei Soldaten zu Fuß (bei weniger Soldaten alle) 2,5 s zugleich draufstehen; Pilot ist, wer
  am längsten draufsteht. Er hat 220 Lebenspunkte, läuft durch Häuser und schlägt aus 15 m für 35 zu.
  Fußsoldaten und Jets fallen beim ersten Treffer, Panzer und Mecha nach ihren Lebenspunkten. Wer
  fällt, ist 5 s später zu Fuß zurück in der Basis (danach 2 s unverwundbar). Kaputte Fahrzeuge
  kommen wieder (Panzer 20 s, Jet 15 s, Mecha 35 s).
- **Sieg:** Ist die Hälfte der Stadt (nach Lebenspunkten) kaputt, gewinnt das Monster; fällt es,
  gewinnt die Armee gemeinsam (alle teilen den ersten Platz, das Monster ist Letzter). Gewinnt das
  Monster, kommt die Armee nach Schaden am Monster dahinter. Zeitlimit 150 s + 5 s je Spieler über
  zwei; läuft es ab, gewinnt, wer seinem Ziel näher ist (Anteil zerstörter Stadt am Ziel gegen
  Anteil verlorener Lebenspunkte). Rekord: meister Schaden eines Soldaten (je Besetzung).
- **Netzwerk:** Laufen ist client-autoritativ (`AvatarSync`, ohne Vorhersage), Jets fliegt der eigene
  Rechner selbst (Physik der Figur aus). Der Server prüft jeden Schuss und jeden Angriff (Abklingzeit,
  Einheit, Reichweite, Häuser im Weg) mit den zuletzt gemeldeten Positionen und rechnet allen Schaden.
  Häuser gehen gebündelt 10-mal je Sekunde als ganze Lebenspunkte an alle, dazu Schüsse, Angriffe,
  Einheitswechsel (mit Sprung an eine Stelle beim Einsteigen und bei der Rückkehr) und der Zustand
  der Fahrzeuge.
- **Bots** (`--bot`): Das Monster läuft zum nächsten großen Haus und haut darauf, stampft, wenn Armee
  nah ist, und brennt mit dem Strahl Jets, Panzer und den Mecha oder eine Häuserreihe weg. Soldaten
  starten zuerst den Mecha, steigen in freie Panzer und Jets und suchen sich sonst einen Platz im
  Ring um das Monster mit freier Sicht (nicht bei den anderen), laufen über die Straßenkreuzungen
  dorthin und schießen. Zu nah am Monster laufen sie weg. Reaktion und Zielfehler nach `--bot-staerke`.
- Tests: `godot --headless --path . res://tools/kaiju_alarm_test.tscn` (Anmeldung, Stadt und Straßen,
  Trefferzylinder, Schüsse und Häuser im Weg, Hieb, Strahl, Stampfen, Zertrampeln, Rückkehr, Panzer,
  Jet, Mecha zu dritt und mit weniger Soldaten, Sieg, Niederlage, Zeitablauf, Verlassen, beide Bots,
  12 Spieler) und über das Netz `tools/kaiju_alarm_lauf.sh AUSGABEORDNER [PORT [BOTS [STÄRKE]]]`
  (Server und Bots: dasselbe Monster und dieselbe Stadt, gleich viele Schüsse, Treffer, Angriffe,
  eingestürzte Häuser und Einheitswechsel, derselbe Ausgang).

## Mongo-Panzer

- Solo und Team, 2 bis 12 Spieler (`minigames/mongo_panzer/`). Jeder fährt einen kleinen Panzer in
  Spielerfarbe, die eigene Figur schaut oben aus der Luke und dreht sich mit dem Turm. Die Kamera
  steht fest schräg über der ganzen Arena (Draufsicht), gezielt wird mit der Maus.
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
- Tests: `godot --headless --path . res://tools/mongo_panzer_test.tscn` (Karten für 2 bis 12 Spieler,
  Abprallen genau zweimal und an Ecken, Treffer = raus, eigener Schuss, Teams, Zusammenstoß,
  Schussgrenzen, Minen mit Scharfwerden, Kisten, Kette und Selbstzündung, Mine per Schuss, Punkte,
  Verlassen, Bot-Schüsse über die Bande, 12 Spieler solo und in Teams) und über das Netz
  `tools/mongo_panzer_lauf.sh AUSGABEORDNER [PORT [BOTS [solo|team]]]` (Server und Bots: dieselben
  Ausgeschiedenen je Durchgang, gleich viele Schüsse, Minen, Explosionen und Kisten, derselbe Endstand).

## Piratenschiffe

- Team-Spiel für 2 bis 12 Spieler (`minigames/piratenschiffe/`, `supports_solo = false`, bis 4 Teams
  „Die Rotbärte“, „Die Seeteufel“, „Die Krakenbande“, „Die Möwenschrecks“, `uneven_teams = true`: bei
  5, 7, 11 Spielern lost das Framework Teams aus, die sich um einen Spieler unterscheiden). Jede
  Mannschaft segelt ein Schiff in Teamfarbe um eine Schatzinsel. Kleinere Mannschaften bekommen je
  fehlendem Mann 20 % mehr Rumpf. **Ohne Teams** (2 oder 3 Spieler) segelt jeder allein in seiner
  Spielerfarbe (`schiff_rules.gd`, `make_crews`; gäbe es mehr Spieler ohne Teams, teilt sie das Spiel
  selbst nach Spieler-ID in zwei bzw. drei Schiffe, auf allen Rechnern gleich).
- **Rollen:** Der Erste der Mannschaft ist **Steuermann** (W/S Segel setzen bzw. reffen, A/D Ruder,
  Maus umschauen; Standardbelegung). Alle anderen sind **Kanoniere** an einer
  eigenen Kanone: Maus zielt (seitlich bis 40° um die Breitseite, hoch/runter = Reichweite bis ca. 70 m,
  ein Ring auf dem Wasser und Punkte zeigen die Flugbahn), Linksklick dreimal laden (Pulver, Kugel,
  Stopfen), dann Linksklick Feuer. Wer zur anderen Seite schaut, wechselt an die Kanone dort. Allein
  ist man Kapitän und macht beides. Geht der Steuermann, übernimmt der Nächste das Ruder.
- **Entern:** Liegt ein Gegner längsseits (Bordwände höchstens 5 m auseinander), schwingt ein Kanonier
  mit E hinüber. An Bord plündert er mit Linksklick je 1 Gold aus der Truhe des Gegners (0,4 s
  Pause), mit E schwingt er zurück, solange das eigene Schiff nah genug ist. Die Mannschaft
  wehrt sich mit E (Säbelhieb, 0,45 s Pause): nach 3 Hieben geht der Enterer über Bord und
  schwimmt in 4 s zurück; nach 15 s an Bord springt er von selbst. Sinkt das geenterte Schiff, müssen
  alle Enterer schwimmen. Der Steuermann entert nicht.
- **Gold** (mehr Gold = besserer Platz): Schatzbucht (Ring mit Bojen, 24 m um die Insel) 2 Gold je
  Sekunde, aber nur, wenn **ein** Schiff allein drin liegt (sonst „umkämpft“; der Ring leuchtet in der
  Farbe des Halters). In den letzten 30 s **Goldrausch**: doppelt. Je Treffer 1 Gold (12 Schaden von
  100). Versenken: 10 Gold plus ein Viertel vom Gold des Versenkten als Beute. Alle 14 s treibt eine
  Schatztruhe (höchstens zwei) irgendwo im Meer: 8 Gold für das erste Schiff, das sie berührt.
  Versenkte Schiffe sinken 5 s und starten dann am Startplatz neu (3 s geschützt, blinkt).
- **Ablauf:** eine Partie von 2:30 Minuten, danach 3,5 s „Feuer einstellen!“. Rangliste: Team-Modus
  `make_team_ranking`, sonst jeder Spieler mit dem Gold seines Schiffs (eine Mannschaft teilt den Platz).
- **Netzwerk:** Der Server ist autoritativ und rechnet Schiffe (`Rules.step`, Kollision mit Insel,
  Felsenrand und anderen Schiffen über je zwei Kreise), Kugeln, Treffer, Entern und Gold. Clients
  schicken nur Eingaben: Ruder/Segel und Zielrichtung (unzuverlässig, 10- bzw. 12-mal je Sekunde),
  Laden, Feuer, Entern und Säbel (zuverlässig, der Server prüft Rolle, Pausen, Ladezustand und
  Schwenkbereich). 20-mal je Sekunde schickt der Server alle Schiffe, Ziele und Gold; die Schiffe laufen
  beim Client über den Netz-Sync (`RemoteMotion`, Standard Extrapolation, im Menü „Netz-Sync“ als
  „Piratenschiffe“). Kugeln fliegen auf allen Rechnern gleich (`Rules.ball_step`), Wasser und Insel
  rechnet jeder selbst, Rumpftreffer meldet der Server. Knall und Rauch des eigenen Schusses kommen
  sofort, die Kugel mit der Antwort des Servers.
- **Bots** (`--bot`) spielen jede Rolle: Steuermann fährt in die Bucht und kreist dort um die Insel,
  dreht Gegnern in 32 m die Breitseite zu (Abstand 14 bis 24 m), holt Truhen in der Nähe, meidet
  Felsen und Insel. Kanoniere laden, zielen mit Vorhalt (Flugzeit, Kurs und Tempo des Ziels) und
  feuern nur im Schwenkbereich, Zielfehler und Pausen nach `--bot-staerke`. Liegt ein Gegner
  längsseits, entern sie (alle 2 s mit 45 %, allein 15 %), plündern an Bord und wehren eigene
  Enterer ab.
- Tests: `godot --headless --path . res://tools/piratenschiffe_test.tscn` (Mannschaften für 2 bis 12,
  Startplätze, Fahrphysik und Zusammenstoß, Rumpf, Flugbahn und Zielhilfe, Laden und Feuern nur für
  Kanoniere, Treffer, Versenken mit Beute, Neustart und Schutz, Bucht mit Goldrausch, Entern mit
  Plündern, Abwehr, Rückweg und Zeitlimit, Truhen, Verlassen, Bots, ein Bot-Gefecht, 12 Spieler in
  allen Aufteilungen) und über das Netz `tools/piratenschiffe_lauf.sh AUSGABEORDNER [PORT [BOTS]]`
  (Server und Bots: dieselben Mannschaften und Rollen, gleich viele Schüsse, Treffer, versenkte
  Schiffe, Enterungen und Truhen, derselbe Endstand; es muss geschossen, getroffen und geentert werden).

## Liga der Mongos

Kleines MOBA für **zwei Teams** (Kennung `liga_der_mongos`, `minigames/liga_der_mongos/`). **Etappe 3:**
fünf Champions (Brocken, Säbel, Zunder, Schleuder, Pflaster) mit allen Fähigkeiten; davor Bahn mit Turm und
Kern je Team, Vasallenwellen, Heilpakete, Stufen und Bewegungsprüfung (Plan: `docs/plan-liga-der-mongos.md`). Anfangs ausgeschaltet
(`off_by_default`): Es kommt nur dran, wenn der Spielleiter es im Menü „Modi & Mutationen“ einschaltet.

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
- **Karte** (`liga_map.gd`, 56 × 26 m, spiegelsymmetrisch): eine Bahn von links (Team Sonne) nach rechts.
  Je Team von hinten nach vorn: **Kern** (x = ±25), Startplätze/Basis (±21), **Turm** (±13). Zwei
  Steinwände begrenzen die Bahn, in der Mitte liegen zwei neutrale **Heilpakete** (z = ±11,4).
- **Regeln:** Jeder bekommt zufällig einen Champion (je Team ohne Doppelte, solange es genug gibt).
  Wer stirbt, kommt nach 5 s in der eigenen Basis wieder. Gewonnen hat das Team, das den **gegnerischen
  Kern zerstört**. Der Kern ist erst angreifbar, wenn der eigene Turm davor gefallen ist (HUD: „geschützt“).
  Nach 180 s zählt: mehr **Kern-Leben** (Anteil), dann mehr **Turm-Leben**, dann mehr **Besiegte**;
  ganz gleich = alle teilen Platz 1. Geht ein ganzes Team, gewinnt das andere sofort.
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
  geheilt) und +7 % Schaden. Anzeige: Stufe neben dem Lebensbalken.
- **Champions** (zufällig verteilt wie im ARAM, je Team ohne Doppelte; mit 6 je Team gibt es einen
  doppelt; Namen und Aussehen sind eigene Erfindungen, das Ausrüstungsteil baut `moba_gear.gd`). Werte
  sind Startwerte zum Ausbalancieren. Schaden = Wert × 100 / (100 + Rüstung), mal Stufenbonus. Alle
  Fähigkeiten treffen auch Vasallen und Bauwerke (Kontrolleffekte nur Champions). Die große Fähigkeit (R)
  hat bei allen mindestens 30 s Abklingzeit.

  | Champion | Rolle, Leben, Rüstung, Angriff | Q | W | E | R |
  |---|---|---|---|---|---|
  | **Brocken** | Tank, Nahkampf; 940, 40, 40 Schaden, 2,4 m, langsam (×0,88) | Schildwurf: Geschoss, 70 Schaden, 40 % langsamer 1,5 s (7 s) | Steinhaut: Schild 15 % des Lebens, 3 s (12 s) | Stampfer: 3 m um sich, 50 Schaden, 0,75 s betäubt (11 s) | Lawine: Sprung bis 8 m, 3,5 m Umkreis, 120 Schaden, 3 m Rückstoß (40 s) |
  | **Säbel** | Kämpfer, Nahkampf; 720, 25, 48 Schaden, 2,4 m | Wirbel: 2,5 m um sich, 75 Schaden (6 s) | Blutdurst: Angriffe heilen 50 % des Schadens, 4 s (14 s) | Satz: Sprung bis 6 m, 60 Schaden am Landeplatz (10 s) | Richtspruch: Gegner nahe der Maus bis 4,5 m, 150 Schaden, +50 % unter 40 % Leben (38 s) |
  | **Zunder** | Magier, Fernkampf; 560, 15, 38 Schaden, 7,5 m | Feuerball: Geschoss, 85 Schaden (4 s) | Glutfeld: Boden, 3 m, 0,8 s Warnung, 60 Schaden, 40 % langsamer (9 s) | Funkensprung: Teleport bis 6 m (12 s) | Meteor: Boden, 4 m, 1,2 s Warnung, 230 Schaden (40 s) |
  | **Schleuder** | Schütze, Fernkampf; 480, 10, 55 Schaden, 9 m, Angriff alle 0,75 s | Durchschlag: Geschoss durch alle in der Linie, 80 Schaden (7 s) | Dauerfeuer: 60 % schnellere Angriffe, 4 s (13 s) | Hechtrolle: Sprung bis 4 m (9 s) | Riesenkiesel: Geschoss 30 m, 140 Schaden, 1 s betäubt (40 s) |
  | **Pflaster** | Unterstützer, Fernkampf; 520, 15, 30 Schaden, 7,5 m | Heilwelle: Verbündeter nahe der Maus (oder man selbst) bis 7 m, +130 Leben (8 s) | Schutzkuppel: Boden, 3,5 m, Schild 110 für alle Verbündeten, 4 s (14 s) | Fessel: Geschoss, 20 Schaden, 1,25 s festgehalten (12 s) | Hymne: Verbündete in 8 m ×1,3 Tempo und +30 Leben je Sekunde, 4 s (45 s) |

  Beim Rundenstart steht 7 s lang „Du bist …“ mit den vier Fähigkeiten im Bild.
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
  `moba_hud.gd`, `moba_bot.gd`, `moba_actions.gd`, `ability_def.gd`, `champion_def.gd`.
- **Neuen Champion anlegen:** `moba/champions/brocken.gd` (Nahkampf) oder `schleuder.gd` kopieren, Werte
  und vier Fähigkeiten (`AbilityDef.build(Name, Text, Zielart, { Werte })`, Felder siehe `ability_def.gd`)
  ändern, in `moba/champions.gd` eintragen und in `moba_gear.gd` ein Ausrüstungsteil ergänzen.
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
  Fenster, eigene Sounds (bisher klingen Treffer, Fähigkeiten und Türme mit vorhandenen Dateien), `shader_warmup.gd`-Einträge.
- **Menübild:** `assets/modi/liga_der_mongos.webp` (echtes Spielbild: 6 Spieler, aufgenommen mit
  `EXTRA="--moba-struct 0.25 --moba-time 90" tools/modus_bild.sh … liga_der_mongos 5 200`, Software-Grafik).
- **Tests:** `godot --headless --path . res://tools/liga_der_mongos_test.tscn` (Eintrag, Champions, Karte
  und Wegsuche, Teilung, Fähigkeiten, Angriff, Tod, Bauwerke, Wellen, Turmziele, Pakete, Basisheilung, Stufen,
  Bewegungsprüfung, Sieg, Zeitlimit, Weggang, ungerade Zahlen, die vier weiteren Champions mit allen
  Fähigkeiten und Statuseffekten, Verteilung, Bot-Entscheidungen) und über das Netz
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
  **Leertaste** springen, ein zweites Mal in der Luft mit Richtung = Salto in diese Richtung (Schub),
  ohne Richtung = Doppelsprung, **Shift** oder **linke Maustaste** Boost (in der Luft schiebt er in
  Richtung der Nase), **E** Ballkamera an/aus, **Mausrad gedrückt** nach hinten schauen.
- **Arena** (`arena.gd`): Größe nach Spielerzahl (Breite 42 + 2,5 m je Spieler, Länge 62 + 3,5 m,
  Torbreite 16 + 0,4 m), Glaswände mit abgeschrägten Ecken, Decke bei 22 m, Tore 8,5 m hoch und 6,5 m
  tief mit Pfosten und Latte, Tribünen und Flutlicht (ohne Zuschauerfiguren). 6 große Boostfelder
  (+100, 10 s) und 6 kleine (+25, 4 s). Startplätze: je Team eine Reihe in der eigenen Hälfte.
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
  (eigener Ping jede Sekunde) vorausgerechnet, Versatz mit 10/s geglättet, ab 8 m gesprungen.
  Berührt das eigene Auto den gezeigten Ball, stößt der Client ihn sofort selbst an und meldet den
  Stoß (Ball, Tempo, eigene Position); der Server nimmt ihn nur, wenn sein Ball höchstens
  4 m + 0,3 s × Balltempo davon weg ist, das Auto nahe an seiner gemeldeten Position und am Ball steht
  und das neue Balltempo mit diesem Auto möglich ist. Bis die Antwort kommt, übergeht der Client ältere
  Ballzustände (sonst nähme er den eigenen Stoß kurz zurück).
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
  bis 60 m spürbar), nächster Anstoß. Die Uhr läuft nur beim Anstoß nicht. Zeit um: Wer vorne liegt,
  gewinnt; bei Gleichstand einmal 60 s Verlängerung mit Golden Goal, danach unentschieden (alle
  teilen Platz 1). Geht ein ganzes Team, gewinnt das andere sofort. Wertung: Siegerteam Platz 1,
  das andere Platz 2. Torschützen stehen in der Liste rechts (⚽), Eigentore werden genannt.
- **Bots** (`bot.gd`): Wer im Team am nächsten am Ball ist, fährt hinter den Ball und schiebt ihn aufs
  gegnerische Tor (springt mit Salto bei hohem Ball), der zweite folgt mit Abstand, die anderen
  verteilen sich vor dem eigenen Tor und warten zum Ball gedreht. Ist der Ball weit weg, rammen sie
  gern einen Gegner. Festgefahren setzen sie zurück. Ohne `--bot-staerke`.
- **Server-Log:** alle 20 s und am Ende „Rocket Mongos: …, Stand a:b, Ballkontakte N (abgelehnt N),
  Rempler N, Boostfelder N“, dazu jedes Tor (auch bei den Clients).
- **Tests:** `godot --headless --path . res://tools/rocket_mongos_test.tscn` (Eintrag, Teams 2–12,
  Arena, Ball, Fahrphysik, Rammphysik, Prüfung gemeldeter Stöße, Bot-Partien ohne Netz, Ablauf mit
  Tor, Verlängerung, Unentschieden, Weggang, Rempler im Kartrennen) und über das Netz
  `tools/rocket_mongos_lauf.sh AUSGABE [PORT [BOTS [SPIELZEIT [SEKUNDEN]]]]` (Spielzeit zum Testen
  kürzer mit `--rocket-time S`).

## Flugzeuge abschießen

Nachtgefecht gegen Bomber (Kennung `flugabwehr`, `minigames/flugabwehr/`): Feindliche Verbände
überfliegen die Stellungen, jedes Team holt mit 2-cm-Flak und Flakscheinwerfern so viele herunter wie
möglich. 2:30 Minuten, dann gewinnt das Team mit den meisten Punkten.

- **Ablauf:** Zum Start heult die Sirene (echte Aufnahme), jedes Team steht zu Fuß in der Mitte
  seiner Geräte (`Rules.spawn_points`). Über jedem freien Gerät des eigenen Teams steht „Flak“ bzw.
  „Scheinwerfer“; jeder sucht sich eins aus und setzt sich mit **E** (`interact`) daran. Der Server
  nimmt das nächste freie Gerät des Teams im Umkreis von 3,4 m; wer zuerst kommt, sitzt. Nach 20 s
  (`Rules.PREP_TIME`) kommen die ersten Flugzeuge; wer dann noch steht, wird an ein freies Gerät
  gesetzt (zuerst an seinen ausgelosten Vorschlag `home`). Vorher nimmt der Server weder Richtungen
  noch Schüsse an.

- **Spieler:** 4 bis 12, nur Team (`supports_solo = false`, bis 4 Teams). Mit `uneven_teams` gibt
  es auch bei 5, 7, 9, 11 Spielern Teams, die sich um einen Spieler unterscheiden.
- **Geräte** (`rules.gd`): Jedes Team hat so viele Geräte wie Spieler, davon gleich viele
  Flakgeschütze, halb so viele wie das kleinste Team Spieler hat (mindestens eins). Der Rest sind
  Scheinwerfer, ein größeres Team hat also einen Scheinwerfer mehr. Wer welches Gerät bedient,
  wählen die Spieler selbst (siehe Ablauf); die Auslosung mit der Saat ist nur der Vorschlag für
  Bots und Nachzügler.
- **Gelände** (`field.gd`): Die Zonen der Teams liegen nebeneinander (210 m Abstand), dazwischen eine
  24 m hohe Bruchsteinmauer mit Nadelwald auf beiden Seiten. Die Flugzeuge kreuzen alle Zonen, alle
  schießen auf dieselben. Bäume (sehr unterschiedlich groß), Feldsteine und Findlinge und Sandsäcke
  sind MultiMeshes. Boden und Mauern haben Kollision für die Laufphase.
- **Flugzeuge** (`plane_model.gd`, Flugplan in `rules.gd`): Wellen alle 11 bis 15,5 s (die ersten
  beiden mit je einem Flugzeug weniger), abwechselnd
  aus Ost und West, leicht schräg. Bomber (zweimotorig, 10 Treffer, 3 Punkte) fliegen im Keil auf
  150–250 m, jede dritte Welle sind es Jäger (4 Treffer, 2 Punkte, schneller, schlingern). Bahnen
  sind Funktionen der Spielzeit; ohne Licht sind sie fast schwarz und matt, kaum mehr als ein
  Schattenriss vor Mond und Wolken mit ganz schwach glimmenden Auspuffflammen, aber zu hören (3D-Motorbrummen). Im Lichtkegel leuchtet die Haut
  silbrig auf (für **alle** Teams, Licht hilft also auch dem Gegner). Abgeschossene stürzen brennend
  ab und explodieren am Boden.
- **2-cm-Flak 38** (`flak38.gd`): Dreibein mit Stellspindeln, Oberlafette mit Schild (links niedriger
  für das Visier), Sitz, Handräder, Stangenmagazin, Mündungsfeuerdämpfer. Ego-Sicht durch das
  Schwebekreisvisier, kein Fadenkreuz: Der innere Ring ist der Vorhalt für Bomber, der äußere für
  Jäger. Kadenz 450 Schuss/min, Magazin 20 Schuss, Wechsel 3 s (automatisch, wenn leer, oder
  **R**). Granate 560 m/s mit Fallkurve, Leuchtspur, nach 2,6 s Selbstzerlegung (kleiner Blitz).
- **Flakscheinwerfer 34, 150 cm** (`searchlight.gd`): Trommel mit Kühlrippen, Streifenglas,
  Lüfterhaube, Gabel, Handräder, Maschinensatz mit Kabel. Kamera hinter und neben der Lampe.
  Der Kegel (`beam.gdshader`): Das Mesh ist nur eine geschlossene, etwas größere Hülle (Rückseiten).
  Der Shader schneidet jeden Blickstrahl selbst mit dem Kegel (Kegelgleichung), mit Glas und Ende
  des Strahls und mit dem Tiefenpuffer und summiert das Streulicht auf dieser Strecke (drei
  Stützstellen): weicher Rand, längs gesehen hell, Vorwärtsstreuung (gegen die Lampe heller), Dunst
  schluckt mit der Entfernung, ziehende Schwaden. So ist der Kegel von jeder Seite rund, auch am
  Glas und an der Spitze. Dazu ein echtes `SpotLight3D` und ein Blendfleck, wenn man in die Lampe schaut.
- **Richten:** mit den Bewegungstasten wie an den Handrädern: **A/D** schwenken, **W/S** heben und
  senken, **rechte Maustaste** gedrückt fein. Das Gerät läuft mit Trägheit an und aus (Flak flott,
  Scheinwerfer träge); die Handräder drehen sich mit, dazu Kurbelgeräusch. Bots richten weiter auf
  ein Ziel.
- **Schein-Flak:** Alle paar Sekunden schießt jenseits der Wälder eine unsichtbare Batterie einen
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

Prügelspiel von der Seite (Kennung `mongo_fighters`, `minigames/mongo_fighters/`), nur solo, 2–12 Spieler,
immer **1 gegen 1 im K.-o.-Turnier**.

- **Ablauf:** Heldenauswahl (12 s, endet früher, wenn alle bestätigt haben; wer nicht bestätigt, kämpft
  mit dem zuletzt markierten Helden), dann je Turnierrunde
  Ansage (3 s), Kampf, Ergebnis (4 s). **Alle Kämpfe einer Runde laufen gleichzeitig** in eigenen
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
- **Steuerung** (über die Tastenbelegung): `move_left`/`move_right` laufen, `jump` oder `move_forward`
  springen, `crouch` oder `move_back` ducken, `dash` (Shift) blocken, `primary` leichter, `aim` schwerer,
  `interact` Spezialangriff. **Gamepad** (das erste angeschlossene, feste Belegung, weil die
  Tastenbelegung keine Gamepad-Tasten kennt): Stick/Steuerkreuz laufen, A oder hoch springen, runter ducken,
  LB/RB/RT blocken, X leicht, Y schwer, B Spezial; in der Auswahl Stick und A. Zuschauer schalten mit
  `spectate_prev`/`spectate_next` zwischen den laufenden Arenen.
- **Kampf:** Ducken senkt die Trefferzone (Feuerball fliegt drüber, außer beim großen Brummbär),
  Blocken hält nur nach vorn und lässt 20 % (Erdbeben 30 %) durch. Getroffene sind kurz benommen und
  fliegen zurück, ihr eigener Angriff bricht ab. Kämpfer schieben sich weg, Wände an beiden Seiten.
- **Vier Helden** (je eine Datei in `heroes/`), sichtbar verschieden durch Größe und Zierteile auf der
  Spielfigur in Spielerfarbe:

  | Held | Spielstil | Spezialangriff |
  |---|---|---|
  | Ritter Rüdiger | ausgewogen, große Reichweite (Schwert, Schild, Helm) | Wirbelklinge: trifft vorn und hinten |
  | Brummbär | groß, 130 Leben, langsam, steckt wenig Rückstoß ein (Ringergürtel, Boxhandschuhe) | Erdbeben: Bodenwelle rundum, Springen hilft |
  | Wiesel | klein, schnell, Doppelsprung, 85 Leben (Ninja-Maske, Stirnband) | Blitzschritt: Vorstoß quer durch die Arena |
  | Funkel | Fernkampf (Zauberhut, glühende Hände) | Feuerball: Geschoss, man kann sich ducken |

  **Neuen Helden hinzufügen:** eine Datei in `minigames/mongo_fighters/heroes/` anlegen, fertig.
  Anleitung mit allen Feldern: [`docs/mongo_fighters.md`](docs/mongo_fighters.md).
- **Netz** (wie Lasertag und Scharfschützen): Jeder rechnet seinen Kämpfer selbst (`fighter_sim.gd`)
  und schickt den Zustand 30×/s; der Server bündelt und verteilt. Fremde Kämpfer zeigen Clients mit
  `RemoteMotion` (Standard Hybrid, im Menü „Netz-Sync“ umschaltbar), der Server (auch als Host) mit dem
  bisherigen Puffer. Angriffe meldet der Client mit Ort und Tempo beim Ausholen; der Server prüft
  Kampfphase, Benommenheit, Abklingzeit und Ort (höchstens 1,5 m neben dem letzten Zustand), rechnet die
  Trefferbox selbst (auch Vorstoß und Sprungbahn) gegen die Trefferzone, die er vom Gegner sieht, und
  entscheidet Treffer, Block, Leben, Rückstoß und Sieg. Geschosse fliegen auf dem Server, Clients zeigen sie.
- **Bots** (`--bot`) wählen zufällig einen Helden, laufen zum Gegner, schlagen in Reichweite zu, blocken
  manchmal, springen über Bodenwellen, ducken sich unter Geschossen und nutzen den Spezialangriff passend.
- Dateien: `mongo_fighters.gd` (Ablauf, Netz, Server-Treffer), `fighter_sim.gd` (Bewegung, Trefferboxen),
  `fighter_view.gd` (Figur, Zierteile, Haltungen), `fighter_hud.gd`, `fighter_bot.gd`, `fight_rules.gd`
  (Paarungen, Zeitlimit, Gleichstand), `arena.gd`, `hero_registry.gd`.
- **Tests:** `godot --headless --path . res://tools/mongo_fighters_test.tscn` (Helden, Bewegung,
  Trefferboxen, Regeln, ganze Turniere mit 2–12 Spielern im Host-Modus, Block, abgelehnte Angriffe, Abgang
  im Kampf) und über das Netz `tools/mongo_fighters_lauf.sh AUSGABE [PORT [BOTS]]` (Server und Bots:
  dieselben Paarungen, Freilose, Helden, Kampfausgänge und Treffer auf allen Rechnern, Platzierung).

## Mongo-Mechs

- Solo und Team, 2 bis 12 Spieler (`minigames/mongo_mechs/`). Erst bauen sich alle in 25 s einen
  Riesenroboter aus drei Teilen, dann 90 s Arena, jeder gegen jeden (oder Team gegen Team). Die
  eigene Figur sitzt oben im offenen Cockpit, die Kamera ist Third-Person hinter dem Mech.
- **Bauen:** Je Platz (Beine, Arm, Waffe) lost der Server für die Partie drei von fünf Teilen aus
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
  | Reparaturarm | +6 LP/s, wenn man 2,5 s nicht getroffen wurde |
  | Ladearm | Waffe feuert 35 % schneller |

  | Waffe | Schaden | Reichweite | Takt | Eigenheit |
  |---|---|---|---|---|
  | Maschinenkanone | 4 | 24 m | 0,13 s | Dauerfeuer (Taste halten), leichte Streuung |
  | Raketenwerfer | 26 | 34 m | 1,35 s | langsam (19 m/s), Explosion 3,2 m |
  | Schrotkanone | 6 × 6 | 13 m | 0,95 s | Fächer |
  | Plasmawerfer | 17 | 30 m | 0,7 s | – |
  | Riesenhammer | 32 | 4,2 m | 1,05 s | Nahkampf mit Rückstoß |

- **Aussehen** (`mech_look.gd`): jedes Teil aus Quadern und Zylindern, deutlich verschieden (Knie nach
  hinten, vier Spinnenbeine, Ketten mit Laufrollen, Räder, Säulenbeine; Schild, Boxhandschuh, Düse
  mit Flamme, Schraubenschlüssel, Munitionskiste; drehende MG-Läufe, Raketenkasten auf der Schulter …),
  Rumpf in Spielerfarbe, 1,3-mal so groß wie der Bauplan. Zerstörte Mechs bleiben als dunkles Wrack stehen.
- **Kampf:** Geschosse fliegen waagerecht in Höhe der Mündung (rechts am Mech), das Fadenkreuz zeigt,
  wohin. Container, Säulen und der Block in der Mitte halten sie auf. Bei 0 LP ist man raus und schaut zu.
  Teamkameraden treffen sich nie (auch nicht mit Raketen). Der Kampf endet nach 90 s oder 1,5 s,
  nachdem nur noch eine Gruppe steht.
- **Wertung:** Punkte = verursachter Schaden + 30 je Abschuss + 1 je überlebter Sekunde (wer bis zum
  Schluss steht, bekommt die vollen 90). Die Punkte stehen oben rechts; daraus macht das Framework die
  Plätze (im Team die Summe).
- **Arena:** Betonplatz mit Mauern, 15 m + 0,9 m je Spieler halbe Kantenlänge, auf allen Rechnern gleich.
  Startplätze auf einem Kreis, Teams nebeneinander.
- **Netzwerk** (Hybrid wie Lasertag): Laufen ist client-autoritativ (`AvatarSync`, fremde Mechs
  per Netz-Sync vorhergesagt). Schüsse, Treffer und Nahkampf gehören dem Server: Er prüft jeden Schuss
  (Abklingzeit, Abschussort), rechnet Flugbahn und Treffer mit den neuesten gemeldeten Positionen und
  schickt Schuss, Treffer, Lebenspunkte und Abschuss an alle. Wo ein Geschoss an der Wand endet, rechnet
  jeder selbst (`MechParts.flight_time`); der eigene Schuss erscheint sofort und wird mit der Kennung
  des Servers übernommen. Reparierte LP schickt der Server viermal je Sekunde.
- **Bots** (`--bot`): wählen nach ein paar Sekunden zufällig und melden sich fertig, laufen auf den
  nächsten Gegner zu, halten Abstand passend zur Waffe, laufen seitlich, umgehen Deckungen, schießen nur
  mit freier Bahn (zielen aus der Mündung), schlagen oder sprinten mit dem Arm.
- Tests: `godot --headless --path . res://tools/mongo_mechs_test.tscn` (Teile und Werte, Auswahl je
  Partie, Geometrie, alle 125 Kombinationen bauen und bewegen, Bauphase und „Fertig“, Schüsse,
  Abklingzeit, Abschussort, Deckung, Teams, Raketen-Fläche, Hammer, Boxarm, Schild, Düse, Reparatur,
  Abschuss und Wrack, Bots, Wertung, Verlassen, 12 Spieler solo und in Teams), über das Netz
  `tools/mongo_mechs_lauf.sh AUSGABEORDNER [PORT [BOTS [solo|team]]]` (überall dieselben Mechs,
  Geschosse auf derselben Bahn, dieselben Abschüsse, Lebenspunkte und Endstand) und mit zwölf Bots
  `tools/zwoelf_lauf.sh AUSGABEORDNER PORT mongo_mechs`.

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
       pass

   # Irgendwann auf dem Server: Rangliste übergeben, das Framework vergibt die Punkte.
   #   finish([[sieger_id], [zweiter_id], [dritter_a, dritter_b]])
   # oder aus Punktzahlen (funktioniert auch im Team-Modus automatisch):
   #   finish(make_ranking({ id_a: 12, id_b: 7 }))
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
   `emotes_while_playing` (siehe „Emotes“) und `off_by_default` (anfangs ausgeschaltet, kommt
   erst dran, wenn der Spielleiter es im Menü „Modi & Mutationen“ einschaltet).
   In der Regel gilt `max_players = 12` (so viele lässt der Server zu); mit 2 bis 12 Spielern prüft es
   `godot --headless --path . res://tools/zwoelf_test.tscn`, über das echte Netz `tools/zwoelf_lauf.sh`.
   `max_duration` ist eine Absicherung: Danach beendet das Framework das
   Minispiel zwangsweise.
5. **Registrieren:** den Pfad der `info.tres` in `MINIGAMES` in
   `core/minigame_registry.gd` eintragen.
6. **Bild fürs Menü** nach `assets/modi/<id>.webp` legen (siehe „Bilder im Menü“). Fertig.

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
