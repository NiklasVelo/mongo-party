# Kosmetik: Hüte, Haare, Masken und Bärte

Alles, was man auf dem Kopf tragen kann. Jedes Stück ist **eine einzige Datei**.

- [Ich habe eine Idee (ohne Programmieren)](#ich-habe-eine-idee-ohne-programmieren)
- [Für die KI, die es baut](#für-die-ki-die-es-baut)
- [Spieler-ID und Fortschritt auf dem Server](#spieler-id-und-fortschritt-auf-dem-server)

---

## Ich habe eine Idee (ohne Programmieren)

Du musst nichts können. Kopiere die Vorlage, fülle sie aus und schick sie an Josh oder
Niklas. Eine KI baut daraus das Stück.

### Vorlage zum Kopieren

```text
Neue Kosmetik für Mongo Party (bitte nach docs/kosmetik.md bauen):

Name:
Platz: Haare/Hut, Gesicht oder Bart
So sieht es aus (Form, Farben, 1 bis 3 Sätze):
Lustiger Spruch dazu:
Freischalten durch:
Bewegt sich etwas? (nein / wippt / dreht sich)
```

**Freischalten** geht zum Beispiel so: von Anfang an dabei · ein bestimmtes Minispiel gewinnen ·
5 Runden gewinnen · 3 Runden in Folge gewinnen · 10 Runden spielen · eine ganze Partie gewinnen ·
3-mal Letzter werden · 5 verschiedene Minispiele gewinnen.

### Beispiel 1: ganz kurz

```text
Neue Kosmetik für Mongo Party (bitte nach docs/kosmetik.md bauen):

Name: Donut-Hut
Platz: Haare/Hut
So sieht es aus: Ein großer Donut liegt flach auf dem Kopf. Rosa Glasur, bunte Streusel.
Lustiger Spruch dazu: Enthält Spuren von Niederlage.
Freischalten durch: 2-mal Letzter werden
Bewegt sich etwas? nein
```

### Beispiel 2: etwas genauer

```text
Neue Kosmetik für Mongo Party (bitte nach docs/kosmetik.md bauen):

Name: Tintenfisch-Bart
Platz: Bart
So sieht es aus: Sechs lila Tentakel hängen vom Kinn bis zur Brust, unten dünner und
leicht eingerollt. Innen heller mit kleinen Saugnäpfen. Wie ein alter Seeräuber.
Lustiger Spruch dazu: Riecht bei Ebbe am strengsten.
Freischalten durch: Sumo-Ring gewinnen
Bewegt sich etwas? Die Tentakel wippen beim Laufen.
```

**Gut zu wissen:** Nur Sachen am Kopf, keine ganze Kleidung. Grobe Formen und kräftige Farben
wirken am besten, denn man sieht die Figur meist klein und **von hinten**. Schrift und feine
Muster gehen nicht. Vorteile im Spiel gibt es dadurch nie.

---

## Für die KI, die es baut

Lege `assets/kosmetik/<kennung>.json` an. **Mehr ist nicht nötig**: Das Spiel findet die Datei
selbst, auch im exportierten Spiel. Kein Code, keine Liste, keine Textur, nichts herunterladen.

1. Ähnliches Stück als Vorlage ansehen (Hut: `zylinder.json`, Haare: `miku_twintails.json`,
   Brille: `nerdbrille.json`, Bart: `rauschebart.json`).
2. Datei schreiben (Format unten).
3. Prüfen und **das Bild wirklich ansehen** (nur Python nötig):
   ```bash
   tools/kosmetik_pruefen.py                              # alle Dateien prüfen
   tools/kosmetik_pruefen.py --bild /tmp/a.png KENNUNG    # vorn, schräg, hinten
   tools/kosmetik_pruefen.py --bild /tmp/b.png --kamera KENNUNG            # wie im Spiel von hinten
   tools/kosmetik_pruefen.py --bild /tmp/c.png --zusammen KENNUNG zylinder rauschebart   # kombiniert
   ```
   Achte auf: sitzt es auf dem Kopf, schwebt nichts, dringt nichts durch, erkennt man es von hinten?
4. Wenn Godot da ist: `godot --headless --path . --script tools/kosmetik_test.gd`, und im Spiel
   mit `godot --path . -- --no-intro --open-wardrobe --unlock-all` ansehen.

### Die Datei

```json
{
	"name": "Donut-Hut",
	"description": "Enthält Spuren von Niederlage.",
	"slot": "hair",
	"unlock": {"type": "last_places", "count": 2},
	"parts": [
		{"shape": "ring", "color": "#d9a05b", "pos": [0, 0.31, 0], "radius": 0.2, "thickness": 0.1},
		{"shape": "ring", "color": "#ff8ac0", "pos": [0, 0.34, 0], "radius": 0.2, "thickness": 0.09},
		{"shape": "box", "color": "#ffe14a", "pos": [0.2, 0.44, 0], "rot": [0, 30, 0], "size": [0.06, 0.02, 0.02], "mirror": true}
	]
}
```

| Feld | Bedeutung |
|---|---|
| Dateiname | Kennung: `a-z`, `0-9`, `_`, höchstens 32 Zeichen. Später **nie ändern** (steht in Speicherständen). |
| `name`, `description` | Deutsch, höchstens 28 bzw. 120 Zeichen |
| `slot` | `hair` (Haare/Hut), `face` (Gesicht) oder `beard` (Bart). Je Platz trägt man ein Stück. |
| `unlock` | Bedingung, siehe unten |
| `with_crown` | `true`: bleibt auf dem Siegerthron unter der Krone sichtbar (nur für Haare) |
| `full_head` | `true`: Maske über den ganzen Kopf (nur für `face`). Haare, Hüte und Bärte sind darunter nicht zu sehen. |
| `parts` | feste Bauteile |
| `groups` | bewegliche Gruppen: `{"pivot": [x,y,z], "swing": 1.0, "mirror": true, "parts": [...]}` |

Gruppen: `pivot` ist der Drehpunkt (Ansatz am Kopf). `swing` wippt (0.5 wenig, 1 normal, negativ
für Stehendes wie Ohren), `spin` dreht um die Hochachse (Grad je Sekunde). `mirror` baut die Gruppe
links noch einmal. Teile in Gruppen stehen ganz normal in Kopf-Koordinaten.

### Bedingungen

| `unlock` | schaltet frei bei |
|---|---|
| `{"type": "start"}` | von Anfang an |
| `{"type": "win_minigame", "minigame": "flieger", "count": 1}` | Minispiel gewonnen (`minigame` = Ordnername in `minigames/`) |
| `{"type": "wins", "count": 5}` | Runden gewonnen |
| `{"type": "win_streak", "count": 3}` | Runden in Folge gewonnen |
| `{"type": "different_wins", "count": 5}` | so viele verschiedene Minispiele gewonnen |
| `{"type": "team_wins", "count": 3}` | Runden im Team gewonnen |
| `{"type": "rounds", "count": 10}` | Runden gespielt |
| `{"type": "matches", "count": 3}` | Partien zu Ende gespielt |
| `{"type": "match_wins", "count": 1}` | ganze Partie gewonnen |
| `{"type": "last_places", "count": 3}` | Letzter geworden |
| `{"type": "points", "count": 200}` | Punkte gesammelt |

Runden allein zählen nicht, es müssen mindestens zwei Spieler gewertet werden.

### Koordinaten

Meter, gemessen von der **Kopfmitte** (0, 0, 0). **Vorn ist -Z**, oben +Y, rechts (aus Sicht der
Figur) +X.

- Kopf: ein Quader, x ±0.26, y ±0.25, z ±0.24. Oberseite y = 0.25, Gesicht z = -0.24.
- Augen: Kugeln bei (±0.12, 0.05), reichen bis z = -0.33. Brillengläser also bei z ≈ -0.35.
- Schultern ab y = -0.27 (x ±0.31), Arme bei x 0.32 bis 0.50, sie schwingen vor und zurück.
  Lange Zöpfe deshalb bei x > 0.55 oder z > 0.2.
- Erlaubt: x ±0.95, y -1.3 bis 0.8, z ±0.75, höchstens 4000 Dreiecke.
- Hüte beginnen bei y ≈ 0.25. Nur `face` darf die Augen verdecken.
- Das Team-Stirnband (y 0.12 bis 0.22) soll sichtbar bleiben: Haare dort höchstens x ±0.32, z ±0.31.
- Masken bei z ≈ -0.36 und nicht höher als y = 0.13, dann passen Bärte (z -0.25 bis -0.34) dahinter.

### Formen

Alle Teile: `shape`, `color` (`"#rrggbb"`), optional `pos`, `rot` (Grad, `[x, y, z]`), `scale`,
`mirror: true` (zusätzlich links gespiegelt), `outline: false` (ohne dunklen Rand, für kleine
aufgesetzte Details).

| `shape` | Felder |
|---|---|
| `box` | `size` [x, y, z]; `taper` (Breite oben, 0 = spitz). Spitze nach unten: `rot` [180, 0, 0] |
| `ball` | `size` [x, y, z]; `half: true` = obere Hälfte mit Boden |
| `cylinder` | `radius` (unten), `height`; `top_radius` (0 = Kegel), `sides` |
| `ring` | `radius`, `thickness`; liegt flach, aufgestellt mit `rot` [90, 0, 0] |
| `tube` | `points` (2 bis 12 Punkte), `radii` (je Punkt); `flat` (0.5 = flach), `color2` = Farbe am Ende. Für Strähnen, Zöpfe, Bärte, Hörner |
| `drill` | `radius`, `tip_radius`, `length`, `turns` (1 bis 8); `ridge`, `color2` = Farbe der Rillen. Bohrlocke, hängt nach unten |

### Wie es im Spiel funktioniert

| Was | Wo |
|---|---|
| Dateien lesen, Werte aus dem Netz prüfen | `core/cosmetics/cosmetic_registry.gd`, `cosmetic.gd` |
| Modell bauen | `core/cosmetics/cosmetic_mesh.gd` (gleiche Formen in `tools/kosmetik_pruefen.py`: **immer beide ändern**) |
| Wippen und Drehen | `core/cosmetics/cosmetic_motion.gd` |
| Erfolge zählen, freischalten, alten Stand prüfen | `cosmetic_stats.gd` (reine Daten) |
| Auf dem Server führen und speichern | `core/player_profiles.gd` (Autoload), `core/player_store.gd` (Datei) |
| Beim Spieler anzeigen | `cosmetic_progress.gd` (Autoload) |
| Spieler-ID | `core/player_identity.gd`, Anmeldung in `NetworkManager` |
| Auf die Figur setzen | `Character.set_cosmetics()`, in Minispielen automatisch über `setup_for_player()` |
| Netzwerk | `NetworkManager`, Abschnitt „Kosmetik“ |
| Auswahlfenster, Vorschaubilder, Meldung | `ui/wardrobe.gd`, `ui/cosmetic_thumbs.gd`, `ui/unlock_toast.gd` |

- Übertragen werden nur Kennungen. Server und Clients übergehen Unbekanntes.
- Den Fortschritt führt der Server, er lässt nur Freigeschaltetes durch (nächster Abschnitt).
- `--unlock-all` (nur im Entwicklungsstand) zeigt alles im Fenster. Tragen kann man es nur, wenn
  auch der Server oder Host so gestartet ist.
- Das Auswahlfenster nimmt neue Dateien von selbst auf: Karte, Zähler und Vorschaubild (auch das
  graue für Gesperrtes) entstehen aus der Datei. Gesperrtes lässt sich nur anprobieren.
- Umziehen geht im Hauptmenü und in der Lobby, nicht während einer Partie.
- Materialien: bewusst `StandardMaterial3D` wie die Figur selbst. Der Oberflächen-Shader hängt an
  Weltkoordinaten (das Muster würde beim Laufen wandern), und Geister im Jump and Run brauchen
  ein Standardmaterial. Alle Varianten sind in `core/shader_warmup.gd` schon enthalten.
- Neue **Bedingungsart**: `UNLOCK_TEXTS` in `cosmetic.gd`, Zählen in `cosmetic_stats.gd`,
  `COUNT_TYPES` in `tools/kosmetik_pruefen.py` und die Tabelle oben ergänzen.

---

## Spieler-ID und Fortschritt auf dem Server

Der **Server** merkt sich je Spieler Erfolge, Freischaltungen und was er trägt. Dafür hat jeder
Rechner eine feste **Spieler-ID (UID)**, ohne Konto und ohne Passwort. Sie entsteht beim ersten
Start von selbst und steht unten im Kosmetik-Fenster, mit Knopf zum Kopieren.

### Neuer PC: so behält man seinen Fortschritt

**Entweder** die Schlüsseldatei mitnehmen: auf dem alten Rechner `spieler_schluessel.pem` in den
gleichen Ordner auf dem neuen kopieren (Spiel vorher schließen). Fertig, es ist dieselbe UID.
Die Datei ist wie ein Passwort, also niemandem sonst geben.

- Windows: `%APPDATA%\Godot\app_userdata\Mongo Party\`
- Linux: `~/.local/share/godot/app_userdata/Mongo Party/`

**Oder** der Server-Betreiber stellt um:

1. Auf dem neuen PC einmal mit dem Server verbinden.
2. Die neue Spieler-ID kopieren (Kosmetik-Fenster) und dem Server-Betreiber schicken.
3. Er sucht die alte ID heraus und stellt um; der Server darf dabei laufen:
   ```bash
   sudo bash server_spieler.sh liste
   sudo bash server_spieler.sh umstellen NEUE-UID ALTE-UID
   ```
4. Neu verbinden. Alles ist wieder da, Neues vom neuen PC bleibt auch freigeschaltet.

Vertippt? `server_spieler.sh loesen NEUE-UID` macht es rückgängig. Einzelne Stücke von Hand:
`server_spieler.sh freischalten SPIELER zylinder afro` (Kennungen: `server_spieler.sh stuecke`).

### Für den Server-Betreiber

Das Werkzeug einmal holen, alle Befehle zeigt es ohne Angaben:

```bash
curl -fsSLO https://raw.githubusercontent.com/devjosh8/mongo-party/dev/tools/server_spieler.sh
sudo bash server_spieler.sh liste
```

- Die Datei ist `user://spieler.json`, neben `rekorde.json` (README, „Rekorde“). **Ab und zu
  sichern.** Sie übersteht Neustart und Update. Ist sie kaputt, bleibt sie als
  `spieler.json.kaputt` liegen und der Server fängt neu an.
- **Einmalige Übernahme:** Verbindet sich eine UID zum ersten Mal, übernimmt der Server den alten
  Fortschritt aus `user://kosmetik.json` des Spielers, danach nie wieder. Das geht nur 30 Tage
  lang, ab dem ersten Spieler. Sonst könnte sich jeder mit neuer UID und bearbeiteter Datei
  alles geben. Früher schließen: `server_spieler.sh uebernahme 0`, wieder öffnen: `uebernahme 14`.
- Eine Freischaltung oder Umstellung sieht der Spieler, sobald er neu verbindet.

### Wie es funktioniert

- Beim ersten Start entsteht ein Schlüsselpaar (RSA 2048) in `user://spieler_schluessel.pem`. Die
  UID ist der Anfang des SHA-256 vom öffentlichen Schlüssel. Nach der Versionsprüfung schickt der
  Server eine Zufallszahl, der Client unterschreibt sie. Der private Schlüssel bleibt auf dem Rechner.
- Die UID kennt nur der Server. Im Spiel gilt überall weiter die `peer_id`.
- **Zweites Fenster** auf demselben Rechner: darf mitspielen und trägt dasselbe. Je Runde zählt
  nur eine Verbindung je UID, und gegen sich selbst spielen zählt nicht.
- **Testbots** (`--bot`) sind Gäste ohne UID: Sie tragen nur, was jeder von Anfang an hat, und
  werden nicht gespeichert. `--with-uid` gibt ihnen eine. Gast ist auch, wessen Schlüsseldatei
  sich nicht lesen oder speichern lässt.
- **Hosten:** Der Host führt seinen eigenen Speicher, getrennt vom Server. Ein neuer Server fängt
  also mit dem alten lokalen Fortschritt an, nicht mit dem des anderen Servers.
- **Beim Spieler** liegt in `user://kosmetik_server.json` nur der zuletzt gesehene Stand, für das
  Fenster im Hauptmenü. Die alte `user://kosmetik.json` wird nur noch gelesen und nie verändert,
  damit die Übernahme auch klappt, wenn man vorher woanders gespielt hat. Fehlt sie oder ist sie
  kaputt, fängt man von vorn an.
- Tests: `godot --headless --path . res://tools/spieler_test.tscn` und
  `tools/spieler_lauf.sh AUSGABEORDNER` (Server und Clients über das echte Netz).
