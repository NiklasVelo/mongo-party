# Konzept: Minispiele beim ersten Spielen sofort verstehen

Stand: 14.12.2026, Grundlage: `dev` mit Commit 86d2d72b7. Dies ist nur ein Konzept, es ändert keinen Spielcode.

**Umsetzung:** Niklas hat Variante A gewählt (zuerst Küche, Stichfest, Piratenschiffe, Imbiss, Börse,
dazu das Ritterturnier). Die Bausteine stehen in `minigames/shared/game_help.gd`, beschrieben in
`docs/framework.md`, „Hilfen im Spiel“; was jeder dieser sechs Modi zeigt, steht in `docs/minigames.md`.
Die übrigen Modi aus Abschnitt 5 folgen später.

Anlass ist Niklas' Rückmeldung (Handy, 14.12.):

> „ein paar der neuen mongo party modi sind sehr unübersichtlich auf dem erste blick ohne direkten
> verständniss, was eigentlich bei einem partypiel recht wichtig ist. diese vielleicht anpassen oder ein
> konzept für etwas komplexere modi finden, dass man beim ersten mal spielen direkt versteht was wie
> gemacht werden muss."

Als Vorbild nennt er „U-Boot im Dunkeln“: „inerhalb der ersten 10 sekunden verstanden und super spaßig
sowohl mit 4 als auch mit 12 leuten“.

Das Konzept beruht darauf, Code und Doku aller 48 Minispiele zu lesen: Hinweiszeilen, Startmeldungen,
Rückmeldungen und `info.tres`. Gespielt wurde dafür nicht. Dateiangaben beziehen sich auf den genannten
Stand.

---

## 1. Was ein Spieler heute vor der Runde sieht

1. **Ladescreen, 5 s** (`GameManager.PHASE_DURATIONS[INTRO]`, höchstens 7 s), gebaut in
   `ui/round_overlay.gd` `_show_intro`. Er zeigt nacheinander:
   - den Titel
   - die `description` (1–3 Sätze)
   - die Zeile „Steuerung: …“, die bei manchen Spielen 8–12 Punkte lang ist
   - eine Mutation, falls aktiv
   - die Teams
   - Rekord und Bestenliste
   - den Ladebalken
2. **Countdown, 3 s.**
3. **Spiel.** Ab hier hängt alles vom einzelnen Minispiel ab: Startmeldung, Hinweiszeile, Marker.

In 5 s liest niemand Beschreibung, Steuerung, Teams und Rekord zugleich. Ehrlich gerechnet bleibt aus
dem Ladescreen **ein Satz** hängen. Alles Weitere muss das Spiel selbst in den ersten Sekunden zeigen.

Ein Beispiel dafür, wie viel dabei verloren geht, ist die Mongo-Küche. Sie zeigt ihren Küchen-Hinweis
(Laster, Eisscholle oder Sahur) 6 s lang, startet ihn aber schon in `_ready()`
(`minigames/mongo_kueche/mongo_kueche.gd:176`). Der Zähler läuft hinter dem deckenden Ladescreen ab
(`_update_hud` wird auch ohne `_running` aufgerufen, `:215–218`, `:1127–1130`). Sichtbar bleibt davon
höchstens etwa 1 s im Countdown.

---

## 2. Warum „U-Boot im Dunkeln“ in 10 Sekunden sitzt

Diese Punkte dienen als Maßstab. Belege stehen in `minigames/uboot_sonar/`.

