# Ideen für neue Modi

**Nur Merkliste:** Nichts hiervon umsetzen, bevor Josh es ausdrücklich sagt.

- [ ] **Sniper vs Runner** (ausgearbeitet, noch nicht freigegeben)
- [ ] **Guitar-Heroes-Spiel** (ausgearbeitet, noch nicht freigegeben)
- [ ] **Mongo Fortnite** (Battle Royale, ausgearbeitet, noch nicht freigegeben)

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

## Entwurf: Guitar-Heroes-Spiel (Arbeitstitel)

**Noch nicht umsetzen.** Was unter „Festgelegt“ steht, hat Josh entschieden, der Rest ist Vorschlag.

**In einem Satz:** Die ganze Gruppe steht als Band auf der Bühne; im Takt der Musik laufen Noten
auf vier Spuren heran, und wer sie am genauesten trifft, gewinnt.

### Festgelegt

- **4 Tasten**, gedrückt im Takt der Musik.
- **Alle spielen gleichzeitig dieselben Noten.** Wer am meisten trifft, gewinnt. Niemand scheidet aus.
- **Freie Musik (CC0).**

### Ablauf

| Punkt | Vorschlag |
|---|---|
| Spieler | 1 bis 8, solo oder Team (im Team zählt der Durchschnitt) |
| Lied | Eines pro Runde, vom Server ausgelost, Ausschnitt von etwa 90 s |
| Tasten | **D, F, J, K** (je zwei Finger pro Hand), Pfeiltasten als Alternative |
| Anzeige | Vier farbige Spuren, Noten laufen von oben auf eine Trefferlinie zu |
| Noten | Einzelne Noten, gehaltene Noten und Doppelgriffe |
| Schwierigkeit | Steigt im Lied: die ersten 20 s einfache Viertel, dann Achtel, am Ende Doppelgriffe |

### Punkte

| Treffer | Abweichung | Punkte |
|---|---|---|
| Perfekt | höchstens 50 ms | 100 |
| Gut | höchstens 110 ms | 50 |
| Verpasst oder falsche Taste | mehr | 0, Serie weg |

- **Serie:** ab 10 Treffern am Stück doppelte, ab 25 dreifache, ab 50 vierfache Punkte.
- Gehaltene Noten geben beim Loslassen am richtigen Ende noch einmal dieselben Punkte.

### Bild und Ton

- Bühne mit Scheinwerfern und Publikum; alle Spielfiguren stehen als Band darauf und spielen mit.
  Wer trifft, rockt, wer verpasst, stolpert kurz. Bei langen Serien jubelt das Publikum.
- Rechts die Rangliste live, unten groß die eigene Serie. Kurzer Misston bei falscher Taste.

### Musik und Notendateien

- **4 bis 5 Lieder** mit klarem Schlagzeug, 90 bis 140 BPM. **Vor dem Herunterladen Josh eine Liste
  mit Link und Lizenz zeigen**; Quelle in `assets/musik/QUELLE.txt` eintragen. OpenGameArt ist
  als Quelle schon bewährt.
- Je Lied eine Datei `assets/rhythmus/<lied>.json`:
  `{"title", "file", "bpm", "offset", "notes": [[Takt-Schlag, Spur 0-3, Länge in Schlägen], …]}`.
  JSON-Ordner in `export_presets.cfg` in `include_filter` aufnehmen, sonst fehlt er im fertigen Spiel.
- Ein Werkzeug `tools/rhythmus_erzeugen.py` erkennt Schläge und schlägt Noten vor. Dazu ein
  Prüfmodus: Lied läuft, jemand klopft mit, die Abweichung wird angezeigt.

### Technik

- **Der Takt ist das Wichtigste.** Zeit immer aus der Musikposition nehmen, nicht aus `delta` addieren:
  `get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()`.
- **Jeder Client wertet seine Tasten selbst aus**, sonst würde der Ping den Takt verfälschen. Er meldet
  alle 0,2 s seinen Stand; der Server lehnt mehr ab, als die Noten bis dahin hergeben.
- Neue Einstellung **„Ton-Versatz“** (−200 bis +200 ms), weil Bluetooth-Kopfhörer stark verzögern.
- Wer die Musik-Lautstärke auf 0 hat, sieht einen Hinweis. Figuren mit `setup_for_player()`.
- Testbots treffen zufällig etwa 80 %.

### Reihenfolge beim Bauen

