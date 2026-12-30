# Emotes: Winken, Tanzen, Lachen und mehr

Kurze Bewegungen der Spielfigur, die alle Mitspieler sehen. Jedes Emote ist **eine einzige Datei**.

- [So benutzt man sie](#so-benutzt-man-sie)
- [Freischalten und Emote-Rad belegen](#freischalten-und-emote-rad-belegen)
- [Ich habe eine Idee (ohne Programmieren)](#ich-habe-eine-idee-ohne-programmieren)
- [Für die KI, die es baut](#für-die-ki-die-es-baut)

---

## So benutzt man sie

- **T gedrückt halten** öffnet das Emote-Rad in der Bildmitte. Mit der Maus auf ein Emote zeigen und
  T loslassen löst es aus; bleibt die Maus in der Mitte, passiert nichts. Das Mausrad blättert zur
  zweiten Seite, wenn dort etwas liegt.
- In der Lobby öffnet auch ein Knopf das Rad; dann wählt ein Klick, ESC schließt.
- **Controller:** View (PlayStation: Share/Create) öffnet das Rad, linker Stick oder Steuerkreuz zeigen, A löst aus, LB/RB blättern, B oder View schließt.
- **1 bis 8** lösen das Emote auf Platz 1 bis 8 der ersten Seite direkt aus, ohne Rad.
- Es geht in der **Lobby**, beim **Rundenergebnis** und bei der **Siegerehrung**. Während des Spiels
  nur in Minispielen, die es erlauben (`emotes_while_playing = true` in ihrer `info.tres`; in Mongo Royale nur auf dem Flugzeug, vor dem Absprung).
- Man kann sich dabei weiter bewegen: Wer läuft oder sitzt, macht das Emote mit Kopf und Armen.
- Kopfkreisel geht nur im Stehen und Sitzen: Wer losläuft, springt oder getroffen wird, hat den Kopf sofort wieder auf.
- Jonglieren läuft, bis man abbricht: dasselbe Emote noch einmal auslösen oder ein anderes machen.
- Zwischen zwei Emotes vergehen mindestens 1,5 Sekunden. Vorteile im Spiel gibt es dadurch nie.

## Freischalten und Emote-Rad belegen

Emotes schaltet man frei wie Kosmetik ([`docs/kosmetik.md`](kosmetik.md), „Seltenheitsgrade“, „Quellen“,
„Bedingungen“): Jedes hat einen Seltenheitsgrad (gewöhnlich, selten, episch, legendär) und genau einen Weg,
von Anfang an (`start`), im Battle Pass (`pass`), im Shop gegen Mongo-Münzen (`shop`) oder durch einen Erfolg
(`earned`).

- **Von Anfang an** hat jeder die fünf Basis-Emotes Winken, Tanzen, Jubeln, Lachen und Oink: Das Rad ist nie leer.
  Ein später dazugekommenes Basis-Emote (Oink) liegt bei selbst belegtem Rad nicht von selbst darauf, man legt es im Spind dazu.
- **Alte Konten** (Daten-Version 1, also von vor diesem Update) behalten alle 14 Emotes, die es vorher gab
  (`LEGACY_EMOTES` in `core/cosmetics/cosmetic_stats.gd` und `account_service/.../rules/stats.py`, Migration
  `006_emotes.sql` für Konten ohne Fortschritt). Sie bekommen trotzdem ihre Seltenheit angezeigt.
- **Entzogen (Daten-Version 3):** Alle Emotes außer den Basis-Emotes wurden jedem entzogen, auch vom
  Emote-Rad (`REVOKED_EMOTES`, gleiche Liste in Spiel und Dienst; jeder Stand vor Version 3 verliert sie beim
  Laden). Erfolgs-Emotes kommen von selbst zurück, sobald die Bedingung erfüllt ist (die Zähler bleiben).
  Wer ein Shop-Emote gekauft hatte, bekam die Münzen zurück (Migration `007_emotes_entziehen.sql`, Münzbuch
  `refund`). Neue Basis-Emotes nie nachträglich in `REVOKED_EMOTES` aufnehmen, ohne die Version zu erhöhen.
  **Jedes neue Shop-, Pass- oder Erfolgs-Emote dagegen gleich in `REVOKED_EMOTES` eintragen** (Spiel und Dienst, prüft
  `tools/emote_freischalten_test.gd`): Die Liste wirkt nur auf Stände vor Version 3, jeder Kauf wird mit der
  aktuellen Version gespeichert, also verliert niemand ein später gekauftes Emote. Migration 007 bleibt, wie sie ist.
- **Einteilung:** Weinen (10 Runden), Umfallen (3× Letzter) gewöhnlich; Helikopter (30 Runden), Salto
  (5 verschiedene Minispiele gewonnen) selten; Six Seven und Kopfstand selten im Shop (je 300 Münzen); Pissen,
  Rauchen, Demon Shot episch im Shop; Haufen, Wurm und Kopfkreisel legendär im Shop; Jonglieren selten im Battle Pass (Stufe 21).
- **Emote im Battle Pass:** Die Stufe steht in `assets/battle_pass.json` und als `count` in der Emote-Datei
  ([`docs/battle_pass.md`](battle_pass.md)). Wer die Stufe schon hatte, bekommt das Emote beim nächsten Laden des
  Kontos (auch auf den ersten freien Platz eines selbst belegten Rads). Bei einer neuen Stufe ist es bis zum Abholen
  im Battle-Pass-Fenster gesperrt und kommt dann aufs Rad.
- **Kopfstand im Shop (Daten-Version 4):** Kopfstand war ein Erfolg (5 Siege), fast dieselbe Bedingung wie
  Salto, und liegt jetzt im Shop. Jeder Stand vor Version 4 mit mindestens 5 Siegen behält ihn
  (`FORMER_WIN_EMOTES`, gleiche Tabelle in Spiel und Dienst); danach geht er nur noch per Kauf.
- **Emote-Rad belegen:** im **Spind**, Reiter „Emotes“. Oben das Rad mit 16 Plätzen (Seite 1 = Tasten 1 bis 8,
  Seite 2 per Mausrad), darunter alle Emotes als Karten, Gesperrtes grau mit Schloss, Seltenheit und Bedingung.
  Platz anklicken, dann ein Emote: Es landet dort (lag es schon woanders, tauschen die beiden). Jeder Klick
  führt das Emote an der Figur vor, auch gesperrte. „Platz leeren“ und „Wie am Anfang“ (von selbst belegt).
- Ohne eigene Belegung liegen alle freigeschalteten Emotes nach `order` auf dem Rad. Wer selbst belegt hat,
  bekommt neu freigeschaltete oder gekaufte Emotes auf den ersten freien Platz (ein volles Rad bleibt).
- Die Belegung liegt im **Konto** (`emote_wheel` im Fortschritt, `PUT /v1/me/emotes`), also auf jedem Rechner.
- Der **Server** spielt nur freigeschaltete Emotes ab (`PlayerProfiles.server_may_emote`); nach einem Kauf oder
  einer neuen Belegung fragt er beim Konto-Dienst nach (`NetworkManager.request_unlock_refresh`).
- Kennungen von Emotes und Kosmetik stehen zusammen in der Liste `unlocked` und sind deshalb über beide Ordner
  eindeutig (prüfen `tools/emotes_pruefen.py` und `tools/emote_test.gd`). Admin: `mongo-konten freischalten
  NUMMER pissen` geht auch für Emotes.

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
Freischalten durch (von Anfang an / Battle Pass / Shop / ein Erfolg wie bei der Kosmetik):
Seltenheit (gewöhnlich / selten / episch / legendär, oder leer lassen):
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

1. Ähnliches Emote als Vorlage ansehen (Arme, ganzer Körper und Liegen am besten rechnen lassen, siehe [Gerechnete Emotes](#gerechnete-emotes-turnen-winken-jubeln-lachen)).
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
| `description` | kurze Beschreibung für Spind und Shop, höchstens 120 Zeichen (fehlt = `text`) |
| `rarity` | Seltenheitsgrad (Pflicht): `common`, `rare`, `epic` oder `legendary` (wie Kosmetik) |
| `source`, `unlock`, `price` | Quelle (Pflicht): `start` (`unlock` `{"type": "start"}`), `shop` (`{"type": "shop"}` und `price`, Richtwerte wie Kosmetik), `pass` (`{"type": "pass", "count": 21}`, dieselbe Stufe in `assets/battle_pass.json`), `earned` (jede Bedingung aus `docs/kosmetik.md`) oder `worn` (`{"type": "worn", "cosmetic": "KENNUNG"}`, [gehört zu einem Kosmetikstück](#emote-zu-einem-kosmetikstück)) |
| `thumb` | Augenblick fürs Vorschaubild in Spind und Shop, 0 bis 1 der Dauer (fehlt = 0.3) |
| `text` | Ruf über dem Namen, höchstens 18 Zeichen (darf fehlen) |
| `hand_l`, `hand_r` | kurzer Ruf (höchstens 3 Zeichen), der der linken bzw. rechten Hand folgt, z. B. eine Zahl über der Faust; je höher die Hand, desto größer (`core/emotes/hand_text.gd`, darf fehlen) |
| `order` | Platz im Rad, klein = zuerst. Die ersten acht liegen auf den Tasten 1 bis 8, weitere auf der nächsten Seite (Mausrad im offenen Rad). Neue Emotes hinten anstellen (90, 100 …), damit sich niemand umgewöhnen muss. |
| `duration` | Dauer in Sekunden (1 bis 8; üblich sind höchstens 5, nur das Klavier braucht länger) |
| `cycle` | so lange dauert ein Durchgang der Bewegung, dann beginnt sie von vorn (fehlt = `duration`) |
| `loop_from` | macht das Emote endlos: Nach `duration` geht es bei diesem Zeitpunkt (Sekunden) weiter, bis der Spieler abbricht. Die Haltung dort und am Ende muss gleich sein; ohne `cycle` (darf fehlen) |
| `effect` | `tears` (Tränen und Pfütze nach dem Zeitplan von `weinen.json`), `confetti` (ein Stoß nach 0,74 s, passend zum Sprung aus `jubeln.json`), `pee` (gelber Strahl im Bogen nach vorn, spritzt am Boden, kleine Pfütze; dazu plätschert der Ton `pissen` als Schleife an der Figur, für alle in der Nähe hörbar, er endet mit dem Emote), `poop` (Schweißtropfen, nach 3 s Sound und ein Haufen hinter der Figur, siehe unten) oder `cigarette` (Feuerzeug, Zigarette, Rauch und Kippe; nur mit der Haltung aus `rauchen.json`, siehe unten) oder `demon_shot` (glühend roter Shot in der Hand, Stichflamme; nur mit der Haltung aus `demon_shot.json`, siehe unten) oder `flare` (Bengalo: Leuchtfackel mit rotem Licht, Funken und Rauch; nur mit der Haltung aus `bengalo.json`, siehe unten) oder `piano` (Klavier: Koffer, Flügel, Hocker, Ton und aufsteigende Noten; nur mit der Haltung aus `klavier.json`, siehe unten) oder `juggle` (drei Bälle; nur mit der Haltung aus `jonglieren.json`, siehe unten) oder `rotor` (Luftring am Boden und Ton `propeller`, beides folgt der Drehung aus `body`, siehe [Helikopter](#gerechnete-emotes-turnen-winken-jubeln-lachen)) oder `head_spin` (Hals, Finger, fliegende Haare und Schwunglinien zum abgenommenen Kopf; nur mit der Haltung aus `kopfkreisel.json`), darf fehlen |
| `flow` | `true`: Die Bewegung läuft durch die Haltepunkte hindurch, statt an jedem kurz anzuhalten (siehe [Gerechnete Emotes](#gerechnete-emotes-turnen-winken-jubeln-lachen)), darf fehlen |
| `thuds` | Aufsetzer mit Staubwölkchen und dumpfem Ton: Liste aus `[Sekunde, Stärke 0 bis 1, m vor, m nach links]`, höchstens 10, darf fehlen |
| `sounds` | Töne zur Bewegung, an der Figur: Liste aus `[Sekunde, Ton, Lautstärke in dB, Tonhöhe]`, nach Sekunden sortiert, höchstens 10, z. B. `[[0.4, "landung", -14, 1.6]]`. Ton = Name aus `Sfx.SOUNDS` (`core/sfx.gd`), Lautstärke -40 bis 6, Tonhöhe 0.25 bis 4 (1 = normal). Jeder spielt einmal je Emote (nicht je `cycle` oder Schleife), auch im Sitzen und Laufen; ein Abbruch beendet laufende, am Ende klingen sie aus. Darf fehlen |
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
| `height` | Höhe über dem Boden (-0.5 bis 3; negativ nur, wenn die Beine nach vorn gehen, z. B. Hocke) |
| `shift` | nur mit `flow`: Figur versetzen, vor und nach links (m) |
| `reach_arms`, `reach_legs` | nur mit `flow`: links und rechts weiter aus dem Rumpf heraus (+) oder hinein (-), in m; ersetzt Ellenbogen und Knie |
| `head_shift` | nur mit `flow`: Kopf abgenommen, so weit von seinem Platz: vor, nach links, hoch (m, mit dem Rumpf gedreht). Damit gelten eigene Regeln, siehe [Kopfkreisel](#gerechnete-emotes-turnen-winken-jubeln-lachen) |
| `hat_flat` | nur mit `flow`: 0 bis 1, alles über dem Kopf (Hut, Hörner, hohe Haare) plattgedrückt |

- „Links“ ist aus Sicht der Figur. Der Körper dreht sich um den Punkt zwischen den Füßen: Beim
  Liegen (`body` -88) braucht es `height` 0.22, kopfüber (180) 1.87, sonst versinkt sie.
- Hocke auf flachen Füßen: rechnen lassen (`stehen()`, siehe `emote_posen/haufen.py`), denn ohne Knie müssen sich die Beine in den Rumpf schieben.
- Bäuchlings liegen: `body` 85, `height` 0.2, Kopf -50 (schaut nach vorn). Bewegtes am Boden rechnen lassen (`emote_posen/wurm.py`).
- Ganze Drehungen: über 360 hinausgehen (`[[0, 0, 0, 0], [1, 0, 720, 0]]` = zweimal herum).
- Läuft, fällt oder sitzt die Figur, wirken nur `head`, `arm_l` und `arm_r`. Auch dann muss man das Emote erkennen: Der
  Sieger sitzt bei der Siegerehrung auf dem Thron.

### Gerechnete Emotes (Turnen, Winken, Jubeln, Lachen)

Zu jeder Datei `tools/emote_posen/<id>.py` schreibt **`tools/turn_emotes.py [ID …]`** (nur Python; ohne ID alle) die
Bewegung in `assets/emotes/<id>.json`. Diese JSON-Dateien nicht von Hand ändern, sondern den Ablauf in `emote_posen/`
(Zeiten, Winkel, Standorte) und das Skript dann laufen lassen; Name, Preis, Freischaltung und Texte bleiben stehen,
`cycle` und alte Haltepunkte fallen weg. Neues Emote: JSON mit Name, Texten und irgendeiner `pose` anlegen, dann eine Datei mit
`ablauf()` wie `winken.py` (das einfachste Beispiel).

- Das Skript rechnet aus, wie Arme und Beine stehen müssen, damit Füße und Hände am Boden nicht rutschen, der Kopf satt
  aufliegt und die Körpermitte im Sprung einer Wurfbahn folgt. Die Figur dreht sich ja um den Punkt zwischen den Füßen.
- Knie und Ellenbogen gibt es nicht: In der Hocke schieben sich die Beine in den Rumpf (`reach_legs`), beim Abstützen
  die Arme an der Schulter vorbei (`reach_arms`).
- `stehen(hip, torso, feet)` ist die Grundlage für alles, was auf den Füßen bleibt: Nur der Rumpf beugt sich in der Hüfte, die
  Füße bleiben flach an ihrem Platz, für Hocke und Gewichtsverlagerung verschiebt man die Hüfte.
- Anfang und Ende sind immer der ruhige Stand (prüft `tools/emotes_pruefen.py`), Wiederholungen sind nicht alle gleich.
- Arme gehen kaum vor den Bauch, ohne im Rumpf zu stecken: bei 60 Grad nach vorn höchstens 9 Grad nach innen, bei 45 Grad 5.
- **Winken:** kurz ausholen, Arm mit Schwung und kleinem Hüpfer hoch, Gewicht aufs linke Bein, zweimal weit und einmal klein
  winken, der Kopf läuft nach, ruhig senken. Ohne Ton.
- **Jubeln:** in die Knie, hoher Sprung mit der Faust voran, tief federnd landen, zwei kleine Hüpfer mit offenen Armen. Das
  Konfetti kommt als ein Stoß am höchsten Punkt (`CONFETTI_AT` in `core/emotes/emote_effect.gd`; Sprung verschoben: mit ändern).
- **Lachen:** drei Zucker der Schultern, krümmen und zweimal auf den Schenkel schlagen (`sounds`), Kopf in den Nacken.
- **Oink:** Rüssel vor, links und rechts schnüffeln, dann dreimal grunzen: Knie, Kopf und Pfoten wippen zum Ton, der Po schwenkt mit.
  Ton `oink` über `sounds`, je Grunzer zufällig eine von drei Fassungen (`oink_1` bis `oink_3`), so klingt es nie ganz gleich.
- **Tanzen:** rechts, schließen, links, schließen, die Hüfte schiebt gegen die Schultern, dann eine Drehung im Sprung und die
  Schlusspose. Die Füße setzen auf den Schlägen des Tons `tanzbeat` auf (`STEPS`, alle 0,5 s): Zeiten in
  `emote_posen/tanzen.py` und `tanzbeat()` in `tools/sounds_erzeugen.py` **zusammen ändern**.
- **Six Seven:** Die Hände wiegen sechsmal gegeneinander (weit, weit, klein, klein, weit, weit), am Ende stehen beide gleich
  hoch (Vorschaubild). Ohne Ton.
- **Weinen:** Hände reiben vor den Augen (der Kopf dreht abwechselnd ein Auge in die Hand, weiter innen steckte der Arm im
  Kopf), Schultern und Knie schluchzen, Kopf in den Nacken und heulen, dann die Nase wischen. Tropfen, zwei Tränenbögen und die
  Pfütze (nur im Stehen) haben ihren Zeitplan in `emote_effect.gd` (`TEARS_FROM`, `TEARS_WAIL`, `TEARS_TO`, `PUDDLE_FROM`):
  mit `emote_posen/weinen.py` **zusammen ändern**. Ton `tropfen` über `sounds`.
- **Haufen:** zwei Schritte vor in den breiten Stand, hocken, ein Probedrücken, dann immer stärker zittern bis zum Plopp
  (`PLOP`, gleich `HEAP_AT` in `emote_effect.gd`: **zusammen ändern**), Ruck nach oben, Kopf in den Nacken, aufrichten und
  zurücktreten. Die Hüfte steht beim Plopp 13 cm vor dem Platz, damit der Haufen danach vor den Füßen zu sehen ist. Den Rumpf höchstens
  17 Grad vorbeugen, sonst ragen die hineingeschobenen Beine hinten heraus.
- **Umfallen:** schwanken, zwei Stolperschritte vor, steif nach hinten kippen (die Füße rutschen vor, so liegt der Körper
  über dem Platz), Aufprall (`thuds`), einmal nachfedern, ein Bein zuckt zweimal, aufsetzen, aufstehen. Den liegenden Kopf
  höchstens 5 Grad zur Seite neigen, sonst steckt langes Haar (Femme Soule) im Boden (`tools/haare_test.tscn`).
- **Helikopter:** Rumpf ausholen, mit Trippelschritten andrehen, abheben, wackelnd schweben, austrudeln, tief federnd landen, torkeln.
  Der Kopf bleibt wie bei einer Pirouette möglichst lange vorn (`gaze`), so sieht man das Gesicht. Luftring und Ton
  (`core/emotes/emote_rotor.gd`) lesen das Tempo aus der Drehung selbst, ein eigener Zeitplan ist nicht nachzuziehen.
- **Wurm:** über die Knie hinlegen, vier Wellen vom Kopf zu den Füßen, dabei 25 cm vor, 50 cm zurück und wieder vor, Schlusspose
  mit Kopf hoch. Die Brust stemmt sich so hoch, dass Bärte Platz haben (`BEARD`). Der Kopf ist am Boden immer über
  25 Grad geneigt, sonst hängen lange Zöpfe starr in den Boden. Ton `scharren` über `sounds`.
- **Kopfstand:** ausholen, mit halber Drehung zurückhüpfen, Hände und Kopf aufsetzen, Beine nacheinander hoch,
  balancieren (kurz freihändig), Beine herunter, hochdrücken, zurückhüpfen. Durch die halbe Drehung sieht man ihm
  kopfüber von vorn ins Gesicht. Hüte, Hörner und hohe Haare werden zwischen Kopf und Boden platt
  (`core/emotes/emote_hat.gd`, zweite Form des Meshes), danach sind sie wieder normal.
- **Salto:** ausholen, abspringen, gehockt rückwärts, strecken, tief federnd landen, Arme hoch.
- **Kopfkreisel:** Hände an den Kopf, ruckeln, mit einem Plopp abnehmen, hochwerfen und andrehen, auf dem Finger fangen,
  balancieren, zweimal nachschubsen, hochrecken, mit beiden Händen fangen, falsch herum aufsetzen, stutzen, mit einem
  Ruck nach vorn drehen und zurechtrücken. Der Kopf (`head_shift`, `head`) nimmt alles mit, was an ihm hängt. Dazu
  `core/emotes/emote_head.gd`: glatter Hals und glatte Scheibe unter dem Kopf, Finger (`FINGER_FROM`, `FINGER_TO`: mit
  `TOSS` und `HOLD` in `emote_posen/kopfkreisel.py` **zusammen ändern**), Schwunglinien, und lange Haare und Bärte (`hang`)
  fliegen beim Drehen nach außen (`CosmeticMotion.whirl`), sonst wickelten sie sich um Arm und Rumpf. Hände und Drehwinkel
  sind so gelegt, dass Bärte an ihnen vorbeifliegen: Zeiten nur mit `tools/emote_kopf_test.tscn -- --werte` verschieben.
  Der Kopf bleibt nur ab, solange die Figur ruhig steht oder sitzt und die Hände frei hat (`Character._may_take_head_off`),
  sonst endet das Emote, und er sitzt im selben Bild wieder. Im Sitzen (Siegerthron) geht der ganze Ablauf mit Kopf und Armen.
- Fließende Emotes blenden 0,2 s ein (`EMOTE_BLEND_IN`), danach folgt die Figur ihnen genau (wer kopfüber oder im
  Sprung ein neues beginnt: 0,4 s, `EMOTE_BLEND_FAR`). Bricht man mittendrin ab
  (Loslaufen, anderes Emote), geht sie weich in den Stand zurück und wird dabei nicht in den Boden gedrückt (auch bei den
  übrigen, z. B. beim Aufstehen vom Klavier).
- Tests: `tools/emote_turnen_test.tscn` (Kopfstand, Salto: Bodenkontakt, Rutschen, Wurfbahn, Abbruch, Schuhe, Hut) und
  `tools/emote_boden_test.tscn` für **alle** Emotes: Fußkanten höchstens 3 cm im Boden, Hand am Anfang und Ende unter 8 m/s,
  Arm höchstens 3 cm in Kopf oder Rumpf (`-- --werte` gibt die Messwerte aus). Was noch nicht überarbeitet ist, steht dort in
  `EXCEPTIONS`; wer ein Emote überarbeitet, streicht seinen Eintrag.

### Emote zu einem Kosmetikstück

Ein Emote mit `"source": "worn"` und `"unlock": {"type": "worn", "cosmetic": "beethoven"}` gehört zu diesem Stück:

- Solange man das Stück trägt, liegt es auf **Platz 1** (Taste 1) und ersetzt dort das eigene Emote. Die gespeicherte
  Belegung ändert sich dabei nicht: Nach dem Ablegen ist das eigene Emote wieder da. Im Spiel gilt deshalb
  `CosmeticProgress.get_active_wheel()`, gespeichert und belegt wird `get_emote_wheel()`.
- Es wird nie selbst freigeschaltet, steht nicht unter den Karten im Spind (`EmoteRegistry.all()` lässt es weg,
  `worn_emote()` findet es zu den getragenen Stücken) und der Konto-Dienst kennt es nicht (`rules/catalog.py`).
  Es gehört deshalb auch nicht in `REVOKED_EMOTES`.
- Der Server spielt es nur ab, wenn der Spieler das Stück gerade trägt (`PlayerProfiles.server_may_emote`), auch
  mit `--unlock-all`.
- Im Shop führt die Figur es beim Anprobieren des Stücks gleich vor, im Spind ein Klick auf Platz 1.

### Wie es im Spiel funktioniert

| Was | Wo |
|---|---|
| Dateien lesen und prüfen, Haltung zu einem Zeitpunkt | `core/emotes/emote_registry.gd`, `emote.gd` (gleiche Rechnung in `tools/emotes_pruefen.py`: **immer beide ändern**) |
| Auf der Figur abspielen | `Character.play_emote()`, in Minispielen automatisch über `setup_for_player()` |
| Tränen, Konfetti, Strahl, Schweiß | `core/emotes/emote_effect.gd` |
| Requisiten im Vorschaubild (feste Formen statt Teilchen) | `core/emotes/emote_still.gd`, Kamera in `ui/cosmetic_thumbs.gd` |
| Ruf und Name über dem Kopf, Töne (`sounds`) | `Character._move_tag()`, `Character._play_emote_sounds()` |
| Haufen (Emote „Haufen“) | `core/emotes/emote_heap.gd`, Sound `assets/sounds/haufen.wav` aus `tools/sounds_erzeugen.py` |
| Shotglas und Stichflamme (Emote „Demon Shot“) | `core/emotes/emote_demon_shot.gd`, geworfen `emote_glass.gd`, Ton `assets/sounds/demon_shot.wav` aus `tools/sounds_erzeugen.py` |
| Freischalten, Seltenheit, Quelle (gemeinsam mit Kosmetik) | `core/unlockable.gd`, `core/cosmetics/cosmetic_stats.gd` (auch das Rad: `wheel()`), Dienst `account_service/.../rules/stats.py` |
| Rad belegen, Vorschaubilder | `ui/wardrobe.gd` (Reiter „Emotes“), `ui/cosmetic_thumbs.gd`, `CosmeticProgress.get_emote_wheel()` |
| Gerechnete Bewegung (alle in `tools/emote_posen/`) | `tools/turn_emotes.py`, Abläufe in `tools/emote_posen/`, `core/emotes/emote_hat.gd` (platter Hut), `core/emotes/emote_dust.gd` (Aufsetzer) |
| Leuchtfackel, Licht, Funken, Rauch (Emote „Bengalo“) | `core/emotes/emote_flare.gd`, Rauch in `emote_effect.gd`, Ton `assets/sounds/bengalo.wav` aus `tools/sounds_erzeugen.py` |
| Flügel, Hocker, Koffer (Emote „Klavier“) | `core/emotes/emote_piano.gd`, Noten in `emote_effect.gd`, Ton `assets/sounds/mondschein.wav` aus `tools/mondschein_ton.gd` |
| Luftring und Propellerton (Emote „Helikopter“) | `core/emotes/emote_rotor.gd` |
| Hals, Finger, fliegende Haare (Emote „Kopfkreisel“) | `core/emotes/emote_head.gd`, Töne `plopp` und `wusch` aus `tools/sounds_erzeugen.py` |
| Bälle (Emote „Jonglieren“) | `core/emotes/emote_juggle.gd` |
| Zigarette und Kippe (Emote „Rauchen“) | `core/emotes/emote_cigarette.gd`, `emote_butt.gd`, Sound `assets/sounds/feuerzeug.wav` aus `tools/sounds_erzeugen.py` |
| Netzwerk | `NetworkManager`, Abschnitt „Emotes“ |
| Wann erlaubt | `GameManager.emotes_allowed()` |
| Auswahlrad, Tasten | `ui/emote_wheel.gd`, Aktion `emote_menu` in `project.godot` |

- Der Client schickt nur die Kennung. Der Server prüft Absender, Kennung, Spielphase und
  Abklingzeit (`EMOTE_COOLDOWN`) und verteilt sie an alle.
- Nur Optik: Position, Kollision und Steuerung ändern sich nicht.
- **Effekte sitzen am Körper:** Tränen (Augen), Rauch und Stichflamme (Mund), Schweiß, Konfetti (Kopf) und Strahl (Hüfte)
  rücken jedes Bild an ihre Stelle (`_follow_body` in `emote_effect.gd`), also auch beim Beugen, Sitzen und Laufen. Die
  Richtung ist immer die der Figur, was schon fliegt, bleibt in der Welt.
- **Im Sitzen** (`anim` = `sit`) gibt es keinen Strahl, keine Pfütze, kein Plätschern und keinen Haufen, und das Klavier
  ist ein Luftklavier. Spritzer und Pfütze erscheinen erst, wenn der Strahl unten ankommt (`pee_flight`).
- **Ruf und Name** folgen weich der Kopfoberkante, nie tiefer als der Name ohne Emote (im Sitzen also tiefer als im Stand); bei liegender Figur über der Körpermitte.
- **Vorschaubild** (`thumb`): In Spind und Shop laufen keine Teilchen. Ein neuer Effekt braucht deshalb eine feste Form in
  `emote_still.gd`, sonst erkennt man das Emote dort nicht. Gesicht zur Kamera.
- Der Haufen (`poop`): Jeder Rechner legt ihn selbst ab, wenn er das Emote abspielt, also ohne
  eigene Nachricht. Er hängt am nächsten Vorfahren der Figur, der kein Körper (`PhysicsBody3D`)
  ist, läuft also nicht mit und verschwindet mit dem Minispiel bzw. der Lobby. Er liegt direkt
  unter der Figur, senkrecht unter ihrer Hüfte (Mitte der Beingelenke, `EmoteHeap.spot_under`),
  also da, wo sie hockt. Die Stelle kommt aus dem Modell der Figur (samt Drehung und Elternknoten),
  nicht aus einem festen Versatz, und ist so in jeder Blickrichtung und auf jedem Rechner gleich.
  In der Hocke verdeckt ihn die Figur (gewollt), danach ist er zu sehen. Liegt dort schon einer,
  rückt der neue daneben (`SPACING`). Keine Kollision, 60 s liegen, dann 1,5 s wegsinken (Größe statt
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
  Boden und schrumpft in 1 s weg. Bei den Zügen dreht und neigt sich der Kopf zur Hand, sonst steckte der Arm darin;
  das Feuerzeug ragt dafür nach innen aus der Faust (`LIGHTER_AT`, `LIGHTER_TURN`). Der Zeitplan steht in `emote_cigarette.gd` (`PUFFS`, `EXHALES`,
  `THROW_AT`) und passt zu den Haltepunkten in `rauchen.json`: **beide zusammen ändern**. Die Lage
  der Zigarette in der Faust (`HOLD_AT`, `HOLD`) ist aus der Zug-Haltung ausgerechnet; der Test prüft,
  dass der Filter dann an den Lippen liegt. Die Kippe hängt wie der Haufen in der Welt (kein Körper,
  keine Kollision), die Bodenhöhe am Landepunkt kommt aus einem Strahl (ohne den Körper der Figur),
  höchstens 3 je Figur und 24 insgesamt. Abbruch vor dem Wurf: Zigarette und Feuerzeug sind sofort
  weg, keine Kippe. Test: `tools/emote_rauchen_test.tscn`.
- Demon Shot (`demon_shot`, passend zur Kosmetik „Femme Soule“): Die Figur hebt ein Shotglas mit glühend rotem
  Inhalt zum Anstoßen (Ping, rote Funken), kippt es in zwei Schlucken (das Glas neigt sich zum Mund, der Inhalt
  sinkt), wirft das leere Glas zur Seite, dann spuckt sie eine rote Stichflamme, schüttelt den Kopf und jubelt. Das Glas
  wächst in der Hand auf (`GROW_TIME`) und steht in der Welt aufrecht, egal wie der Arm steht. Zum Trinken dreht sich der Kopf
  zur Hand und das Glas rückt von der Faust an die Lippen (`AT_LIPS`), der Arm bleibt neben dem Gesicht. Geworfen hängt es wie
  die Kippe in der Welt (`core/emotes/emote_glass.gd`): springt einmal auf, bleibt kurz liegen, schrumpft weg. Zeitplan in `emote_demon_shot.gd` (`TOAST_AT`, `DRINK_FROM`,
  `SLAM_AT`, `FIRE_FROM`), Haltepunkte in `demon_shot.json` und der Ton `demon_shot`: **alle drei zusammen
  ändern**. Abbruch vor dem Wurf: Glas sofort weg. Test: `tools/emote_freischalten_test.tscn`.
- Bengalo (`flare`, episch, nur im Shop): Die Figur hält eine Leuchtfackel in der rechten Faust (sie verlängert den
  Arm, zeigt über dem Kopf also nach oben), die linke Hand reißt die Kappe ab, die Fackel zündet mit einem Funkenstoß
  und brennt dann grell rot: ein rotes `OmniLight3D` an der Spitze (flackert über zwei Sinus, ohne Zufall, beim
  Zünden ein heller Blitz), Funkenregen und dichter, nah an der Flamme rot angeleuchteter Rauch. Funken und Rauch
  sind in Weltkoordinaten, beim Schwenken bleibt also eine Spur in der Luft. Die Figur reckt die Fackel hoch und
  schwenkt sie wie ein Ultra in der Kurve hin und her, die linke Faust pumpt mit, sie wippt dabei. Kurz vor Schluss
  geht die Fackel aus (`OUT_AT`). Zeitplan in `emote_flare.gd` (`IGNITE_AT`, `OUT_AT`), Haltepunkte in
  `bengalo.json` und der Ton `bengalo` (Abreißen, Zünden, Zischen mit Knistern, Ausstottern): **alle drei zusammen
  ändern**. Der Ton hängt an der Fackel, wandert mit der Hand und endet mit ihr. Abbruch: Fackel samt Licht sofort
  weg, der Rauch verzieht sich. Im Vorschaubild (Spind, Shop) steckt die brennende Fackel ohne Teilchen und Licht in
  der Hand (`EmoteFlare.build_flare(true)`, `emote_still.gd`), sonst sähe es nach Winken aus. Test: `tools/emote_freischalten_test.tscn`.
- Klavier (`piano`, gehört zum Gesicht „Ludwig van Beethoven“): Die Figur wirft einen kleinen Koffer vor sich, daraus
  springt ein Hammerflügel samt Hocker auf, sie setzt sich und spielt den Anfang vom 3. Satz der Mondscheinsonate
  (Takt 1 bis 4 und ein Schlussakkord), die rechte Hand läuft die Lagen hinauf, die Akkorde schlagen beide Hände,
  dann packt sich alles wieder ein. Zeitplan und Tempo in `emote_piano.gd` (`LAND_AT`, `MUSIC_AT`, `BEAT`,
  `PACK_AT`), Haltepunkte in `klavier.json` und der Ton `mondschein`: **alle drei zusammen ändern**. Der Flügel hat
  keinen Deckel, damit das Gesicht von vorn frei bleibt. Die Beinwinkel gleichen das Vorbeugen des Körpers aus
  (`leg` = rund 66 + `body`), so bleiben die Füße am Boden. Alles hängt an der Figur (Knoten `Klavier`), der Ton
  auch: Abbruch räumt sofort alles weg. Läuft oder springt die Figur länger als `WALK_AWAY`, ist das
  Konzert vorbei (der Flügel fährt nicht mit). Sitzt sie (Siegerthron), spielt sie Luftklavier: Arme, Ton und Noten
  über den Händen, aber ohne Koffer, Flügel und Hocker. Test: `tools/emote_klavier_test.tscn`.
- Jonglieren (`juggle`, selten, nur im Battle Pass, endlos): Die Figur zieht drei Bälle (rot, gelb, grün) hinter der
  Hüfte hervor und jongliert sie als Kaskade (alle 0,3 s ein Wurf, abwechselnd rechts und links, jeder Ball landet in
  der anderen Hand), bis der Spieler abbricht. Wo ein Ball ist, hängt nur von der Zeit ab (`EmoteJuggle.ball_at`): In
  der Hand folgt er der Armhaltung, dazwischen fliegt er eine Parabel von Hand zu Hand, auf jedem Rechner gleich. Nach
  sechs Würfen (1,8 s) steht alles wieder gleich, so lang ist die Schleife. Zeitplan in `emote_juggle.gd`
  (`FIRST_THROW`, `BEAT`, `FLIGHT` …) und Haltepunkte in `jonglieren.json`: **beide zusammen ändern**, der Test prüft,
  dass die Schleife nahtlos ist und kein Ball springt, neben der Hand liegt oder in einem anderen steckt. Kein Ton.
  Abbruch: Bälle sofort weg; hält die Figur schon etwas in den Händen (`holds_item`), sind keine zu sehen. Tests:
  `tools/emote_jonglieren_test.tscn` und über das echte Netz `tools/emote_jonglieren_lauf.sh`.
- Endlos-Emotes (`loop_from`): Es endet, wenn der Spieler dasselbe Emote noch einmal auslöst (im Rad steht dort so
  lange „Aufhören“) oder ein anderes, wenn er geht oder wenn Emotes nicht mehr erlaubt sind (Rundenbeginn). Der Server
  führt mit, wer gerade eines macht (`NetworkManager.get_endless_emote`), und schickt zum Beenden die leere Kennung an
  alle. Wer später beitritt, bekommt laufende nachgereicht; neu aufgebaute Figuren machen in `follow_emotes` weiter.
- Nur für einen Abschnitt erlauben: `Minigame.emotes_allowed_now(id)` überschreiben (Royale: nur im Flugzeug).
- Neues Minispiel: In seiner `info.tres` schaltet `emotes_while_playing = true` Emotes während des
  Spiels frei. Nur, wo sie niemanden verraten (Verstecken) oder verdecken (Schießspiele) und T und
  1 bis 8 frei sind.
- Neuer Effekt: `emote_effect.gd`, `EFFECTS` in `emote.gd` und in `tools/emotes_pruefen.py`, dazu `emote_still.gd`.
- **Prüfbilder** mit der echten Figur: `tools/emote_schau.tscn` rechnet Bildfolgen mit Kosmetik, Winkel, Abstand, Haltung
  (`idle`, `sit`, `run`) und Abbruch und gibt Messwerte aus (tiefster Punkt, Arm in Kopf oder Rumpf, Handtempo), mit
  `VORSCHAU=1` alle Vorschaubilder auf einem Bogen. Aufruf im Kopf des Skripts.
- Testen ohne Tastatur: `--auto-emote [KENNUNG]` löst alle 2 s eines vom eigenen Rad aus (bzw. KENNUNG) und
  schreibt jedes empfangene ins Log. Testbots sind Gäste und haben nur die Grund-Emotes; alle anderen spielt
  der Server nur mit `--unlock-all` (bei Server und Bot) ab.
- Tests: `tools/emote_test.gd` (Dateien), `tools/emote_oink_test.tscn` (Oink: Grundausstattung, Ton, Texte) und `tools/emote_oink_lauf.sh` (Oink
  übers echte Netz), `tools/emote_koerper_test.tscn` (Effekte am Körper, Sitzen, Ruf, `sounds`,
  Vorschaubilder), `tools/emote_freischalten_test.tscn` (Freischalten, Migration, Rad,
  Server-Prüfung, Spind, Demon Shot, Bengalo), `tools/emote_klavier_test.tscn` (Beethoven, Platz 1, Klavier),
  `tools/emote_jonglieren_test.tscn` (Battle Pass, Bälle) und im Dienst `account_service/tests/test_emotes.py`.