| Prinzip | So macht es das U-Boot |
|---|---|
| **Ein Ziel in einem Satz** | „Versenke die anderen.“ Es gibt nur eine Zahl („Versenkt“, oben rechts, live sortiert, `uboot_sonar.gd:957–963`). Gestorben zählt nur bei Gleichstand. |
| **Höchstens 3 Eingaben, davon 2 bekannt** | Steuern, `jump` = Ping, `primary` = Torpedo. Es gibt kein Zielen mit der Maus und kein Aufladen: Der Torpedo läuft geradeaus (`sonar_rules.gd:31–36`). |
| **Genau eine neue Regel, dreimal gesagt** | „Der Ping zeigt alles, verrät aber dich.“ Sie steht in der Beschreibung, in der Startmeldung („Abtauchen! Lauscht – und pingt mit Bedacht.“, `:434`) und in der Hinweiszeile („Sonar-Ping (verrät dich!)“, `:978`). |
| **Dauerhafte Hinweiszeile unten, passend zur Lage** | Im Spiel stehen dort die drei Tasten. Versenkt: „gleich tauchst du wieder auf“. Als Zuschauer: Bootwechsel (`:966–978`). |
| **Die Welt zwingt zur Kernmechanik** | Ohne Ping sieht man fast nichts (nur etwa 9 m). Darum drückt jeder sofort Ping, und der Ping erklärt den Rest von selbst. |
| **Sofortige, reiche Rückmeldung** | Wellenring, Felsen leuchten auf, Echo mit Richtungston, fremde Pings in Spielerfarbe aus ihrer Richtung (`:437–455`, `:631–640`). |
| **Regeln werden im richtigen Moment erklärt** | „Getroffen! Noch ein Treffer und du sinkst.“ und „Versenkt! Gleich tauchst du woanders wieder auf …“ (`:512`). Die Lebenspunkte erklärt also das Spiel selbst, wenn sie zum ersten Mal zählen. |
| **Abklingzeiten sichtbar** | „Sonar: bereit / 3.2 s“, „Torpedo: bereit“ unten links (`:969–972`). Nichts fühlt sich kaputt an. |
| **Fehler sind billig** | Kein Ausscheiden: Nach 3 s taucht das Boot wieder auf, weit weg von allen, mit 2 s Schutz. Man lernt durch Ausprobieren und sitzt nie draußen. |
| **Skaliert mit der Spielerzahl** | Becken 34 m + 3 m je Spieler, Felsen 6 + Spielerzahl. Bei 4 wie bei 12 Spielern ist es ähnlich dicht. Mit mehr Spielern gibt es mehr fremde Pings, also mehr Information umsonst. |
| **Tiefe kommt später** | Sonar-Schatten, das Verraten beim Schuss, Echos zeigen den alten Ort: Man entdeckt es nach und nach. Für den Start braucht man nichts davon. |

**Die 10-Sekunden-Regel, die sich daraus ableitet:**

1. Ein Ziel, eine sichtbare Zahl.
2. Höchstens drei Tasten in der Hinweiszeile.
3. Eine neue Idee, nicht fünf.
4. Was man in den ersten Sekunden braucht, steht **im Spiel** und nicht nur im Ladescreen.
5. Jede Regel wird in dem Moment erklärt, in dem sie zum ersten Mal zuschlägt.
6. Fehler kosten wenig Zeit.

---

## 3. Bewertung aller Modi

Legende:
- ✅ in etwa 10 s klar
- 🟡 Grundidee klar, aber wichtige Teile bleiben unsichtbar oder es ist zu viel auf einmal
- ❌ beim ersten Mal nicht verständlich

Die Aufzählung folgt der Reihenfolge in der Registry. „Neu“ heißt: eingebaut am 13. oder 14.12.

