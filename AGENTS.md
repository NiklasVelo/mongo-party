# AGENTS.md – Arbeitsanweisungen für KI-Agenten

> **⚠️ STOPP FÜR NEUE MINISPIELE (Stand 2026-12-14): Keine neuen Minispiele mehr integrieren!
> Erst die vorhandenen Minispiele reviewen, patchen, balancen und prüfen. Danach ein neues Release machen.**

Diese Datei ist der Einstiegspunkt für jede KI, die an **Mongo Party** arbeitet. Wer seinen
Kontext verloren hat, liest zuerst diese Datei, dann die `README.md` (Überblick, Verweise auf `docs/`: Minispiele in
`docs/minigames.md`, Framework in `docs/framework.md`) und dann `git log --oneline | head -30`.

## Projekt in einem Satz

3D-Low-Poly-Multiplayer-Partyspiel (1–12 Spieler) in **Godot 4.7** / GDScript. Ein
**dedizierter Server** (ENet, Port 7777) simuliert alles, Clients verbinden sich. Eine Partie
besteht aus N Runden, jede Runde ist ein zufälliges Minispiel. Ausgeliefert wird per
Launcher auf Desktop-PCs (Linux/Windows), **nicht** im Web.
Repo: `git@github.com:devjosh8/mongo-party.git`. Entwickelt wird auf `dev`; **jeder Push auf `main` veröffentlicht
automatisch ein Release** an alle Spieler.

## Feste Regeln (vom Nutzer vorgegeben)

**Sprache und Kommunikation**
- Der Nutzer schreibt Deutsch. Antworten auf **Deutsch**, knapp.
- Bezeichner im Code (Variablen, Funktionen, Klassen, Dateien): **Englisch**.
  Kommentare, README/Doku, Commit-Messages und alle Texte im Spiel: **Deutsch**.
