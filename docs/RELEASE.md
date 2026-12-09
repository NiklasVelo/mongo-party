# Eine neue Version veröffentlichen

Die Spieler bekommen das Spiel über den
[Mongo Party Launcher](https://github.com/NiklasVelo/mongo-party-launcher). Er holt immer das
neueste GitHub-Release dieses Repos und installiert nur, was mit deinem Schlüssel unterschrieben
ist. Einen Download-Server brauchst du nicht.

## Einmal einrichten

Befehle im Projektordner. Gebraucht werden Godot 4.7.2 mit Export-Vorlagen (README, „Bauen und
Deployen“) und:

- `python3` und `openssl` (`sudo apt install python3 openssl`),
- `gh`, die Kommandozeile von GitHub: [cli.github.com](https://cli.github.com).

Unter Windows alles in WSL.

**1. Bei GitHub anmelden**

```bash
gh auth login
```

Fragen mit „GitHub.com“, „HTTPS“ oder „SSH“ und „Login with a web browser“ beantworten.

**2. Schlüssel erzeugen**

```bash
tools/release.sh --setup
```

Das legt `~/.config/mongo-party/release_key.pem` an und zeigt den öffentlichen Schlüssel.

**3. Schlüssel sichern.** Die Datei `~/.config/mongo-party/release_key.pem` in den
Passwortmanager oder auf einen USB-Stick kopieren. Gib sie niemandem und lade sie nirgends hoch.
Geht sie verloren, bekommen die Spieler keine Updates mehr, bis alle einen neuen Launcher haben.

**4. Öffentlichen Schlüssel an Niklas schicken.** Das ist der Block von
`-----BEGIN PUBLIC KEY-----` bis `-----END PUBLIC KEY-----`. Er ist nicht geheim und kommt in den
Launcher. Noch einmal anzeigen: `tools/release.sh --public-key`.

## Jedes Update: ein Befehl

Alles committen und pushen, dann:

```bash
tools/release.sh 1.0.0 --notes "Was neu ist"
```

Die Versionsnummer muss jedes Mal größer werden. Der Befehl baut Windows und Linux,
unterschreibt, lädt alles als Entwurf hoch und veröffentlicht am Ende. Das Tag `v1.0.0` legt
GitHub dabei selbst an. Bricht etwas ab, sehen die Spieler nichts davon; einfach noch einmal
starten.

Danach den Spielserver auf denselben Stand bringen: [SPIELSERVER.md](SPIELSERVER.md).

Ausprobieren, ohne etwas hochzuladen: `tools/release.sh 1.0.0 --dry-run`.

## Wenn etwas nicht klappt

| Meldung | Lösung |
|---|---|
| „Nicht bei GitHub angemeldet“ | `gh auth login` |
| „Dein Stand ist nicht der Stand von main“ | `git push` (oder `git pull`) |
| „gibt es auf GitHub schon“ | höhere Versionsnummer nehmen |
| „ist nicht der Schlüssel, mit dem … unterschrieben wurde“ | den gesicherten Schlüssel zurückspielen |
| „Export … fehlgeschlagen“ | Export-Vorlagen für Godot 4.7.2 installieren |

Eine fehlerhafte Version nimmst du am besten mit einer neuen, höheren Version zurück. Die
Launcher gehen nie auf eine ältere zurück.
