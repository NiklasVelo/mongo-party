# Klavier-Hero: eigene Stücke hinzufügen

Jedes Stück ist **ein Ordner** in `assets/klavier/`. Programmieren muss man nicht, das Spiel findet
neue Ordner von selbst. Ein kaputter Ordner wird übergangen, das Spiel läuft trotzdem.

```
assets/klavier/mein_lied/       Name: nur a-z, 0-9 und _
    noten.json                  was man spielen muss
    musik.ogg                   was man hört (OGG Vorbis, MP3 oder WAV)
```

## Weg 1: aus einer MIDI-Datei (am einfachsten)

Wer am Rechner komponiert, speichert das Stück als MIDI **und** als MP3, OGG oder WAV ab (beides ab
demselben Anfang). Dann im Projektordner:

```bash
python3 tools/klavier_aus_midi.py lied.mid mein_lied --musik lied.mp3 \
    --titel "Mein Lied" --komponist "Josh" --lizenz "eigene Komposition" --quelle "von Josh komponiert"
```

Das Werkzeug verteilt die Melodie auf die vier Tasten (hoher Ton = rechts) und legt den Ordner an.

- Die Notendichte kommt **immer aus dem Stück selbst**: Man tippt jeden Melodieton im Rhythmus des Originals. Nur was
  schneller als `--mindestabstand` (Standard 0,16 s) kommt, ist teilweise nur zu hören.
- Die Schwierigkeit (leicht, mittel, schwer) wird danach aus der fertigen Karte berechnet (Anschläge pro Sekunde in den
  dichtesten 20 Sekunden, `level_of` in `klavier_karte.py`). Sie ist nur eine Info für die Spieler und bestimmt nichts.
- Lange Töne werden gehaltene Noten, Akkorde Griffe mit zwei oder drei Tasten.
- Nimmt es die falsche Stimme? `--liste` zeigt die Spuren, `--spur 2` nimmt nur Spur 2.
- Keine Aufnahme? `--ton` statt `--musik` erzeugt einen Klavierton aus der MIDI-Datei (braucht ffmpeg).
- Die Noten kommen gleichmäßig zu früh oder zu spät? In der `noten.json` den `versatz` ändern. Bei MP3-Dateien
  kommt der Ton oft etwa 0,05 s zu spät, dann hilft `"versatz": -0.05`.

## Weg 2: von Hand

Tondatei in den Ordner legen und diese Vorlage als `noten.json` speichern:

```json
{
	"titel": "Mein Lied",
	"komponist": "Josh",
	"lizenz": "eigene Komposition",
	"quelle": "von Josh komponiert",
	"schwierigkeit": "leicht",
	"musik": "musik.ogg",
	"versatz": 0.0,
	"bpm": 120,
	"noten": [
		[0, 1], [1, 2], [2, 3], [3, 4],
		[4, 4], [5, 4], [6, 2], [6.5, 3],
		[7, 1, 0.8], [8, 1], [8, 3]
	]
}
```

| Feld | Bedeutung |
|---|---|
| `noten` | `[Zeit, Taste]` oder für gehaltene Noten `[Zeit, Taste, Haltedauer]`, Taste 1 (links, D) bis 4 (rechts, K). Zwei Noten zur selben Zeit = zwei Tasten zugleich |
| `bpm` | Tempo. Die Zeiten sind dann **Schläge** (0.5 = halber Schlag). Ohne `bpm` sind es **Sekunden** |
| `versatz` | So viele Sekunden nach der Notenzeit 0 beginnt die Aufnahme. Liegt der erste Schlag bei 0,4 s in der Aufnahme: `-0.4` |
| `schwierigkeit` | `leicht`, `mittel` oder `schwer` (nur Anzeige) |
| `musik` | Name der Tondatei |
| `melodie` | freiwillig: zweite Tondatei, gleich lang, nur mit der Melodie. Sie verstummt, solange man nicht trifft; in `musik` steckt dann nur die Begleitung |
| `komponist`, `lizenz`, `quelle` | damit klar ist, dass wir das Stück benutzen dürfen |

Grenzen: 10 bis 2000 Noten, höchstens 185 Sekunden, auf derselben Taste
mindestens 0,1 s Abstand (nach gehaltenen Noten ab deren Ende). Haltedauer mindestens 0,3 s.

## Weg 3: aus einer Partitur (genau die Noten des Originals)

Für bekannte Stücke am besten: eine **gemeinfreie Notendatei** nehmen (Mutopia Project: LilyPond und
MIDI; Craig Sapps Beethoven-Sonaten im Humdrum-Format auf GitHub; MusicXML) und die gewünschten Takte umsetzen:

```bash
python3 -m venv /tmp/m21 && /tmp/m21/bin/pip install music21     # nur zum Erzeugen
cd tools && /tmp/m21/bin/python klavier_aus_partitur.py sonate.krn mein_stueck \
    --takte 1-24 --takt-viertel 6 --tempo 165 --halt 4:1:1.0 \
    --titel "..." --komponist "..." --quelle-text "Ausgabe, Notensatz, Lizenz"
```