- **Neue Texte im Spiel übersetzbar halten** ([`docs/sprachen.md`](docs/sprachen.md#neue-texte-im-spiel)): fester Text direkt ins
  Label, zusammengesetzter als ganzer Satz `tr("Noch %d übrig") % n` (statisch `Loc.t`), Tabellen mit `# loc`, Sätze vom Server nie
  fertig, sondern `Loc.msg("%s ist raus", [name])`, angezeigt mit `Loc.render` ([Servernachrichten](docs/sprachen.md#servernachrichten)), **Spielernamen, Chat und Getipptes mit `Loc.raw(label)`**. Übersetzungen mitliefern ist nicht nötig.

**Git**
- **Aktive Entwicklung findet immer nur auf dem Branch `dev` statt.** Vor der Arbeit prüfen
  (`git branch --show-current`) und nie direkt auf `main` committen.
- Nach jedem fertigen Feature committen **und auf `dev` pushen** (ausdrücklich erlaubt).
- **Ein Push auf `main` ist immer eine Veröffentlichung** an alle Spieler. Deshalb nur, wenn der
  Nutzer ein Release will, und nur so:
  `git switch main && git merge --ff-only dev && git push && git switch dev`
- Nach dem Push auf `main` prüfen, dass der Workflow „Spiel-Release“ durchgelaufen ist und das
  neue Release mit allen drei Dateien bei GitHub steht. Erst dann ist es fertig. (Reine
  `*.md`-Änderungen lösen kein Release aus.)
- **Versionsnummer vor jedem Release passend wählen** (Vorgabe des Nutzers, Regeln in
  `docs/release.md`, „Branches, Version und Release“). Dazu `git log v<letztes Release>..dev` durchsehen; die größte
  Änderung entscheidet:
  - **Major** (2.0.0): inkompatibler Bruch (z. B. Spielstände/Rekorde oder Launcher) oder Komplettumbau.
  - **Minor** (1.1.0): neues Minispiel, neuer Modus oder andere größere neue Funktion.
  - **Patch** (1.0.5): nur Fixes, Feinschliff, einzelne Kosmetik.

  Der Workflow zählt von selbst **nur Patch** hoch. Für Minor/Major vorher auf `dev`
  `config/version="X.Y.0-dev"` in `project.godot` eintragen und committen, dann mit
  `tools/release.sh --next-version` prüfen und erst danach auf `main` gehen.
- **Update-Texte (`docs/patchnotes/<Version>.md`, Release, Launcher) nennen nie Namen von Minispielen,
  Modi oder Mutationen**, nur allgemein („ein neues Minispiel“): Namen verraten Überraschungen.
  Vor dem Push `tools/patchnotes_pruefen.py` laufen lassen.
- Commit-Messages auf Deutsch, Zeile `Co-Authored-By: …` des jeweiligen Modells am Ende.
- `build/` (Binaries, Windows-Zip) wird nicht bei jedem Feature neu gebaut.

**Testen**
- Wenige, gebündelte Testläufe. Pro Änderung höchstens: ein Botlauf + bei Optischem ein
  Screenshot-Kontaktbogen. Für kosmetische Kleinigkeiten nicht erneut laufen lassen.
- **Test-Suite:** `tools/tests.sh` (Standardlauf, wenige Minuten, vor jedem Commit reicht der),
  `tools/tests.sh --lang` zusätzlich mit allen Netztests (optional, gut zehn Minuten). Einzelne Tests:
  `tools/tests.sh WORT`. Neue Tests landen von selbst darin, Langsames/Netz mit `## Testlauf: lang`
  markieren ([`docs/tests.md`](docs/tests.md)).
- Testclients **immer mit `--no-intro`** starten.
- Standardweg: `tools/test_run.sh OUT PORT MINISPIEL BOTS SEKUNDEN` (siehe Skriptkopf).
  PORT ist am besten `auto` (freier Port, reserviert), so laufen mehrere gleichzeitig. Screenshots mit ImageMagick
  `montage a.png b.png -tile 2x1 -geometry 853x690+4+4 sheet.png` zusammenfassen und ansehen.
- `godot --headless --script …` funktioniert für Spielskripte **nicht** (keine Autoloads).
  Ausnahmen: `tools/kosmetik_test.gd`, `tools/emote_test.gd` und `tools/klavier_test.gd` prüfen nur Skripte ohne Autoloads und laufen so.
- **Jedes Minispiel muss 12 Spieler vertragen** (Startplätze, Anzeigen, Wartezeiten). Prüfung mit 2 bis 12:
  `godot --headless --path . res://tools/zwoelf_test.tscn`, echte Runde mit 12 Bots: `tools/zwoelf_lauf.sh`.
- Nach einem neuen `class_name`: `godot --headless --path . --import`.
- Die Bots in **Plattform-Fallen** funktionieren nur auf der obersten Ebene. **Nicht beheben**
  (Nutzerentscheidung: später spielen nur echte Spieler).

**Spieldesign**
- **Jedes Minispiel nutzt die Spielfigur des Spielers** (Blockfigur in Spielerfarbe, mit
  Animationen und Name über dem Kopf), auch wenn sie nur irgendwo sitzt.
- Die Kamera ist pro Minispiel frei wählbar (Third-Person, Ego, fest …).
- Solo/Team pro Minispiel in `info.tres` (`supports_solo`, `supports_teams`). Teams nur exakt
  gleich groß (2–4 Teams, je ≥ 2 Spieler); bei 1–3, 5, 7, 11 Spielern immer solo (außer mit `uneven_teams`).
  Im Team-Modus der Partie außerdem: `team_match_variant` (Solo-Modus mit eigenen Team-Regeln, jede Teamgröße, begrenzbar mit `team_variant_diff`) und `uneven_team_match`.
  **Die letzte Runde ist immer solo**, damit jeder noch aufholen kann (Nutzervorgabe, `docs/framework.md`).
- Punkte 10/7/5/3/2/1/0, ab 9 Spielern 15/12/10/8/6/5/4/3/2/1/0; Gleichstand teilt den besseren Platz.
  Letzte Runde (ab 3 Runden) = Finale, doppelte Punkte. Vor jeder Runde 50 % Chance auf eine Abstimmung zwischen 3 Minispielen (10 s).
- Intro/Ergebnis/Zwischenstand laufen automatisch weiter; Ergebnis 4 s, Zwischenstand/Endstand je 5 s.
- Fragen der Wissensabfrage: `assets/fragen/wissensabfrage.json`. **Format stabil halten**
  (der Nutzer füllt sie per KI auf).
- Verstecken (Prop Hunt): genau 1 Sucher, mindestens 4 Spieler, nur solo; im Team-Modus suchen die Teams abwechselnd.
- Heiße Kartoffel: mindestens 5 Spieler, nur solo. Kritzel-Raten: Team nur 2er-Teams,
  mindestens 4 Spieler, höchstens 5 Durchgänge, niemand zeichnet doppelt.
- Flugzeuge abschießen (`flugabwehr`): ab 2 Spielern, nur Team (zu zweit/dritt jeder sein eigenes, `single_teams`), ungleiche Teams erlaubt (`uneven_teams`), je Team
  genau ein Scheinwerfer, Rest Flak (25 Schuss), an der Flak sind Flugzeuge ohne Licht kaum zu sehen; 2-cm-Flak 38 mit Kreisvisier (kein Fadenkreuz), Licht hilft
  allen Teams, Abschuss zählt fürs Team mit dem letzten Treffer, Gerät wählt jeder selbst (E).
- Spielbeschreibungen (`description` in `info.tres`) kurz halten: 1–2 Sätze.
- Mongo Date (Dating-Sim): Texte in `minigames/mongo_date/dates.gd`, immer jugendfrei (albern,
  ein bisschen romantisch, nie anzüglich). Herzen je Frage genau 3/2/1/0.
- Kosmetik hat genau eine Quelle (`source`): `start`, `pass` (Battle Pass), `shop` oder `earned` (nur Minispiele/Erfolge),
  nie zwei davon, dazu einen Seltenheitsgrad (`docs/kosmetik.md`, „Quellen“). Shop-Stücke: `"unlock": {"type": "shop"}` und `price` (Mongo-Münzen); gekauft wird im Konto-Dienst.
- Assets: nichts herunterladen ohne Zustimmung. Grafik entsteht prozedural (Shader, Meshes
  aus Code). Keine Nachbauten existierender Spiele.

## Architektur-Spickzettel

| Was | Wo |
|---|---|
| Netzwerk, Lobby-Zustand | `core/network_manager.gd` (Autoload `NetworkManager`) |
| Rundenablauf, Punkte, Phasen | `core/game_manager.gd` (Autoload `GameManager`) |
| Minispiel-Basisklasse | `core/minigame.gd` (`Minigame`) |
| Finale, Abstimmung, Spezialpreise, Daumen | `core/game_manager.gd`, `core/awards.gd`, `ui/finale_splash.gd`, `ui/vote_screen.gd`, `ui/awards_screen.gd`, `ui/rating_bar.gd` ([`docs/framework.md`](docs/framework.md), „Finale, Abstimmung …“) |
| Minispiel-Liste | `core/minigame_registry.gd` (`MINIGAMES`, `TEST_MINIGAMES`) |
| Selbst betriebene Server: Serverliste, Einstellungsdatei, Portfreigabe, Serverpaket | `core/server_config.gd`, `core/port_forward.gd`, `server_paket/`, [`docs/serverliste.md`](docs/serverliste.md), Anleitung für Betreiber [`docs/server-hosten.md`](docs/server-hosten.md) |
| Ewige Rekorde (nur Server) | `core/highscores.gd`, anmelden mit `report_record` / `report_board` (`docs/framework.md`, „Rekorde“) |
| Gesamtrangliste (Woche, Monat, gesamt) | Konto-Dienst `overall.py`, Fenster `ui/overall_panel.gd` ([`docs/gesamtrangliste.md`](docs/gesamtrangliste.md)) |
| Konten, Erfolge und Freischaltungen | Konto-Dienst `account_service/`, Client `core/account/` (Autoload `Account`), Zählen `core/player_profiles.gd` (Autoload `PlayerProfiles`) ([`docs/kosmetik.md`](docs/kosmetik.md), „Konto und Fortschritt“) |
| Private Runden mit Einladungscode (Verwalter, Serverprozess, Fenster) | `tools/runden_verwalter.py`, `core/round_server.gd`, `ui/private_round_panel.gd`, **Anleitung: [`docs/private-runden.md`](docs/private-runden.md)** |
| Mutationen, Menü „Modi & Mutationen“ | `core/mutation_info.gd`, `core/mode_settings.gd`, `ui/mode_menu.gd` (`docs/framework.md`, „Mutationen“) |
| Plattform (Zwischenschicht: Sprache, Gerät, Anmeldung; nie direkt fragen) | `core/platform/` (`Platform`, `docs/framework.md`, „Plattform“) |
| Team-Modus (feste Teams für die ganze Partie) | `core/team_match.gd`, Zustand im `GameManager`, `lobby/team_panel.gd`, `ui/team_row.gd` (`docs/framework.md`, „Team-Modus“) |
| Kommandozeile | `core/cmdline.gd`, Tabelle in `docs/entwicklung.md` |
| Tastenbelegung (InputMap, Fenster, Platzhalter `{jump}` in Hinweisen) | `core/keybinds.gd`, `ui/keybind_panel.gd` (`docs/framework.md`, „Tastenbelegung“) |
| Menüs mit dem Controller (Fokus, A/B, neue Fenster anmelden) | `ui/menu_pad.gd` (`docs/framework.md`, „Menüs mit dem Controller“) |
| Controller im Minispiel (Knöpfe → Aktionen, Namen in Hinweisen) | `minigames/shared/pad_play.gd` (`docs/framework.md`, „Controller im Minispiel“) |
| Spielfigur | `core/character/` (`Character`, `PlayerAvatar`, `AvatarSync`, `ThirdPersonCamera`) |
| Ladescreen: Clip und Kurztext je Modus | `ui/loading_clip.gd`, `assets/ladeclips/` (`tipps.json`, `<id>.ogv`), aufnehmen mit `tools/lade_clips.sh` (`docs/framework.md`, „Lade-Clips“) |
| Schutz vor Godots Absturz im Ton-Thread | `core/audio_guard.gd` (Autoload `AudioGuard`, `docs/framework.md`, „Sound“) |
| Grafikstil (Nebel, Tonemap, SSAO, Glow, Wolkenhimmel) | `core/visual_style.gd`, automatisch für jedes `WorldEnvironment` |
| Shader | `core/shaders/` (Lava, Oberflächen, Himmel), `core/surface_material.gd` |
| Kosmetik (Hüte, Haare, Masken, Bärte, Kleidung, Schuhe, Autos, Flugzeuge) | `assets/kosmetik/<id>.json`, Code in `core/cosmetics/`, **Anleitung: [`docs/kosmetik.md`](docs/kosmetik.md)** |
| Battle Pass (40 Stufen, EP, Mongo-Münzen; gespeichert auf dem Server) | `core/battle_pass/battle_pass.gd`, Fenster `ui/battle_pass_panel.gd`, **Anleitung: [`docs/battle_pass.md`](docs/battle_pass.md)** |
| Sprachen (Übersetzungen als JSON, eigene Sprache, Serversprache) | `locale/<Kennung>/`, `core/languages.gd`, `core/loc.gd`, **Anleitung: [`docs/sprachen.md`](docs/sprachen.md)** |
| Emotes (Winken, Tanzen …), freischaltbar mit Seltenheit wie Kosmetik, Rad im Spind belegen | `assets/emotes/<id>.json`, Code in `core/emotes/`, gemeinsam mit Kosmetik `core/unlockable.gd`, **Anleitung: [`docs/emotes.md`](docs/emotes.md)** |
| Serverliste, selbst betriebene Server, Rauswerfen/Sperren (ab Werk aus) | `ui/server_*.gd`, `account_service/src/mongo_konten/hosting.py`, **Anleitung: [`docs/serverliste.md`](docs/serverliste.md)** |
| Vorschauvideos vom Server (Cache, Download, Dienst, Rendern) | `core/preview_videos.gd` (Autoload `PreviewVideos`), `tools/render_preview.sh`, `tools/vorschau_veroeffentlichen.sh`, **Anleitung: [`docs/release.md`](docs/release.md#vorschauvideos-vom-server)** |
| Stücke für Klavier-Hero | `assets/klavier/<id>/`, **Anleitung: [`docs/klavier.md`](docs/klavier.md)** |
| Helden für Mongo Fighters (eine Datei je Held) | `minigames/mongo_fighters/heroes/<id>.tres`, **Anleitung: [`docs/mongo_fighters.md`](docs/mongo_fighters.md)** |
| Ein Minispiel | `minigames/<id>/`: `<id>.gd`, `<id>.tscn`, `info.tres` |
| Rammphysik für Fahrzeuge (Rocket Mongos, Kartrennen) | `minigames/shared/ram_physics.gd` (`docs/minigames.md`, „Rocket Mongos“) |
| Panzer-Vorlage (Modell, Fahren, Turm, Lackierungen, Leuchten „einsteigen“) | `minigames/shared/tank/`, **Anleitung: [`docs/panzer.md`](docs/panzer.md)** |
| Flugmodell aus Flieger zum Wiederverwenden (Maus-Zielen) | `minigames/shared/plane_flight.gd` (Kaiju-Alarm) |
| MOBA-Steuerung (Klick-Bewegung, Fähigkeiten, Champions) | `minigames/liga_der_mongos/moba/` (zieht später nach `core/moba/`), `docs/minigames.md` „Liga der Mongos“, Plan `docs/plan-liga-der-mongos.md` |

Wichtige Muster:
- Der **Server ist autoritativ**. Clients schicken Eingaben per `rpc_server`, der Server
  schickt Zustand per `rpc_clients`. Im Host-Modus ruft `rpc_server` direkt auf.
- Alles, was auf allen Rechnern gleich aussehen muss (z. B. Objektverteilung), mit einem
  `RandomNumberGenerator` mit fester Saat bauen, **nie** mit dem globalen Zufall.
- Sofort treffende Schüsse zählen dort, wo der Schütze die Figur sieht, und unmögliche Sprünge lehnt der Server ab:
  `AvatarSync.use_rewind`, `limit_movement`, `cast_shot` (`docs/framework.md`, „Lag und faire Treffer“).
- Lauf-Spiele: `AvatarSync.spawn(players, positions, facings)`; `PlayerAvatar` hat
  `controls_enabled`, `speed_factor`, `knockback()`, `teleport()`, `bot_brain` (Callable →
  Richtung `Vector2`). Bots (`--bot`) sollen jedes neue Minispiel grob spielen können.
- **Material-Features nie zur Laufzeit einschalten** (`emission_enabled`, `transparency`,
  `shading_mode` …): Jede neue Kombination ist eine neue Shader-Variante, und deren
  Kompilierung friert unter Windows (Direct3D 12) das Bild ein (war der Checkpoint-Hänger im
  Jump and Run). Features beim Laden setzen und später nur Werte ändern; Effekt-Varianten
  stehen in `core/shader_warmup.gd` (dort ergänzen, falls eine neue dazukommt).
- **Einmal-Partikel** (`one_shot`) vor `add_child` auf `emitting = false` setzen (oder vorher an den
  Platz stellen), erst nach dem Versetzen `emitting = true`: `CPUParticles3D.new()` steht auf
  `emitting = true` und pufft sonst am Ursprung (Kartenmitte). Prüft `tools/partikel_pruefen.py`.
- **Neuer Grafikspeicher ist unbeschrieben** und zeigt sonst riesige bunte Flächen: Nach `MultiMesh.instance_count = …`
  alle Teile im selben Schritt setzen, nicht erst im nächsten `_process`. Ruhende `CPUParticles3D` blendet
  `VisualStyle.on_node_added` bis zum ersten Start aus; ihr `amount` danach nur zusammen mit `restart()` ändern.
- Mausempfindlichkeit immer mit `Settings.mouse("third_person"|"first_person"|"flight"|"kart")`
  multiplizieren (Spieler stellt sie im Einstellungsfenster ein).
- Tasten nie fest abfragen (`KEY_E`, `MOUSE_BUTTON_LEFT`), sondern über InputMap-Aktionen
  (`interact`, `primary` …), sonst wirkt die Tastenbelegung der Spieler nicht. Tastenhinweise
  mit Platzhaltern über `Keybinds.fill("{reload}: nachladen")` (`docs/framework.md`, „Tastenbelegung“).
- Materialien: `SurfaceMaterial.make(farbe, SurfaceMaterial.Kind.X)` statt flacher Farben.
  Leuchten: Farben/Emission > 1 glühen über das Glow aus `VisualStyle`.
- Neue Kosmetik (auch aus einem kurzen Wunsch-Prompt von Freunden): eine JSON-Datei nach
  `docs/kosmetik.md`, dann `tools/kosmetik_pruefen.py --bild …` und das Bild ansehen.
- Neues Emote (auch aus einem Wunsch-Prompt): eine JSON-Datei nach `docs/emotes.md`, dann
  `tools/emotes_pruefen.py --bild …` und das Bild ansehen. Die Tasten T und 1 bis 8 gehören den Emotes.
  Jedes Emote braucht `rarity`, `source` und `unlock` wie Kosmetik; Kennungen nie umbenennen.
- Neue Figuren immer mit `setup_for_player()` einrichten, dann tragen sie auch ihre Kosmetik und
  machen Emotes mit.
- Neues Minispiel: Anleitung „Ein neues Minispiel hinzufügen“ in `docs/entwicklung.md`. Danach
  Abschnitt für das Spiel in `docs/minigames.md` schreiben und ins Inhaltsverzeichnis dort aufnehmen.

## Arbeitsablauf

1. Offene Aufgabe aus der Liste unten nehmen (Reihenfolge einhalten).
2. Umsetzen, kurz mit Bots testen, Doku (`docs/`) aktualisieren.
3. Committen, auf `dev` pushen, Aufgabe hier abhaken (`[x]`), Annahmen notieren.
4. Kurz auf Deutsch berichten. Bei Designfragen, die der Nutzer nicht entschieden hat:
   sinnvoll entscheiden und die Annahme im Bericht nennen.

## Aufgabenliste

Ideen für neue Modi stehen in `TODO.md`. **Erst umsetzen, wenn der Nutzer es ausdrücklich sagt.**

Umbau auf Konten (Kontonummer + Passwort, zentraler Konto-Dienst): [`docs/plan-konten.md`](docs/plan-konten.md).
Entscheidungen stehen fest; Etappen dort der Reihe nach abarbeiten, **erst wenn der Nutzer den Start sagt**.

Plan für bezahlte Kosmetik (Repo privat, Lizenz, Zahlungsanbieter; baut auf dem Konto-Plan auf):
[`docs/monetizing-plan.md`](docs/monetizing-plan.md). **Nicht starten, auch keine Vorarbeiten,
außer der Nutzer verlangt es ausdrücklich.** Die Ausarbeitung steht noch aus.

Erledigt (Auswahl): alle Minispiele aus `docs/minigames.md`, Grafik-Runde (Forward+, VisualStyle,
Outline, Lava, Oberflächen-Shader, Wind, Wolkenhimmel, Staub/Kamerastoß, Leuchten),
Flieger-Cockpit, größerer Verstecken-Hof.

Offen, in dieser Reihenfolge:
- [x] Scharfschützen: Gewehr optisch etwas aufwerten (nach eigenem Ermessen)
- [x] Malerei-Arena: zufällig auf der Map erscheinendes Item, gibt eine Extra-Farbbombe
- [x] Kartrennen
- [x] Bodenlava (Lava steigt, Plattformen hochklettern; Lava-Shader wiederverwenden)
- [x] Hot Potato: `min_players = 5`, nur solo
- [x] Kritzel-Raten, Vorgaben:
  - Solo: wer zuerst errät, gewinnt. Team: das Team, das zuerst errät. **Nur 2er-Teams.**
  - Zeichner kann Stiftgröße und Farbe ändern, radieren und alles löschen.
  - Das Wort ist für alle zuerst komplett als Unterstriche zu sehen; mit der Zeit werden
    Buchstaben aufgedeckt.
  - Zum Start 100 zeichenbare deutsche Nomen.
  - Maximal 3 Runden. Nicht jeder muss zeichnen, aber niemand zeichnet doppelt.

Erledigt (Runde 3): Bodenlava mit Blockvielfalt und garantierten Wegen, Hot-Potato-Map
größer und Träger brennt, Siegerehrung gestaffelt, kürzere Spielbeschreibungen, Builds.

Offen, in dieser Reihenfolge:
- [x] Showdown (Western-Duell im Turnier, Tribüne, Ego-Sicht, zufällig 3–10 s bis „ZIEH!“)
- [x] Zuschauen: Name des Beobachteten anzeigen (`Minigame.show_spectating`)
- [x] Seifenkistenrennen (nach eigenem Ermessen)
- [x] Kosmetik: Hüte, Haare, Masken und Bärte, hinter Erfolgen gesperrt (`docs/kosmetik.md`)
- [x] Emotes: Rad auf T, Tasten 1 bis 8 (`docs/emotes.md`)

## Bekannte Baustellen (nicht von selbst angehen)

- Bots im Jump and Run kommen kaum voran.
- Bots in Verstecken schummeln (kennen die Verstecke). Reicht für Tests.
- Verbindung zum VPS ungeklärt; nur auf Nachfrage wieder versuchen.