| Modus | Urteil | Kurzbegründung |
|---|---|---|
| Plattform-Fallen | ✅ | Eine Regel, sichtbar. |
| Wissensabfrage | ✅ | Bekanntes Quiz. |
| Lampenfieber | ✅ | „Merken und nachklicken“. |
| Scharfschützen | ✅ | Bekanntes Genre, ein Treffer reicht. |
| Jump and Run | ✅ | Bekanntes Genre. |
| Flieger | 🟡 | Maus-Flug: grüner Punkt und Kreis werden verwechselt. Trefferzonen und Vorhalt sind unsichtbar. Team-Farben sieht man nah nicht, Namen erst ab 180 m. |
| Sumo-Ring | ✅ | Rempeln, runterfallen. |
| Verstecken | ✅ | Rollen werden angesagt, die Hinweise passen zur Lage. Kleinigkeiten: 2 s Strafe nach Fehlgriff und Auto-Pfiff kommen ohne Vorwarnung. |
| Malerei-Arena | ✅ | Der Boden färbt sich sofort. Es fehlt nur eine Startmeldung. |
| Kartrennen | ✅ | Bekanntes Genre. |
| Bodenlava | ✅ | Eine Regel, sichtbar. |
| Heiße Kartoffel | ✅ | Eine Regel. |
| Kritzel-Raten | ✅ | Bekanntes Spielprinzip. |
| Spelling Bee, Fast Typers, Tasten-Duell, Klavier-Hero | ✅ | Eine Handlung. |
| Showdown | ✅ | Die Ansagen führen durch. |
| Seifenkiste | ✅ | Rennen. |
| Lasertag | ✅ | Bekanntes Genre. |
| Sniper vs Runner | 🟡 | Rollen werden gut angesagt. Aber für Runner zeigt nichts an, **wo das Ziel ist**, und dass dort ein Gewehr wartet, steht nur in der Beschreibung. |
| Mongo Date, Pferderennen, Woolblock | ✅ | Eine Handlung. |
| Mongo Royale (aus Voreinstellung aus) | 🟡 | Für Genre-Kenner klar. Die Steuerungszeile hat etwa 12 Punkte, die Systeme (Seltenheit, Inventar, Wiederbeleben) sind viele. |
| Tung Tung Tung Sahur | ✅ | Jäger gegen Gejagte, gut angesagt. Einige Tastentexte sind fest verdrahtet (Linksklick, Q, WASD) statt mit `Keybinds.fill`. |
| Kaiju-Alarm | 🟡 | Als Monster klar. Die Armee hat viel zu lernen (Gewehr, Panzer, Jet, Mecha zu dritt). Es gibt keinen Hinweis „{interact}: einsteigen“ direkt am Fahrzeug und keine Trefferanzeige für eigene Schüsse. |
| Mongo-Panzer | 🟡 | Steuerung bekannt. Abpraller und Minen lernt man aber durch den eigenen Tod („Autsch, dein eigener Schuss!“). Ein Treffer bedeutet lange zuschauen. |
| Ritterturnier | ✅ | Eine Taste, das Ziel ist auf dem Bildschirm. |
| Liga der Mongos (aus Voreinstellung aus) | ❌ | MOBA-Steuerung (Rechtsklick statt WASD). Das **eigene Team wird nie genannt** (oben steht nur „Team Sonne … Team Mond“, die Seite erkennt man an Ringfarben). Dazu viele Regeln (Vasallen, Turm schützt Kern, Stufen). |
| Mongo Fighters | ❌ | 7 Aktionen plus eine zweizeilige Hinweiszeile samt Gamepad. Die ersten 12 s gehen an die Heldenwahl. Wildes Drücken trägt aber trotzdem. |
| Kissenschlacht | 🟡 | „Vom Dach hauen“ ist klar. Was „Zerzaust %“ bedeutet (je höher, desto weiter fliegt man), wird nicht erklärt. Windböen kommen unangekündigt. |
| Rocket Mongos | ✅ | Fußball. Kleinigkeit: Das eigene Team wird nicht in Worten genannt. |
| Flugzeuge abschießen (neu) | 🟡 | Die Gerätewahl ist gut geführt. Die Flak-Zeile „Magazin x/20 · Innerer Ring: Vorhalt Bomber, äußerer: Jäger“ ist viel Lesestoff; das Kreisvisier ohne Fadenkreuz ist die Haupthürde. |
| Mongo-Mechs (neu) | ✅ | Der Bau ist angeleitet, danach Shooter. Der Tastenhinweis steht nur 4 s. Die Punkte (Schaden + Abschuss + Überleben) sind unsichtbar. |
| Piratenschiffe (neu) | 🟡 | Die **eigene Rolle** (Steuermann, Kanonier, Kapitän) steht nur klein in einer Ecke. Die Startmeldung ist nur „Leinen los!“. Dazu viele Regeln: 3× laden, Schatzbucht zählt nur allein, Goldrausch, Truhen, Entern. |
| Stichfest (neu) | ❌ | Kartenspiel mit Ansage. Es gibt 9 Sonderkarten, und die Wertung (10 + 5 je Stich, −5 je Stich daneben, Nullansage) steht nirgends im Spiel. Die Punktliste „12 Name (2/3)“ hat keine Legende. **Kein einziger Ton**, auch nicht „du bist dran“. Gemildert dadurch, dass man Zeit hat (Zugzeit 15 s) und ungültige Karten grau sind. |
| Leck im U-Boot (neu) | ✅ | Sofort klar. Der Haken ist eher der Spaß: Es ist reiner Zufall, und der erste Countdown von 20 s fühlt sich nach Warten an. |
| Mongo-Börse (neu) | 🟡 | Das Ziel („am reichsten sein“) ist klar. Der Bildschirm ist sehr dicht (etwa 30 Knöpfe, 6 Felder), man weiß nicht, wohin man zuerst schauen soll. Ein Kauf hat keine sichtbare Bestätigung außer einem Klick-Ton. |
| Brückenbauer (seit 3.4.0 ganz neu, Stand davor) | 🟡 | Die Farb-Rückmeldung (gelb hält gerade so, rot bricht) ist gut. Die Hinweiszeile ist sehr lang, der Unterschied Strebe/Pfeiler braucht Zeit, und während des Baus gibt es keinen Zwischenstand. |
| Pointen-Battle (neu) | ✅ | Bekanntes Partyspiel-Format, gut beschriftet. |
| Mongo-Imbiss (neu) | 🟡 | „Essen verkaufen, Geld verdienen“ ist klar. Die Hebel sind aber unsichtbar: Der Ruf steigt nur bei ≤ 5 T, über etwa 7,5 T gehen die Kunden heim, und Restvorrat ist am Ende nichts wert. Der Knopf „Ratten schicken“ versteckt sich in der Rangliste. |
| Mongo-Küche (neu) | ❌ | Die Kette „Zutat holen → schneiden/braten → auf Teller → Ausgabe“ steht nirgends. Teller und Ausgabe fehlen in der Hinweiszeile. Fleisch brät von selbst und verbrennt. Der Küchen-Hinweis geht hinter dem Ladescreen verloren (siehe oben). Wer das Vorbild-Genre kennt, kommt zurecht, alle anderen nicht. |
| Mongo-Taktik (neu) | 🟡 | Die Anleitung im Spiel ist gut („Kauf Helden … zieh sie aufs Brett“). Auto-Battler kennen viele aber nicht. Das Verschmelzen (3 zu 1) wird nicht vorgeführt, und dass die Bank sich von selbst aufs Brett setzt, überrascht. |
| Schleuder-Mongos (neu) | ✅ | Das Prinzip „Ziehen und loslassen“ mit Flugbahn-Punkten erklärt sich selbst. Was Eis, Holz, Stein und Pokal wert sind, steht nicht im Spiel. |
| Chaos-Minigolf (neu) | ✅ | Minigolf. Jede Gefahr wird beim ersten Auftreten erklärt (Lava +1, Looping zu langsam). Dass man erst schlagen kann, wenn der Ball liegt, sagt der Hinweis nicht. |
| U-Boot im Dunkeln (neu) | ✅ | **Der Maßstab**, siehe Abschnitt 2. |
| Schwerkraft-Billard (neu) | ✅/🟡 | Das Ziel ist glasklar („Schieß die anderen in die Sonne!“), mit Flugbahn-Vorschau. Der orange Sog-Ring wird nicht erklärt. |

