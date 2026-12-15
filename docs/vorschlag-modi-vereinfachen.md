# Vorschlag: weitere Modi nach dem Börsen-Prinzip vereinfachen

Stand 14.12.2026 (Aris-Ticket #2205, nach Niklas' Wunsch in Inbox #3692). Nur ein Vorschlag, nichts
davon ist umgesetzt.

**Das Prinzip** (so ist die Mongo-Börse jetzt gebaut): **ein Knopf, eine Anzeige, Farben statt
Zahlen.** Grün = gut, rot = schlecht, gelb = unklar. Alles, was man nicht in zwei Sekunden versteht,
fliegt raus oder wird zu einer Farbe. Grundlage ist die Bewertung in
[`konzept-verstaendlichkeit.md`](konzept-verstaendlichkeit.md), Abschnitt 3.

Modi, die schon nach diesem Prinzip funktionieren (z. B. Ritterturnier, Showdown, Woolblock, Tasten-Duell,
Leck im U-Boot), fehlen in der Liste.

## Lohnt sich am meisten

1. **Mongo-Imbiss** *(abgelehnt: Niklas will kein Warten; stattdessen voller Umbau mit Bedienen und Ratten,
   siehe [`plan-mongo-imbiss-neu.md`](plan-mongo-imbiss-neu.md))*: Statt Preis, Zutaten, Werbung und Ratten nur ein Preisregler mit Farbe (grün =
   Kunden kommen, gelb = knapp, rot = zu teuer) und ein Knopf „Nachkaufen“, der von selbst rot
   blinkt, wenn der Vorrat ausgeht. Ratten und Werbung als eigene Knöpfe streichen oder in eine
   Mutation verschieben.
2. **Mongo-Küche** *(umgesetzt in Ticket #2253, auf Niklas' Wunsch mit Schwerpunkt „was hält man in der Hand,
   womit tut man was“: Schild über jeder Figur, Tasten-Hinweis an der Station, passende Stationen leuchten;
   Ampel-Kärtchen und Pfanne wie unten. Die Teller bleiben, die Kette ist nur in der Anleitung auf drei
   Schritte gekürzt, die Regeln sind unverändert. Siehe [`minigames.md`](minigames.md#mongo-küche))*: Jede Bestellung als Kärtchen, dessen Rand die Farbe wechselt (grün frisch, gelb
   eilt, rot gleich verfallen), und eine Pfanne, die grün (fertig) und rot (verbrennt) leuchtet; die
   Kette „holen → schneiden → braten → Teller → Ausgabe“ auf höchstens drei Schritte kürzen (etwa ohne
   Teller).
3. **Stichfest:** Beim Ansagen nur ein Regler mit Ampel (grün = deine Karten schaffen das, rot =
   unwahrscheinlich), berechnet aus der Hand; im Spiel erlaubte Karten grün umrahmen statt nur graue
   verbotene. Die Punkteliste auf „Ansage getroffen ✓ / daneben ✗“ in Farbe reduzieren.
4. **Mongo-Taktik:** Nur ein Knopf „Kaufen“ (kauft den passendsten Helden) und automatisches
   Aufstellen; das Brett zeigt die Stärke jeder Seite als grün/roten Balken statt Werten. Das
   Verschmelzen passiert ohnehin von selbst und braucht keine Anzeige.
5. **Brückenbauer** *(umgesetzt in Ticket #2256, auf Niklas' Wunsch dazu mit einer Holzanzeige als
   Holzstücke samt Kostenvorschau und vier wählbaren Bauteilen (Brett, Balken, Strebe, Pfeiler) mit
   Geisterbild; die Statik ist unverändert. Siehe [`minigames.md`](minigames.md#brückenbauer))*: Während des Baus die eigene Brücke schon live einfärben (grün hält, gelb
   wackelt, rot bricht) statt erst beim Überfahren, und die lange Hinweiszeile auf „Klick: Balken
   setzen“ kürzen. Holz als Balken statt als Zahl.

## Kleinere Schritte, gleicher Gedanke

- **Kissenschlacht:** „Zerzaust %“ als Farbe der Figur bzw. eines Rings unter ihr (grün → gelb →
  rot = fliegt gleich weit) statt einer Prozentzahl.
- **Piratenschiffe:** Jede Rolle hat genau einen Knopf mit großer Anzeige (Kanonier: ein Ladebalken,
  der grün wird = Feuer; Steuermann: ein Pfeil zur Schatzbucht). Entern und Goldrausch höchstens als
  Ereignis mit farbiger Ansage.
- **Flugzeuge abschießen** *(Modus von Josh, vorher fragen)*: Das Kreisvisier leuchtet grün, wenn
  der Vorhalt stimmt, statt der Textzeile über innere und äußere Ringe.
- **Flieger** *(überwiegend Josh)*: Gegner-Markierung grün = im Visier, gelb = Vorhalt fast richtig;
  Trefferzonen nicht erklären, sondern beim Treffer farbig aufblitzen lassen.
- **Kaiju-Alarm (Armee):** Fahrzeuge in der Nähe leuchten grün, sobald man einsteigen kann, mit nur
  einer Taste („{interact}: einsteigen“); Treffer am Monster färben dessen Lebensbalken sichtbar.
- **Mongo-Panzer:** Die Vorschau der Flugbahn zeigt den Abpraller und wird rot, wenn er einen selbst
  trifft – dann braucht man die Regel nicht durch den eigenen Tod zu lernen.
- **Mongo Fighters:** Für Neulinge nur zwei Tasten (Schlag, Spezial) mit großen Symbolen; die übrigen
  Aktionen bleiben, stehen aber nicht mehr in der Hinweiszeile.
- **Liga der Mongos** *(aus der Voreinstellung aus)*: Nur eine Fähigkeit pro Champion statt vier und
  der Kern als einzige große Anzeige (eigener grün, gegnerischer rot) – oder den Modus aus dem Pool
  lassen, bis er grundsätzlich vereinfacht ist.

## Wenn Niklas zustimmt

Pro Modus ein eigenes kleines Ticket, in obiger Reihenfolge; Muster sind `minigames/mongo_boerse/`
(eine Anzeige, ein Knopf, `Market.MOOD_COLORS`) und `minigames/shared/game_help.gd`. Josh' eigene
Modi (Flugabwehr, Flieger) nur nach seiner Zustimmung.
