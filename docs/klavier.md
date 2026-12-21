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

- `--schwierigkeit leicht`, `mittel` oder `schwer` bestimmt, wie dicht die Noten kommen.
- Es wird von selbst immer schwerer: in den ersten 20 Sekunden nur Viertel, danach auch Achtel.
- Lange Töne werden gehaltene Noten; im letzten Viertel des Stücks kommen auf den Schlägen Doppelgriffe.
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

Grenzen: 10 bis 2000 Noten, höchstens 150 Sekunden (am besten 45 bis 90), auf derselben Taste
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
Klavierton wird berechnet. `--halt` setzt Fermaten, `--raster` macht den Anfang leichter (`--raster 2`:
in den ersten 20 s nur Noten auf jeder Halben). Die Zeit kommt aus Taktnummern, Verschiebungen in
MIDI-Dateien aus Notensatz schaden also nicht.

## Weg 4: Spielkarte neu setzen, Ton bleibt (Beethoven-Stücke)

Die Noten der Beethoven-Stücke (5. und 9. Sinfonie, Ode, Appassionata, beide Bagatellen) werden
nicht direkt von `klavier_aus_partitur.py` oder `klavier_stuecke.py` ausgedünnt, sondern von `tools/klavier_karten_neu.py`:

```bash
python3 tools/klavier_karten_neu.py [ID ...]     # schreibt nur noten.json, Ton und Zeiten bleiben
```

**Ganze Melodie** (`FULL_PIECES`: Appassionata 1. und 3. Satz, 9. Sinfonie, Ode; für neue Stücke der bessere Weg):

- Man tippt jeden Melodieton im Rhythmus der Partitur, von Anfang an. Nur wo Töne schneller als 0,16 s kommen
  (Vorschläge, Sechzehntel im 3. Satz), bleiben die auf den schwereren Zählzeiten (`accents`); der Rest ist zu hören.
- In `tools/klavier_melodien/<id>.json` steht je Note `[Sekunde, Beat, Tonhöhe, Dauer, Tasten]`. `Tasten` = 1 bis 3:
  Akkorde und Orchesterschläge bekommen 2, die fettesten 3. Von Hand änderbar. Dort stehen auch Stellen der linken
  Hand, die zur Melodie gehören (Klopfmotiv der Appassionata, Takt 10, 12, 13; Bass auf der Eins im 3. Satz).
- Griffe wandern mit der Tonhöhe von DF (DFJ) nach JK (FJK). Reichen vier Tasten für einen Lauf nicht, springt er
  einmal zurück und läuft weiter.
- `neunte_sinfonie`: Nach `klavier_stuecke.py neunte_sinfonie` (Ton) immer `klavier_karten_neu.py neunte_sinfonie`
  laufen lassen, sonst steht dort die ausgedünnte Karte. Dasselbe gilt für die Ode.

**Ausgedünnt** (`PIECES`: 5. Sinfonie, beide Bagatellen):

- Die ganze Melodie (Zeit, Beat, Tonhöhe, Dauer) steht in `tools/klavier_melodien/<id>.json`. Die Zeiten
  sind auf den Ton der Aufnahme abgeglichen, also passt jede Note auf die Millisekunde.
- `tools/klavier_karte.py` wählt daraus die Noten: Die Dichte steigt gleichmäßig von ruhig (1,5 bis 2 Noten/s)
  bis zum Höhepunkt kurz vor dem Ende (leicht 3,4, mittel 4,8, schwer 6 Noten/s), immer auf einem festen
  Raster (Halbe, Viertel, Achtel, Sechzehntel), damit der Rhythmus stimmt. Doppelgriffe kommen erst im letzten Fünftel.
- Die Tasten folgen der Tonhöhe (hoch = rechts); ein Durchlauf über alle Töne sorgt dafür, dass die Richtung
  stimmt, gleiche Töne auf einer Taste liegen und Tonschritte Nachbartasten bleiben.
- `full` in `PIECES` (klavier_karten_neu.py) nimmt für ein Kennmotiv jede Note, z. B. das Kopfmotiv der 5. Sinfonie.
- Die Karten der übrigen Stücke (`klavier_stuecke.py`) bleiben wie sie sind.