1. Spielbar mit einem Lied und von Hand gesetzten Noten, ohne Bühne. Fühlt sich der Takt richtig an?
2. Notenwerkzeug und die übrigen Lieder.
3. Bühne, Band, Publikum, Rangliste.
4. Ton-Versatz, Team-Modus, Testbots, README.

---

## Entwurf: Mongo Fortnite (Battle Royale, Arbeitstitel)

**Noch nicht umsetzen.** Was unter „Festgelegt“ steht, hat Josh entschieden, der Rest ist Vorschlag.
Alle Zahlen sind Startwerte.

**In einem Satz:** Alle springen aus einem alten Propellerflugzeug über einer großen Karte ab, suchen
Waffen und kämpfen, während die Zone schrumpft, bis nur noch einer oder ein Team übrig ist.

### Festgelegt

- Wie Fortnite, nur **eine Runde**, etwa **6 Minuten**. **Third Person, kein Bauen, keine Bots** als
  Gegner.
- **Solo oder Teams** (2er und 3er).
- Absprung aus einem **Propellerflugzeug der 1930er**, Landung mit dem **Fallschirm**.
- Karte etwa **250 × 250 m** (9-fache Fläche der Sniper-Karte), verschiedene **Biome**, **Häuser**,
  Low Poly.
- **6 Waffen:** Raketenwerfer, Sniper, Sturmgewehr, Schrotflinte, Pistole und eine weitere
  Schnellfeuerwaffe. Dazu Granaten, Heilung und Schilde, in **Kisten** und **auf der Karte**.
- **5 Plätze** im Inventar für alles zusammen.
- **Zone** wie in Fortnite.
- Getroffene gehen **zu Boden** und können **wiederbelebt** werden. **Kein Neustart-Bus.**

### Ablauf und Zone

Anfangs deckt die Zone fast die ganze Karte ab. Jeder neue Kreis liegt zufällig im alten und ist
vorher auf der Minikarte zu sehen.

| Zeit | Was passiert | Radius danach | Schaden außerhalb |
|---|---|---|---|
| 0:00 | Flug quer über die Karte (etwa 20 s); Leertaste springt, wer nicht springt, fällt am Ende raus | 125 m | – |
| 1:30 – 2:15 | Zone 1 | 70 m | 2 je s |
| 2:45 – 3:25 | Zone 2 | 35 m | 4 je s |
| 3:50 – 4:25 | Zone 3 | 15 m | 7 je s |
| 4:45 – 5:45 | Zone 4, schließt ganz | 0 m | 12 je s |

Flug etwa 120 m hoch, Richtung zufällig. Freier Fall lenkbar, der Fallschirm öffnet 30 m über dem
Boden von selbst. In der Luft kann niemand schießen, Fallschaden gibt es nicht.

### Leben, Schild, Wiederbeleben

- **100 Leben**, dazu bis zu **100 Schild** (am Anfang 0). Schaden geht erst aufs Schild; der Zonenschaden
  geht direkt aufs Leben. Keine Regeneration.
- **Team:** Wer auf 0 fällt, liegt am Boden, kann nur kriechen und hat 25 s. Ein Teamkollege hält 5 s
  lang E gedrückt, dann geht es mit 30 Leben weiter. Weitere Treffer verkürzen die Zeit um 5 s.
- Liegt das ganze Team, ist es raus. **Solo** ist man sofort raus.
- Wer ausscheidet, lässt sein Inventar fallen und schaut zu (Teamkollegen zuerst).

### Waffen

Kopftreffer zählen 1,5-fach, beim Sniper 2-fach. Munition ist unbegrenzt, man muss nur nachladen;
Ausnahme ist der Raketenwerfer.

| Waffe | Schaden | Magazin | Zwischen Schüssen | Nachladen | Stark auf |
|---|---|---|---|---|---|
| Pistole | 25 | 12 | 0,25 s | 1,2 s | mittel |
| Maschinenpistole (Schnellfeuer) | 12 | 30 | 0,08 s | 1,8 s | nah, streut |
| Sturmgewehr | 22 | 30 | 0,15 s | 2,2 s | mittel bis weit |
| Schrotflinte | 8 × 11 | 5 | 0,9 s | 3 s | sehr nah |
| Sniper mit Zielfernrohr | 110 | 5 | 1,5 s | 2,5 s | weit |
| Raketenwerfer | bis 100, Umkreis 5 m | 1, insgesamt 5 Raketen | – | 3 s | Gruppen, Häuser |

