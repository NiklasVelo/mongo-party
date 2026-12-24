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

Fragen nach einer Jahreszahl müssen mit **„In welchem Jahr“** beginnen: Nur daran erkennt das Spiel, dass es `1912` statt
`1.912` schreiben muss.

```json
{"id": "sch-005", "type": "estimate", "category": "Weltall", "difficulty": 2,
 "question": "Wie weit ist der Mond im Durchschnitt von der Erde entfernt?",
 "answer": 384400, "unit": "km", "min": 1000, "max": 100000000, "scale": "log"}
```

## Andere Sprachen

Jeder liest die Fragen in seiner Sprache. Über das Netz gehen nur Kennung und Reihenfolge der Antworten, die Texte setzt
jeder Rechner selbst ein. Die Übersetzungen stehen in `locale/<Kennung>/content/wissensabfrage.json` (Englisch: `locale/en/…`),
Anleitung: [`docs/sprachen.md`](../../docs/sprachen.md), „Inhalte für eine neue Sprache ergänzen“.

- **Neue deutsche Frage:** `tools/sprachen_inhalte.py en wissensabfrage --schreiben` legt den leeren Eintrag an, dann ausfüllen.
  Bis dahin erscheint die Frage deutsch.
- **Reihenfolge behalten:** `correct` und jede Antwort in `wrong` gehören zu der deutschen an derselben Stelle.
- **Nur auf Deutsch sinnvoll** (Wortspiel, Rechtschreibung): durch eine gleich schwere Frage ersetzen, die in der
  anderen Sprache funktioniert. Lösung bleibt `correct`. Bei Schätzfragen geht das nicht: Zahl, Einheit und Regler gelten für alle.
- Zahlen in der Schreibweise der Sprache (englisch `3.5` und `1,000`).
- **Kennung nie ändern**, auch nicht, wenn sich der Text ändert. `tools/fragen_pruefen.py` prüft alle Sprachen mit.

## Vorlage für eine KI

> Erzeuge N neue Fragen im JSON-Format unten (nur die Objekte, durch Kommas getrennt).
> Deutsch, Allgemeinwissen, Fakten müssen stimmen und eindeutig sein. Etwa ein Drittel
> Schätzfragen. Schwierigkeit gemischt (1–3), ruhig auch schwer. IDs fortlaufend ab `<präfix>-<nummer>`.
> Bei Schätzfragen sehr weite Spannen min/max, bei mehreren Größenordnungen `"scale": "log"`.
> (dann die beiden Beispiele oben einfügen)
