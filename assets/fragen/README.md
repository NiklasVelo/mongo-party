# Fragen für die Wissensabfrage

Alle Fragen stehen in `wissensabfrage.json`. Neue Fragen einfach in das Array
`questions` anhängen. Beim Start prüft das Spiel jede Frage; fehlerhafte Fragen werden mit
einer Warnung übersprungen. Prüfen ohne Spielstart:

```bash
python3 tools/fragen_pruefen.py
```

## Felder für alle Fragen

| Feld | Pflicht | Bedeutung |
|---|---|---|
| `id` | ja | Eindeutiger Text, z. B. `"geo-017"`. Darf sich nie doppeln. |
| `type` | ja | `"choice"` (4 Antworten) oder `"estimate"` (Schätzfrage mit Schieberegler). |
| `category` | ja | Wird über der Frage angezeigt, z. B. `"Geografie"`. |
| `difficulty` | ja | `1` leicht, `2` mittel, `3` schwer. Leichte Fragen kommen eher am Anfang. |
| `question` | ja | Der Fragetext (max. ca. 150 Zeichen, damit er gut lesbar bleibt). |

## Auswahlfragen (`"type": "choice"`)

| Feld | Bedeutung |
|---|---|
| `correct` | Die richtige Antwort (Text). |
| `wrong` | Genau 3 falsche Antworten (Texte). Plausibel wählen. |

Die Reihenfolge der Antworten wird im Spiel zufällig gemischt.

```json
{"id": "geo-001", "type": "choice", "category": "Geografie", "difficulty": 1,
 "question": "Wie heißt die Hauptstadt von Australien?",
 "correct": "Canberra", "wrong": ["Sydney", "Melbourne", "Perth"]}
```

## Schätzfragen (`"type": "estimate"`)

| Feld | Bedeutung |
|---|---|
| `answer` | Die richtige Zahl. |
| `unit` | Einheit hinter der Zahl, z. B. `"km"`, oder `""`. |
| `min`, `max` | Anfang und Ende des Schiebereglers. Bewusst sehr weit wählen (die Antwort darf nicht in der Mitte liegen). |
| `scale` | `"linear"` oder `"log"`. `"log"` für Spannen über mehrere Größenordnungen (z. B. 1.000 bis 100.000.000); dann muss `min` größer als 0 sein. |

Gewertet wird der Abstand auf dem Schieberegler. Bei `"log"` zählt also das Verhältnis
(doppelt so viel ist genauso falsch wie halb so viel).

```json
{"id": "sch-005", "type": "estimate", "category": "Weltall", "difficulty": 2,
 "question": "Wie weit ist der Mond im Durchschnitt von der Erde entfernt?",
 "answer": 384400, "unit": "km", "min": 1000, "max": 100000000, "scale": "log"}
```

## Vorlage für eine KI

> Erzeuge N neue Fragen im JSON-Format unten (nur die Objekte, durch Kommas getrennt).
> Deutsch, Allgemeinwissen, Fakten müssen stimmen und eindeutig sein. Etwa ein Drittel
> Schätzfragen. Schwierigkeit gemischt (1–3), ruhig auch schwer. IDs fortlaufend ab `<präfix>-<nummer>`.
> Bei Schätzfragen sehr weite Spannen min/max, bei mehreren Größenordnungen `"scale": "log"`.
> (dann die beiden Beispiele oben einfügen)