**Unübersichtlich sind also vor allem:**
- ❌: Stichfest, Mongo-Küche, Mongo Fighters, Liga der Mongos
- 🟡: Piratenschiffe, Mongo-Imbiss, Mongo-Börse, Brückenbauer, Flugzeuge abschießen, Mongo-Taktik, Kaiju-Alarm (Armee), Kissenschlacht, Mongo-Panzer, Flieger, Sniper vs Runner, Mongo Royale

**Die Ursachen, gebündelt:**
1. **Zu viele Regeln auf einmal.** Das betrifft Stichfest, Küche, Piraten, Imbiss und Liga. Wirtschafts- und Kartenspiele bringen mehrere Hebel mit, die alle gleichzeitig zählen.
2. **Unsichtbare Mechanik.** Beispiele: Imbiss-Preisgrenzen, Zerzaust-%, Sog-Ring, Bucht zählt nur allein, Stichfest-Wertung, Mech-Punkte.
3. **Die eigene Rolle oder das eigene Team wird nicht laut gesagt.** Betroffen sind Piraten, Liga, Rocket und Flieger im Team.
4. **Kein Wegweiser zum Ziel.** Ziel bei Sniper vs Runner, Truhen bei Piraten, Fahrzeuge bei Kaiju.
5. **Zu lange Hinweis- und Steuerungszeilen.** Fighters, Brückenbauer, Royale, Flugabwehr.
6. **Fehlende Rückmeldung auf die eigene Handlung.** Börsen-Kauf, Imbiss-Verkauf beim Spieler selbst, Stichfest ohne Ton, Kaiju-Armee ohne Trefferanzeige.
7. **Tod lehrt die Regel.** Panzer-Abpraller, Küchen-Fleisch, Kissen-Prozente.

Die guten Modi (✅) machen dagegen fast alle, was das U-Boot macht: eine Startmeldung mit dem Ziel,
eine kurze Hinweiszeile und eine Erklärung im Moment des ersten Fehlers.

---

## 4. Drei Varianten

### Variante A: „Die ersten 15 Sekunden“ im Spiel selbst (ohne Kernänderung)

**Was gebaut würde:** Jedes komplexe Minispiel bekommt nach dem U-Boot-Muster vier Bausteine:

1. **Startmeldung mit Ziel und Rolle**, groß in der Mitte, 3–4 s, ausgelöst erst in `start()` (nicht in
   `_ready()`, sonst verpufft sie hinter dem Ladescreen). Beispiele: „Du bist KANONIER: 3× {primary}
   laden, dann Feuer!“ oder „Du bist Team Sonne (links): Zerstör den Kern rechts!“.