Takte mit Wiederholungen, Auftakt oder 1./2. Klammer: erst `--liste` (Index je Takt), dann
`--folge 0-8,0-8,9-52` in Spielreihenfolge; `0-15/1` nimmt für den Abschnitt die 1. Klammer
(MEI-Dateien, z. B. vom TROMPA-Projekt). Die Zeit kommt dann aus der echten Länge jedes Takts.
Bei CC-BY-Noten die Urheber in `--quelle-text`/`--lizenz` und in der Tabelle oben nennen.

Melodie ist die oberste Stimme der ersten Spur (meist die rechte Hand), der Rest wird Begleitung; der
Klavierton wird berechnet. `--halt` setzt Fermaten. Die Zeit kommt aus
Taktnummern, Verschiebungen in MIDI-Dateien aus Notensatz schaden also nicht.

## Weg 4: Spielkarte neu setzen, Ton bleibt (alle mitgelieferten Stücke)

Bei allen mitgelieferten Stücken tippt man die **ganze Melodie**. Ihre `noten.json` kommt nicht direkt von
`klavier_aus_partitur.py` oder `klavier_stuecke.py`, sondern von `tools/klavier_karten_neu.py`:

```bash
python3 tools/klavier_karten_neu.py [ID ...]     # schreibt nur noten.json, Ton und Zeiten bleiben
```

- Man tippt jeden Melodieton im Rhythmus der Partitur, von Anfang an. Schneller als `gap` (sonst 0,16 s) muss
  niemand tippen: Dann bleiben die Töne auf den schwereren Zählzeiten (`accents`), der Rest ist zu hören. Schwere
  Stücke gehen bis 0,09 bis 0,13 s. `gap`, `accents` und `hold` (ab wann ein Ton zu halten ist) stehen
  je Stück in `PIECES`.
- In `tools/klavier_melodien/<id>.json` steht je Note `[Sekunde, Beat, Tonhöhe, Dauer, Tasten]`. `Tasten` = 1 bis 3:
  Akkorde und Orchesterschläge bekommen 2, die fettesten 3; 0 = nur zu hören. Von Hand änderbar.
- Dort stehen auch Stellen der linken Hand oder der Begleitung, die zur Melodie gehören oder ihre Pausen und langen
  Töne füllen. Alle Töne kommen aus der Partitur und sind in der Aufnahme zu hören:
  - Appassionata, 1. Satz: Klopfmotiv (Takt 10, 12, 13), Nachschläge zwischen den Akkorden (Takt 17, 20, 22),
    durchlaufende Achtel (Takt 24 bis 35). Griffe nach der Zahl der Töne, die beide Hände zusammen anschlagen
  - Bagatelle h-Moll: Thema in der linken Hand (Takt 40/41); G-Dur: Gegenstimme (Takt 9 bis 12, 35 bis 38), Wiegebass (17 bis 30)
  - 5. Sinfonie: Hornruf und Antworten im Bass; 9. Sinfonie: Puls des Tremolos, Marschruf der Pauken und Trompeten (Takt 27, 29)
- Nur zu hören sind u. a.: 5. Sinfonie in den Achtelketten das erste Achtel des Motivs (es bleibt „da-da-daa“; ganz kommt
  es am Anfang und nach den letzten Fermaten), Sechzehntelläufe zur Hälfte, Bagatelle h-Moll Takt 12 bis 20 zwei von acht Achteln.
- Griffe wandern mit der Tonhöhe von DF (DFJ) nach JK (FJK). Reichen vier Tasten für einen Lauf nicht, springt er
  einmal zurück und läuft weiter.
- Nach `klavier_stuecke.py ID` (Ton neu, nur Für Elise und das eigene Country-Stück) immer `klavier_karten_neu.py ID` laufen lassen, sonst steht dort die
  ausgedünnte Karte. Ändert sich dabei die Melodie, auch `tools/klavier_melodien/<id>.json` anpassen
  (beim Country-Stück schreibt `klavier_stuecke.py` sie selbst).

### Abschnitte aus Partituren (`tools/klavier_abschnitte.py`)

**Regel (Josh), gilt für jedes Stück:** Der Abschnitt steht genau so am Stück im Original. Nichts zusammenkleben, was dort
nicht aufeinanderfolgt; ausgelassen werden höchstens Wiederholungen. Er endet, wo die Musik schließt (Tonart!), und darf bis
3 Minuten dauern. Ein ergänzter Schlussakkord ist nur erlaubt, wenn er die Stelle harmonisch auflöst.

```bash
V/bin/python tools/klavier_abschnitte.py QUELLORDNER [ID ...] [--nur-noten]   # Ton und Melodie-Datei
python3 tools/klavier_karten_neu.py ID ...                                     # danach immer: die Spielkarte
```

Quellen, Takte, Tempo, Fermaten, Griffe und gerollte Akkorde (vier schnelle Anschläge D F J K, der letzte auf dem Schlag)
stehen dort je Stück. Punktierte Auftakte tippt man vollständig, auch wenn sie nur 0,1 s vor dem Zielton liegen.

## Prüfen und ausprobieren

