# Plan: Mongo-Imbiss neu (Aris-Ticket #2252)

Stand 15.12.2026. Niklas: Der alte Imbiss (Preis setzen, dann warten) läuft zu lange und lädt zum
Nichtstun ein. Ziel: **1 Minute**, die **Ratten bleiben**, ständig gute Gründe zu handeln, klare Optik,
neues Modusbild. Muster für Verständlichkeit: `minigames/mongo_boerse/` (eine Anzeige, wenige Knöpfe,
Farben statt Zahlen).

## Die Spielschleife in einem Satz

Vor jeder Bude steht eine echte Schlange; **man bedient den vordersten Kunden, indem man anklickt, was
er will** (Wurst = rot, Pommes = gelb, Limo = blau), und wer schneller bedient, hat die kürzere
Schlange und bekommt deshalb mehr neue Kunden.

## Was tue ich alle paar Sekunden, und warum?

| Alle … | Was ich tue | Warum |
|---|---|---|
| 1–2 s | Den Wunsch des vordersten Kunden anklicken (1–3 Gerichte) | Nur so kommt Geld in die Kasse; falsch geklickt: Kunde geht sauer |
| laufend | Auf die Geduld achten (Blase grün → gelb → rot) | Grün bedient gibt Trinkgeld, abgelaufen geht der Kunde |
| 5–10 s | Ratten zum reichsten Gegner schicken (5 T, ein Knopf) | Sie klauen aus seiner Kasse für **mich**, seine Schlange flieht, er kann kurz nicht verkaufen |
| wenn's mich trifft | Ratten wegklicken (3 Klicks) | Solange Ratten da sind, verkaufe ich nichts und keiner stellt sich an |
| Ansturm (Sek. 32–46) | Schneller klicken, größere Bestellungen | 1,6-mal so viele Kunden, wer mithält, zieht davon |

Es gibt **keinen Preis** mehr: Damit fällt das „einmal einstellen und warten“ ganz weg. Geld gibt es
nur fürs Bedienen, und die Konkurrenz entsteht über die gemeinsame Kundschaft: Neue Kunden stellen
sich lieber dort an, wo die Schlange kurz ist (und nie, wo Ratten sind).

## Regeln (Zahlen zum Abstimmen)

- Markt 60 s. Start mit 0 T. Jedes Gericht 2 T, Trinkgeld +3 T (Geduld noch grün) bzw. +1 T (gelb).
- Geduld 8 s für den vordersten Kunden, die übrigen werden halb so schnell ungeduldig.
- Schlange höchstens 4 Kunden. Neue Kunden: 0,3 + 0,75 je Bude pro Sekunde, im Ansturm × 1,6;
  Gewicht je Bude = freie Plätze in der Schlange, 0 mit Ratten. Ist überall voll, geht der Kunde heim.
- Bestellungen wachsen: erste 12 s ein Gericht, dann 1–2, im Ansturm 2–3, danach 1–3.
- Ratten: 5 T, danach 10 s warten, Ziel ist der reichste Gegner. Sie brauchen 1,5 s über den Platz
  (man sieht sie kommen), dann flieht die ganze Schlange zu anderen Buden, und jede Ratte klaut alle
  0,4 s 1 T für den Absender (höchstens 20 T je Rudel). 3 Ratten, jeder Klick vertreibt eine; danach
  6 s rattensicher. Keine Ratten an Teamkameraden.
- Mutation „Rattenplage“: Ratten kosten 3 T, und alle 8 s rennt von selbst ein Rudel zur längsten Schlange.
- Wertung: Kasse (Teams zusammen). Rekord: meiste Taler, neue Rekordvariante „1 Minute“, damit der
  alte Rekord aus der 2:15-Fassung nicht unerreichbar oben steht.

## Anzeige (Börsen-Prinzip)

- Unten Mitte die einzige große Anzeige: Kasse, die Bestellung des vordersten Kunden als große farbige
  Kacheln mit Haken, Geduldsbalken in Ampelfarbe, darunter **drei große Knöpfe** (Wurst/Pommes/Limo
  mit gezeichnetem Symbol). Mit Ratten ersetzt **ein** roter Knopf „Ratten verjagen“ die drei.
- Rechts die Rangliste (Kasse und Schlangenlänge) und darunter **ein** Rattenknopf mit Zielnamen.
- In der Welt: echte Schlangen vor den Buden, Sprechblase mit den Gerichten über dem vordersten
  Kunden (Leiste in Geduldsfarbe), Ratten flitzen sichtbar über den Platz zum Opfer, fliehende Kunden
  laufen zu anderen Buden.

## Beim Bauen geändert

Zuerst sollten die Ratten nur die wartenden Kunden des Opfers zum Absender schicken. Eine Simulation
(`tools/mongo_imbiss_test.gd`, `_test_balance`) zeigte: Das bringt dem Absender nichts, weil seine eigene
Schlange länger wird und dann weniger neue Kunden kommen. Deshalb **klauen** die Ratten jetzt aus der
Kasse für den Absender, und Ziel ist der Reichste statt der mit der längsten Schlange (sonst träfe es
meist den Langsamsten). Außerdem laufen neue Kunden erst 1,6 s zur Bude, bevor man sie bedienen kann:
Im ersten Lade-Clip bedienten die Bots Kunden, die noch am Rand des Platzes waren.

## Optik

Pflasterplatz mit Brunnen, Wimpelketten zwischen den Buden, Bäume, Häuser mit Fenstern; Buden mit
Schild (Budenname), Grill mit Rauch, Menütafel mit den drei Symbolen; Kunden als kleine Blockfiguren
mit Beinen. Neues Menübild als Screenshot (Software-Grafik), neuer Lade-Clip.

## Nicht angefasst

Joshs Netz- und Spielkern (`core/`: Sync, Vorhersage, Lobby). Alles bleibt in `minigames/mongo_imbiss/`,
Tests in `tools/`, Doku in `docs/`.