2. **Hinweiszeile unten mit höchstens 3 Punkten**, passend zur Lage. In den ersten 15 s steht dort der
   nächste Schritt, danach nur noch die Tasten. Ein Beispiel für die Küche: „Zutat holen → schneiden →
   auf Teller → zur Ausgabe“.
3. **„Erklären, wenn es zuschlägt“**: eine Mitteilung, sobald eine unsichtbare Regel zum ersten Mal
   wirkt. Beispiele: „Sog! Schieß dich raus!“, „Über 7 T kommen kaum Kunden“, „Abpraller treffen
   auch dich!“, „Fleisch verbrennt gleich!“. Jede Mitteilung erscheint nur einmal pro Runde.
4. **Wegweiser und Rückmeldung**: ein Label3D „ZIEL ▼“ oder „Truhe ▼“ ohne Tiefentest, „+X T“ über
   der eigenen Bude, „Treffer!“ beim eigenen Schuss, Töne in Stichfest.

Damit nicht jedes Spiel das neu erfindet, kommt ein kleiner gemeinsamer Helfer nach
`minigames/shared/` (also **nicht** nach `core/`), etwa `first_seconds_hints.gd`. Er bietet:
- `show_goal(text, seconds)`
- `step_hint(text)` für die ersten N Sekunden
- `explain_once(key, text)`, merkt sich, was schon erklärt wurde

Dazu kommt die 10-Sekunden-Regel aus Abschnitt 2 als Prüfliste in `docs/entwicklung.md` („Ein neues
Minispiel hinzufügen“), damit neue Modi von Anfang an so gebaut werden.

- **Betrifft:** alle 🟡/❌-Modi, jeder einzeln, Maßnahmen siehe Abschnitt 5.
- **Aufwand:** Helfer und Prüfliste etwa ½ Tag. Pro Modus ½ bis 1 Tag (Text, Auslöser, ein Botlauf,
  ein Screenshot). Für die 12 wichtigsten Modi zusammen also etwa 6–9 KI-Arbeitstage, gut aufteilbar
  in einzelne kleine Branches.
- **Joshs Kern:** **nein.** Nur Minispiel-Ordner und `minigames/shared/`. Josh muss nur bei seinen
  eigenen Modi gefragt werden: Flugabwehr ist ganz von ihm, Flieger überwiegend.
- **Vorteile:**
  - wirkt genau dort, wo der Spieler hinschaut
  - stufenweise lieferbar, jeder Modus für sich
  - kein Risiko für den Ablauf der Partie
  - folgt dem Muster, das beim U-Boot nachweislich funktioniert
- **Nachteile:**
  - Fleißarbeit pro Modus
  - sieht von Spiel zu Spiel leicht unterschiedlich aus, solange nicht alle den Helfer nutzen
  - komplizierte Regeln bleiben kompliziert, sie werden nur besser erklärt

### Variante B: Neuer Ladescreen „Ziel zuerst“, mit Bild und Erstspieler-Verlängerung (Kernänderung)

**Was gebaut würde:**

1. **Neue Felder in `MinigameInfo`:**
   - `goal`: ein Satz, z. B. „Versenk die anderen.“
   - `core_controls`: höchstens 3 Tasten
   - optional `steps`: 3 kurze Schritte mit Symbol, z. B. „① Zutat holen ② schneiden ③ an die Ausgabe“

   `description` und `controls` bleiben für das Menü des Spielleiters.
2. **`round_overlay._show_intro` neu geordnet:**
   - `goal` groß als erstes
   - darunter die Schritte und die 3 Kerntasten
   - das Vorschaubild aus `assets/modi/<id>.webp` daneben, für alle 48 Modi gibt es schon eins
   - Rekord und Bestenliste klein am Rand
3. **Erstes Mal länger:** Der Client merkt sich lokal (`user://`), welche Modi er schon gesehen hat.
   Hat ein Spieler der Runde einen Modus noch nie gespielt, dauert das Intro z. B. 9 statt 5 s.
   Dafür muss der Client es dem Server melden, und der Server wartet höchstens bis zu einer Obergrenze,
   ähnlich wie heute schon `INTRO_MAX`.
4. Optional später: eine kurze **gezeigte Szene** statt des Standbilds. Das wären 3–4 Sekunden mit
   Bots, die das Spiel im Kleinen vorführen, als Zusatz-Szene pro Modus. Das ist teuer und gehört
   nicht in den ersten Schritt.

