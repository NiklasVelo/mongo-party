# Versteht man einen Modus beim ersten Mal?

Stand: 24.12.2026. Anlass ist die Rückmeldung von Niklas' Bruder nach seiner ersten Partie:

> „Es ist absolut unmöglich rechtzeitig die Regeln von einem Modus durchzulesen, in der partie ist man dann aufgeschmissen,
> wenn es nicht etwas super simples ist. Ritterturnier hat das ehrlicherweise perfekt gelöst“

Ziel: Wer einen Modus zum ersten Mal spielt, versteht ihn durch Ausprobieren, ohne Regeltext zu lesen. Der Baustein für
Probephasen ist `minigames/shared/practice.gd` ([framework.md](framework.md#probephase)). Grundlage der Einschätzung sind Code,
Doku und Hinweise jedes Modus sowie [konzept-verstaendlichkeit.md](konzept-verstaendlichkeit.md), nicht Spielen mit Neulingen.

## Wann welche Lösung passt

- **Probephase**, wenn ein früher Fehler das Aus bedeutet und man danach lange zuschaut. Sie ist kurz, alle machen mit, nichts zählt.
- **Führung in der echten Runde** (Wegweiser, nächster Schritt, Erklärung, wenn eine Regel greift: `game_help.gd`), wenn man
  weiterspielt oder wiederkommt. Eine Probe wäre dort nur Wartezeit.
- **Nichts**, wenn die ersten Sekunden sich selbst erklären oder der erste Durchgang schon wie eine Probe wirkt.

## Alle Modi

„Fehler“: Was kostet ein Anfängerfehler? Paket 1 bis 6 sind umgesetzt (fett).

| Modus | Sofort klar? | Fehler | Woran es hakt | Lösung |
|---|---|---|---|---|
| Plattform-Fallen | ja | Schicht tiefer | – | bleibt: drei Schichten und zwei Durchgänge verzeihen genug |
| Wissensabfrage | ja | 1 von 3 Leben | – | bleibt |
| Lampenfieber | ja | raus | Ein Fehler reicht, aber Stufe 1 hat nur 2 Lampen | bleibt |
| Scharfschützen | ja | raus im Durchgang | – | bleibt (wird gerade woanders bearbeitet) |
| Jump and Run | ja | zurück zur Fahne | – | bleibt (wird gerade woanders bearbeitet) |
| Flieger | teils | raus | Mausflug, Trefferzonen | bleibt auf Wunsch, wie es ist |
| Sumo-Ring | ja | raus im Durchgang | – | bleibt |
| Verstecken | teils | gefunden, sucht mit | Dass man sich verwandeln muss, steht im Hinweis; 20 s Versteckzeit sind Übung genug | bleibt |
| Malerei-Arena | ja | nichts | – | bleibt |
| Kartrennen | ja | Zeit | Driften entdeckt man nebenbei | bleibt |
| Bodenlava | ja | raus | Umgebaut (#3023): Stampfen und Geysir erklären sich durch Hinweise im Moment, 12 s ohne Lava zum Üben | bleibt |
| **Heiße Kartoffel** | fast | raus | Wer sie zuerst bekommt, weiß nicht, dass Berühren hilft | **Paket 2:** zwei Wellen Übungskartoffeln, die nur verpuffen; jeder hat einmal eine |
| Kritzel-Raten | ja | nichts | – | bleibt |
| **Spelling Bee** | nein | raus, oft minutenlang | Wort kommt nur als Ton, Groß/klein zählt, wenig Zeit | **Paket 1:** Probewort, alle tippen gleichzeitig |
| Klavier-Hero | ja | Punkte | – | bleibt |
| Fast Typers | ja | Zeit | – | bleibt |
| **Showdown** | nein | Turnier vorbei | Zu früh ziehen verliert; zwei Tasten in der richtigen Reihenfolge | **Paket 1:** Schießbude, jeder zieht auf einen Holzcowboy |
| **Seifenkistenrennen** | fast | Zeit | Anschieben am Start | **Paket 4:** großes Tastenbild, das im richtigen Takt gedrückt wird, bis die Kiste rollt |
| Lasertag | ja | kurz weg | – | bleibt |
| **Sniper vs Runner** | teils | raus im Durchgang | Runner sehen das Ziel nicht, Sniper kennen das Kar98k nicht | **Paket 3:** Wegweiser „ZIEL“, bis man einmal dort war; drei Zielscheiben für Sniper in den 4 s vor dem Durchgang, bis eine getroffen ist |
| Tasten-Duell | ja | nichts | – | bleibt |
| Oinkspiel | ja | nichts | – | das Einpegeln ist die Probe |
| Mongo Date | ja | nichts | – | bleibt |
| **Mongo Royale** | teils | raus | Viele Systeme auf einmal: abspringen, plündern, Zone, heilen | **Paket 6:** immer nur der nächste Schritt, in dem Moment, in dem er dran ist |
| **Woolblock** | fast | raus | Beim ersten Ansagen weiß man nicht, was mit den anderen Blöcken passiert | **Paket 1:** ein Probedurchgang mit Wegweiser, wer fällt, kommt zurück |
| Pferderennen | ja | nichts | – | bleibt |
| **Tung Tung Tung Sahur** | teils | raus | Klar, wovor man wegläuft; Kisten und Fallen findet kaum einer | **Paket 3:** Wegweiser zur nächsten Kiste, dann die Taste für die Falle, bis man die erste benutzt hat |
| **Kaiju-Alarm** | teils | kommt wieder | Fahrzeuge übersieht man | **Paket 3:** ein Wegweiser zum nächsten freien Fahrzeug, bis man das erste Mal eingestiegen ist |
| Mongo-Panzer | fast | raus im Durchgang | Abpraller und Minen; die Ziellinie zeigt sie schon | bleibt: drei Durchgänge |
| Ritterturnier | ja | – | – | Vorbild, bleibt unverändert |
| **Liga der Mongos** | nein | kommt wieder | Laufen mit Rechtsklick, vier Fähigkeiten, eigenes Team unklar | **Paket 5:** immer nur der nächste Schritt: hierhin laufen, diesen Gegner angreifen, diese Taste halten, erst der Turm |
| **Mongo Fighters** | nein | Turnier vorbei | Vier Angriffs- und Blocktasten, der Hinweis zeigt nur zwei | **Paket 1:** Übungskampf am Sandsack mit vier Schritten |
| **Kissenschlacht** | fast | raus im Durchgang | Der Farbring unter den Figuren („Zerzaust“) | **Paket 4:** Beim ersten gelben Ring pulsiert der eigene, dazu ein Satz, was die Farbe heißt |
| **Rocket Mongos** | fast | nichts | Welches Tor ist meins? | **Paket 4:** Wegweiser „HIER REIN“ auf dem gegnerischen Tor, bis man den Ball einmal dorthin gestoßen hat |
| Flugzeuge abschießen | teils | nichts | Vorhalt | bleibt auf Wunsch, wie es ist |
| **Mongo-Mechs** | fast | Punkte | Nach dem Bauen kennt man die eigenen Tasten nicht | **Paket 4:** Klick aufs Teil führt es vor und nennt die Taste; im Kampf stehen die Tasten da, bis jede einmal benutzt ist |
| **Piratenschiffe** | nein | raus | Sechs Stationen, Schwert, Entern; Sprung ins Wasser tötet | **Paket 2:** Hafenmanöver vor Anker, jeder schießt mit einer Kanone ein Floß ab |
| **Stichfest** | nein | Punkte | Ansage, Bedienen, Trumpf und Sonderkarten zugleich | **Paket 2:** Übungsdurchgang mit zwei Karten: ansagen, bedienen, trumpfen |
| **Leck im U-Boot** | nein | raus nach 14 s | Dass Tropfen und Strahlen etwas bedeuten, merkt man erst beim Absaufen | **Paket 1:** Probealarm mit allen vier Stufen |
| Mongo-Börse | fast | Geld | Ein Knopf, die erste Erklärung steht | bleibt |
| Brückenbauer | teils | Platz | Dreiecke; es gibt schon die Probefahrt | bleibt |
| Pointen-Battle | ja | nichts | – | bleibt |
| **Mongo-Imbiss** | fast | Geld | Die Runde dauert nur 60 s, da bleibt kaum Zeit zum Lernen | **Paket 3:** eine Punktelinie vom Kunden zum richtigen Knopf, bis der erste bedient ist; Pfeil auf „Ratten verjagen“ bei den ersten Ratten |
| **Mongo-Küche** | nein | Zeit fürs Team | Kette Zutat, Brett, Herd, Teller, Ausgabe | **Paket 2:** Probegericht, ein Pfeil führt jeden durch die ganze Kette, die Küche steht still |
| **Mongo-Taktik** | teils | Kampf | Auto-Battler kennt nicht jeder | **Paket 3:** im ersten Einkauf drei Schritte zum Abhaken: kaufen, aufs Brett ziehen, „Bereit“; ein Zeiger zeigt, wo |
| Schleuder-Mongos | ja | Schuss | – | bleibt |
| Chaos-Minigolf | ja | Schlag | – | bleibt |
| U-Boot im Dunkeln | ja | kurz weg | – | bleibt, Maßstab |
| **Schwerkraft-Billard** | fast | kurz weg | Der gestrichelte Sog-Ring | **Paket 4:** Pfeil nach außen, wenn man hineingerät, bis man sich einmal herausgeschossen hat |
| Sand Run | ja | Ebene tiefer | – | bleibt: drei Ebenen verzeihen genug |

## Paket 1 (umgesetzt)

| Modus | Dauer höchstens | Was man tut |
|---|---|---|
| Showdown | 16 s, früher nach zwei Treffern aller | An einer Schießbude warten, bei „ZIEH!“ ziehen, treffen. Zu früh: rotes Kreuz und der Satz, dass man im Duell verloren hätte. |
| Mongo Fighters | 22 s, früher, wenn alle fertig sind | Mit dem gewählten Helden am Sandsack Schlag, starken Schlag und Spezial landen, dann blocken, wenn er zurückschwingt. |
| Woolblock | 12 s | Ein Durchgang mit Wegweiser zur Farbe. Wer fällt, sieht es und steht gleich wieder oben. |
| Leck im U-Boot | 19 s | Probealarm: Die Räume haben alle vier Stufen, der schlimmste läuft voll. |
| Spelling Bee | rund 13 s | Ein leichtes Wort mit großem Anfang, alle tippen gleichzeitig, 4 s mehr Zeit. |

Dazu kommt danach je 1,6 s „Jetzt gilt's!“. Kennt jeder den Modus, gibt es nichts davon.

## Paket 2 (umgesetzt)

| Modus | Dauer höchstens | Was man tut |
|---|---|---|
| Heiße Kartoffel | 18 s | Zwei Wellen Übungskartoffeln für je die Hälfte der Spieler, Neulinge zuerst. Ein Pfeil zeigt, wen man berühren kann. Weitergegeben: Haken. Verpufft sie bei einem: Kreuz, man bleibt dabei. |
| Stichfest | 22 s, früher, wenn alle fertig sind | Jeder für sich, die anderen haben schon gelegt: Ansage 0, 1 oder 2, dann ein Stich zum Bedienen und einer für den Trumpf. Es ist immer genau ein Stich, also zeigt die Abrechnung sofort, ob die Ansage stimmt. |
| Mongo-Küche | 22 s, früher, wenn alle serviert haben | Jeder macht für sich ein Käsebrötchen: Käse holen, schneiden, auf den Teller, zur Ausgabe. Ein Pfeil zeigt auf die nächste Station. |
| Piratenschiffe | 20 s, früher, wenn alle getroffen haben | Hafenmanöver vor Anker: zur Kanone laufen, sie nehmen, zielen, ein Floß versenken. Wer ins Wasser springt, erfährt, dass er im Kampf tot wäre. |

Anders als zuerst vorgeschlagen:

- **Heiße Kartoffel:** mehrere Kartoffeln zugleich statt einer nach der anderen, sonst wartet bei zwölf Spielern fast jeder.
- **Stichfest:** zwei Karten statt einer. Mit einer Karte sieht man entweder Bedienen oder Trumpf, und die Ansage wäre geraten.
- **Mongo-Küche:** Was auf den Stationen liegt, führt der eigene Rechner. So stehen nicht sechs Neulinge vor drei Brettern an.
- **Piratenschiffe:** ein Treffer je Spieler statt je Mannschaft, sonst schießt einer, und fünf schauen zu. Entern und Schwert werden weiter
  erklärt, wenn sie zum ersten Mal vorkommen.

## Paket 3 (umgesetzt)

Führung in der echten Runde statt einer Probe ([framework.md](framework.md#hilfen-im-spiel), „Führung für Neulinge“). Sie steht nur bei dem, der den Schritt
noch nie getan hat, geht mit ihm weg und kommt nie wieder. Die Runde wird nicht länger, Regeln und Punkte bleiben gleich.

| Modus | Was man sieht | Weg, sobald |
|---|---|---|
| Kaiju-Alarm | Pfeil zum nächsten freien Fahrzeug, daneben die Taste zum Einsteigen | man das erste Mal in einem sitzt |
| Sniper vs Runner | Runner: „ZIEL“ über dem Rohbau. Sniper: drei Zielscheiben vor dem Durchgang, dazu erst „zielen“, dann „schießen“ | man im Ziel war bzw. eine Scheibe getroffen hat |
| Tung Tung Tung Sahur | „KISTE“ über der nächsten vollen Kiste, danach die Taste für Netz oder Falle | die erste Falle benutzt ist |
| Mongo-Imbiss | Punktelinie vom Kunden zum richtigen Knopf; bei den ersten Ratten ein Pfeil auf „Ratten verjagen“ | der erste Kunde bedient ist bzw. die Ratten weg sind |
| Mongo-Taktik | drei Schritte zum Abhaken, der Zeiger geht mit: Karte, Bank zum Brett, „Bereit“ | man „Bereit“ gedrückt hat |

Anders als zuerst vorgeschlagen:

- **Kaiju-Alarm:** ein Pfeil statt der bisherigen drei, und nur für Neulinge. Vorher sah sie jeder 20 s lang und musste sich eins aussuchen.
- **Sniper vs Runner:** Zielscheiben vor jedem Durchgang, in dem man das erste Mal Sniper ist, nicht nur vor dem ersten: Wer erst im zweiten dran ist, kennt
  das Gewehr dann auch noch nicht.
- **Mongo-Imbiss:** Die Punktelinie ersetzt die Karte mit drei Regeln. Sie lag genau über den Kunden, und die Runde dauert nur 60 s.
- **Mongo-Taktik:** „kaufen“ ist erst mit vier Helden (oder ohne Gold) abgehakt, sonst schickt die Führung einen Neuling mit einem einzigen in den Kampf.

## Paket 4 (umgesetzt)

Führung in der echten Runde wie in Paket 3.

| Modus | Was man sieht | Weg, sobald |
|---|---|---|
| Kissenschlacht | Der eigene Ring pulsiert beim ersten Gelb: „Je röter er ist, desto weiter fliegst du!“ | man es zwei Sekunden vor Augen hatte |
| Rocket Mongos | „HIER REIN“ auf dem gegnerischen Tor, außer Sicht als Pfeil am Rand | man den Ball in diese Richtung gestoßen hat |
| Schwerkraft-Billard | im Sog eine Punktelinie nach außen: „Die Sonne zieht dich rein! Schieß dich nach außen.“ | man sich selbst herausgeschossen hat |
| Mongo-Mechs | Beim Bauen führt der eigene Mech jedes angeklickte Teil vor, dazu die Taste; im Kampf die Tasten der eigenen Teile | jede einmal benutzt ist |
| Seifenkistenrennen | die Taste zum Anschieben groß im Bild, sie geht im schnellen Takt auf und ab | die Kiste rollt (gemerkt ab sechs Mal drücken) |

Anders als zuerst vorgeschlagen:

- **Rocket Mongos:** nicht bis zum ersten Ballkontakt, sondern bis zum ersten Stoß in die richtige Richtung. Beim Anstoß trifft fast jeder den Ball
  zufällig, dann wäre der Wegweiser nach drei Sekunden weg.
- **Mongo-Mechs:** Das Vorführen allein reicht nicht, weil man im Kampf die Tasten wieder vergessen hat. Deshalb stehen sie dort, bis jede benutzt ist.
- **Kissenschlacht:** Wer gleich nach der Erklärung herunterfällt, sieht sie im nächsten Durchgang noch einmal.

## Paket 5: Liga der Mongos (umgesetzt)

Führung in der echten Runde wie in Paket 3 (`minigames/liga_der_mongos/liga_fuehrung.gd`). Immer nur der nächste Schritt, an der Stelle, um die es geht.

| Schritt | Was man sieht | Weg, sobald |
|---|---|---|
| laufen | Kreis auf der Bahn, Punktelinie von der Figur dorthin: „Rechtsklick: hierhin laufen“ | man 4 m gelaufen ist |
| angreifen | Pfeil auf den nächsten Gegner; ist keiner da: „Lauf mit deinen Vasallen die Bahn entlang“ | man zweimal getroffen hat |
| Fähigkeit | Pfeil auf eine bereite Karte: „Q halten: zielen · loslassen: wirken“ | man zweimal gezaubert hat |
| Turm | „ERST DER TURM“ über dem gegnerischen Turm, danach „JETZT DER KERN“ | man Turm oder Kern getroffen hat |

Dazu für alle die Startmeldung mit Ziel und eigenem Team und Erklärungen im Moment: Der Turm schießt auf einen, wenig Leben (einmal), WASD gedrückt.

Anders als zuerst vorgeschlagen: kein Übungsplatz während der Champion-Wahl. Die 15 s braucht ein Neuling zum Aussuchen, und wer stirbt, kommt nach
5 s wieder; ein früher Fehler kostet also fast nichts. Mit dem Controller lässt sich die Liga weiter nicht spielen (Zielen mit der Maus).

## Paket 6: Mongo Royale (umgesetzt)

Führung in der echten Runde wie in Paket 3 (`minigames/battle_royale/br_guide.gd`). Eine Probe vorab passt hier nicht: Der Flug ist schon die Ruhe
zum Umsehen, und bis zur Landung ist jeder geschützt.

| Schritt | Was man sieht | Weg, sobald |
|---|---|---|
| abspringen | Pfeil auf die eigene Figur mit der Taste, dazu: such dir auf der Karte einen Ort aus | man gesprungen ist |
| landen | „HAUS“ über dem nächsten Haus, dazu: hinlenken, drinnen steht eine Kiste | man gelandet ist |
| Waffe | „KISTE“ oder „WAFFE“ über der nächsten, auch durch Wände; davor die Taste | man eine Schusswaffe hat |
| schießen | die Tasten zum Zielen und Schießen, sobald ein Gegner zu sehen ist | man dreimal geschossen hat |
| Zone | „HIERHIN“ im weißen Kreis, ab 25 s vor dem Schrumpfen; geht allem anderen vor | man einmal rechtzeitig drin war |
| heilen | verletzt und gerade kein Gegner da: Platz wählen, dann benutzen | man das erste Mal heilt oder trinkt |

Dazu je einmal auf jedem Rechner, wenn es zum ersten Mal vorkommt: was die Farben der Waffen bedeuten und was unter der Rauchsäule liegt.
Aufhelfen im Team erklärt sich weiter selbst (Meldung und Taste stehen über dem Mitspieler). Das Inventarfenster bleibt außen vor: Man kommt
ohne es aus.

## Mit dem Controller

Bis Paket 2 ließ sich im Spiel nur Mongo Fighters mit dem Controller steuern; in den anderen Modi mit Probe kam vom Controller gar
nichts an, und Mongo Fighters nannte in den Übungsschritten die Tasten der Tastatur. Jetzt gehen Probe und echte Runde in allen neun
Modi ([framework.md](framework.md#controller-im-minispiel)), und die Hinweise nennen die Knöpfe. **Ausnahme Spelling Bee:** Buchstaben
tippt man nur mit der Tastatur.

Mit Paket 3 kamen Kaiju-Alarm, Sniper vs Runner, Tung Tung Tung Sahur, Mongo-Imbiss und Mongo-Taktik dazu. Neu dafür: Y lädt nach und trommelt; Imbiss und
Taktik bedient man mit Steuerkreuz und A, auch Bank und Brett.

Mit Paket 4 auch Kissenschlacht, Rocket Mongos, Schwerkraft-Billard, Mongo-Mechs und Seifenkistenrennen. Beim Fahren lenkt der Stick, RT gibt Gas bzw. duckt, LT bremst;
im Billard zeigt ein Stick die Richtung.

**Einmal für alle:** Wer einen dieser Modi schon vor dem Update gespielt hat, gilt beim ersten Mal trotzdem als neu, weil sich das Spiel das bisher
nicht gemerkt hat (außer im U-Boot). Die Probe kommt also einmal und dann nie wieder.

## Was noch fehlt

Nichts: Alle Modi, die beim ersten Mal nicht sofort klar sind, haben eine Probe oder eine Führung.
