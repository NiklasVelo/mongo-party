# Sprachen

Mongo Party ist auf Deutsch geschrieben. Jede weitere Sprache ist ein Ordner mit JSON-Dateien in
`locale/`; das Spiel findet ihn beim Start selbst, am Code ändert sich dafür nichts.

- [Neue Sprache hinzufügen](#neue-sprache-hinzufügen)
- [Festgelegte Begriffe (Englisch)](#festgelegte-begriffe-englisch)
- [Anzeigen eines Minispiels übersetzen](#anzeigen-eines-minispiels-übersetzen)
- [Neue Texte im Spiel](#neue-texte-im-spiel) (Regel für alle, die am Spiel arbeiten)
- [Servernachrichten](#servernachrichten)
- [Aufbau der Dateien](#aufbau-der-dateien)
- [Eigene Sprache und Serversprache](#eigene-sprache-und-serversprache)
- [Minispiele mit Sprachinhalt](#minispiele-mit-sprachinhalt)
- [Inhalte für eine neue Sprache ergänzen](#inhalte-für-eine-neue-sprache-ergänzen)
- [Bilder und Filme](#bilder-und-filme)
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
6. Fragen, Wörter und Date-Texte sind eigene Dateien: [Inhalte ergänzen](#inhalte-für-eine-neue-sprache-ergänzen). Ohne sie geht
   die Sprache trotzdem, nur kommen Kritzel-Raten, Fast Typers, Spelling Bee, Pointen-Battle und Dateinamen-Raten auf einem Server in dieser Sprache nicht dran.
7. Fertig: in `language.json` `"finished": true` setzen. Erst dann steht die Sprache im Auswahlfeld und wird
   bei Spielern mit französischem System von selbst genommen. Vorher sieht sie niemand, man kann also jederzeit
   veröffentlichen.

Kommen später deutsche Texte dazu oder ändern sie sich, Schritt 2 bis 4 wiederholen. Vorhandene Einträge fasst das
Werkzeug nie an. Ein geänderter deutscher Text ist ein neuer Schlüssel: Der alte Eintrag wird als „verwaist“ gemeldet,
seine Übersetzung von Hand zum neuen verschieben und den alten löschen.

## Festgelegte Begriffe (Englisch)

Locker und kurz, amerikanische Schreibweise (color), du-Ton, keine Übersetzung Wort für Wort. Sprechende Namen von
Modi, Mutationen und Kosmetik werden übersetzt (`locale/en/modi.json`), Eigennamen (Mongo …, Battle Pass, Tung Tung Tung Sahur,
Femme Soule, Pirsch GT3 SR) bleiben. Witze sinngemäß. Dieselben Begriffe überall:

| Deutsch | Englisch | | Deutsch | Englisch |
|---|---|---|---|---|
| Spielleiter | leader (nie „host“, das ist der Server) | | Spind | locker |
| Partie / Runde (aber: private Runde) | match / round (private game) | | Kosmetik, Stück | cosmetics, item |
| Modus / Minispiel | mode / minigame | | anziehen / Anprobe | wear / trying on |
| Punkte, Pkt. | points, pts | | Emote-Rad, Platz | emote wheel, slot |
| Platz (Rang) | place | | freigeschaltet / gesperrt | unlocked / locked |
| Finale, doppelte Punkte | finale, double points | | Stufe (Battle Pass) | tier |
| Siegerehrung / Zwischenstand | award ceremony / standings | | Erfahrung (EP) | XP |
| zuschauen | spectate | | Mongo-Münzen | Mongo Coins |
| Los, Auslosung | raffle ticket, draw | | abholen | claim |
| Rekord | record | | gewöhnlich, selten, episch, legendär | common, rare, epic, legendary |
| laufen / springen / ducken | move / jump / crouch | | Durchgang | round (3 rounds) |
| Treffer, ein Treffer reicht | hit, one hit is enough | | raus sein | be out |
| Taler | thalers | | Ansage, Stich (Stichfest) | bid, trick |
| Serversprache | server language | | Wiederherstellungscode | recovery code |
| du bist raus / %s ist raus | you're out / %s is out | | Zeit um! | Time's up! |
| noch dabei, noch %d | still in, %d left | | Unentschieden, Gleichstand | tie |
| Los! / Fertig! | Go! / Done! | | %s teilen sich den Sieg | %s share the win |
| weg (hat das Spiel verlassen) | left | | Runde (der Partie, eines Duells) | round |
| Turnier, Freilos | tournament, bye | | Serie (ohne Fehler) | streak |
| Bestrafung: gesperrt | locked | | Verlängerung | overtime |
| Schaden / Leben / Treffer | damage / lives (HP: health) / hits | | Nachladen, Munition | reload, ammo |
| wechseln (beim Zuschauen) | switch | | Klicken, um zu spielen | Click to play |
| anmelden / abmelden | log in / log out | | Benutzername / Anzeigename | username / display name |

Anführungszeichen “…”, Auslassung mit Leerzeichen davor wie im Deutschen („Saving …“).

## Anzeigen eines Minispiels übersetzen

Je Minispiel gibt es eine Datei `locale/en/minispiel_<id>.json`. Was in mehreren Minispielen vorkommt („Zeit um!“,
„Du bist raus!“), steht in `minispiel_gemeinsam.json` und ist übersetzt. So können mehrere gleichzeitig an verschiedenen
Minispielen arbeiten: jeder nur an `minigames/<id>/` und den Dateien dazu, nie an `minispiel_gemeinsam.json`, `minigames/shared`,
den Werkzeugen und Tests oder dieser Anleitung. Fehlt dort etwas, kommt es in den Bericht. Steht derselbe Text zufällig in zwei Dateien, ist das
nur ein Fehler, wenn er verschieden übersetzt ist: vor dem Übersetzen `grep` in `locale/en`.

1. **Unsichere sortieren:** `tools/sprachen_sammeln.py --unsicher --bereich minispiel_<id>`. Jede Fundstelle ansehen, bis die Liste leer ist:

   | Was ist es? | Dann |
   |---|---|
   | wird angezeigt, zusammengesetzt oder über eine Variable | `tr("…")` an der Stelle, wo der Text entsteht (statisch: `Loc.t`) |
   | Tabelle mit Namen | `# loc` hinter die Tabelle, beim Einsetzen in einen Satz `tr(name)`. Allein in einem Label übersetzt Godot ihn selbst |
   | Argument für HudKit-Anzeigen (`Board.title`, `Clock.new("…")`, `Bar.new("…")`), Teamzeilen und `GameHelp` | nur kenntlich machen (`# loc`): Diese Bausteine übersetzen selbst |
   | selbst gezeichnet (`draw_string`, `HudKit.Draw.title/text`) | `Loc.t("…")` beim Zeichnen |
   | Log, Fehlermeldung, Prüftext, Kennung | `# noloc`; hinter `func …:` gilt es für die ganze Funktion |
2. **Zusammengesetztes:** Die Spalte „zus.gesetzt“ der Übersicht zählt Texte mit `%` oder `+` ohne `tr()`. Satzteile zu ganzen Sätzen
   machen („noch 1 Leben“ und „noch %d Leben“ statt Stücke), Sieger mit `Loc.render(winner_message(namen))`. Der deutsche Text bleibt dabei, wie er ist.
   Teamnamen in Sätzen: `tr(Teams.team_name(i))` oder `Loc.render(group_label(gruppe))`. `# loc`-Namen, die zugleich Rekordschlüssel sind (Karten), im Rekord deutsch lassen.
3. **Vergleiche suchen:** Wird ein angezeigter Text später verglichen (`if label.text.begins_with("…")`), bricht das mit `tr()`. Den gezeigten
   Text in eine Variable legen und mit ihr vergleichen.
4. **Zahlen:** `Loc.decimal("%.1f" % x)` statt `.replace(".", ",")`. **Namen und Getipptes** allein in einem Label: `Loc.raw(label)`.
5. **Übersetzen:** `tools/sprachen_sammeln.py en --bereich minispiel_<id> --schreiben`, Einträge füllen, `tools/sprachen_pruefen.py`.
   Dieselben Wörter wie im Namen, in den Regeln und im Ladetipp des Minispiels (`modi.json`, `ladetipps.json`).
6. **Passt es?**
   `godot --headless --path . res://tools/sprachen_spiele_test.tscn -- --nur <id> --bot --zeiten 0.2,30,90 --ungesehen`
   spielt das Minispiel deutsch und englisch und meldet, was nur auf Englisch abgeschnitten ist, aus dem Bild ragt oder übereinander liegt.
   Rot heißt: kürzer übersetzen oder die Anzeige breiter machen. Dazu nennt er die Texte, die nie zu sehen waren, und wie viel breiter sie sind.
   Mit `--zu-lang "deutscher Text"` muss er rot werden (Gegenprobe). Nicht geprüft werden Schilder in der Welt (`Label3D`) und Texte ohne `HudKit.Draw`.
7. **Ansehen:** `godot --path . --fixed-fps 30 res://tools/modus_schau.tscn -- --lang en --modus <id> --zeiten 3,20 --bilder ORDNER`,
   besonders für Texte aus Schritt 6, die nie zu sehen waren (besondere Lagen: `tools/schau/<id>.gd`).

Gleiches Wort, andere Bedeutung: „Stufe“ ist im Battle Pass „tier“, bei einem Champion oder Schwierigkeitsgrad „level“, bei Lampenfieber „stage“.
„Verstecken“ ist ein Modus (Hide and Seek) und eine Phase: die Phase braucht einen Kontext, `Loc.t("Verstecken", "Phase")`.

## Neue Texte im Spiel

Geschrieben wird weiter Deutsch, direkt im Code. Der deutsche Text ist der Schlüssel.

| Fall | So |
|---|---|
| fester Text in Label, Button, Tooltip, Szene | einfach zuweisen: `label.text = "Einstellungen"`. Godot übersetzt ihn selbst und wechselt sofort mit. Kein `tr()`, sonst bleibt beim Umschalten der alte Text stehen |
| zusammengesetzter Text | erst übersetzen, dann einsetzen: `label.text = tr("Noch %d Sekunden") % n`. Ganze Sätze, nie Stücke mit `+` aneinanderhängen |
| in statischen Funktionen und bei `draw_string` | `Loc.t("…")` statt `tr("…")` |
| Mehrzahl | `Loc.n("%d Punkt", "%d Punkte", n) % n`; beide Formen mit denselben Platzhaltern |
| gleiches Wort, andere Bedeutung | Kontext dazu: `Loc.t("Bank", "Möbel")`. Auch nötig, wenn es denselben Text einzeln und als Mehrzahl gibt |
| Dezimalzahl | `Loc.decimal("%.1f" % x)`: „1,5“ oder „1.5“ |
| Tabelle (`const NAMEN := […]`) | Kommentar `# loc` in die Anweisung, damit das Werkzeug sie findet; übersetzt wird beim Anzeigen. Mit Kontext: `# loc: Fach` |
| Tasten in Hinweisen | erst übersetzen, dann füllen: `Keybinds.fill(tr("{jump}: springen"))`. Die Tastennamen übersetzt `Keybinds` selbst |
| **Spielernamen, Chat, alles Getippte** | **nie übersetzen: `Loc.raw(label)`** (in Szenen `auto_translate_mode = 2`), sonst wird aus dem Spieler „Fertig“ ein „Done“. Ein Name mitten in einem Satz ist ein Argument (`tr("%s ist raus") % name`) und bleibt von selbst, wie er ist |
| Satz, den der Server verschickt | nie fertig: `Loc.msg("%s ist raus", [name])` schicken, `Loc.render(nachricht)` anzeigen, siehe [Servernachrichten](#servernachrichten) |

- **Umschalten:** Anzeigen mit zusammengesetzten Texten, die lange stehen bleiben, bauen sie bei
  `NOTIFICATION_TRANSLATION_CHANGED` neu (in `_notification`). Was sich ohnehin laufend auffrischt, braucht nichts.
  Vorlagen: `ui/hub_bar.gd` (baut die offene Seite neu), `ui/round_overlay.gd`, `lobby/lobby_screen.gd`.
- **Nie mit angezeigtem Text rechnen:** Vergleiche, Schlüssel und Rekorde benutzen Kennungen oder den deutschen Text,
  nie das Ergebnis von `tr()`. Log-Ausgaben bleiben deutsch und werden nicht übersetzt.
- **Gleiche Wörter prüfen:** „Flieger“ ist ein Modus (Dogfight) und ein Fach im Spind (Planes), deshalb hat das Fach einen Kontext.
  Rekord-Einheiten haben den Kontext „Einheit“ (Schaden: damage, klein), eine Überschrift „Schaden“ also nicht.
- **Kennungen statt Namen:** Gespeichert und verschickt werden Kennungen (`flieger`, `partyhut`) und Rekorde unter dem deutschen Namen,
  nie das Ergebnis von `tr()`.
- `# noloc` nimmt eine Anweisung vom Sammeln aus (z. B. eine interne Kennung, die wie Text aussieht), hinter `func …:` die ganze Funktion.
- Übersetzungen muss man beim Einbauen neuer Texte **nicht** mitliefern: Fehlendes ist kein roter Test, nur eine Meldung.

## Servernachrichten

Der Server kennt die Sprachen der Spieler nicht. Er schickt deshalb Schlüssel und Argumente, und jeder Client macht daraus
den Satz in seiner Sprache:

```gdscript
# Server (im Host-Modus auch die eigene Anzeige)
var text := Loc.msg("%s stößt %s vom Pferd!", [get_player_name(a), get_player_name(b)])
_on_result(text)
rpc_clients(&"_rpc_result", text)

@rpc("authority", "call_remote", "reliable")
func _rpc_result(text: Variant) -> void:   # Variant, nicht String
	_on_result(text)

func _on_result(text: Variant) -> void:
	_label.text = Loc.render(text)         # erst hier wird übersetzt
```

| Fall | So |
|---|---|
| Mehrzahl | `Loc.msg_n("%d Boot versenkt", "%d Boote versenkt", n)`; mit weiteren Werten die Liste dahinter: `…, n, [name, n])` |
| Aufzählung | `Loc.list([name_a, name_b], " & ")` als ein Argument |
| Spielername, Chat, Getipptes | einfach als Text ins Argument. Texte in Argumenten werden **nie** übersetzt, auch wenn einer wie ein Schlüssel heißt |
| Teamname, Titel, Kartenname | wieder eine Nachricht: `Loc.msg(info.title)` |
| Sieger eines Minispiels | `winner_message(winner_labels(ranking[0]))` → „Anna & Ben gewinnen!“; einzelne Gruppe: `group_label(gruppe)` (alles in `core/minigame.gd`) |
| Zeile im Schlussbild | `_finale.play(ranking, Loc.msg_n("mit %d Punkt", "mit %d Punkten", n))` |
| kein Text | `{}` (nicht mit `""` vergleichen, sondern `is_empty()` oder das Ergebnis von `Loc.render`) |
| Log | `Loc.german(text)`: immer deutsch |
| Rekord unter einem Namen | `record_variant()` bleibt deutsch, denn es ist der Schlüssel in der Datenbank; angezeigt wird `record_label()`. Hängt der Wert am Inhalt der Serversprache, gehört deren Kennung hinein, Deutsch bleibt leer (`fast_typers`, `fast_typers/en`) |

- **Nie nach dem Satz entscheiden.** Muss der Client wissen, was passiert ist, bekommt er eine Kennung oder ein Enum dazu
  (`Verdict.KO` in Mongo Fighters), nicht `if text == "K.O.!"`.
- `Loc.render` traut dem Netz nicht: Fehlt ein Argument oder passt seine Art nicht, steht „?“ da, zu Langes wird gekürzt
  (`Loc.MAX_TEXT`), Unbekanntes bleibt deutsch.
- `tools/sprachen_pruefen.py` meldet als Fehler, wenn ein RPC einen fertigen deutschen Satz verschickt, auch über Variablen und
  Parameter derselben Datei. Ist es keiner (z. B. ein Lösungswort), `# noloc` in die Zeile. Nicht verfolgt werden Texte in
  Eigenschaften (`_last_result`) und im Zustand des `GameManager`: dort selbst aufpassen.
- **Netzformat:** Server und Client spielen nur mit genau derselben Spielversion zusammen (`GameVersion`, geprüft vor dem ersten
  RPC). Nachrichten dürfen sich also von Version zu Version ändern. Nur zwei verschiedene Stände von `dev` mit derselben
  `…-dev`-Nummer hält das nicht auseinander: beim Testen überall denselben Commit nehmen.

### Meldungen des Konto-Dienstes

Der Dienst läuft unabhängig von der Spielversion, deshalb schickt er weiter den fertigen deutschen Satz (`message`) und dazu einen
festen Code mit Zahlen (`message_code`, `message_args`). Die Texte stehen auf beiden Seiten gleich, in
`account_service/src/mongo_konten/messages.py` und `core/account/account_messages.gd`; `tools/konto_texte_test.py` vergleicht sie.
Neue Meldung: in beide eintragen, im Dienst `raise ApiError(409, "art", text("code", zahl))`. Codes und Platzhalter nie ändern.

| | alter Dienst | neuer Dienst |
|---|---|---|
| altes Spiel | wie bisher | liest nur `message`, wie bisher |
| neues Spiel | Sätze ohne Zahl werden trotzdem übersetzt (der deutsche Satz ist der Schlüssel), die mit Zahl bleiben deutsch | alles in der eigenen Sprache |

## Aufbau der Dateien

```
locale/en/language.json        Kopfdatei
locale/en/einstellungen.json   Texte, nach Themen getrennt
locale/en/…
locale/en/content/             Inhalte der Sprachspiele, eine Datei je Minispiel (unten)
```

`language.json`:

```json
{
	"id": "en",
	"name": "English",
	"finished": true,
	"plural_rules": "nplurals=2; plural=(n != 1);"
}
```

| Feld | Bedeutung |
|---|---|
| `id` | Kennung wie der Ordner: `en`, `fr`, `pt_BR` |
| `name` | Name der Sprache in der Sprache selbst |
| `finished` | erst mit `true` für Spieler sichtbar |
| `decimal` | Dezimalzeichen, `"."` (Standard) oder `","` |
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
Exportiert werden `locale/*.json` und `locale/*.bin` (auch in Unterordnern) über den `include_filter` in `export_presets.cfg`.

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

- **Gemeinsamer Inhalt** (alle tippen, hören oder raten dasselbe, also die Serversprache): Kritzel-Raten, Fast Typers, Spelling Bee,
  Pointen-Battle und Dateinamen-Raten. In ihrer `info.tres` steht `content_languages = PackedStringArray("de")`. Gibt es in der Serversprache
  keine Datei mit Inhalt, wird das Spiel weder ausgelost noch zur Abstimmung gestellt (`GameManager.unavailable_modes`),
  und das Menü „Modi & Mutationen“ sagt es. Bleibt kein Modus übrig, lässt sich nicht starten, und die Lobby nennt den Grund.
- **Eigener Inhalt** (Wissensabfrage, Mongo Date): Jeder liest in seiner eigenen Sprache; was dort fehlt, kommt in der
  Serversprache, sonst deutsch. Deshalb ohne Sperre.
- Alle anderen lassen `content_languages` leer.
- **Mutation nur in einer Sprache** (Schwäbisch): `server_languages = PackedStringArray("de")` bei der Mutation in der `info.tres`.
  In anderen Serversprachen wird sie nicht ausgewürfelt, das Menü zeigt es an.

## Inhalte für eine neue Sprache ergänzen

Die deutschen Inhalte stehen beim Minispiel selbst. Jede andere Sprache hat dafür JSON-Dateien in `locale/<Kennung>/content/`.
Das Spiel erkennt sie an den Dateien, am Code und an der `language.json` ändert sich nichts.

1. Vorlage: `tools/sprachen_inhalte.py en mongo_date --schreiben` (Kennung und Minispiel). Ist die Datei schon da, kommt nur Fehlendes dazu.
2. Ausfüllen (Aufbau unten). `""` heißt „noch nicht übersetzt“.
3. Prüfen: `tools/sprachen_pruefen.py`. Es meldet leere, doppelte, zu lange und zu wenige Einträge, falsche Platzhalter und Zeichen,
   die niemand tippen oder die Schrift nicht zeigen kann. `tools/sprachen_inhalte.py` zeigt den Stand.
4. Ansehen: `godot --path . -- --lang en --server-lang en`.

| Datei | Aufbau |
|---|---|
| `wissensabfrage.json` | `entries`: je Kennung der Frage `question`, `correct`, `wrong` (drei), bei Schätzfragen nur `question`. `de` ist die deutsche Frage zum Nachlesen: stehen lassen, daran merkt das Werkzeug, wenn sie sich ändert. `texts`: Kategorien und Einheiten |
| `mongo_date.json` | `texts`: deutscher Text → Übersetzung, wie bei den Texten der Oberfläche |
| `kritzel_raten.json` | `words`: Liste |
| `fast_typers.json` | `texts`: Liste, 140 bis 170 Zeichen |
| `spelling_bee.json` | `words`: je Stufe `"1"` bis `"6"` eine Liste; Aufnahmen daneben als `spelling_bee.bin` |
| `pointen_battle.json` | `prompts` (je eine Lücke `___`), `fallbacks`, `bot_answers` |
| `dateinamen_raten.json` | `files`: je Datei `name`, `truth` (Wahrheit), `art` (Motiv wie im Deutschen) und mindestens fünf `bluffs`; `spares`: Ersatz-Bluffs, die immer passen |

- In den fünf Listen-Spielen werden eigene Inhalte **geschrieben, nicht übersetzt**. Eine halbe Liste ist ein Fehler, denn das Spiel käme damit schon
  dran; eine leere Vorlage nicht.
- Tippbar sind a bis z und die üblichen Satzzeichen. Weitere Buchstaben der Sprache: `"letters": "éèç"` in derselben Datei.

Im Code liest `LanguageContent` (`core/language_content.gd`) die Dateien. Fehlt etwas oder passt es nicht, nimmt es von selbst die Ersatzsprache:

```gdscript
# Jeder liest für sich: eigene Sprache, sonst Serversprache, sonst Deutsch
LanguageContent.text("mongo_date", deutscher_text, GameManager.server_language)
LanguageContent.entry("wissensabfrage", frage["id"], frage, ["question", "correct", "wrong"], GameManager.server_language)
# Alle benutzen dasselbe: Serversprache, leer = die deutschen Inhalte des Minispiels
LanguageContent.read(GameManager.server_language, "kritzel_raten").get("words", [])
LanguageContent.path(GameManager.server_language, "spelling_bee.bin")
```

`entry` nimmt eine Frage nur ganz: Fehlt ein Feld, kommt alles aus der nächsten Sprache. Übersetzt wird beim Anzeigen auf dem eigenen Rechner; über
das Netz gehen Kennungen, keine Texte. Ein neues Sprachspiel wird in `tools/sprachen_inhalte.py` (`SHARED` oder `OWN`) eingetragen.

## Bilder und Filme

Menübilder (`assets/modi/`) und Lade-Clips (`assets/ladeclips/`) zeigen am besten keinen lesbaren Text, dann passt eine Datei für
alle Sprachen. Nur wo man den Modus ohne Text nicht versteht (Wissensabfrage, Fast Typers, Karten …), gibt es je Sprache eine eigene
Fassung. Sie liegt unter demselben Dateinamen im Ordner der Sprache, eingetragen wird nichts:

| | für alle (und Deutsch) | Englisch |
|---|---|---|
| Menübild | `assets/modi/wissensabfrage.webp` | `assets/modi/en/wissensabfrage.webp` |
| Lade-Clip | `assets/ladeclips/fast_typers.ogv` | `assets/ladeclips/en/fast_typers.ogv` |
| Vorschauvideo auf dem Server | `fast_typers.ogv` | `fast_typers_en.ogv` (Kennung klein geschrieben) |

Es zählt die **eigene Menüsprache**, nicht die Serversprache. Fehlt eine Fassung, kommt die Datei für alle. Im Ladescreen geht die eigene
Sprache vor: Server, Spiel, erst dann die Fassung für alle vom Server und aus dem Spiel. Bei einer Mutation gilt zuerst ihr eigener Clip.
Code: `Languages.localized`, `MinigameInfo.get_preview`, `LoadingClip.clip_path`.

**Für eine neue Sprache** (Beispiel `fr`):

1. Was fehlt, zeigt `ls assets/modi/en assets/ladeclips/en`: genau diese Dateien brauchen eine Fassung.
2. Aufnehmen wie sonst ([Bilder im Menü](framework.md#mutationen), [Lade-Clips](framework.md#lade-clips)), dazu Anzeige und Inhalte in der Sprache:
   `SPRACHE=fr tools/lade_clips.sh fast_typers` legt den Clip gleich nach `assets/ladeclips/fr/`; für Bilder
   `godot --path . --fixed-fps 30 res://tools/modus_schau.tscn -- --lang fr --server-lang fr --modus <id> --zeiten 3,8 --bilder ORDNER`,
   verkleinert auf 640×360 nach `assets/modi/fr/<id>.webp`.
3. `godot --headless --path . --import`; Bild und `.import` (darin `compress/mode=1`) bzw. Clip und `.uid` committen.
4. Jede Datei ansehen (kein deutsches Wort, nichts abgeschnitten), dann `tools/tests.sh sprachbilder ladeclips`.

**Neue Aufnahme eines Modus:** zuerst ohne Text versuchen, `OHNE_TEXT=1 tools/lade_clips.sh <id>` blendet Anzeigen und Schilder aus (Spielernamen
bleiben). Braucht der Modus seinen Text, alle Fassungen neu aufnehmen, sonst zeigen sie verschiedene Stände. Schilder, die im englischen Spiel ebenso heißen
(„DEM DEUTSCHEN VOLKE“ am Reichstag), dürfen bleiben.

## Werkzeuge und Tests

| Aufruf | Zweck |
|---|---|
| `tools/sprachen_sammeln.py` | Übersicht: Texte und Wörter je Bereich, zusammengesetzte (brauchen `tr()`) und unsichere |
| `tools/sprachen_sammeln.py en --bereich lobby [--schreiben]` | Fehlendes zeigen bzw. leer ergänzen |
| `tools/sprachen_sammeln.py --unsicher --bereich lobby` | Texte, bei denen das Werkzeug nicht weiß, ob sie jemand sieht: mit `tr()`, `Loc` oder `# loc` kenntlich machen |
| `tools/sprachen_inhalte.py [en mongo_date [--schreiben]]` | Stand der Inhalte bzw. Vorlage anlegen und ergänzen |
| `tools/sprachen_pruefen.py [--fehlend]` | prüft alle Sprachen samt Inhalten; Fehler machen den Standardlauf rot, Fehlendes und Verwaistes ist nur eine Meldung |
| `tools/ui_schau.tscn -- --bilder ORDNER --nur einstellungen --lang en` | Prüfbilder in einer Sprache |

`tools/sprachen_werkzeug_test.py` prüft die Werkzeuge, `tools/sprachen_test.tscn` das Spiel: Es legt Test-Sprachen nur als
Dateien unter `user://` an (auch kaputte) und wählt sie aus. `tools/sprachen_layout_test.tscn` prüft
in jeder übersetzten Sprache, dass in Modusauswahl, Abstimmung, Ladescreen, Spind, Shop und Battle Pass kein Name und keine
Beschreibung abgeschnitten ist (mit `-- --bilder ORDNER` samt Bildern), auch auf Deutsch.
`tools/sprachen_spiele_test.tscn` prüft dasselbe in den Minispielen, für die es schon eine Datei gibt ([oben](#anzeigen-eines-minispiels-übersetzen)). `tools/sprachen_lauf.sh` schickt zwei Clients
über das echte Netz dieselben Nachrichten, einer zeigt sie deutsch, einer englisch. `tools/sprachbilder_test.tscn` prüft, dass jeder die
[Bilder und Filme](#bilder-und-filme) seiner Sprache sieht und sonst die vorhandenen. Alles läuft im Standardlauf.

Das Zusammenspiel prüft `tools/sprach_partie_lauf.sh AUSGABEORDNER` (langer Lauf, gut zehn Minuten): eine ganze Partie mit allen sechs
Sprachspielen auf einem englischen Server, vier Bots mit abwechselnd deutschen und englischen Menüs. Jeder schreibt jeden sichtbaren Text
mit, `tools/sprach_partie.py` vergleicht ihn mit den Inhalten und sucht deutsche Reste beim englischen Client.
