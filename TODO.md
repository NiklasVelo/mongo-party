# Ideen für neue Modi

**Nur Merkliste:** Nichts hiervon umsetzen, bevor Josh es ausdrücklich sagt.

- [ ] **Sniper vs Runner** (Entwurf unten, noch nicht freigegeben)
- [ ] **Guitar-Heroes-Spiel:** Man muss 4 Tasten im Takt der Musik drücken.
- [ ] **Mongo Fortnite** (Battle Royale, Vorgaben unten, noch nicht freigegeben)

---

## Entwurf: Sniper vs Runner

**Noch nicht umsetzen.** Alles unter „Festgelegt“ hat Josh entschieden, der Rest ist Vorschlag.
Alle Zahlen sind Startwerte.

**In einem Satz:** Die Runner müssen durch einen Parcours voller Deckung, während Sniper vom Turm
auf sie schießen. Wer es bis ans Ende schafft, bekommt selbst ein Gewehr und kann zurückschießen.

### Festgelegt

- Höchstens **3 Durchgänge**. Kommt dabei nicht jeder als Sniper dran, ist das in Ordnung.
- Runner haben **1 Leben**: ein Treffer, und man ist für den Durchgang raus.
- Die Karte muss dazu passen: genug Deckung, dass man mit einem Leben durchkommen kann.
- Am Ende der Karte bekommen Runner ein **Scharfschützengewehr**. Sie wechseln dann in die
  **First Person** und können den Sniper erschießen.
- Kulisse: **Markt und Baustelle** bei Tag.

### Ablauf

| Punkt | Vorschlag |
|---|---|
| Spieler | 3 bis 8, jeder spielt für sich |
| Sniper je Durchgang | 1 bei 3–4 Spielern, 2 ab 5. Ausgelost; niemand zweimal, solange andere noch nicht dran waren |
| Dauer | 75 s je Durchgang, zusammen etwa 4 bis 5 Minuten |
| Vorsprung | In den ersten 5 s darf der Sniper nicht schießen |
| Ende | Alle Runner raus, alle Sniper raus oder Zeit um |

### Runner

- Unterwegs Third Person: laufen, springen, ducken, keine Waffe.
- Schaut ein Sniper durchs Zielfernrohr, blitzt es am Turm auf. So weiß man, wann es gefährlich ist.
- Am Ziel: Gewehr aufnehmen, First Person, 5 Schuss und Nachladen wie beim Sniper. Auch dort
  bleibt es bei einem Leben.

### Sniper

- First Person, nur oben auf dem Turm beweglich, mit Brüstung zum Ducken.
- Gewehr wie im Scharfschützen-Spiel: 5 Schuss, 1 s Pause, 2,5 s Nachladen, Zielfernrohr.
- Auch 1 Leben: Trifft ihn ein Runner, ist er raus. Bei zwei Snipern spielt der andere weiter.

### Karte (etwa 80 × 30 m, quer vor dem Turm)

Regel wegen des einen Lebens: Keine offene Stelle dauert länger als etwa 1,5 s (rund 10 m), und
hinter jeder folgt Deckung, hinter der man ganz verschwindet.

1. **Markt:** dichte Stände, Kisten und Planen. Man gewöhnt sich ein.
2. **Baustelle:** Betonrohre, Mauern und langsam fahrende Container, hinter denen man mitläuft.
3. **Rohbau am Ende:** letzter kurzer Sprint, dann ein Gebäude mit den Gewehren. Vom Turm aus nicht
   einsehbar; erst an einem der Fenster sehen sich Runner und Sniper. Mehrere Fenster, damit der
   Sniper nicht nur eines bewachen muss.

In Markt und Baustelle je zwei Wege: kurz und offener oder länger und sicherer.

### Punkte (beide Rollen höchstens 5 je Durchgang)

- **Runner:** je 1 Punkt für Markt geschafft, Baustelle geschafft und Gewehr erreicht. Dazu 2 Punkte,
  wenn man einen Sniper erschießt (höchstens einmal je Durchgang).
- **Sniper:** 5 × Anteil der ausgeschalteten Runner, gerundet. Zwei Sniper bekommen beide dasselbe.
  Wer erschossen wird, behält seine Punkte.
- Am Ende entscheidet die Summe aller Durchgänge.

### Wiederverwendbar

Gewehr, Zielfernrohr und Trefferprüfung (Scharfschützen), Figur und Kamera (Jump and Run),
Rollenwechsel (Verstecken), vorhandene Sounds. Neu zu bauen: Karte, fahrende Deckung, Wechsel
von Third zu First Person mitten im Durchgang, Wertung.

---

## Vorgaben: Mongo Fortnite (Battle Royale)

**Noch nicht umsetzen.**

### Festgelegt von Josh

- Battle Royale **wie Fortnite**, nur **eine Runde**, höchstens etwa **6 Minuten**, bis die Zone zu ist.
- **Third Person.** Kein Bauen.
- **Solo oder Teams:** 2er- und 3er-Teams.
- **Start:** Man springt aus einem fliegenden **Propellerflugzeug der 1930er** ab und landet mit dem
  **Fallschirm**.
- **Karte:** mindestens 9-fache Fläche der Sniper-Karte, also etwa **250 × 250 m**. Verschiedene
  **Biome**, **Häuser**, Low-Poly-Stil.
- **6 Waffen:** Raketenwerfer, Sniper, Sturmgewehr (AR), Schrotflinte, Pistole und eine weitere
  Schnellfeuerwaffe.
- **Weiteres:** Granaten, Heilung und Schilde.
- Alles liegt in **Kisten** und verteilt **auf der Karte**.
- Mit der Zeit kommt eine **Zone**.
- Wer ausgeschaltet wird, ist erst **am Boden** und kann von Teamkollegen **wiederbelebt** werden.
  **Kein Neustart-Bus**: Wer ganz raus ist, bleibt raus.

### Beim Umsetzen beachten

- **Teamgrößen:** Das Framework kennt nur gleich große Teams und in `info.tres` nur eine feste
  Teamgröße. 2er und 3er gehen also bei 4, 6 und 8 Spielern; „2er oder 3er, aber keine 4er“
  muss erst ergänzt werden. Bei 5 und 7 Spielern bleibt es nach heutiger Regel solo.
- **Kartengröße:** Etwa 40 s zu Fuß quer rüber. Sichtweite, Nebel und Zahl der Objekte früh prüfen.
- **Name:** „Fortnite“ ist eine geschützte Marke und das Repo ist öffentlich. Als Arbeitstitel in
  Ordnung, vor dem Release über einen eigenen Namen entscheiden.

### Wiederverwendbar

Sniper und Zielfernrohr, Zone (Scharfschützen), Propellersound (Flieger), Items (Malerei, Kart),
Explosion, Figur und Third-Person-Kamera.