```bash
python3 tools/klavier_pruefen.py            # sagt auf Deutsch, was nicht stimmt
python3 tools/klavier_takt_test.py          # liegt jede Note auf einem Ton der Musik?
godot --headless --path . --import          # neue Tondateien einlesen (macht auch der Editor)
godot --headless --path . -- --server --minigame klavier_hero --track mein_lied &
godot --path . -- --no-intro --join --name Josh --auto-ready --auto-start --track mein_lied
```

`--track` gilt nur, wenn man es beim Server und bei jedem Spieler angibt. Beim Einchecken gehören auch die
`.import`-Dateien dazu, die Godot neben die Tondateien legt.

## Was darf hinein?

Nur Eigenes oder eindeutig frei Nutzbares. Bei klassischer Musik ist die **Komposition** frei, wenn der
Komponist über 70 Jahre tot ist. Die **Aufnahme** oder eine MIDI-Datei aus dem Netz ist es dadurch noch nicht.
Im Zweifel weglassen. Notensätze mit „NC“ (nicht kommerziell) gehen nicht, z. B. Craig Sapps Mozart-Sonaten.

## Die mitgelieferten Stücke

| Ordner | Stück | Komponist | Lizenz |
|---|---|---|---|
| `ode_an_die_freude` | Ode an die Freude (9. Sinfonie, 4. Satz), Thema in der Originalform (24 Takte), zweimal | Ludwig van Beethoven, † 1827 | Komposition gemeinfrei, Noten und Ton CC0 |
| `fuer_elise` | Für Elise (gekürzt) | Ludwig van Beethoven, † 1827 | Komposition gemeinfrei, Noten und Ton CC0 |
| `bergkoenig` | In der Halle des Bergkönigs, ganz | Edvard Grieg, † 1907 | Klavierfassung (The University Society, 1918), Notensatz Coyau, Mutopia Project, gemeinfrei; Ton CC0 |
| `tuerkischer_marsch` | Türkischer Marsch (Sonate KV 331), ganz, ohne Wiederholungen | Wolfgang Amadeus Mozart, † 1791 | Notensatz Rune Zedeler und Chris Sawer, Mutopia Project, gemeinfrei; Ton CC0 |

| `fuenfte_sinfonie` | 5. Sinfonie, 1. Satz, Reprise und Coda: Takt 248 bis Schluss (c-Moll) | Ludwig van Beethoven, † 1827 | Klavierauszug (Augener), Notensatz Mutopia Project, gemeinfrei; Ton CC0 |
| `neunte_sinfonie` | 9. Sinfonie, 1. Satz, Takt 1–67, Schlussakkord d-Moll ergänzt | Ludwig van Beethoven, † 1827 | Einzelstimmen aus dem S3-Datensatz (github.com/iis-mctl/mctl-symphony-dataset), MIT; Ton CC0 |
| `appassionata` | Appassionata (Sonate Nr. 23), 1. Satz, ganze Exposition (Takt 1–65, Schluss as-Moll) | Ludwig van Beethoven, † 1827 | Ausgabe Durand 1915 (gemeinfrei), kodiert von Craig Sapp (github.com/craigsapp/beethoven-piano-sonatas); Ton CC0 |
| `bagatelle_h_moll` | Bagatelle h-Moll op. 126 Nr. 4 (Presto), Takt 0–51 mit Wiederholung von Teil A | Ludwig van Beethoven, † 1827 | Ausgabe Breitkopf & Härtel; MEI-Kodierung Werner Goebl, TROMPA-Projekt (github.com/trompamusic-encodings/Beethoven_Op126_BreitkopfHaertel), **CC BY 4.0**; Ton CC0 |
| `bagatelle_g_dur` | Bagatelle G-Dur op. 126 Nr. 5 (Quasi allegretto), ganz, ohne Wiederholungen | Ludwig van Beethoven, † 1827 | wie Nr. 4, **CC BY 4.0**; Ton CC0 |
| `appassionata_finale` | Appassionata, 3. Satz, Reprise ab Takt 206 und Presto bis Schluss (f-Moll) | Ludwig van Beethoven, † 1827 | Ausgabe Breitkopf & Härtel, Notensatz Stelios Samelis, Mutopia Project, gemeinfrei; Ton CC0 |
| `trecker_scheunenfest` | Mit dem Trecker zum Scheunenfest, Country in G-Dur, Schlussrefrain in A-Dur | Mongo Party | eigene Komposition, Noten und Ton berechnet |

Die Bagatellen kommen aus `tools/klavier_aus_partitur.py` (Weg 3), Für Elise und das eigene Country-Stück aus
`tools/klavier_stuecke.py` (von Hand gesetzt), alle übrigen aus `tools/klavier_abschnitte.py`. Der Klavierton ist überall berechnet, ohne fremde Aufnahme oder Klangbibliothek.
Das Country-Stück liegt als WAV vor (ohne ffmpeg erzeugt, 22 kHz mono reicht dem berechneten Ton); `klavier_stuecke.py` macht daraus
OGG, danach die beiden Dateinamen in der `noten.json` prüfen und die WAV-Dateien löschen.
