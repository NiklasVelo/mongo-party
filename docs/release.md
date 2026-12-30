# Bauen, Release und Server

Exportieren, Versionsnummern, Änderungsnotizen, experimenteller Build und Server-Betrieb.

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
nur Icon und Versionsangaben ersetzt sind. Zum Weitergeben beide Dateien und die Credits (siehe unten) zippen:

```bash
cd build && python3 -c "import zipfile; z = zipfile.ZipFile('MongoParty-Windows.zip', 'w', zipfile.ZIP_DEFLATED); [z.write('windows/' + f, 'MongoParty/' + f) for f in ('MongoParty.exe', 'MongoParty.pck', 'CREDITS-UND-LIZENZEN.txt')]"
```
Die Fragen und die Kosmetik (`assets/fragen/*.json`, `assets/kosmetik/*.json`) werden automatisch mit exportiert.

### Bauen für Linux und Windows

```bash
godot --headless --import                     # einmalig nach dem Auschecken
mkdir -p build/linux build/windows
godot --headless --export-release "Linux"   build/linux/MongoParty.x86_64
godot --headless --export-release "Windows" build/windows/MongoParty.exe
godot --headless --path . --script res://tools/credits_schreiben.gd -- build/windows   # ebenso für build/linux
```

Beides geht von Linux aus; für Windows ist kein Windows-Rechner nötig. Der Ordner `build/`
steht in `.gitignore`. Die fertigen Dateien an die Mitspieler weitergeben; sie starten sie
einfach per Doppelklick (Linux: vorher `chmod +x MongoParty.x86_64`).

### Credits und Lizenzen

Manche Bestandteile dürfen wir nur benutzen, wenn wir sie nennen (CC BY) oder ihren Lizenztext mitgeben (Godot, Schrift).
Beides steht im Spiel unter Einstellungen → „Credits …“ und in `CREDITS-UND-LIZENZEN.txt` neben dem Spiel; `tools/release.sh`
und `tools/experimental_build.sh` legen die Datei in jedes Zip. Einzige Quelle für beides ist `core/credits.gd`: Kommt etwas mit
Namensnennung dazu, dort eine Zeile eintragen (Urheber, Quelle, Lizenz mit Link, was geändert wurde). `tools/credits_test.tscn` wird
rot, wenn eine CC-BY-Quelle aus `assets/sounds/QUELLEN.md`, `assets/musik/QUELLE.txt` oder den Klavierstücken fehlt. Die Lizenzen der Engine
und ihrer Bibliotheken liefert Godot selbst (`Engine.get_license_text()`, `get_copyright_info()`, `get_license_info()`), immer passend zur Version.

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
  „Mongo Party Experimental“ (Einstellungen, Anmeldung, Rekorde beim Hosten), das installierte Spiel bleibt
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

- Damit jede Zeile sofort im Log steht (das fertige Spiel puffert sonst, nach einem Absturz fehlen die letzten), liegt auf dem Server neben
  dem Programm eine `override.cfg` mit `[application]` und `run/flush_stdout_on_print=true`. `server_update.sh --install` legt sie an, wirksam ab dem
  nächsten Serverstart. Nie ins Spiel der Spieler einbauen: Dort ist der Puffer erwünscht.
- `StateDirectory` und `HOME` geben dem Server einen Datenordner. Ohne ihn gehen die ewigen
  Rekorde (siehe „Rekorde“) und die Freischaltungen der Spieler bei jedem Neustart verloren.
