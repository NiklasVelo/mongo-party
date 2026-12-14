# Testbots (`--bot`) und ihre Stärke

Ein Bot ist ein eigener Client (`--bot`, meist `--headless`), der das Minispiel im Client-Code
selbst spielt. Der Server merkt davon nichts: Er sieht einen ganz normalen Spieler.
Bots sind Gäste ohne Spieler-ID (`--with-uid` ändert das).

## Flags

| Flag | Wirkung |
|---|---|
| `--bot` | Client spielt automatisch |
| `--bot-staerke leicht\|mittel\|schwer` | gemeinsame Schwierigkeit, Standard `mittel` (= bisheriges Verhalten) |
| `--bot-fehler N` | nur Spelling Bee: Prozent falscher Wörter; überschreibt den Standard der Stärke |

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
| Wissensabfrage | Bot kennt die Lösung (aus der Fragendatei, `QuestionBank.find_by_text`) mit 55 % (mittel; leicht ≈ 21 %, schwer ≈ 87 %), sonst rät er. Schätzfragen: nah an der Lösung, Streuung nach Stärke. Antwortzeit ×Reaktion. **Änderung zu vorher:** mittel antwortet jetzt etwas besser als reines Raten (vorher 25 % bei Auswahlfragen). |
| Spelling Bee | Fehlerquote 20 % (mittel; leicht 35 %, schwer 8 %), Startverzögerung und Tipptempo je nach Stärke. Ausdrückliches `--bot-fehler` gilt unverändert. |
| Fast Typers | Tipptempo ×0,7 / ×1 / ×1,4, Vertipper 4 % (leicht 7 %, schwer 1,6 %). |
| Tasten-Duell | Drückintervall ×Reaktion, falsche Taste 8 % (mittel) skaliert. |
| Pferderennen | Tippverzögerung ×Reaktion. Es gibt keine Quoten (der Sieger ist rein zufällig), also tippt jeder Bot zufällig. |
| Klavier-Hero | Trefferquote 80 % (mittel; leicht 65 %, schwer 94 %), Zeitfehler ±35 ms/±50 ms nach Stärke. |
| Showdown | Reaktion nach „ZIEH!“ und Nachladepause ×Reaktion, Zielfehler nach Stärke. |
| Stichfest | Wartezeit vor Ansage und Karte ×Reaktion. Ansage: Skull King, Piraten und Trumpf ab 8 zählen als ein Stich, andere Zahlen ab 11 als halber. Braucht der Bot noch Stiche, spielt er die stärkste erlaubte Karte, sonst die schwächste (Wal und Kraken gelten als schwächste Karten und werden so losgeworden; dieselbe Wahl trifft der Server für Spieler, deren Zeit abläuft). |
| Mongo-Börse | Alle 0,6–1,5 s ×Reaktion ein Auftrag. Glaubt frischen Gerüchten (85 %): kauft bei „steigt“ so viel wie geht, verkauft bei „fällt“ alles. Verkauft bei einer Crash-Warnung die betroffene Aktie (80 %). Löst zwischen 20 und 60 s einen Crash auf die Aktie aus, die die anderen am meisten halten und er selbst nicht. Sonst kauft oder verkauft er zufällig. Trefferquoten nach Stärke. |
| Pointen-Battle | Schickt jede Pointe nach 2–7 s ×Reaktion ab, eine zufällige aus `BOT_ANSWERS` in `rules.gd` (höchstens drei Wörter, passt also auch zur Mutation). Stimmt nach 1–4 s ×Reaktion für eine zufällige Seite. Kein Humor, nur Zufall. |
| Mongo-Taktik | Beim Einkaufen alle 0,5–1,1 s ×Reaktion eine Handlung: erst freie Brettplätze mit Helden von der Bank füllen (Nahkämpfer vorn), dann kaufen (bevorzugt, was er schon hat, für Sterne; Trefferquote 90 % nach Stärke), mit Gold ≥ 3 manchmal neu würfeln, sonst „Bereit“. Den Kampf steuert niemand. |
| Ritterturnier | Senkt die Lanze, wenn der Zeiger die Mitte kreuzt, mit einem Zeitfehler von bis zu ±0,08 s ×Zielfehler (mittel meist Treffer, ab und zu ein Volltreffer; leicht öfter Streifschüsse). Spätestens 0,15 s vor dem Zusammenstoß senkt er sie in jedem Fall. |
| Scharfschützen | Zielt nur auf Gegner mit freier Sichtlinie (Raycast gegen das Level); sieht er niemanden, schaut er nach 0,5 s neu. Zielfehler und Schussabstand nach Stärke. |
| Lasertag | Zielwahl nur unter sichtbaren Gegnern (Raycast). Ohne Sicht läuft der Bot zur letzten bekannten Position, danach zu zufälligen Startpunkten (Wegpunkte der Karte). Reaktionszeit und Zielwackeln nach Stärke. |
| Mongo-Panzer | Direkter Schuss bei freier Linie, sonst Suche über 240 Winkel mit bis zu zwei Abprallern (nie, wenn er sich selbst oder einen Teamkameraden zuerst träfe). Weicht Geschossen seitlich aus, meidet Minen, fährt per Breitensuche zum nächsten Gegner, legt in dessen Nähe ab und zu eine Mine. Schussabstand ×Reaktion, Zielfehler nach Stärke. |
| Piratenschiffe | Steuermann: in die Schatzbucht und um die Insel kreisen, Gegnern in 32 m die Breitseite zeigen, Truhen in der Nähe holen, Felsen und Insel meiden. Kanoniere: laden, zielen mit Vorhalt, feuern nur im Schwenkbereich; entern längsseits liegende Gegner (45 % alle 2 s), plündern, wehren Enterer ab. Lade- und Hiebpausen ×Reaktion, Zielfehler nach Stärke. |
| Tung Tung Tung Sahur | Jäger läuft zum nächsten sichtbaren Gejagten (Raycast gegen Säulen/Wände), sonst zur letzten gesehenen Stelle, danach zu zufälligen Punkten der Bahn. Reaktionszeit nach dem Sichten und Schlagfehler nach Stärke. Gejagte holen Kisten auf dem Bahnsteig, werfen/legen Fallen und zünden bei Nähe den Boost. |
| Mongo Fighters | Wählt einen zufälligen Helden. Läuft zum Gegner, schlägt in Reichweite nach kurzer Überlegung (×Reaktion) zu, blockt, wenn der Gegner ausholt (Chance 35 % mittel, nach Trefferquote), springt über Bodenwellen, duckt sich unter Geschossen; Spezialangriff passend zur Art (Feuerball aus der Distanz, Blitzschritt aus mittlerer Entfernung). |
| Kaiju-Alarm | Monster: läuft zum nächsten großen Haus und haut darauf, stampft bei Armee in der Nähe, Strahl auf Fahrzeuge oder eine Häuserreihe; Wartezeit ×Reaktion, Zielfehler nach Stärke. Armee: startet zuerst den Mecha, steigt in freie Panzer und Jets, sucht sonst einen Platz mit freier Sicht im Ring um das Monster (Wegpunkte über die Straßenkreuzungen) und schießt nach einer Reaktionszeit; Zielfehler nach Stärke. |