### Gegenstände

| Gegenstand | Wirkung | Dauer | Je Platz |
|---|---|---|---|
| Granate | bis 80 Schaden, Umkreis 5 m | 2,5 s Zünder | 3 |
| Verband | +30 Leben | 2 s | 3 |
| Verbandskasten | volles Leben | 5 s | 1 |
| Schildtrank | +50 Schild | 3 s | 2 |

Beim Heilen ist man langsam und kann nicht schießen. Granaten und Raketen verletzen auch einen selbst,
nie aber Teamkollegen.

### Steuerung

WASD laufen · Leertaste springen · Strg/C ducken · Linksklick schießen oder benutzen · Rechtsklick
zielen · R nachladen · 1–5 oder Mausrad Platz wechseln · E aufheben, Kiste öffnen, wiederbeleben ·
G ablegen

### Karte

Feste Karte aus Code mit fester Saat. Was in den Kisten liegt, würfelt der Server jede Runde neu.

| Gebiet | Aussehen | Besonderheit |
|---|---|---|
| Mitte: Kleinstadt | etwa 10 Häuser, Kirche, Marktplatz | meiste Beute, gefährlich |
| Nordwest: Wald | dichte Bäume, Hütten, Sägewerk | gut zum Verstecken |
| Nordost: Schnee | Berg, Skihütte, zugefrorener See | Höhenvorteil, gut für Sniper |
| Südwest: Wüste | Westerndorf, Felsbögen, Kakteen | offen, weite Sicht |
| Südost: Hafen | Strand, Container, Kran, Schiff | eng und verwinkelt |

- Etwa **25 begehbare Häuser** mit Türen und Fenstern, **40 Kisten** und **60 Fundstellen** am Boden.
  Kisten leuchten leicht und summen in der Nähe.
- Eine Kiste enthält eine Waffe und einen Gegenstand.
- Häufigkeit der Waffen: Pistole 25 %, Maschinenpistole 20 %, Sturmgewehr 20 %, Schrotflinte 20 %,
  Sniper 10 %, Raketenwerfer 5 %.

### Wertung

Platz nach Überleben: Wer als Letzter übrig ist, gewinnt; gleichzeitig Ausgeschiedene teilen sich den
Platz. Abschüsse werden angezeigt, geben aber keine Punkte. Im Team zählt der Platz des Teams.

### Technik

- **Teamgrößen:** Das Framework kennt nur gleich große Teams und in `info.tres` nur eine feste Größe.
  `MinigameInfo` um erlaubte Größen (hier 2 und 3) erweitern. Teams gibt es damit bei 4, 6 und 8
  Spielern, sonst solo.
- `min_players = 2`, `max_players = 8`, `max_duration` etwa 390 s.
- **Server entscheidet** über Beute, Treffer, Leben, Zone und Wiederbeleben. Schüsse als Strahl:
  erst von der Kamera zum Zielpunkt, dann von der Waffe dorthin, sonst schießt man durch Ecken.
- **Leistung ist das größte Risiko:** Blöcke je Gebiet zu wenigen Meshes zusammenfassen (wie in
  `minigames/lasertag/laser_map.gd`), Sichtweiten begrenzen, Nebel. Effekt-Materialien in
  `core/shader_warmup.gd`.
- Figuren mit `setup_for_player()`. Einfache Testbots (`--bot`), nur zum Testen.
- **Name:** „Fortnite“ ist eine geschützte Marke und das Repo öffentlich. Vor dem Release einen
  eigenen Namen festlegen.

### Wiederverwendbar

Sniper, Zielfernrohr und Zone (Scharfschützen), Propellersound (Flieger), Explosion, Zusammenfassen der
Karte (Lasertag), Figur und Third-Person-Kamera.

### Reihenfolge beim Bauen

1. Karte als grober Rohbau in voller Größe, Laufen, Bildrate prüfen.
2. Flugzeug, Absprung, Fallschirm.
3. Leben, Schild und zwei Waffen (Sturmgewehr, Schrotflinte), Zone, Wertung. **Ab hier spielbar.**
4. Inventar, Kisten, übrige Waffen und Gegenstände.
5. Teams, Wiederbeleben, Zuschauen.
6. Biome und Häuser ausgestalten, Sounds, Testbots, README.
