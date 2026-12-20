# Emotes: Winken, Tanzen, Lachen und mehr

Kurze Bewegungen der Spielfigur, die alle Mitspieler sehen. Jedes Emote ist **eine einzige Datei**.

- [So benutzt man sie](#so-benutzt-man-sie)
- [Ich habe eine Idee (ohne Programmieren)](#ich-habe-eine-idee-ohne-programmieren)
- [Für die KI, die es baut](#für-die-ki-die-es-baut)

---

## So benutzt man sie

- **T gedrückt halten** öffnet das Emote-Rad in der Bildmitte. Mit der Maus auf ein Emote zeigen und
  T loslassen löst es aus; bleibt die Maus in der Mitte, passiert nichts. Das Mausrad blättert zur
  nächsten Seite (ab neun Emotes).
- In der Lobby öffnet auch ein Knopf das Rad; dann wählt ein Klick, ESC schließt.
- **1 bis 8** lösen ein Emote direkt aus, ohne Rad.
- Es geht in der **Lobby**, beim **Rundenergebnis** und bei der **Siegerehrung**. Während des Spiels
  nur in Plattform-Fallen, Jump and Run, Bodenlava, Malerei-Arena, Sumo-Ring und Heiße Kartoffel sowie in Mongo Royale auf dem Flugzeug (vor dem Absprung).
- Man kann sich dabei weiter bewegen: Wer läuft oder sitzt, macht das Emote mit Kopf und Armen.
- Zwischen zwei Emotes vergehen mindestens 1,5 Sekunden. Vorteile im Spiel gibt es dadurch nie.

## Ich habe eine Idee (ohne Programmieren)

Du musst nichts können. Kopiere die Vorlage, fülle sie aus und schick sie an Josh oder
Niklas. Eine KI baut daraus das Emote.

### Vorlage zum Kopieren

```text
Neues Emote für Mongo Party (bitte nach docs/emotes.md bauen):

Name (höchstens 11 Buchstaben):
So bewegt sich die Figur (1 bis 3 Sätze):
Das ruft sie dabei (kurz, darf leer sein):
Wie lange? (1 bis 5 Sekunden):
Dazu: nichts / Tränen / Konfetti / Strahl
```

### Beispiel

```text
Neues Emote für Mongo Party (bitte nach docs/emotes.md bauen):

Name: Huhn
So bewegt sich die Figur: Sie beugt sich vor, flattert mit den Armen und pickt mit dem Kopf.
Das ruft sie dabei: Bok bok bok!
Wie lange? 3 Sekunden
Dazu: nichts
```

**Gut zu wissen:** Die Figur hat keine Ellenbogen, Knie, Hände und kein Gesicht, das sich bewegt.
Große, übertriebene Bewegungen wirken am besten. Bitte keine Tänze aus anderen Spielen nachbauen.

---

## Für die KI, die es baut

Lege `assets/emotes/<kennung>.json` an. **Mehr ist nicht nötig**: Das Spiel findet die Datei
selbst, auch im exportierten Spiel. Kein Code, keine Liste, nichts herunterladen.

1. Ähnliches Emote als Vorlage ansehen (Arme: `winken.json`, ganzer Körper: `tanzen.json`,
   Drehung: `helikopter.json`, Liegen: `umfallen.json`, Kriechen am Boden: `wurm.json`).
2. Datei schreiben (Format unten).
3. Prüfen und **das Bild wirklich ansehen** (nur Python nötig):
   ```bash
   tools/emotes_pruefen.py                                # alle Dateien prüfen
   tools/emotes_pruefen.py --bild /tmp/a.png KENNUNG      # acht Augenblicke von vorn
   tools/emotes_pruefen.py --bild /tmp/b.png --seite KENNUNG   # von der Seite
   ```
   Achte auf: versinkt nichts im Boden, schwebt nichts ungewollt, erkennt man die Bewegung?
4. Wenn Godot da ist: `godot --headless --path . --script tools/emote_test.gd`.

### Die Datei

```json
{
	"name": "Huhn",
	"order": 90,
	"text": "Bok bok bok!",
	"duration": 3,
	"cycle": 0.5,
	"pose": {
		"arm_l": [[0, 0, 20], [0.5, 0, 80], [1, 0, 20]],
		"arm_r": [[0, 0, 20], [0.5, 0, 80], [1, 0, 20]],
		"head": [[0, -10, 0, 0], [0.5, 35, 0, 0], [1, -10, 0, 0]],
		"body": [[0, 20, 0, 0]]
	}
}
```

| Feld | Bedeutung |
|---|---|
| Dateiname | Kennung: `a-z`, `0-9`, `_`, höchstens 32 Zeichen |
| `name` | Text im Rad, höchstens 11 Zeichen |
| `text` | Ruf über dem Namen, höchstens 18 Zeichen (darf fehlen) |
| `hand_l`, `hand_r` | kurzer Ruf (höchstens 3 Zeichen), der der linken bzw. rechten Hand folgt, z. B. eine Zahl über der Faust (darf fehlen) |
| `order` | Platz im Rad, klein = zuerst. Die ersten acht liegen auf den Tasten 1 bis 8, weitere auf der nächsten Seite (Mausrad im offenen Rad). Neue Emotes hinten anstellen (90, 100 …), damit sich niemand umgewöhnen muss. |
| `duration` | Dauer in Sekunden (1 bis 5) |
| `cycle` | so lange dauert ein Durchgang der Bewegung, dann beginnt sie von vorn (fehlt = `duration`) |
| `effect` | `tears` (Tränen), `confetti`, `pee` (gelber Strahl im Bogen nach vorn, spritzt am Boden, kleine Pfütze; dazu plätschert der Ton `pissen` als Schleife an der Figur, für alle in der Nähe hörbar, er endet mit dem Emote), `poop` (Schweißtropfen, nach 3 s Sound und ein Haufen hinter der Figur, siehe unten) oder `cigarette` (Feuerzeug, Zigarette, Rauch und Kippe; nur mit der Haltung aus `rauchen.json`, siehe unten), darf fehlen |
| `pose` | die Bewegung, siehe unten |

### Die Bewegung (`pose`)

Je Körperteil eine Liste von Haltepunkten `[Zeitpunkt, Werte …]`. Der Zeitpunkt läuft von `0` (Anfang
des Durchgangs) bis `1` (Ende); dazwischen wird weich übergeblendet. Damit eine Wiederholung nicht
ruckt, ist der letzte Haltepunkt gleich dem ersten. Ein einziger Haltepunkt = feste Haltung.
Körperteile, die fehlen, bleiben ruhig.

| Körperteil | Werte (Grad, `height` in Metern) |
|---|---|
| `arm_l`, `arm_r` | nach vorn heben (0 = hängt, 90 = nach vorn, 180 = nach oben), zur Seite abspreizen (negativ = vor den Bauch) |
| `leg_l`, `leg_r` | nach vorn, zur Seite |
| `head` | nicken (positiv = nach unten), nach links drehen, nach links neigen |
| `body` | nach vorn lehnen, nach links drehen, nach links neigen |
| `height` | Höhe über dem Boden (-0.5 bis 2; negativ nur, wenn die Beine nach vorn gehen, z. B. Hocke) |

- „Links“ ist aus Sicht der Figur. Der Körper dreht sich um den Punkt zwischen den Füßen: Beim
  Liegen (`body` -88) braucht es `height` 0.22, beim Kopfstand (180) 1.87, sonst versinkt sie.
- Hocke ohne Knie (`haufen.json`): Beine 78 nach vorn und 25 zur Seite, Körper 15 bis 20 vor, `height` -0.3.
- Bäuchlings liegen (`wurm.json`): `body` 85, `height` 0.2, Kopf -50 (schaut nach vorn). Buckel
  wie eine Raupe: Körper über 90 (Kopf zum Boden), Beine nach vorn, Hüfte oben, z. B. `body` 112,
  Beine 100, `height` 0.93 (dazwischen 100 / 48 / 0.62).
- Ganze Drehungen: über 360 hinausgehen (`[[0, 0, 0, 0], [1, 0, 720, 0]]` = zweimal herum).
- Läuft, fällt oder sitzt die Figur, wirken nur `head`, `arm_l` und `arm_r`.

### Wie es im Spiel funktioniert

| Was | Wo |
|---|---|
| Dateien lesen und prüfen, Haltung zu einem Zeitpunkt | `core/emotes/emote_registry.gd`, `emote.gd` (gleiche Rechnung in `tools/emotes_pruefen.py`: **immer beide ändern**) |
| Auf der Figur abspielen | `Character.play_emote()`, in Minispielen automatisch über `setup_for_player()` |
| Tränen, Konfetti, Strahl, Schweiß | `core/emotes/emote_effect.gd` |
| Haufen (Emote „Haufen“) | `core/emotes/emote_heap.gd`, Sound `assets/sounds/haufen.wav` aus `tools/sounds_erzeugen.py` |
| Zigarette und Kippe (Emote „Rauchen“) | `core/emotes/emote_cigarette.gd`, `emote_butt.gd`, Sound `assets/sounds/feuerzeug.wav` aus `tools/sounds_erzeugen.py` |
| Netzwerk | `NetworkManager`, Abschnitt „Emotes“ |
| Wann erlaubt | `GameManager.emotes_allowed()` |
| Auswahlrad, Tasten | `ui/emote_wheel.gd`, Aktion `emote_menu` in `project.godot` |

- Der Client schickt nur die Kennung. Der Server prüft Absender, Kennung, Spielphase und
  Abklingzeit (`EMOTE_COOLDOWN`) und verteilt sie an alle.
- Nur Optik: Position, Kollision und Steuerung ändern sich nicht.
- Der Haufen (`poop`): Jeder Rechner legt ihn selbst ab, wenn er das Emote abspielt, also ohne
  eigene Nachricht. Er hängt am nächsten Vorfahren der Figur, der kein Körper (`PhysicsBody3D`)
  ist, läuft also nicht mit und verschwindet mit dem Minispiel bzw. der Lobby. Er liegt hinter
  der Figur und zur Seite versetzt (`EmoteHeap.SPOT`), sonst verdecken ihn die Beine, auf der
  Lobby-Bühne (Figuren schauen zur Kamera) sogar ganz. Liegt dort schon einer, rückt der neue
  daneben (`SPACING`). Keine Kollision, 60 s liegen, dann 1,5 s wegsinken (Größe statt
  Transparenz, keine neue Shader-Variante). Höchstens 3 je Figur und 24 insgesamt, sonst fliegt
  der älteste. Darüber 4 Fliegen und 3 Stinkwölkchen (CPU-Teilchen). Wird das Emote vor 3 s
  abgebrochen, gibt es weder Sound noch Haufen. Die Liste der Haufen ist statisch: Haufen, die
  mit ihrer Szene freigegeben werden, gehen in `_exit_tree` raus, und `_prune()` filtert ohne
  Typ (ein freigegebenes Objekt in einem Lambda mit `h: Node3D` lässt `filter()` abbrechen,
  danach erschien bis zum Neustart kein Haufen mehr). Tests: `tools/emote_haufen_test.tscn`
  (Hocke, Sound, Lebensdauer, Obergrenzen) und `tools/emote_haufen_sicht_test.tscn`
  (Sichtbarkeit per Strahlen von Lobby-, Third-Person- und Frontkamera, jeder Rechner legt
  seinen Haufen, Szenenwechsel, Abstand).
- Rauchen (`cigarette`): Die Figur zündet sich mit einem Feuerzeug (Funken, kleine Flamme, Ton
  `feuerzeug` an der Figur) eine Zigarette an, nimmt drei Züge (Glut glüht hell auf, dünner Rauchfaden
  von der Glut) und bläst dazwischen dreimal Rauch aus, dann schnippt sie die Kippe nach vorn weg. Die
  Kippe fliegt im Bogen, sprüht beim Aufprall ein paar Funken, liegt 6 s glimmend mit Rauchfaden am
  Boden und schrumpft in 1 s weg. Der Zeitplan steht in `emote_cigarette.gd` (`PUFFS`, `EXHALES`,
  `THROW_AT`) und passt zu den Haltepunkten in `rauchen.json`: **beide zusammen ändern**. Die Lage
  der Zigarette in der Faust (`HOLD_AT`, `HOLD`) ist aus der Zug-Haltung ausgerechnet; der Test prüft,
  dass der Filter dann an den Lippen liegt. Die Kippe hängt wie der Haufen in der Welt (kein Körper,
  keine Kollision), die Bodenhöhe am Landepunkt kommt aus einem Strahl (ohne den Körper der Figur),
  höchstens 3 je Figur und 24 insgesamt. Abbruch vor dem Wurf: Zigarette und Feuerzeug sind sofort
  weg, keine Kippe. Test: `tools/emote_rauchen_test.tscn`.
- Nur für einen Abschnitt erlauben: `Minigame.emotes_allowed_now(id)` überschreiben (Royale: nur im Flugzeug).
- Neues Minispiel: In seiner `info.tres` schaltet `emotes_while_playing = true` Emotes während des
  Spiels frei. Nur, wo sie niemanden verraten (Verstecken) oder verdecken (Schießspiele) und T und
  1 bis 8 frei sind.
- Neuer Effekt: `emote_effect.gd`, `EFFECTS` in `emote.gd` und in `tools/emotes_pruefen.py`.
- Testen ohne Tastatur: `--auto-emote [KENNUNG]` löst alle 2 s eines aus und schreibt jedes
  empfangene ins Log.
