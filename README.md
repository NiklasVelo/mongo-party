# Mongo Party

> **⚠️ STOPP FÜR NEUE MINISPIELE (Stand 2026-12-14): Keine neuen Minispiele mehr integrieren!
> Erst die vorhandenen Minispiele reviewen, patchen, balancen und prüfen. Danach ein neues Release machen.**

Ein 3D-Low-Poly-Partyspiel für **1 bis 12 Spieler** über das Netz. Eine Partie besteht aus
mehreren Runden; jede Runde ist ein zufälliges Minispiel, mal jeder gegen jeden, mal im Team.
Es gibt über 45 Minispiele: Kartrennen, Seeschlachten, Lava, Quiz, Duelle, Kartenspiele,
Kochen, Minigolf und mehr. Alle stehen in **[docs/minigames.md](docs/minigames.md)**.

| | | |
|---|---|---|
| ![Kartrennen](assets/modi/kartrennen.webp) | ![Piratenschiffe](assets/modi/piratenschiffe.webp) | ![Bodenlava](assets/modi/bodenlava.webp) |

## Kurz erklärt

- Gebaut mit **Godot 4.7** und GDScript. Ein **dedizierter Server** (ENet, Port 7777/UDP)
  simuliert alles, die Spieler verbinden sich als Clients.
- Jeder spielt eine Blockfigur in seiner Farbe, mit freischaltbarer Kosmetik und Emotes.
- Punkte pro Runde nach Platz, am Ende Siegerehrung. Seltene **Mutationen** wandeln Minispiele ab,
  ewige **Rekorde** führt der Server.
- Ausgeliefert wird für Linux und Windows über den
  [Launcher](https://github.com/devjosh8/mongo-party-launcher), der Updates von selbst holt.

## Entwickeln

**Voraussetzung:** Godot **4.7.2** als `godot` im `PATH`. Nach dem Auschecken einmal
`godot --headless --import`.

```bash
godot --headless --path . -- --server     # Server (Port 7777)
godot --path .                            # Client: Name und Server-IP eintragen, „Beitreten“
```

**Tests:** `tools/tests.sh` (Standardlauf, wenige Minuten, vor jedem Commit), `--lang` zusätzlich
mit allen Netztests ([docs/tests.md](docs/tests.md)). Ein Minispiel mit Bots ansehen:
`tools/test_run.sh OUT PORT MINISPIEL BOTS SEKUNDEN` (Server, Bots und ein Fenster mit Screenshots). Alle Kommandozeilen-Argumente (`--minigame`, `--bot`, `--quick` …)
stehen in [docs/entwicklung.md](docs/entwicklung.md).

### Wichtige Regeln

- **Branches:** Entwickelt wird nur auf `dev`. **Jeder Push auf `main` ist ein Release** an alle
  Spieler, also nur gewollt und nur per
  `git switch main && git merge --ff-only dev && git push && git switch dev`.
- **Version** nach Umfang wählen (Major: Bruch, Minor: neues Minispiel/Modus, Patch: Fixes).
  Änderungsnotizen in `docs/patchnotes/<Version>.md` nennen **keine Namen** von Minispielen,
  Modi oder Mutationen (`tools/patchnotes_pruefen.py`). Details: [docs/release.md](docs/release.md).
- **Sprache:** Code-Bezeichner Englisch; Kommentare, Doku, Commits und Spieltexte Deutsch. Neue Spieltexte
  übersetzbar halten, Spielernamen und Getipptes nie übersetzen ([docs/sprachen.md](docs/sprachen.md)).
- **Server ist autoritativ:** Clients schicken Eingaben (`rpc_server`), der Server schickt
  Zustand (`rpc_clients`). Was überall gleich aussehen muss, mit fester Saat bauen
  (`RandomNumberGenerator`), nie mit dem globalen Zufall.
- **Jedes Minispiel** nutzt die Spielfigur der Spieler, verträgt **12 Spieler**
  (`res://tools/zwoelf_test.tscn`) und lässt sich grob von Bots spielen.
- **Eingaben** nur über InputMap-Aktionen (nie feste Tasten), Mausempfindlichkeit über `Settings.mouse(…)`.
- **Materialien:** `SurfaceMaterial.make(…)`; Material-Features nie zur Laufzeit einschalten
  (Shader-Kompilierung friert Windows ein, siehe `core/shader_warmup.gd`).
- **Grafik prozedural** (Shader, Meshes aus Code), nichts ohne Zustimmung herunterladen, keine
  Nachbauten existierender Spiele.

Für KI-Agenten gilt zusätzlich [AGENTS.md](AGENTS.md).

### Dokumentation

| Datei | Inhalt |
|---|---|
| [docs/minigames.md](docs/minigames.md) | alle Minispiele mit Regeln und Technik |
| [docs/entwicklung.md](docs/entwicklung.md) | Ordner, Starten, Kommandozeile, neues Minispiel anlegen |
| [docs/framework.md](docs/framework.md) | Lobby, Runden, Rekorde, Mutationen, Grafik, Spielfigur, Einstellungen, Netz-Sync |
| [docs/private-runden.md](docs/private-runden.md) | Private Runden mit Einladungscode: Aufbau, Einrichten, Ports |
| [docs/release.md](docs/release.md) | Bauen, Version, Release, experimenteller Build, Server betreiben |
| [docs/server-hosten.md](docs/server-hosten.md) ([English](docs/server-hosting.en.md)) | Eigenen Server betreiben: Anleitung für alle, ohne Vorwissen |
| [docs/serverliste.md](docs/serverliste.md) | Serverliste und selbst betriebene Server: Aufbau, Regeln, Portfreigabe, Serverpaket |
| [docs/gesamtrangliste.md](docs/gesamtrangliste.md) | Gesamtrangliste über alle Minispiele: Punkte, Zeiträume, falsche Einträge entfernen |
| [docs/kosmetik.md](docs/kosmetik.md), [docs/emotes.md](docs/emotes.md), [docs/klavier.md](docs/klavier.md) | Kosmetik, Emotes, Klavierstücke anlegen |
| [docs/sprachen.md](docs/sprachen.md) | Sprachen: neue Sprache hinzufügen, Regeln für Texte, Serversprache |
| [docs/battle_pass.md](docs/battle_pass.md) | Battle Pass: Stufen, Erfahrung, Belohnungen, Mongo-Münzen |
| [docs/tests.md](docs/tests.md), [docs/bots.md](docs/bots.md) | Test-Suite, Testbots |
| [docs/panzer.md](docs/panzer.md) | Panzer-Vorlage (Modell, Fahrmodell, Lackierungen) für Panzermodi |
