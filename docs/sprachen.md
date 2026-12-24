# Sprachen

Mongo Party ist auf Deutsch geschrieben. Jede weitere Sprache ist ein Ordner mit JSON-Dateien in
`locale/`; das Spiel findet ihn beim Start selbst, am Code ändert sich dafür nichts.

- [Neue Sprache hinzufügen](#neue-sprache-hinzufügen)
- [Neue Texte im Spiel](#neue-texte-im-spiel) (Regel für alle, die am Spiel arbeiten)
- [Aufbau der Dateien](#aufbau-der-dateien)
- [Eigene Sprache und Serversprache](#eigene-sprache-und-serversprache)
- [Minispiele mit Sprachinhalt](#minispiele-mit-sprachinhalt)
- [Werkzeuge und Tests](#werkzeuge-und-tests)

## Neue Sprache hinzufügen

Beispiel Französisch (`fr`); nur Sprachen mit lateinischer Schrift.

1. Anlegen: `tools/sprachen_sammeln.py --neu fr "Français"`. Das schreibt `locale/fr/language.json`. Hat die
   Sprache andere Mehrzahlregeln als Deutsch, dort `plural_rules` anpassen (siehe unten).
2. Texte holen: `tools/sprachen_sammeln.py fr --schreiben`. Das legt je Bereich eine Datei mit allen deutschen
   Texten an, die Übersetzung ist noch leer (`""`). Nur ein Teil: `--bereich einstellungen lobby`.
3. Übersetzen: den Text **rechts** eintragen, links bleibt der deutsche Text Zeichen für Zeichen stehen. Platzhalter
   (`%d`, `%s`, `%%`, `{jump}`, `{name}`) unverändert übernehmen, `%…` auch in derselben Reihenfolge. Auszeichnungen wie `*Ziel*`,
   `~Gefahr~`, `[b]` und Zeilenumbrüche (`\n`) ebenfalls behalten. Kurz bleiben: Der Platz ist fürs Deutsche bemessen.
4. Prüfen: `tools/sprachen_pruefen.py` (mit `--fehlend` jeder fehlende Text). Es dürfen keine `FEHLER` dastehen.
5. Ansehen: `godot --path . -- --lang fr`. Das geht auch mit einer unfertigen Sprache; was fehlt, ist deutsch.
6. Fertig: in `language.json` `"finished": true` setzen. Erst dann steht die Sprache im Auswahlfeld und wird
   bei Spielern mit französischem System von selbst genommen. Vorher sieht sie niemand, man kann also jederzeit
   veröffentlichen.

Kommen später deutsche Texte dazu oder ändern sie sich, Schritt 2 bis 4 wiederholen. Vorhandene Einträge fasst das
Werkzeug nie an. Ein geänderter deutscher Text ist ein neuer Schlüssel: Der alte Eintrag wird als „verwaist“ gemeldet,
seine Übersetzung von Hand zum neuen verschieben und den alten löschen.

## Neue Texte im Spiel

Geschrieben wird weiter Deutsch, direkt im Code. Der deutsche Text ist der Schlüssel.

| Fall | So |
|---|---|
| fester Text in Label, Button, Tooltip, Szene | einfach zuweisen: `label.text = "Einstellungen"`. Godot übersetzt ihn selbst und wechselt sofort mit. Kein `tr()`, sonst bleibt beim Umschalten der alte Text stehen |
| zusammengesetzter Text | erst übersetzen, dann einsetzen: `label.text = tr("Noch %d Sekunden") % n`. Ganze Sätze, nie Stücke mit `+` aneinanderhängen |
| in statischen Funktionen und bei `draw_string` | `Loc.t("…")` statt `tr("…")` |
| Mehrzahl | `Loc.n("%d Punkt", "%d Punkte", n) % n`; beide Formen mit denselben Platzhaltern |
| gleiches Wort, andere Bedeutung | Kontext dazu: `Loc.t("Bank", "Möbel")`. Auch nötig, wenn es denselben Text einzeln und als Mehrzahl gibt |
| Tabelle (`const NAMEN := […]`) | Kommentar `# loc` in die Anweisung, damit das Werkzeug sie findet; übersetzt wird beim Anzeigen |
| **Spielernamen, Chat, alles Getippte** | **nie übersetzen: `Loc.raw(label)`** (in Szenen `auto_translate_mode = 2`), sonst wird aus dem Spieler „Fertig“ ein „Done“. Ein Name mitten in einem Satz ist ein Argument (`tr("%s ist raus") % name`) und bleibt von selbst, wie er ist |
| Satz, den der Server verschickt | Der Server kennt die Sprachen der Spieler nicht: `Loc.msg("%s ist raus", [name])` schicken, der Client zeigt `Loc.render(nachricht)`. Ist ein Argument selbst Spieltext (Titel eines Minispiels), wieder `Loc.msg(titel)` |

- **Umschalten:** Anzeigen mit zusammengesetzten Texten, die lange stehen bleiben, bauen sie bei
  `NOTIFICATION_TRANSLATION_CHANGED` neu (in `_notification`). Was sich ohnehin laufend auffrischt, braucht nichts.
- **Nie mit angezeigtem Text rechnen:** Vergleiche, Schlüssel und Rekorde benutzen Kennungen oder den deutschen Text,
  nie das Ergebnis von `tr()`. Log-Ausgaben bleiben deutsch und werden nicht übersetzt.
- `# noloc` nimmt eine Anweisung vom Sammeln aus (z. B. eine interne Kennung, die wie Text aussieht).
- Übersetzungen muss man beim Einbauen neuer Texte **nicht** mitliefern: Fehlendes ist kein roter Test, nur eine Meldung.

## Aufbau der Dateien

```
locale/en/language.json        Kopfdatei
locale/en/einstellungen.json   Texte, nach Themen getrennt
locale/en/…
```

`language.json`:

```json
{
	"id": "en",
	"name": "English",
	"finished": false,
	"content": ["kritzel_raten"],
	"plural_rules": "nplurals=2; plural=(n != 1);"
}
```

| Feld | Bedeutung |
|---|---|
| `id` | Kennung wie der Ordner: `en`, `fr`, `pt_BR` |
| `name` | Name der Sprache in der Sprache selbst |
| `finished` | erst mit `true` für Spieler sichtbar |
| `content` | Minispiele, für die es in dieser Sprache Inhalte gibt ([unten](#minispiele-mit-sprachinhalt)); darf fehlen |
| `plural_rules` | Mehrzahlregel wie bei gettext; fehlt sie, gilt die gezeigte (Englisch, Spanisch, Italienisch, Niederländisch …) |

Andere Mehrzahlregeln:

```
Französisch  nplurals=2; plural=(n > 1);
Polnisch     nplurals=3; plural=(n==1 ? 0 : n%10>=2 && n%10<=4 && (n%100<10 || n%100>=20) ? 1 : 2);
```

Alle anderen `*.json` im Ordner sind Texte. Wie sie heißen und aufgeteilt sind, ist dem Spiel egal:

```json
{
	"Einstellungen": "Settings",
	"Noch nicht übersetzt": "",
	"%d Punkt": { "plural": "%d Punkte", "forms": ["%d point", "%d points"] },
	"Bank": { "text": "bank", "contexts": { "Möbel": "bench" } }
}
```

`forms` hat so viele Einträge, wie `nplurals` sagt; bei `contexts` darf jeder Kontext wieder eine Mehrzahl sein.

Kaputtes hält das Spiel nie auf: Eine unlesbare Datei, ein Eintrag mit falschen Platzhaltern oder falscher Anzahl Formen
wird mit einer Warnung im Log übergangen und bleibt deutsch, eine Sprache mit kaputter `language.json` gibt es nicht.

Code: `core/languages.gd` (`Languages`: finden, lesen, auswählen) und `core/loc.gd` (`Loc`: die Helfer). Es ist immer nur
die gewählte Sprache in Godots `TranslationServer` geladen, damit für Fehlendes Deutsch erscheint und keine dritte Sprache.
Exportiert wird `locale/*.json` über den `include_filter` in `export_presets.cfg`.

## Eigene Sprache und Serversprache

| | Eigene Sprache | Serversprache |
|---|---|---|
| gilt für | Menüs, Regeln, Anzeigen auf diesem Rechner | was alle gemeinsam tippen, hören und raten |
| stellt ein | jeder Spieler, „Sprache / Language“ in den Einstellungen, wirkt sofort | der Spielleiter in der Lobby, nur zwischen den Partien |
| Kommandozeile | `--lang en` | `--server-lang en` (dedizierter Server und Host) |
| Standard | Systemsprache, wenn es sie fertig gibt, sonst Deutsch | Deutsch |
| im Code | `Languages.active()`, `Settings.language` | `GameManager.server_language` (im Zustand, kommt also auch bei später Beigetretenen an) |

Beide Schalter gehen auch mit unfertigen Sprachen. Sie stehen wie alle Spielschalter **nach** dem `--`:
`godot --path . -- --lang en`. Mit `tools/tests.sh --lang` („langer Lauf“) haben sie nichts zu tun. Die Auswahl der
Serversprache in der Lobby erscheint erst, wenn es mehr als eine fertige Sprache gibt.

## Minispiele mit Sprachinhalt

- **Gemeinsamer Inhalt** (alle tippen, hören oder raten dasselbe): Kritzel-Raten, Fast Typers, Spelling Bee und
  Pointen-Battle. In ihrer `info.tres` steht `content_languages = PackedStringArray("de")`. Hat ein solches Spiel in der
  Serversprache keinen Inhalt, wird es weder ausgelost noch zur Abstimmung gestellt (`GameManager.unavailable_modes`),
  und das Menü „Modi & Mutationen“ sagt es. Bleibt kein Modus übrig, lässt sich nicht starten, und die Lobby nennt den Grund.
- **Neue Sprache für so ein Spiel:** Inhalte anlegen und die Kennung des Minispiels in `content` der `language.json` eintragen,
  nicht in die `info.tres`.
- **Eigener Inhalt** (Wissensabfrage, Mongo Date): Jeder liest in seiner eigenen Sprache, deshalb ohne Sperre.
- Alle anderen lassen `content_languages` leer.

## Werkzeuge und Tests

| Aufruf | Zweck |
|---|---|
| `tools/sprachen_sammeln.py` | Übersicht: Texte und Wörter je Bereich, zusammengesetzte (brauchen `tr()`) und unsichere |
| `tools/sprachen_sammeln.py en --bereich lobby [--schreiben]` | Fehlendes zeigen bzw. leer ergänzen |
| `tools/sprachen_sammeln.py --unsicher --bereich lobby` | Texte, bei denen das Werkzeug nicht weiß, ob sie jemand sieht: mit `tr()`, `Loc` oder `# loc` kenntlich machen |
| `tools/sprachen_pruefen.py [--fehlend]` | prüft alle Sprachen; Fehler machen den Standardlauf rot, Fehlendes und Verwaistes ist nur eine Meldung |
| `tools/ui_schau.tscn -- --bilder ORDNER --nur einstellungen --lang en` | Prüfbilder in einer Sprache |

`tools/sprachen_werkzeug_test.py` prüft die Werkzeuge, `tools/sprachen_test.tscn` das Spiel: Es legt Test-Sprachen nur als
Dateien unter `user://` an (auch kaputte) und wählt sie aus. Beides läuft im Standardlauf.
