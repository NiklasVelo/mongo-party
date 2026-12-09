# Partyspiel

3D-Low-Poly-Multiplayer-Partyspiel für 1–8 Spieler, gebaut mit **Godot 4.7** und GDScript.
Das Spiel läuft auf einem **zentralen Server**, mit dem sich alle Spieler verbinden.

> Stand: **Schritt 1 – Lobby und Netzwerk.** Runden-Framework (Schritt 2) und das
> Minispiel „Plattform-Fallen“ (Schritt 3) folgen.

## Ordnerstruktur

```
core/        Autoloads (NetworkManager, GameManager), Hauptszene, Hilfsskripte
lobby/       Lobby-Screen
ui/          Hauptmenü und weitere UI-Screens
minigames/   ein Unterordner pro Minispiel (ab Schritt 3)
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

**Server auf einem anderen Rechner:** Projektordner auf den Server kopieren und dort mit
dem gleichen Befehl starten. Dafür muss dieselbe Godot-Version installiert sein.
Alternativ im Editor eine Linux-Exportvorlage anlegen und die exportierte Datei
mit `--headless -- --server` starten.
Der Port (Standard **7777, UDP**) muss in der Firewall offen sein. Steht der Server hinter
einem Router, braucht er dort eine Portweiterleitung.

### Client

```bash
godot --path .
```

Im Hauptmenü Name, Server-IP und Port eintragen und auf **Beitreten** klicken.
Name, IP und Port werden für das nächste Mal gespeichert.

### Host (Spieler ist gleichzeitig Server – zum lokalen Testen)

Im Hauptmenü auf **Hosten** klicken. Andere treten mit deiner IP bei.
Verlässt der Host das Spiel, landen alle anderen mit einer Meldung im Hauptmenü.

## Lokal mit mehreren Instanzen testen

Einfach mehrere Godot-Prozesse auf einem PC starten. Alle verbinden sich mit `127.0.0.1`.
Für schnelleres Testen gibt es Entwickler-Argumente:

| Argument            | Wirkung                                                        |
|---------------------|----------------------------------------------------------------|
| `--name NAME`       | Name vorausfüllen                                              |
| `--join [IP]`       | sofort beitreten (ohne IP: 127.0.0.1)                          |
| `--host`            | sofort hosten                                                  |
| `--port N`          | Port (Server, Host und Client)                                 |
| `--auto-ready`      | in der Lobby automatisch „Bereit“ drücken                      |
| `--auto-start`      | als Spielleiter automatisch starten, sobald alle bereit sind   |
| `--autoquit SEK`    | Instanz nach SEK Sekunden beenden (für automatische Tests)     |

Beispiel: 1 Server, 1 Fenster für dich und 2 Bots ohne Fenster:

```bash
godot --headless --path . -- --server &
godot --headless --path . -- --join --name Bot1 --auto-ready &
godot --headless --path . -- --join --name Bot2 --auto-ready &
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
- Jeder bekommt zufällig eine freie Farbe und kann eine andere freie Farbe wählen.
- Doppelte Namen bekommen automatisch eine Nummer angehängt („Anna 2“).
- Maximal 8 Spieler. Wer danach kommt, wird mit einer Meldung abgewiesen.