- Spieler verwalten (Passwort, Stücke freischalten, Münzen): `mongo-konten` beim Konto-Dienst, siehe
  [`docs/kosmetik.md`](kosmetik.md#konto-und-fortschritt). Fortschritt liegt nicht mehr beim Spielserver.
- Offizieller Server: Schlüssel mit `mongo-konten server-neu NAME ADRESSE` holen und den Server mit
  `--server-key-file PFAD` starten, sonst zählen seine Runden nicht.
- Port **7777/UDP** in der Firewall öffnen (z. B. `sudo ufw allow 7777/udp`). Steht der
  Server zu Hause hinter einem Router, dort eine Portweiterleitung für UDP 7777 einrichten.
- **Update:** neue Datei bauen, hochladen, `sudo systemctl restart mongo-party`. Die
  Mitspieler brauchen dann ebenfalls die neue Version, sonst passen die Netzwerkaufrufe
  nicht zusammen.
- Ohne Export geht es auch: Repo auf dem Server klonen, Godot 4.7.2 installieren und
  `godot --headless --path /pfad/zum/repo -- --server` als `ExecStart` verwenden.

Die Spieler tragen im Hauptmenü die IP oder den Hostnamen des Servers und den Port ein.

### Serverpaket zum Selbst-Hosten

`tools/server_paket.sh` baut aus dem ausgecheckten Release-Tag die Zips für Betreiber ([`server-hosten.md`](server-hosten.md)) nach `build/server/out`. Der
Workflow baut sie noch nicht mit, und das Skript lädt nichts hoch. Vorher einmalig den Dienst mit Migration 018 ausrollen (erst `mongo-konten sichern ~/mongo-konten/sicherung`): Der ältere Dienst
kennt die Einstellungsdatei nicht, Server mit Name oder Passwort darin beenden sich dann mit einer Meldung.

### Private Runden

Freiwillig dazu: Ein Rundenverwalter startet auf demselben Rechner je privater Runde einen eigenen Serverprozess. Einrichten, Ports und
Einstellungen: [`private-runden.md`](private-runden.md). Ohne ihn ändert sich nichts.

### Konto-Dienst (konten.halluzinator.de)

Der zentrale Konto-Dienst (`account_service/`, Plan: [`docs/plan-konten.md`](plan-konten.md)) läuft auf
Joshs Server als `systemd --user`-Dienst `mongo-konten` auf `127.0.0.1:8791`, öffentlich über Caddy unter
`https://konten.halluzinator.de`. Daten: `~/.local/share/mongo-konten/konten.db`, Sicherung täglich 03:30
(`mongo-konten-backup.timer`, 14 Stände in `~/mongo-konten/sicherung/`, zweite Kopie über
`MONGO_KONTEN_OFFSITE` in `~/.config/mongo-konten/env`).

- Ausrollen/aktualisieren: `account_service/deploy/deploy.sh [REF]` (Standard `origin/dev`, ab dem
  Konto-Release der Release-Tag). Eigener Checkout in `~/mongo-konten/app`.
- **Reihenfolge bei jedem Release: erst den Dienst ausrollen, dann `main` mergen.** Kennt der Dienst ein
  neues Stück noch nicht, ignoriert er es nur; umgekehrt bräche das Spiel.
- **Server-ID (Migration 016), einmalig:** vorher `mongo-konten server-liste` ansehen: Jede Adresse darf nur bei einem Server stehen, sonst gelten
  Tickets nur noch für den neuesten. Dann `mongo-konten sichern ~/mongo-konten/sicherung`, Dienst ausrollen, Spiel-Release. Ältere Spiele und Server
  laufen am neuen Dienst weiter; der Schutz zwischen fremden Servern gilt erst mit neuem Dienst **und** neuem Spiel. Ein paar Wochen später
  `MONGO_KONTEN_ALTE_TICKETS_BIS` in `~/.config/mongo-konten/env` setzen ([`plan-konten.md`](plan-konten.md), „Server-ID“).
- **Serverliste (Migration 017), einmalig:** `mongo-konten sichern ~/mongo-konten/sicherung`, Dienst ausrollen, Spiel-Release. Die Liste ist danach
  aus, zu sehen ist nichts. Einschalten erst, wenn das Release bei allen ist: `mongo-konten serverliste an` ([`serverliste.md`](serverliste.md)).
- Admin: `cd ~/mongo-konten/app/account_service && .venv/bin/mongo-konten` (ohne Angaben zeigt es alle Befehle).
- Status: `systemctl --user status mongo-konten`, `journalctl --user -u mongo-konten`; Kachel „Mongo Konten“ im Portal.

### Vorschauvideos vom Server

Die Videos im Ladescreen gibt es in zwei Fassungen: klein im Spiel (`assets/ladeclips/`, 960×540, 12 Bilder/s,
zusammen ~29 MB mit den englischen Fassungen) und groß auf dem Server (1280×720, 30 Bilder/s, ~2 MB je Video). Die großen machen das
Release nicht größer: Sie liegen im **Pre-Release `vorschauvideos`** auf GitHub (der Launcher lädt nur
`releases/latest`, nie ein Pre-Release), `tools/server_update.sh` holt sie alle 5 Minuten nach
`/opt/mongo-party/vorschau/`, und der Dienst `mongo-party-vorschau` gibt sie per HTTP auf **TCP-Port 7777**
heraus (das Spiel selbst nutzt UDP 7777). Das Spiel lädt sie beim Beitritt im Hintergrund in seinen Cache
(`docs/framework.md`, „Vorschauvideos vom Server“).

Sicherheit:

- Das Manifest `vorschau.json` (Name, Datei, Größe, SHA-256 je Video) ist mit dem Release-Schlüssel signiert.
  Server und Spiel prüfen Signatur, Form und Hash; ohne gültige Signatur wird nichts geändert bzw. benutzt.
- Der Dienst (ein kleines Python-Skript, steht in `server_update.sh` und wird nach
  `/usr/local/lib/mongo-party/vorschau_server.py` geschrieben) gibt nur `/vorschau/vorschau.json` und die darin
  genannten `/vorschau/<name>.ogv` heraus: nur GET/HEAD, keine Verzeichnisliste, keine Pfade, höchstens 32
  Verbindungen gleichzeitig. Er läuft als systemd-`DynamicUser` ohne Schreibrechte (`ProtectSystem=strict`,
  `NoNewPrivileges`, keine Capabilities, 256 MB Speicher).
- Ein Fehler bei den Videos stört das Spiel-Update nicht; es gilt dann der alte Stand.

**Einrichten (Josh, einmal, in dieser Reihenfolge):**

1. Den Branch mit dieser Funktion nach `dev` und mit dem nächsten Release nach `main` bringen. Bis dahin ändert
   sich für niemanden etwas: Spieler ohne Video im Cache sehen wie bisher die Clips im Spiel.
2. Auf dem Server die neue Fassung des Update-Skripts installieren (richtet den Dienst ein, das alte bleibt
   sonst unverändert):
   ```bash
   curl -fsSLO https://raw.githubusercontent.com/devjosh8/mongo-party/dev/tools/server_update.sh
   sudo bash server_update.sh --install
   sudo ufw allow 7777/tcp          # bzw. Portweiterleitung TCP 7777 zusätzlich zu UDP 7777
   systemctl status mongo-party-vorschau
   ```
3. Videos rendern (`tools/render_preview.sh`, siehe unten) oder fertige bekommen und veröffentlichen, auf dem
   eigenen Rechner mit dem Release-Schlüssel und `gh` (angemeldet):
   ```bash
   tools/vorschau_veroeffentlichen.sh build/vorschau     # neue/geänderte hochladen, Manifest signieren
   ```
4. Auf dem Server sofort holen und prüfen (sonst von selbst innerhalb von 5 Minuten):
   ```bash
   sudo mongo-party-update
   ls -l /opt/mongo-party/vorschau/
   curl -sI http://<server>:7777/vorschau/vorschau.json    # von außen: 200
   ```
5. Erst wenn das klappt, die kleinen Clips aus dem Release nehmen (spart ~29 MB), committen, Release:
   ```bash
   tools/vorschau_im_release.sh aus
   ```
   Wer dann noch kein Video im Cache hat (erster Start, Server nicht erreichbar), sieht bis zum ersten
   Beitritt das Menübild statt eines Clips. Zurück: `tools/vorschau_im_release.sh an`.

**Sprachen:** Ein Video mit lesbarem Text braucht je Sprache eine Fassung (`fast_typers_en.ogv`, aufnehmen mit `SPRACHE=en`), sonst sehen
englische Spieler dort die deutsche: Ein Servervideo geht dem Clip im Spiel vor. Wo der Clip im Spiel ohne Text auskommt, auch das Servervideo mit
`OHNE_TEXT=1` aufnehmen ([sprachen.md](sprachen.md#bilder-und-filme)).

**Ein Video herausnehmen:** `tools/vorschau_veroeffentlichen.sh --entfernen sumo_ring`.

**Rendern** (`tools/render_preview.sh`, Ausgabe `build/vorschau/`): wie die Lade-Clips (Liste mit Bots und
Startzeit in `tools/lade_clips.sh`), aber 1280×720 mit 30 Bildern/s und 6 s (Niklas: 30 reicht im kleinen Feld, ~35 % kleiner
und auf schwachen PCs halb so teuer abzuspielen wie 60). Ohne Grafikkarte zeichnet die
Software-Grafik nur ~7 Bilder/s; deshalb laufen dort alle Spiel-Prozesse unter libfaketime 6-mal langsamer
(`ZEITLUPE`), so kommen in Spielzeit gut 30 Bilder/s zusammen. Ein Video dauert so etwa 2 Minuten.

```bash
tools/software_grafik.sh /tmp/sg 49                              # nur ohne Grafikkarte, einmal
GL=/tmp/sg/gl.sh tools/render_preview.sh sumo_ring flieger/flak   # einzelne
GL=/tmp/sg/gl.sh tools/render_preview.sh                          # alle
```

Einstellbar: `DAUER`, `QUALITAET` (Theora, Standard 0.3 ≈ 4,4 MBit/s; Godot regelt danach die Datenrate, 0.5
≈ 8,8 MBit/s), `FPS`, `AUFLOESUNG`, `ZEITLUPE`, `ZIEL`.