- **Betrifft:** alle Modi. `goal` und `core_controls` müssen für alle 48 geschrieben werden; das ist
  reine Textarbeit.
- **Aufwand:**
  - Felder und neues Layout: etwa 1–1½ Tage
  - Texte für alle Modi: etwa ½ Tag
  - Erstspieler-Verlängerung über das Netz: etwa 1 Tag plus Netztest
  - gezeigte Szenen: 1–2 Tage **pro Modus**, darum nur für einzelne
- **Joshs Kern:** **ja.** `core/minigame_info.gd`, `ui/round_overlay.gd` und für die Verlängerung
  `core/game_manager.gd` (Phasendauer, Netz). Nur nach Absprache mit Josh.
- **Vorteile:**
  - einheitlich für alle Modi, auch für künftige
  - entrümpelt den Ladescreen: heute stehen dort bis zu 12 Steuerungspunkte, die niemand in 5 s
    liest
  - Neulinge bekommen mehr Zeit, Kenner verlieren keine
- **Nachteile:**
  - der Ladescreen bleibt ein Ladescreen: Was man nur liest, vergisst man beim Countdown wieder
  - wirkt allein deutlich schwächer als A
  - die Erstspieler-Verlängerung braucht Netzcode im Kern
  - die gezeigten Szenen kosten viel

### Variante C: Vereinfachen und Aufwärmen, für die schwersten Modi (gezielt, teils Kern)

**Was gebaut würde:** Zwei Werkzeuge, nur für die vier ❌-Modi und höchstens zwei, drei 🟡-Modi:

1. **Einsteiger-Fassung.** Beim ersten Durchgang einer Partie bleibt ein Teil der Regeln weg. Er kommt
   erst später dazu, wenn der Modus in derselben Partie erneut drankommt, oder ab Durchgang 2.
   Beispiele:
   - Stichfest: Runde 1 ohne Sonderkarten außer Raketen-Mongo und Heißer Kartoffel
   - Küche: die ersten 30 s nur Gerichte ohne Fleisch, die Bewegung der Küche setzt erst danach ein
   - Piraten: Truhen und Goldrausch erst ab der zweiten Minute
   - Fighters: Block und Ducken zählen erst ab dem Viertelfinale

   Das ist **Minispiel-lokal** und braucht keinen Kern.
2. **Aufwärm-Sekunden ohne Punkte.** Die ersten 15–20 s eines Modus zählen nicht. Man kann
   ausprobieren, Treffer zählen nicht, Fehler kosten nichts. Am Bildschirmrand steht „PROBE – zählt
   noch nicht“. Danach folgt ein kurzes „Jetzt gilt’s!“ und der Zähler beginnt neu.
   - **Lokal** in Modi mit eigener Bauphase oder Wiederauftauchen machbar: Börse, Imbiss, Küche,
     Kaiju, Piraten.
   - **Allgemein** wäre eine neue Phase `WARMUP` zwischen COUNTDOWN und PLAYING nötig, und die ist
     **Kern** (`GameManager`).

- **Betrifft:** Stichfest, Mongo-Küche, Mongo Fighters, Liga der Mongos, optional Piratenschiffe und
  Mongo-Imbiss.
- **Aufwand:** Einsteiger-Fassung 1–2 Tage je Modus, wegen der Balance und der Tests. Lokale
  Aufwärmphase ½–1 Tag je Modus. Eine allgemeine WARMUP-Phase im Kern etwa 2 Tage plus Absprache.
- **Joshs Kern:** Einsteiger-Fassung und lokales Aufwärmen nein. Eine allgemeine Phase ja.
- **Vorteile:**
  - setzt an der Ursache an (zu viele Regeln), statt sie nur zu erklären
  - Aufwärmen nimmt die Angst vor Fehlern, wie das Wiederauftauchen beim U-Boot
- **Nachteile:**
  - verändert das Spielgefühl und die Balance, und Josh bzw. die Urheber der Modi müssen zustimmen
  - Aufwärmzeit verlängert jede Runde, auch für Kenner
  - „Regeln kommen später dazu“ kann auch verwirren, wenn es nicht angesagt wird

### Empfehlung

**Zuerst Variante A**, und zwar mit den Modi aus Abschnitt 5 in der dort genannten Reihenfolge.
- Sie wirkt am stärksten, weil sie das U-Boot-Muster überträgt.
- Sie lässt sich modusweise liefern und berührt Joshs Kern nicht.
- Als Erstes käme der Küchen-Fehler (Hinweis hinter dem Ladescreen). Das ist ein Einzeiler.

