# Kosmetik: Hüte, Haare, Masken, Bärte und Autos

Alles, was man auf dem Kopf tragen kann, und die Autos fürs Kartrennen. Jedes Stück ist **eine einzige Datei**.

- [Ich habe eine Idee (ohne Programmieren)](#ich-habe-eine-idee-ohne-programmieren)
- [Für die KI, die es baut](#für-die-ki-die-es-baut)
- [Autos fürs Kartrennen](#autos-fürs-kartrennen)

---

## Ich habe eine Idee (ohne Programmieren)

Du musst nichts können. Kopiere die Vorlage, fülle sie aus und schick sie an Josh oder
Niklas. Eine KI baut daraus das Stück.

### Vorlage zum Kopieren

```text
Neue Kosmetik für Mongo Party (bitte nach docs/kosmetik.md bauen):

Name:
Platz: Haare/Hut, Gesicht, Bart oder Auto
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

**Gut zu wissen:** Nur Sachen am Kopf und Autos, keine ganze Kleidung. Grobe Formen und kräftige Farben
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
| `slot` | `hair` (Haare/Hut), `face` (Gesicht), `beard` (Bart) oder `kart` (Auto, [siehe unten](#autos-fürs-kartrennen)). Je Platz trägt man ein Stück. |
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

### Autos fürs Kartrennen

Ein Auto ist eine Datei wie jede andere, mit `"slot": "kart"`. Man trägt es zusätzlich zu den
Kopfsachen; ohne Auto fährt man das Standard-Kart. Es ist **nur Optik**: Fahrverhalten, Kollision
und Kamera sind für alle gleich.

1. `assets/kosmetik/auto_<name>.json` anlegen, am besten `auto_traktor.json` oder `auto_rakete.json` kopieren.
2. `tools/kosmetik_pruefen.py --bild /tmp/a.png auto_<name>` zeigt es mit Rädern, Fahrer, Sitz und
   Lenkrad; `--kamera` aus der Sicht im Rennen, `--zusammen auto_<name> zylinder` mit Hut.
3. Mit Godot: `godot --headless --path . res://tools/kart_test.tscn`; ansehen mit
   `godot --path . -- --no-intro --open-wardrobe --unlock-all`.

```json
{
	"name": "Seifenkistchen",
	"description": "Bergab unschlagbar.",
	"slot": "kart",
	"unlock": {"type": "rounds", "count": 5},
	"wheels": {"front_radius": 0.28, "rear_radius": 0.34, "width": 0.28, "rim": "#f2c230"},
	"parts": [
		{"shape": "box", "color": "spieler", "pos": [0, 0.32, 0], "size": [0.9, 0.16, 2.8]},
		{"shape": "box", "color": "#b98f2e", "pos": [0.5, 0.55, 0.1], "size": [0.1, 0.34, 1.5], "mirror": true},
		{"shape": "box", "color": "#b98f2e", "pos": [0, 0.6, -1.05], "size": [0.9, 0.4, 0.8], "taper": 0.8}
	]
}
```

- **Koordinaten:** Meter ab der **Wagenmitte am Boden**. Vorn ist -Z, oben +Y. Erlaubt: x ±1.02,
  y 0.05 bis 1.8, z -1.75 bis 1.7. Was hinter dem Fahrer höher als 1.3 ist, verdeckt ihn von hinten.
- **Das Spiel baut selbst:** vier Räder (x ±0.78, z -0.85 und 0.8), Lenkrad (y 0.78, z -0.35), Sitz mit
  Lehne (x ±0.35, y 0.44 bis 0.8, z 0.15 bis 0.86), den Fahrer, Driftfunken und die Boost-Flamme
  (ab y 0.55, z 1.6). Der Aufbau bleibt zwischen den Rädern, vorn und hinten also bei x ±0.6.
- **Platz für den Fahrer:** x ±0.37, y 0.67 bis 1.5, z 0.1 bis 0.62 und rund ums Lenkrad bleibt frei.
  `kosmetik_pruefen.py` meldet „kein Platz für“. Die Autos sind also immer oben offen.
- **Spielerfarbe:** Statt `"#rrggbb"` geht bei Autos auch `"spieler"`, `"spieler_hell"` und
  `"spieler_dunkel"`. Jedes Auto soll etwas davon haben.
- **`wheels`** (alles optional): `front_radius` und `rear_radius` (0.2 bis 0.6), `width` (0.15 bis 0.44),
  `tire` und `rim` (Farben von Reifen und Felge). Große Räder stehen höher, der Aufbau bleibt.
- `groups` gehen auch (z. B. eine wippende Flosse), dieselben Formen und Bedingungen wie oben.
- Keine echten Marken und keine Nachbauten aus anderen Spielen.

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
| Erfolge zählen und speichern | `cosmetic_stats.gd` (reine Daten), `cosmetic_progress.gd` (Autoload) |
| Autos im Kartrennen (Räder, Sitz, Standard-Kart) | `minigames/kartrennen/kart.gd` |
| Auf die Figur setzen | `Character.set_cosmetics()`, in Minispielen automatisch über `setup_for_player()` |
| Netzwerk | `NetworkManager`, Abschnitt „Kosmetik“ |
| Auswahlfenster, Vorschaubilder, Meldung | `ui/wardrobe.gd`, `ui/cosmetic_thumbs.gd`, `ui/unlock_toast.gd` |

- Übertragen werden nur Kennungen. Server und Clients übergehen Unbekanntes; ein unbekanntes Auto
  wird zum Standard-Kart.
- Der Fortschritt liegt lokal in `user://kosmetik.json` und übersteht Updates. Der Server prüft
  nicht, ob jemand sein Stück wirklich freigespielt hat (nur Optik, unter Freunden).
- Das Auswahlfenster nimmt neue Dateien von selbst auf: Karte, Zähler und Vorschaubild (auch das
  graue für Gesperrtes) entstehen aus der Datei. Gesperrtes lässt sich nur anprobieren.
- Umziehen geht im Hauptmenü und in der Lobby, nicht während einer Partie.
- Materialien: bewusst `StandardMaterial3D` wie die Figur selbst. Der Oberflächen-Shader hängt an
  Weltkoordinaten (das Muster würde beim Laufen wandern), und Geister im Jump and Run brauchen
  ein Standardmaterial. Alle Varianten sind in `core/shader_warmup.gd` schon enthalten.
- Neue **Bedingungsart**: `UNLOCK_TEXTS` in `cosmetic.gd`, Zählen in `cosmetic_stats.gd`,
  `COUNT_TYPES` in `tools/kosmetik_pruefen.py` und die Tabelle oben ergänzen.