## Prüfen und ausprobieren

```bash
python3 tools/klavier_pruefen.py            # sagt auf Deutsch, was nicht stimmt
godot --headless --path . --import          # neue Tondateien einlesen (macht auch der Editor)
godot --headless --path . -- --server --minigame klavier_hero --track mein_lied &
godot --path . -- --no-intro --join --name Josh --auto-ready --auto-start --track mein_lied
```

`--track` gilt nur, wenn man es beim Server und bei jedem Spieler angibt. Beim Einchecken gehören auch die
`.import`-Dateien dazu, die Godot neben die Tondateien legt.

## Was darf hinein?

Nur Eigenes oder eindeutig frei Nutzbares. Bei klassischer Musik ist die **Komposition** frei, wenn der
Komponist über 70 Jahre tot ist. Die **Aufnahme** oder eine MIDI-Datei aus dem Netz ist es dadurch noch nicht.
Im Zweifel weglassen.

## Die mitgelieferten Stücke

| Ordner | Stück | Komponist | Lizenz |
|---|---|---|---|
| `ode_an_die_freude` | Ode an die Freude (9. Sinfonie) | Ludwig van Beethoven, † 1827 | Komposition gemeinfrei, Noten und Ton CC0 |
| `fuer_elise` | Für Elise (gekürzt) | Ludwig van Beethoven, † 1827 | Komposition gemeinfrei, Noten und Ton CC0 |
| `bergkoenig` | In der Halle des Bergkönigs (Hauptthema) | Edvard Grieg, † 1907 | Komposition gemeinfrei, Noten und Ton CC0 |
| `tuerkischer_marsch` | Türkischer Marsch (Sonate KV 331, gekürzt) | Wolfgang Amadeus Mozart, † 1791 | Komposition gemeinfrei, Noten und Ton CC0 |

| `fuenfte_sinfonie` | 5. Sinfonie, 1. Satz, Takt 1–94 | Ludwig van Beethoven, † 1827 | Klavierauszug (Augener), Notensatz Mutopia Project, gemeinfrei; Ton CC0 |
| `neunte_sinfonie` | 9. Sinfonie, 1. Satz, Takt 1–35 | Ludwig van Beethoven, † 1827 | Partitur CCARH-Ausgabe (musedata.org) abgelesen, mit den Einzelstimmen des S3-Datensatzes (iis-mctl, MIT) abgeglichen, von Hand gesetzt; Ton CC0 |
| `appassionata` | Appassionata (Sonate Nr. 23), 1. Satz, Takt 1–24 | Ludwig van Beethoven, † 1827 | Ausgabe Durand 1915 (gemeinfrei), kodiert von Craig Sapp (github.com/craigsapp/beethoven-piano-sonatas); Ton CC0 |
| `bagatelle_h_moll` | Bagatelle h-Moll op. 126 Nr. 4 (Presto), Takt 0–51 mit Wiederholung von Teil A | Ludwig van Beethoven, † 1827 | Ausgabe Breitkopf & Härtel; MEI-Kodierung Werner Goebl, TROMPA-Projekt (github.com/trompamusic-encodings/Beethoven_Op126_BreitkopfHaertel), **CC BY 4.0**; Ton CC0 |
| `bagatelle_g_dur` | Bagatelle G-Dur op. 126 Nr. 5 (Quasi allegretto), ganz, ohne Wiederholungen | Ludwig van Beethoven, † 1827 | wie Nr. 4, **CC BY 4.0**; Ton CC0 |
| `appassionata_finale` | Appassionata, 3. Satz, Takt 1–70 | Ludwig van Beethoven, † 1827 | Ausgabe Breitkopf & Härtel, Notensatz Andreas Scherer, Mutopia Project, gemeinfrei; Ton CC0 |

5. Sinfonie, Appassionata und Bagatellen kommen aus `tools/klavier_aus_partitur.py` (Weg 3), die übrigen Noten
und Klavierton aus `tools/klavier_stuecke.py`: von Hand gesetzt und berechnet, ohne fremde
Aufnahme, Klangbibliothek oder Notendatei. Mit `--nur-noten` schreibt es nur die Noten neu, der Ton bleibt.