**Aus Variante B nur den billigen Teil**, und erst nach Absprache mit Josh: das Feld `goal` groß
zuerst im Ladescreen und die Steuerung dort auf 3 Kerntasten kürzen. Erstspieler-Verlängerung und
gezeigte Szenen erst, wenn A nicht reicht.

**Variante C nur dort, wo A sichtbar nicht genügt.** Das sind voraussichtlich Stichfest und Liga der
Mongos, die man nach A noch einmal mit echten Leuten ausprobieren sollte. Liga ist ohnehin aus
Voreinstellung aus und könnte das bleiben, bis es sitzt.

---

## 5. Maßnahmen pro unübersichtlichem Modus

Die Reihenfolge nennt den Nutzen pro Aufwand. Alle Maßnahmen gehören zu Variante A, außer sie sind
eigens markiert.

1. **Mongo-Küche** ❌
   1. Küchen-Hinweis erst in `start()` zeigen, oder den `_message_time` anhalten, solange `not _running`. Das ist ein Fehler und ein Einzeiler (`mongo_kueche.gd:176`).
   2. Zweite Hinweiszeile mit der Kette: „Zutat holen → schneiden/braten → auf Teller → zur Ausgabe“.
   3. Die Hand-Anzeige sagt den nächsten Schritt, z. B. „Salat (roh): ab aufs Brett“, „Fleisch fast verbrannt!“.
2. **Stichfest** ❌
   1. Wertung in der Ansage-Phase in die Hinweiszeile: „Genau getroffen: 10 + 5 je Stich · daneben: −5 je Stich“.
   2. Legende über der Punktliste („Punkte · Name · Stiche/Ansage“) und die Zeile grün, wenn man auf Kurs ist, sonst rot.
   3. Töne für „Du bist dran“, „Stich gewonnen“ und das Rundenende. Bisher gibt es keinen einzigen Ton.
   - Variante C: Runde 1 nur mit Raketen-Mongo und Heißer Kartoffel als Sonderkarten.
3. **Piratenschiffe** 🟡
   1. Rolle groß ansagen statt nur „Leinen los!“, z. B. „Du bist STEUERMANN: Fahr in die Schatzbucht (Bojenring)!“ / „Du bist KANONIER: 3× {primary} laden, dann Feuer!“.
   2. Statuszeile „Bucht: +2 Gold/s, solange ihr allein drin seid“, damit man versteht, was „umkämpft“ heißt.
   3. Label3D „Truhe ▼“ über treibenden Truhen.
4. **Mongo-Imbiss** 🟡
   1. Unter dem Preis die Grenzen anzeigen: „≤ 5 T: Ruf steigt · über 7 T: kaum Kunden“.
   2. „+X T“ bei jedem Verkauf über der eigenen Bude.
   3. Startmeldung „Zutaten nachkaufen, bevor der Vorrat leer ist! Restvorrat zählt am Ende nicht.“
5. **Liga der Mongos** ❌ (aus Voreinstellung aus)
   1. Eigenes Team in die große Startmeldung („Du bist Zunder (Magier), Team Sonne (links)“) und ein ▶ vor die eigene Seite in der Kopfzeile.
   2. Erste 15 s Hinweis: „Rechtsklick = laufen/angreifen · Folge deinen Vasallen zum gegnerischen Turm“.
   3. Bei WASD-Eingabe kurz „Laufen mit Rechtsklick“ einblenden.
6. **Mongo Fighters** ❌
   1. Hinweiszeile auf „{primary} schlagen · {aim} stark · {interact} Spezial“ kürzen. Block, Ducken und Gamepad gehören nur in den Ladescreen.
   2. Auf den Auswahlkarten ein Satz zum Spielstil je Held.
   3. „Spezial bereit!“ kurz aufblitzen lassen.
7. **Mongo-Börse** 🟡
   1. Ergebnis des Handels kurz an der Aktienzeile zeigen („+10 Tung, −312 T“). Bisher gibt es nur einen Klick-Ton.
   2. Startmeldung „Kauf, was steigt, verkauf vor dem Absturz!“.
   3. Den Crash-Knopf einmal pulsieren lassen, damit man ihn findet.
8. **Brückenbauer** 🟡
   1. Hinweiszeile auf zwei kurze Zeilen kürzen.
   2. Kosten am Mauszeiger zeigen („1 Holz“).
   3. Statuszeile „Übriges Holz entscheidet bei Gleichstand“.