| Leck im U-Boot | Bedenkzeit nach dem Alarm (0,5–3 s) ×Reaktion. Danach ein zufälliger Raum (30 % bleiben, wenn sie schon in einem stehen), Weg über die Mittellinie durch die Gänge. |
| Brückenbauer | Alle 0,6–1,5 s ×Reaktion ein Klick: erst eine von drei tragfähigen Bauweisen fertig bauen, dann Angesägtes reparieren, danach mit 30 % ein zufälliges heiles Teil eines Gegners ansägen (nicht in den ersten 15 s und nicht in den letzten 9 s). |
| Mongo-Imbiss | Alle 0,6–1,4 s ×Reaktion ein Klick: Kammerjäger bei Ratten (80 %), Zutaten nachkaufen unter 6 Portionen (90 %, nicht kurz vor Schluss). Alle 5–8 s Preis anpassen (nicht während Werbung oder Ratten): verkauft er mehr als 110 % seines gerechten Anteils, 1 T teurer (bis 9), unter 60 % 1 T billiger (ab 3). Werbung im Mittagsansturm oder ab 150 T (50 %). Ab 25–70 s alle 25–50 s Ratten an den reichsten Gegner ohne Ratten und Schutz, wenn der mehr hat als er selbst. |
| Mongo-Küche | Entscheidet alle 0,25 s ×Reaktion neu, Abstand zwischen zwei Griffen 0,45 s ×Reaktion. Jeder Bot baut auf seiner eigenen Ablage eine Bestellung (die n-te nach Ablaufzeit, n = sein Platz in der Küche): Teller holen, fehlende Zutat aus der Kiste, schneiden bzw. auf den Herd, aufs eigene Teller, fertig zur Ausgabe; nimmt Fertiges von anderen Stationen mit, wirft Verbranntes und Unbrauchbares weg. Weicht der Insel über die Durchgänge aus und wartet bei den Eisschollen am offenen Spalt. |
| Schleuder-Mongos | Wartet 1–2,5 s ×Reaktion, zielt auf einen zufälligen stehenden Pokal: zufälliger Winkel (0,2–1,0), Kraft aus der Wurfparabel (ohne Hindernisse), Winkel ±0,025 rad und Kraft ±2,5 %, beides ×Zielfehler. |
| Chaos-Minigolf | Schlägt 0,7–1,8 s ×Reaktion, nachdem sein Ball liegt. Zielt auf den weitesten Wegpunkt der Bahn (oder das Loch), den er ohne Bande, Pfosten und Lava dazwischen erreicht (`bot_shot` in `golf_course.gd`); sonst zurück zum letzten Wegpunkt. Kraft aus der Rollformel für die Strecke, am Looping immer voll. Richtung ±0,05 rad und Kraft ±6 % ×Zielfehler. |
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
