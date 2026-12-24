# Kosmetik: Hüte, Haare, Masken, Bärte, Kleidung, Schuhe, Autos und Flugzeuge

Alles, was man auf dem Kopf tragen kann, Kleidung am Rumpf (z. B. eine Schürze), Schuhe, die Autos fürs Kartrennen und die Flugzeuge fürs
Minispiel Flieger. Jedes Stück ist **eine einzige Datei**.

- [Ich habe eine Idee (ohne Programmieren)](#ich-habe-eine-idee-ohne-programmieren)
- [Für die KI, die es baut](#für-die-ki-die-es-baut)
- [Kleidung](#kleidung)
- [Schuhe](#schuhe)
- [Autos fürs Kartrennen](#autos-fürs-kartrennen)
- [Flugzeuge für Flieger](#flugzeuge-für-flieger)
- [Konto und Fortschritt](#konto-und-fortschritt)

---

## Ich habe eine Idee (ohne Programmieren)

Du musst nichts können. Kopiere die Vorlage, fülle sie aus und schick sie an Josh oder
Niklas. Eine KI baut daraus das Stück.

### Vorlage zum Kopieren

```text
Neue Kosmetik für Mongo Party (bitte nach docs/kosmetik.md bauen):

Name:
Platz: Haare/Hut, Gesicht, Bart, Kleidung, Schuhe, Auto oder Flugzeug
So sieht es aus (Form, Farben, 1 bis 3 Sätze):
Lustiger Spruch dazu:
Freischalten durch:
Seltenheit (gewöhnlich / selten / episch / legendär, oder leer lassen):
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

**Gut zu wissen:** Sachen am Kopf, Kleidung am Rumpf (Schürze, Weste, Shirt, Pullover, auch mit Ärmeln),
Schuhe, Autos und Flugzeuge, keine Hosen (die Beine bleiben frei). Grobe Formen und kräftige Farben
wirken am besten, denn man sieht die Figur meist klein und **von hinten**. Feine Muster gehen nicht,
kurze Schrift nur als grobe Klötzchen-Buchstaben (wie auf der GIG-Gastro-Schürze). Vorteile im Spiel gibt es dadurch nie.

---

## Für die KI, die es baut

Lege `assets/kosmetik/<kennung>.json` an. **Mehr ist nicht nötig**: Das Spiel findet die Datei
selbst, auch im exportierten Spiel. Kein Code, keine Liste, keine Textur, nichts herunterladen.

1. Ähnliches Stück als Vorlage ansehen (Hut: `zylinder.json`, Haare: `miku_twintails.json`,
   Brille: `nerdbrille.json`, Bart: `rauschebart.json`, Mütze mit Bommel: `wollmuetze_rot.json`).
   Ein Stück hat genau einen Weg zum Freischalten: entweder einen Erfolg oder den Battle Pass
   ([`docs/battle_pass.md`](battle_pass.md)), nie beides.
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
   mit `godot --path . -- --no-intro --open-wardrobe --unlock-all` ansehen. Wie es neben dem Namen, auf der Karte im
   Shop und an der ganzen Figur aussieht (ohne `--nur` alle Stücke auf einem Bogen, Abgeschnittenes rot umrandet):
   `godot --path . res://tools/kosmetik_schau.tscn -- --bilder ORDNER --ansicht gesicht,karte,figur --nur KENNUNG`

### Die Datei

```json
{
	"name": "Donut-Hut",
	"description": "Enthält Spuren von Niederlage.",
	"slot": "hair",
	"rarity": "common",
	"source": "earned",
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
| `slot` | `hair` (Haare/Hut), `face` (Gesicht), `beard` (Bart), `body` (Kleidung, [siehe unten](#kleidung)), `feet` (Schuhe, [siehe unten](#schuhe)), `kart` (Auto, [siehe unten](#autos-fürs-kartrennen)) oder `plane` (Flugzeug, [siehe unten](#flugzeuge-für-flieger)). Je Platz trägt man ein Stück. |
| `rarity` | Seltenheitsgrad (Pflicht): `common`, `rare`, `epic` oder `legendary`, [siehe unten](#seltenheitsgrade) |
| `source` | Quelle (Pflicht): `start`, `pass`, `shop` oder `earned`, [siehe unten](#quellen) |
| `unlock` | Bedingung, siehe unten |
| `with_crown` | `true`: bleibt auf dem Siegerthron unter der Krone sichtbar (nur für Haare) |
| `full_head` | `true`: Maske über den ganzen Kopf (nur für `face`). Haare, Hüte und Bärte sind darunter nicht zu sehen. |
| `parts` | feste Bauteile |
| (eigenes Emote) | kein Feld hier: Ein Emote kann zu einem Stück gehören und liegt dann beim Tragen auf Platz 1, z. B. zu `beethoven.json` das Klavier ([`docs/emotes.md`](emotes.md#emote-zu-einem-kosmetikstück)) |
| `sleeves` | nur Kleidung: Ärmel, Bauteile am rechten Arm ([siehe unten](#kleidung)), links gespiegelt |
| `groups` | bewegliche Gruppen: `{"pivot": [x,y,z], "swing": 1.0, "hang": 1.0, "mirror": true, "parts": [...]}` |

Gruppen: `pivot` ist der Drehpunkt (Ansatz am Kopf). `swing` wippt (0.5 wenig, 1 normal, negativ
für Stehendes wie Ohren), `spin` dreht um die Hochachse (Grad je Sekunde). `mirror` baut die Gruppe
links noch einmal. Teile in Gruppen stehen ganz normal in Kopf-Koordinaten.

**Hängendes** (`hang`, 0 bis 1, nur bei `hair`, `face` und `beard`, nicht zusammen mit `spin`): Lange Haare, Bärte und Bänder
bekommen `"hang": 1.0`, dann hängen sie bei geneigtem Kopf nach unten (Kopfstand, Salto, Wurm, Umfallen, Kriechen) statt starr am
Kopf zu kleben. Bis 25 Grad Kopfneigung ändert das nichts, ab 60 Grad wirkt es ganz. Die Gruppe weicht Kopf und Rumpf nach außen
aus (von `pivot` aus gesehen: Zöpfe zur Seite, Haare am Hinterkopf nach hinten, Bärte nach vorn) und legt sich auf den Boden. Der Drehpunkt gehört
deshalb an den Ansatz außen am Kopf, nicht in die Mitte. Alles Kurze und Steife (Ohren, Bommeln, Federn) bleibt ohne `hang`.
Prüfen: `godot --headless --path . res://tools/haare_test.tscn`, neue Stücke dort in `PIECES` eintragen.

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
| `{"type": "pass", "count": 12}` | nur über den Battle Pass: Stufe 12 (die Stufe muss in `REWARDS` von `core/battle_pass/battle_pass.gd` genau dieses Stück vergeben, prüft `tools/battle_pass_test.gd`) |
| `{"type": "tung_hits", "count": 25}` | als Jäger im Schläger-Minispiel insgesamt so viele Spieler getroffen (Zähler `tung_hits`, siehe `PlayerProfiles.server_count`) |

Runden allein zählen nicht, es müssen mindestens zwei Spieler gewertet werden.

### Quellen

Jedes Stück hat **genau eine** Quelle (`source`). Dasselbe gilt für Emotes ([`docs/emotes.md`](emotes.md),
„Freischalten und Emote-Rad belegen“; gemeinsamer Code in `core/unlockable.gd`). Was im Shop vorkommen kann, kommt nie in den Battle
Pass und umgekehrt; was man sich verdienen muss, gibt es in keinem von beiden.

| `source` | Bedeutung | `unlock` dazu |
|---|---|---|
| `start` | Grundausstattung, hat jeder | `start` |
| `pass` | kann im Battle Pass vorkommen | `pass` mit der Stufe |
| `shop` | nur im Shop gegen Mongo-Münzen | `{"type": "shop"}`, dazu Pflichtfeld `price` (Richtwert: gewöhnlich 150, selten 300, episch 600, legendär 1200) |
| `earned` | nur durch Minispiele oder Erfolge | jede andere Bedingung |

Ohne Vorgabe: passt es zu einem Minispiel oder ist es eine Auszeichnung, dann `earned`, sonst `shop`.
Widersprüche melden `kosmetik_pruefen.py` und das Spiel selbst.

### Seltenheitsgrade

Jedes Stück hat einen Grad (`rarity`). Er ist nur Anzeige (Kosmetik-Fenster, Battle Pass, Meldung)
und richtet sich danach, wie schwer man an das Stück kommt. Namen und Farben: `RARITIES` in
`core/unlockable.gd`. Im Spind haben die Karten Rahmen und Schildchen in der Farbe ihres Grads, und
jede Liste (auch die Emotes) ist danach sortiert: Seltenstes oben, in einem Grad nach Name
(`Unlockable.rarer_first`, geprüft in `tools/spind_lobby_test.gd`). Die Reiter
passen sich dem Platz selbst an (`_fit_tabs` in `ui/wardrobe.gd`: erst schmalere Figur, dann schmalere
Ränder, dann mehrere Reihen); derselbe Test prüft das mit dem Aussehen des Spiels in allen Bildformaten.

| `rarity` | Name | Richtwert |
|---|---|---|
| `common` | Gewöhnlich | von Anfang an, ein einzelner Sieg, wenige Runden |
| `rare` | Selten | etwa 10 bis 15 Runden, 5 bis 8 Siege oder ein aufwendigeres Stück |
| `epic` | Episch | ab 20 Runden, Siegesserien, Partiesiege, die meisten besonderen Autos |
| `legendary` | Legendär | nur eine Handvoll: das Schwerste und Auffälligste |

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

### Kleidung

Kleidung ist eine Datei mit `"slot": "body"` und hängt am **Rumpf** der Figur, bewegt sich also mit ihm
(auch bei Emotes) und ist unsichtbar, wo der Rumpf es ist. Beispiel: `gig_schuerze.json` (Schürze mit
Bändern über die Schultern, Schleife hinten und Schrift vorn) und `shirt_max_schwein.json` (T-Shirt mit
Rundkragen, Aufdruck „MAX =“ und Schweinchengesicht vorn und hinten; Idee von bscjannis aus dem Discord).
Anzüge (`anzug_*.json`) teilen sich einen Schnitt (Hemd, Krawatte, Revers, Taschen, Knöpfe, Einstecktuch,
Rückennaht); Muster wie Nadelstreifen oder Karo sind flache Streifen knapp vor der Rumpffläche
(z ±0.2158), die vor Hemd und Revers in der Liste stehen und von ihnen verdeckt werden.

- **Koordinaten:** Meter ab der **Rumpfmitte**. Vorn ist -Z, oben +Y, rechts (aus Sicht der Figur) +X.
  Der Rumpf ist ein Quader x ±0.31, y ±0.35, z ±0.2; die Hüfte (Ansatz der Beine) liegt bei y -0.35,
  die Kopfunterseite bei y 0.37. Etwas vorn auf dem Rumpf liegt also bei z ≈ -0.21.
- Erlaubt: x ±0.32 (dahinter schwingen die Arme), y -0.5 bis 0.45, z ±0.4. Unter die Hüfte höchstens
  gut 10 cm, sonst stecken laufende oder sitzende Beine darin.
- **Schrift** gibt es nicht als eigene Form: Buchstaben aus flachen `box`-Teilen (Pixelschrift, je
  Buchstabe 5 × 7 Kästchen, gleiche Kästchen zu Balken zusammengefasst, `"outline": false`), knapp vor
  der Fläche. Die Figur schaut nach -Z: Für den Betrachter läuft die Schrift von **+X nach -X**.
  Gut lesbar ab etwa 1,6 cm je Kästchen.
- **Ärmel** (`sleeves`, optional): Bauteile am **rechten Arm**, das Spiel spiegelt sie für den linken. Sie
  hängen am Arm und schwingen mit. Ursprung ist das **Schultergelenk**; der Arm ist ein Quader x ±0.09,
  y 0.03 bis -0.57, z ±0.09 (außen ist +X), die Hand ist das untere Ende. Erlaubt: x und z ±0.14,
  y -0.6 bis 0.07. Kurzer Ärmel: `{"shape": "box", "pos": [0, -0.065, 0], "size": [0.19, 0.2, 0.2]}`.
  Innen nicht breiter als ±0.1, sonst steckt der Ärmel beim Schwingen im Rumpf.
- **Oberteile** (`tshirt_*`, `muskelshirt_*`, `pullover_*`): drei Schnitte in vielen Farben. T-Shirt mit
  Rundkragen und kurzen Ärmeln, Muskelshirt ohne Ärmel in Feinripp mit rundem Ausschnitt, geschwungenen
  Armlöchern und farbiger Einfassung (Formen `comb` und `tube`; Schultern und Hals bleiben in Spielerfarbe), Pullover mit dickem Kragen, Strickstreifen, Bündchen und langen Ärmeln
  mit Bündchen. Bezug nach Farbe, für alle drei gleich: **einfache Farben** (Weiß, Schwarz, Grau, Rot,
  Blau, Dunkelblau, Grün) durch allgemeine Erfolge (gewöhnlich, keine Minispiel-Siege), **mittlere Farben**
  im Battle Pass (selten), **auffällige** (Neon, Gold, Regenbogen, Polarlicht) nur im Shop (selten oder
  episch). Gemusterte Oberteile bestehen aus waagerechten Streifen statt eines Rumpf-Quaders. Neue
  Farbe: eine Datei des gleichen Schnitts kopieren, Farben tauschen (Kanten etwa 80 % so hell);
  `tools/kosmetik_test.gd` prüft Quellen, Ärmel und doppelte Farben.
- `tools/kosmetik_pruefen.py --bild /tmp/a.png KENNUNG` zeigt die ganze Figur mit dem Stück (samt Ärmeln);
  `--zusammen KENNUNG zylinder` mit Hut.

### Schuhe

Ein Paar Schuhe ist eine Datei mit `"slot": "feet"`. Man baut **nur den rechten Schuh**, den linken
spiegelt das Spiel. Die Schuhe hängen an den Beinen und schwingen beim Laufen mit. Beispiele:
`weisse_sneaker.json` (flach), `gummistiefel.json` (hoch), `high_heels.json` (Absatz).

- **Koordinaten:** Meter ab dem **Boden unter dem rechten Bein**. Vorn ist -Z, oben +Y, außen +X.
  Das Bein ist ein Quader x ±0.12, z ±0.13, 0,65 m hoch. Ein Schuh umschließt es also etwas
  größer (z. B. x ±0.135, z ±0.15) und reicht vorn bis z ≈ -0.25.
- Erlaubt: x -0.15 bis 0.3 (innen nicht weiter, sonst stoßen die Schuhe aneinander), y -0.01 bis 0.7,
  z -0.42 bis 0.35. Ein Teil muss den Boden berühren (y < 0.03).
- Oben auf dem Schuh sieht man nur, was **vor dem Bein** liegt (z < -0.13): Schnürsenkel, Löcher
  und Zehen gehören dorthin.
- **`lift`** (nur Schuhe, 0 bis 0.15): Absatzhöhe. Die Beine werden so viel kürzer, die Figur
  bleibt gleich groß. Das Bein endet dann bei y = `lift`; darunter muss der Schuh etwas haben.
- `tools/kosmetik_pruefen.py --bild /tmp/a.png KENNUNG` zeigt beide Beine; mit `--zusammen` und
  Kopfsachen die ganze Figur.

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
	"rarity": "common",
	"source": "earned",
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
- **`exhaust`** (optional): Abgase, z. B. `{"pos": [[0.3, 1.0, 1.5]], "strength": 3, "color": "#2b2a2a"}`.
  `pos`: 1 bis 4 Auspufföffnungen (Koordinaten wie oben), `strength` 0.5 bis 3 (Menge und Größe der
  Wolken), `color` die Rauchfarbe. Der Rauch steigt auf und bleibt als Fahne hinter dem Auto; beim
  Boost qualmt es schneller, der eigene Rauch ist dünner. Das Prüfbild zeigt ihn nicht, nur das Spiel
  (`minigames/kartrennen/kart.gd`, `_build_exhaust`). Beispiel: `auto_tiger.json`.
- `groups` gehen auch (z. B. eine wippende Flosse), dieselben Formen und Bedingungen wie oben. Beine, die beim Fahren
  abwechselnd vor und zurück schwingen (positives und negatives `swing` je Bein), zeigt `auto_pferd.json`.
- Keine Nachbauten aus anderen Spielen. Echte Automodelle nur auf ausdrücklichen Wunsch des Nutzers (privates Spiel), z. B. `auto_porsche_gt3rs`.

### Flugzeuge für Flieger

Ein Flugzeug ist eine Datei mit `"slot": "plane"`, Kennung `flieger_<name>`. Ohne Flugzeug fliegt man den
Standard-Doppeldecker. Es ist **nur Optik**: Trefferzonen (Motor, Pilot, Rumpf, Flügel, Leitwerk),
Flugverhalten, Zusammenstöße und MGs sind für alle gleich, egal wie groß das Modell aussieht.

1. `assets/kosmetik/flieger_<name>.json` anlegen, am besten `flieger_dreidecker.json` (Doppel-/Dreidecker)
   oder `flieger_rennflieger.json` (Eindecker) kopieren.
2. `tools/kosmetik_pruefen.py --bild /tmp/a.png flieger_<name>` zeigt es mit Pilot, MGs und Propellerkreis;
   `--kamera` den Blick aus dem Cockpit (Ego-Sicht im Spiel), `--zusammen flieger_<name> zylinder` mit Hut.
3. Mit Godot: `godot --headless --path . res://tools/flieger_kosmetik_test.tscn` und
   `tools/flieger_abgleich_lauf.sh AUSGABEORDNER` (Server und zwei Clients); ansehen mit
   `godot --path . -- --no-intro --open-wardrobe --unlock-all`.

```json
{
	"name": "Dreidecker",
	"description": "Drei Flügel übereinander.",
	"slot": "plane",
	"rarity": "common",
	"source": "earned",
	"unlock": {"type": "win_minigame", "minigame": "flieger", "count": 2},
	"propeller": {"pos": [0, 0, -2.66], "size": 2.7},
	"parts": [
		{"shape": "box", "color": "spieler", "pos": [0, 0, -0.9], "size": [0.9, 0.95, 2.4]},
		{"shape": "box", "color": "spieler_hell", "pos": [0, 1.6, -1.45], "size": [6.8, 0.09, 1.0]}
	]
}
```

- **Koordinaten:** Meter ab der **Rumpfmitte**, wie in `minigames/flieger/biplane.gd`. Vorn ist -Z, oben +Y.
  Erlaubt: x ±4.6, y -1.7 bis 2.2, z -3.2 bis 3.65. Zum Vergleich der Standard-Doppeldecker: Rumpf
  0,95 m breit von z -1.85 bis 3.25, Flügel 8 m (unten, y -0.45) und 8,6 m (oben, y 1.65), Leitwerk bei
  z 3, Räder bis y -1.43. Ähnlich groß bauen, dann passen die Treffer zum Bild.
  Einzige Ausnahme ist der **Zwölfdecker** (`flieger_zwoelfdecker`, ein Gag): Er darf bis y 8.2 hoch, seine
  oberen Decks liegen gewollt außerhalb der Trefferzonen (`TALL_PLANES` in `tools/kosmetik_pruefen.py` und
  `tools/flieger_kosmetik_test.gd`; dort zählt Sichtbares über y 2.2 nicht als „neben den Trefferzonen“).
  Trefferform, Flugverhalten und alles unter y 2.2 prüfen die Tests wie bei jedem Flugzeug.
- **Kein Vorteil durch das Modell:** `tools/flieger_kosmetik_test.tscn` prüft für jedes Flugzeug, dass die
  Trefferform dieselbe ist wie beim Standard-Doppeldecker, dass es von außen (vorn, hinten, Seite, oben,
  unten, schräg) mindestens 45 % so viel sichtbare Fläche hat und höchstens 45 % davon neben den
  Trefferzonen liegt, und dass es aus dem Cockpit mindestens 75 % so viel vom Blickfeld verdeckt (ganz, obere
  Hälfte und Mitte; der Doppeldecker verdeckt oben rund 41 %). Flache oder durchsichtige Modelle (z. B. nur
  ein Blatt Papier) fallen da durch: Rumpf, Flügel oben und unten und Leitwerk ungefähr dort bauen, wo die
  Trefferzonen sind. Ein Eindecker braucht über dem Kopf einen Kanzelrahmen (Bügel und Holme als `tube`, siehe
  Rennflieger und Düsenflieger, beide oben rund 38 %). Messwerte aller Flugzeuge:
  `FLIEGER_MESSWERTE=1 godot --headless --path . res://tools/flieger_kosmetik_test.tscn`.
- **Das Spiel baut selbst:** den Piloten (sitzt bei z 0.35, Kopf bei y 0.75), zwei MGs auf dem Rumpf
  (x ±0.18, y 0.53, z -0.5 bis -1.6), die Propellerscheibe, Rauch, Trefferzonen und in der Ego-Sicht das
  Instrumentenbrett (z -0.22).
- **Frei bleiben muss** (`kosmetik_pruefen.py` meldet „kein Platz für“): Pilot (x ±0.24, y 0.52 bis
  1.25, z 0.1 bis 0.6), Sicht nach vorn (x ±0.2, y 0.7 bis 1.45, z bis 0.1), MGs (x ±0.26, y 0.5 bis 0.64,
  z -1.6 bis -0.5) und Instrumente (x ±0.27, y 0.5 bis 0.86, z -0.26 bis 0.1). Der Rumpf endet oben
  also bei y ≈ 0.48, das Cockpit bleibt offen; Flügel, Streben und Kanzelrahmen über dem Kopf gehen (wie beim
  Doppeldecker bzw. Rennflieger).
- **`propeller`** (optional): `pos` (Mitte der Scheibe, x und y ±0.6, z -3.1 bis -2.1, Vorgabe
  `[0, 0, -2.66]`) und `size` (Durchmesser 1.4 bis 3.2, Vorgabe 2.7). Die Nase des Modells endet
  knapp hinter der Scheibe.
- **Spielerfarbe:** wie bei den Autos `"spieler"`, `"spieler_hell"`, `"spieler_dunkel"`. Im Teamspiel ist das
  die Teamfarbe (Rot/Blau), also soll jedes Flugzeug viel davon haben.
- Keine Nachbauten bestimmter Flugzeuge aus anderen Spielen oder echter Typen mit Hoheitszeichen.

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
| `coil` | `radius`, `tip_radius`, `length`, `turns` (1.5 bis 8); `band` (0.1 bis 1: wie viel jede Windung vom Abstand zur nächsten füllt, der Rest ist Lücke), `thickness`, `sides` (Ecken je Windung), `color2` = Farbe der Innenseite. Offene Locke aus einem breiten Band um eine leere Mitte, hängt nach unten; beginnt bei +X, die Kante mit `rot` [0, 180, 0] zum Kopf drehen |
| `comb` | `lines` (2 bis 12 Führungslinien mit gleich vielen Punkten, jede vom Scheitel oder Haaransatz zum Haarhalter; rechts hinten der Reihe nach vom Oberkopf über den Nacken zur Seite, sonst zeigt die Fläche nach innen), `strands` (1 bis 12 Strähnen), `ridge` (Höhe der Strähnen in m), `color2` = Farbe der Rillen. Glatt zum Zopf gekämmtes Haar als eine Fläche, z. B. der Hinterkopf von `miku_twintails.json` |
| `brim` | `radius` (innen, an der Krone), `outer` (Außenrand); `folds` (0 bis 6: so viele Seiten sind hochgeschlagen, die erste bei +X), `lift` (Höhe dort), `pull` (zieht den Rand dort nach innen, also steiler), `dip` (senkt den Rand dazwischen), `thickness`, `color2` = Farbe der Borte am Rand. Geschwungene Hutkrempe, z. B. `cowboyhut.json` (Seiten hoch) und `piratenhut.json` (mit `rot` [0, 90, 0] vorn und hinten hoch) |

### Wie es im Spiel funktioniert

| Was | Wo |
|---|---|
| Dateien lesen, Werte aus dem Netz prüfen | `core/cosmetics/cosmetic_registry.gd`, `cosmetic.gd` |
| Modell bauen | `core/cosmetics/cosmetic_mesh.gd` (gleiche Formen in `tools/kosmetik_pruefen.py`: **immer beide ändern**) |
| Wippen, Drehen und Hängen | `core/cosmetics/cosmetic_motion.gd` |
| Erfolge zählen, freischalten, alten Stand prüfen | `cosmetic_stats.gd` (reine Daten) |
| Auf dem Server führen, ans Konto melden | `core/player_profiles.gd` (Autoload), `core/account/account_reporter.gd`; gespeichert im Konto-Dienst |
| Beim Spieler anzeigen | `cosmetic_progress.gd` (Autoload) |
| Konto, Anmeldung, Join-Ticket | `core/account/account_client.gd` (Autoload `Account`), `NetworkManager` |
| Autos im Kartrennen (Räder, Sitz, Standard-Kart) | `minigames/kartrennen/kart.gd` |
| Flugzeuge im Flieger (Propeller, MGs, Pilot, Standard-Doppeldecker) | `minigames/flieger/biplane.gd` |
| Auf die Figur setzen (Kleidung: `_put_on_clothes()`, unter `Model/Torso`, Ärmel unter `Model/ArmL/Mesh` und `ArmR/Mesh`) | `Character.set_cosmetics()`, in Minispielen automatisch über `setup_for_player()` |
| Netzwerk | `NetworkManager`, Abschnitt „Kosmetik“ |
| Spind, Shop, Vorschaubilder, Meldung | `ui/wardrobe.gd`, `ui/shop_panel.gd`, `ui/cosmetic_thumbs.gd`, `ui/unlock_toast.gd` |

- Übertragen werden nur Kennungen. Server und Clients übergehen Unbekanntes; ein unbekanntes Auto
  wird zum Standard-Kart, ein unbekanntes Flugzeug zum Standard-Doppeldecker.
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

## Konto und Fortschritt

Jeder Spieler hat ein **Konto** (16-stellige Kontonummer und Passwort, beim ersten Start anlegen).
Erfolge, Freischaltungen (Kosmetik und Emotes), Battle Pass, Münzen, was man trägt und die Belegung des
Emote-Rads liegen zentral im **Konto-Dienst**
(`https://konten.halluzinator.de`, Code in `account_service/`, Plan: [`plan-konten.md`](plan-konten.md)).
Auf jedem Rechner einfach anmelden, alles ist da. Kein Schlüssel, keine Datei zum Mitnehmen.

- **Zählen:** Nur offizielle Server melden Runden ans Konto (`core/account/account_reporter.gd`,
  `/v1/server/results`). Auf eigenen Servern und beim Hosten trägt man seine Sachen, sammelt aber nichts.
- **Beitreten:** Der Client holt beim Dienst ein Join-Ticket (60 s), der Spielserver löst es ein und
  bekommt so Kontonummer, Name und Kosmetik. Ein Konto spielt immer nur in einem Fenster.
- **Shop:** Stücke mit `{"type": "shop"}` und `price` gibt es nur gegen Mongo-Münzen; das Angebot
  wechselt täglich um 0 Uhr (6 Stücke, die 2 seltensten groß; `account_service/.../rotation.py`).
- **Testbots** (`--bot`) sind Gäste ohne Konto; ein Server lässt sie nur mit `--allow-bots` herein.
  Testläufe mit Konten: `KONTEN=1 tools/test_run.sh …` (eigener Testdienst, `tools/konten_dev.sh`).

### Für den Admin

Auf dem Server mit dem Dienst (`~/mongo-konten/app/account_service/.venv/bin/mongo-konten`, ohne
Angaben zeigt es alle Befehle):

```bash
mongo-konten liste [SUCHE]                    # Konten finden
mongo-konten passwort-reset NUMMER            # Passwort vergessen
mongo-konten fortschritt NUMMER               # Pass, Zähler, Freigeschaltetes
mongo-konten freischalten NUMMER zylinder afro
mongo-konten muenzen NUMMER +500
```

Gelöschte Konten bleiben als leerer Eintrag stehen, damit eine Nummer nie neu vergeben wird.