9. **Kaiju-Alarm (Armee)** 🟡
   1. Nah an einem freien Fahrzeug „{interact}: in Panzer/Jet steigen“ in die Hinweiszeile.
   2. Fadenkreuz kurz rot bei eigenem Treffer, wie `_hit_flash` im Flieger.
   3. „Dein Schaden: N“ in der Armee-Zeile, weil er die Platzierung entscheidet.
10. **Flugzeuge abschießen** 🟡 (Joshs Modus, mit ihm absprechen)
    1. Flak-Zeile auf „Magazin 14/20“ kürzen. Die Ring-Erklärung nur 10 s nach dem Hinsetzen zeigen.
    2. In der Vorbereitung deutlicher sagen: „Flak = Abschüsse, Scheinwerfer = macht Flugzeuge sichtbar“.
    3. Ein getroffenes Flugzeug kurz aufleuchten lassen, auch ohne Licht.
11. **Mongo-Taktik** 🟡
    1. Ladenkarten markieren, die ein Verschmelzen vollenden würden („2/3“).
    2. Info-Zeile ergänzen: „Freie Plätze füllen sich von der Bank“.
12. **Kissenschlacht** 🟡
    1. „Zerzaust 40 %“ erklären: Startmeldung „Je zerzauster, desto weiter fliegst du!“.
    2. Mitte: „Windböe!“, wenn eine Böe einsetzt.
    3. „Treffer! +12 %“ für den Angreifer.
13. **Mongo-Panzer** 🟡
    1. „Los!“ ergänzen zu „Los! Abpraller treffen auch dich!“.
    2. Kurze Ziellinie bis zum ersten Abpraller.
    3. Eigenen Panzer am Start mit Ring oder Pfeil markieren.
14. **Sniper vs Runner** 🟡
    1. Label3D „ZIEL ▼“ ohne Tiefentest über dem Rohbau, für Runner.
    2. Runner-Startmeldung ergänzen: „Ziel: Rohbau hinten, dort wartet ein Gewehr“.
15. **Flieger** 🟡 (überwiegend Joshs Modus)
    1. Erste 8 s: „Grüner Punkt = wohin du fliegst · Kreis = wohin du schießt“.
    2. Im Team-Modus eine kleine Team-Markierung auf jeder Entfernung, nicht erst ab 180 m.
    3. „Motor!“ oder „Pilot!“ neben dem Trefferblitz.
16. **Mongo Royale** 🟡 (aus Voreinstellung aus)
    1. Steuerungszeile im Ladescreen auf 5 Kernpunkte kürzen, der Rest kommt über die Hinweise im Spiel.
    2. Nach der Landung 8 s: „Kisten öffnen ({interact}) – Waffe suchen“.

**Kleinigkeiten bei Modi, die schon klar sind** (bei Gelegenheit, je ein paar Zeilen):

- **Malerei:** Startmeldung „Lauf los – färb den Boden!“.
- **Schwerkraft-Billard:** „Sog! Schieß dich raus!“, sobald man in den orangen Ring gerät.
- **Chaos-Minigolf:** Hinweis „Warte, bis dein Ball liegt“, solange er rollt.
- **Schleuder-Mongos:** Werte in der Hinweiszeile („Pokal 50 · Stein 20 · Holz 10 · Eis 5“).
- **Mongo-Mechs:** Tastenhinweis 8 statt 4 s.
- **Rocket Mongos:** beim ersten Anstoß „Du bist Team Orange – schieß ins blaue Tor“.
- **Leck im U-Boot:** ersten Countdown kürzen (etwa 12 statt 20 s).
- **Verstecken:** „Daneben – 2 s Pause!“ und „Pfiff in N s“.
- **Tung Tung Tung Sahur und Verstecken:** fest verdrahtete Tastennamen auf `Keybinds.fill`
  umstellen. Das ist kein Verständnis-, sondern ein Tastenbelegungsfehler.

---

## 6. Offene Fragen

- **An Niklas:** Welche Modi meinst du konkret? Die Auswertung hier vermutet Küche, Stichfest,
  Piraten, Imbiss und Börse. Soll der erste Schritt nur diese fünf umfassen?
- **An Josh:** Darf der Ladescreen im Kern auf „Ziel zuerst, 3 Kerntasten“ umgestellt werden (Teil
  von Variante B)? Gilt das auch für Änderungen an seinen Modi Flugzeuge abschießen und Flieger?
- **Einsteiger-Fassungen (Variante C):** Sie verändern die Balance. Die Urheber müssen zustimmen,
  bei Stichfest also Nico.
