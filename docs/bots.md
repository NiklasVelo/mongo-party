# Testbots (`--bot`) und ihre Stärke

Ein Bot ist ein eigener Client (`--bot`, meist `--headless`), der das Minispiel im Client-Code
selbst spielt. Der Server merkt davon nichts: Er sieht einen ganz normalen Spieler.
Bots sind Gäste ohne Konto; ein Server mit Konten lässt sie nur mit `--allow-bots` herein.

## Flags

| Flag | Wirkung |
|---|---|
| `--bot` | Client spielt automatisch |
| `--bot-staerke leicht\|mittel\|schwer` | gemeinsame Schwierigkeit, Standard `mittel` (= bisheriges Verhalten) |
| `--bot-fehler N` | nur Spelling Bee: Prozent falscher Wörter; überschreibt den Standard der Stärke |

Bots nehmen wie jeder Client `--lang ID` (eigene Sprache der Anzeigen) an. Was sie in den gemeinsamen Sprachspielen tippen und raten,
kommt aus der Serversprache (`--server-lang` am Server), unabhängig von `--lang` ([sprachen.md](sprachen.md#eigene-sprache-und-serversprache)).

Die Stärke gilt pro Bot-Prozess. Zentral gelesen wird sie in `core/bot_level.gd`
(`const BotLevel := preload("res://core/bot_level.gd")`). Ein Minispiel ruft nur den Helfer auf und
gibt dabei die Werte von „mittel“ an:

| Aufruf | leicht | mittel | schwer |
|---|---|---|---|
| `BotLevel.reaction(s)` – Wartezeit | ×1,6 | ×1 | ×0,6 |
| `BotLevel.aim_error(x)` – Zielfehler/Zeitstreuung | ×2 | ×1 | ×0,4 |
| `BotLevel.speed(v)` – Tempo | ×0,7 | ×1 | ×1,4 |
| `BotLevel.miss_percent(p)` – Fehlerquote (%) | ×1,75 | ×1 | ×0,4 |
| `BotLevel.hit_chance(c)` / `hits(c)` – Trefferquote | Verlustrest ×1,75 | wie angegeben | Verlustrest ×0,3 |

(Trefferquote 0,8 wird so leicht 0,65, schwer 0,94.) Neue Bots in anderen Minispielen sollen
dieselben Aufrufe benutzen, damit `--bot-staerke` überall dasselbe heißt.

## Was pro Minispiel gilt

| Minispiel | Wirkung der Stärke |
|---|---|
| Wissensabfrage | Bot kennt die Lösung (aus der Fragendatei, `QuestionBank.find`) mit 55 % (mittel; leicht ≈ 21 %, schwer ≈ 87 %), sonst rät er. Schätzfragen: nah an der Lösung, Streuung nach Stärke. Antwortzeit ×Reaktion. **Änderung zu vorher:** mittel antwortet jetzt etwas besser als reines Raten (vorher 25 % bei Auswahlfragen). |
| Spelling Bee | Tippt das Wort der Serversprache, ohne es zu hören. Fehlerquote 20 % (mittel; leicht 35 %, schwer 8 %), Startverzögerung und Tipptempo je nach Stärke. Falsch heißt: Ein Buchstabe fehlt oder ist ein anderer, er tippt gar nichts oder (nur bei deutschen Wörtern) der Anfang ist falsch groß/klein. Ausdrückliches `--bot-fehler` gilt unverändert. |
| Fast Typers | Tippt den Text der Serversprache. Tipptempo ×0,7 / ×1 / ×1,4, Vertipper 4 % (leicht 7 %, schwer 1,6 %). |
| Tasten-Duell | Drückintervall ×Reaktion, falsche Taste 8 % (mittel) skaliert. |
| Pferderennen | Tippverzögerung ×Reaktion. Es gibt keine Quoten (der Sieger ist rein zufällig), also tippt jeder Bot zufällig. |
| Klavier-Hero | Trefferquote 80 % (mittel; leicht 65 %, schwer 94 %), Zeitfehler ±35 ms/±50 ms nach Stärke. |
| Bodenlava | Bedenkzeit je Block 0,15–0,8 s ×Reaktion, dann springt er zu einem erreichbaren Block der nächsten Ebene (gern fest, nah und mit mehreren Auswegen) und lenkt in der Luft; Zielfehler ±0,35 m nach Stärke. Bricht das Ziel, wählt er neu. Einen Geysir auf einem Nachbarblock nimmt er mit, mit einem Gegner dicht unter sich stampft er beim Absprung in 35 % der Fälle. |
| Showdown | Reaktion nach „ZIEH!“ und Nachladepause ×Reaktion, Zielfehler nach Stärke. |
| Stichfest | Wartezeit vor Ansage und Karte ×Reaktion. Ansage: Summe der gemessenen Gewinnchancen aller Handkarten bei dieser Spielerzahl (`CardDeck.CHANCES`, Quelle `tools/stichfest_messung.gd`). Braucht der Bot noch Stiche, spielt er die schwächste Karte, die den Stich gerade gewänne (beim Anspielen die stärkste), sonst wirft er die stärkste ab, die nicht gewinnt. Dieselbe Wahl trifft der Server für Spieler, deren Zeit abläuft. |
| Mongo-Börse | Glaubt dem letzten Gerücht nach 0,4–1,2 s ×Reaktion (85 % nach Stärke): grün kauft, rot verkauft, gelb nach Münzwurf. Sonst alle 0,8–1,6 s ×Reaktion: Gewinn ab +20 % über dem Kaufkurs mitnehmen (50 %), ohne Aktien ab und zu auf gut Glück kaufen (12 %). |
| Kritzel-Raten | Ohne Stärke. Kritzelt Schleifen bzw. rät Wörter aus der Liste der Serversprache, die zu Länge und aufgedeckten Buchstaben passen. |
| Mongo Date | Ohne Stärke. Klickt nach 1,5 bis 5 s irgendeine Antwort. |
| Dateinamen-Raten | Schickt nach 2–7 s ×Reaktion einen vorbereiteten Bluff der Datei ab, jeder Bot nach seinem Platz einen anderen (sind es mehr Bots als Bluffs, teilen sich zwei eine Karte). Stimmt nach 2–6 s ×Reaktion ab: mit 40 % (nach Trefferquote) für die Wahrheit, die er in den eigenen Spieldateien nachschlägt, sonst für irgendeine Karte außer der eigenen. |
| Pointen-Battle | Schickt jede Pointe nach 2–7 s ×Reaktion ab, eine zufällige aus `BOT_ANSWERS` in `rules.gd`, bei anderer Serversprache aus `bot_answers` in `locale/<Kennung>/content/pointen_battle.json` (höchstens drei Wörter, passt also auch zur Mutation). Stimmt nach 1–4 s ×Reaktion für eine zufällige Seite. Kein Humor, nur Zufall. |
| Mongo-Taktik | Beim Einkaufen alle 0,4–0,9 s ×Reaktion eine Handlung (`taktik_bot.gd`, bekommt nur den Stand, den auch ein Spieler sieht): Fundstück zufällig wählen, freie Brettplätze mit den stärksten Helden füllen (Nahkämpfer vorn), tauschen, wenn Sterne, Preis und Banden zusammen besser werden, den Stärksten aufs Kraftfeld stellen, dann kaufen (bevorzugt, was er schon hat oder was eine Bande voller macht; Trefferquote 90 % nach Stärke), mit Gold ≥ 3 oft neu würfeln, sonst „Bereit“. Den Kampf steuert niemand. |
| Ritterturnier | Senkt die Lanze, wenn der Zeiger die Mitte kreuzt, mit einem Zeitfehler von bis zu ±0,08 s ×Zielfehler (mittel meist Treffer, ab und zu ein Volltreffer; leicht öfter Streifschüsse). Spätestens 0,15 s vor dem Zusammenstoß senkt er sie in jedem Fall. |
| Scharfschützen | Läuft von Deckung zu Deckung, nutzt erhöhte Stellungen, hält bei Sichtkontakt an (nicht durch Wände oder Mais), schießt, duckt sich 1–2 s und zieht vor der Zone nach innen. Reaktion und Zielfehler nach Stärke. |
| Kartrennen | Fährt der Mittellinie nach (kleiner fester Versatz). Leicht driftet nie, mittel nur in engen Kurven bis zum kleinen Boost, schwer in allen lohnenden Kurven bis zum großen. |
| Lasertag | Zielwahl nur unter sichtbaren Gegnern (Raycast). Ohne Sicht läuft der Bot zur letzten bekannten Position, danach zu zufälligen Startpunkten. Den Weg um Kisten, Säulen und Mauerwinkel sucht er in einem feinen Raster aus den Kollisionskörpern der Karte (`bot_paths.gd`); ein Ziel, das nur springend zu erreichen ist, gibt er auf. Reaktionszeit und Zielwackeln nach Stärke. |
| Mongo-Mechs | Läuft auf den nächsten Gegner zu, hält Abstand passend zur Waffe und schießt nur bei freier Bahn. Drehen des Oberkörpers und Pausen des Arms ×Reaktion, Streuung ×Zielfehler; leicht wartet nach jedem Schuss länger (Pause ×1,6), schwer hält auf bewegte Ziele zum Teil vor (60 %). |
| Mongo-Panzer | Direkter Schuss bei freier Linie, sonst Suche über 240 Winkel mit bis zu zwei Abprallern (nie, wenn er sich selbst oder einen Teamkameraden zuerst träfe). Weicht Geschossen seitlich aus, meidet Minen, fährt per Breitensuche zum nächsten Gegner, legt in dessen Nähe ab und zu eine Mine. Schussabstand ×Reaktion, Zielfehler nach Stärke. |
| Piratenschiffe | Laufen über das Deck zu ihrer Station. Steuer (Erster der Mannschaft): auf den nächsten Gegner zu, ab 110 m breitseits drehen, 28–55 m Abstand, Inseln und Rand umfahren. Ab 4 Mann der Dritte im Ausguck. Kanoniere: Kanone auf der Seite des nächsten Gegners, zielen mit Vorhalt, feuern nach dem Nachladen. Allein: Steuer, bei Gegner in Reichweite zur Kanone und zurück. Gegner an Bord (oder an Land): Station loslassen, hinlaufen, Schwert. Verhakt mit einem fremden Schiff: alle außer dem Ersten entern. An Land: aufs nächste Schiff springen; nie ins Wasser. Pausen ×Reaktion, Zielfehler nach Stärke. |
| Tung Tung Tung Sahur | Jäger läuft zum nächsten sichtbaren Gejagten (Raycast gegen Säulen/Wände), sonst zur letzten gesehenen Stelle, danach zu zufälligen Punkten der Bahn. Reaktionszeit nach dem Sichten und Schlagfehler nach Stärke. Gejagte holen Kisten auf dem Bahnsteig, werfen/legen Fallen und zünden bei Nähe den Boost. |
| Mongo Fighters | Wählt einen zufälligen Helden. Läuft zum Gegner, schlägt in Reichweite nach kurzer Überlegung (×Reaktion) zu, blockt, wenn der Gegner ausholt (Chance 35 % mittel, nach Trefferquote), springt über Bodenwellen, duckt sich unter Geschossen; Spezialangriff passend zur Art (Feuerball aus der Distanz, Blitzschritt aus mittlerer Entfernung). |
| Kaiju-Alarm | Monster: läuft zum nächsten großen Haus und haut darauf, stampft bei Armee in der Nähe, Strahl auf Fahrzeuge (mit Vorhalt um die Ladezeit) oder eine Häuserreihe; Wartezeit ×Reaktion, Zielfehler nach Stärke. Armee: startet zuerst den Mecha, steigt in freie Panzer und Jets, sucht sonst einen Platz mit freier Sicht im Ring um das Monster (Wegpunkte über die Straßenkreuzungen) und schießt nach einer Reaktionszeit; Zielfehler nach Stärke. Weicht dem angekündigten Strahl zur Seite aus (70 % mittel, nach Trefferquote; Reaktion 0,12–0,5 s ×Reaktion). |

| Leck im U-Boot | Bedenkzeit nach dem Alarm (0,5–3 s) ×Reaktion. Danach ein zufälliger Raum (30 % bleiben, wenn sie schon in einem stehen), Weg über die Mittellinie durch die Gänge. Dort schätzen sie die Anzeichen für den Druck ein und liegen in 15 % (×Fehlerquote) eine Stufe daneben; ab geschätzt 2 wechseln sie zu 70 % (Trefferquote) einmal den Raum, zu 20 % drehen sie am Ventil. |
| Brückenbauer | Baut alle 0,5–1,4 s ×Reaktion ein Teil einer von drei Fachwerkbrücken (`Rules.bot_plan`), am Ende eine Probefahrt. Rampen bauen sie nie. Im Team-Modus bauen alle Bots eines Teams dieselbe Brücke und lassen aus, was schon steht. |
| Rocket Mongos | Mittel wie vor der Stärke. Leicht: sieht den Ball 0,3 s später (kein Vorhalt), zielt bis 1,6 m daneben, 72 % Gas, Boost erst ab 60 im Tank. Schwer: Boost ab 4 im Tank und schon auf 9 m, bremst auch vor einem rollenden Ball für die Kurve. In je 30 Partien gegen Mittel gewann Schwer 18 zu 7 (1 gegen 1), 18 zu 11 (2 gegen 2) und 21 zu 6 (3 gegen 3), Leicht 0 zu 29, 5 zu 20 und 2 zu 23. |
| Mongo-Imbiss | Klickt alle 0,3–0,6 s ×Reaktion das nächste fehlende Gericht des vordersten Kunden (4 % daneben). Ratten in der eigenen Bude: alle 0,25–0,45 s ×Reaktion eine wegklicken. Alle 2–4 s mit 50 % Ratten an den reichsten Gegner, wenn die Wartezeit um ist, das Geld reicht und der Gegner mindestens 10 T hat. |
| Mongo-Küche | Entscheidet alle 0,25 s ×Reaktion neu, Abstand zwischen zwei Griffen 0,45 s ×Reaktion. Jeder Bot baut auf seiner eigenen Ablage eine Bestellung (die n-te nach Ablaufzeit, n = sein Platz in der Küche): Teller holen, fehlende Zutat aus der Kiste, schneiden bzw. auf den Herd, aufs eigene Teller, fertig zur Ausgabe; nimmt Fertiges von anderen Stationen mit, wirft Verbranntes und Unbrauchbares weg. Weicht der Insel über die Durchgänge aus und wartet bei den Eisschollen am offenen Spalt. |
| Schleuder-Mongos | Wartet 1–2,5 s ×Reaktion, zielt auf einen zufälligen stehenden Pokal oder eine TNT-Kiste: zufälliger Winkel (0,2–1,0), Kraft aus der Wurfparabel (ohne Hindernisse), Winkel ±0,025 rad und Kraft ±2,5 %, beides ×Zielfehler. |
| Chaos-Minigolf | Schlägt 0,7–1,8 s ×Reaktion, nachdem sein Ball liegt. Zielt auf den weitesten Wegpunkt der Bahn (oder das Loch), den er ohne Bande, Pfosten und Lava dazwischen erreicht (`bot_shot` in `golf_course.gd`); sonst zurück zum letzten Wegpunkt. Kraft aus der Rollformel für die Strecke, am Looping immer voll. Öffnungen im Reichstag zählen wie Lava; liegt er dort ohne freien Wegpunkt, sucht er rundum eine Stelle, von der es weitergeht (`_way_out`). Auf Schrägen rechnet er den nötigen Schwung dazu (`_climb`), vor den Abstimmungstüren wartet er, bis sie bei Ankunft offen sind (`doors_ready`). Feuerbalken und Stampfblöcke im Drachenschloss kennt er nicht (schlägt einfach, prallt ab und versucht es neu); im Feuerbalken-Saal führen seine Wegpunkte außen am Rand vorbei. Richtung ±0,05 rad und Kraft ±6 % ×Zielfehler. |
| Sand Run | Plant bei jedem neuen Feld (`sand_bot.gd`): Für jeden der acht Nachbarn probiert er bis zu vier Wege aus, 14 Felder weit (durch ×Reaktion geteilt: leicht 9, schwer 23), ohne ein Feld zweimal und ohne Kehrtwende, und nimmt den längsten; dazu gern geradeaus, an Löchern entlang, dorthin, wo mehr Sand liegt, und nicht dicht an andere heran. Bleiben keine fünf Schritte und ist der Sprung geladen, springt er auf ein größeres Stück. Im Fallen steuert er die nächste Ebene an. Streuung der Wertung ×Zielfehler. |
| Schwerkraft-Billard | Sobald nachgeladen, nach 0,3–1,2 s ×Reaktion: rechnet je 3 Kandidaten pro Tick 2,5 s voraus (`score_shot` in `billard_space.gd`, alle Monde, Planeten, Sonne): je drei Richtungen auf die drei Gegner, die der Sonne am nächsten sind (Treffpunkt auf der sonnenabgewandten Seite), und drei weg von der Sonne, je mit voller und 65 % Kraft. Gegner in der Sonne +8, eigener Mond −10, Teamkollege −6, Gegner im Sog oder näher an der Sonne etwas. Richtung ±0,04 rad und Kraft ±5 % ×Zielfehler. |
Alle anderen Minispiele haben Bots wie bisher, ohne Stärke.

## Testen

```
tools/test_run.sh OUT PORT MINISPIEL BOTS SEKUNDEN     # Bots bekommen kein --bot-staerke
```
Für eine Stärke den Bot-Start um `--bot-staerke schwer` ergänzen (z. B. über `EXTRA="--bot-staerke schwer"`:
`test_run.sh` reicht `$EXTRA` an alle Instanzen weiter, `zwoelf_lauf.sh` nur an den Server).

## Absprache mit Josh nötig (nicht Teil dieser Stärke-Änderung)

Damit man später in normalen Runden Bots als Gegner dazuholen kann (ohne dass jemand extra
Bot-Prozesse starten muss), sind größere Umbauten nötig, die zuerst mit Josh besprochen werden:

1. **Bewegungsautorität.** Figuren bewegen sich client-autoritativ; der Server prüft nur
   grob. Virtuelle Bots im Server bräuchten serverseitige Bewegung/Physik pro Minispiel.
2. **Virtuelle Peer-IDs.** Bots haben heute eine echte ENet-Verbindung. Server-Bots brauchen
   eigene IDs (Lobby, Teams, Zuschauer, Reconnect, `rpc`-Absender) ohne Kollision mit echten Peers.
3. **Trennung von Bot- und Client-Logik.** Der Bot-Code steckt in jedem Minispiel-Client
   (`_bot_tick`, `bot_brain`, Rendern, Eingabe). Für Server-Bots muss die Entscheidung
   (Eingabe erzeugen) vom Client (Kamera, HUD, Sound) getrennt werden, z. B. eine Bot-Klasse je
   Minispiel mit der Schnittstelle „Zustand rein, Eingabe raus“.
4. **Highscores und Erfolge mit Bots.** Bots dürfen keine ewigen Rekorde, Erfolge, Freischaltungen
   oder Spieler-Profile verändern; Rundenpunkte und Platzierung mit Bots (Gleichstand, Teamgrößen,
   `min_players`) müssen festgelegt werden.
5. **Schummeln.** Einige Bots kennen versteckte Information (Verstecken-Bots kennen die Verstecke,
   Wissensabfrage-Bots die Lösung). Für echte Gegner braucht es ehrliche Sicht-/Wissensgrenzen.
6. **Minispiele ohne brauchbare Bots** (Jump and Run, Plattform-Fallen nur oben, Verstecken).
7. **Zahl der Spieler.** Bots füllen Plätze auf: Wie mit `max_players`, Teams (nur gleich große)
   und dem Wertungs-/Punkteschema umgehen?
