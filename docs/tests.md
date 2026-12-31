# Tests

Alle Tests startet ein Skript, `tools/tests.sh`. Es sucht die Tests in `tools/` selbst, lässt sie
parallel laufen und meldet am Ende „ALLE GRÜN“ (Ergebnis 0) oder die roten Tests (Ergebnis 1).
Godot muss als `godot` im `PATH` liegen (oder `GODOT=/pfad/zu/godot`).

```bash
tools/tests.sh                # Standardlauf, wenige Minuten
tools/tests.sh --lang         # Standardlauf und langer Lauf (gut zehn Minuten)
tools/tests.sh --nur-lang     # nur der lange Lauf
tools/tests.sh kart spieler   # nur Tests, deren Name „kart“ oder „spieler“ enthält
tools/tests.sh --liste        # zeigt nur, was laufen würde
tools/tests.sh -j 4           # höchstens 4 Tests gleichzeitig (Standard: halbe Kernzahl, höchstens 8)
```

Logs: `$TMPDIR/mongo_party_tests/logs/<test>.log` (anderer Ordner mit `--aus ORDNER`), Ergebnis je Test
in `ergebnis.txt`. Das Skript merkt sich die Dauer jedes Tests (`zeiten.txt`) und startet beim nächsten
Mal die langsamsten zuerst.

## Standardlauf

Für jeden Tag und vor einem Merge (auf einem Rechner mit 16 Kernen gut eine Minute). Prüft:

- jedes Minispiel lädt und läuft durch den Rundenablauf, solo, in jeder Team-Zahl und mit jeder
  Mutation, mit bis zu 12 Spielern (`zwoelf_test.tscn -- --schnell`, in vier Teilen parallel),
  dazu in jeder Aufstellung, ob eine Anzeige unter der Rundenanzeige liegt (`rundenanzeige_test.tscn`, ebenso),
- Regeln und Kernlogik der einzelnen Minispiele (`tools/*_test.tscn`, `tools/*_test.gd`),
- Kosmetik, Emotes, Fragen, Klavierstücke, Spelling-Bee-Wörter, Patchnotes ohne Spoiler
  (`tools/*_pruefen.py`, `tools/patchnotes_test.py`), Speicherstände und Rekorde
  (`spieler_test.tscn`, `highscore_test.tscn`).
- ein kurzer Test über das echte Netz (`kart_abgleich_lauf.sh`, Server und zwei Clients, gut 10 s).

Rot ist ein Test bei Ergebnis ≠ 0, bei Zeitüberschreitung und bei `SCRIPT ERROR` im Log (eine Szene
endet sonst auch mit einem Parse-Fehler im geprüften Skript mit 0).

## Langer Lauf (optional)

Vor einem größeren Release oder wenn am Netzcode gearbeitet wurde. Zusätzlich zum Standardlauf:

- alle übrigen Netztests `tools/*_lauf.sh`: Server und Bots spielen über das echte Netz (je bis zu 13
  Godot-Prozesse; höchstens `NETZ_JOBS` gleichzeitig, Standard 3, nach allen anderen Tests),
- der Zwölf-Test vollständig: jede Spielerzahl von 2 bis 12 (`szene_zwoelf_test_voll_*`).

Einige Netztests sind auf einem belasteten Rechner wacklig (z. B. Flugzeug-Abgleich, Kissenschlacht,
Sumo mit Schneebällen, Inventar im Battle Royale). Ist einer rot, einzeln wiederholen:
`tools/tests.sh --nur-lang flieger_abgleich`.

## Neue Tests

Ein neuer Test braucht keinen Eintrag irgendwo: Eine Datei nach diesem Muster landet von selbst im
Standardlauf (Netztests im langen Lauf).

| Datei | Art | Aufruf |
|---|---|---|
| `tools/x_test.tscn` (+ `x_test.gd`) | Szenen-Test | `godot --headless --path . res://tools/x_test.tscn` |
| `tools/x_test.gd` ohne `.tscn` | Skript-Test (ohne Autoloads) | `godot --headless --path . --script tools/x_test.gd` |
| `tools/x_pruefen.py`, `tools/x_test.py` | Python | `python3 tools/x.py` |
| `tools/x_lauf.sh` | Netztest (lang) | `tools/x_lauf.sh AUSGABE auto [ARGUMENTE]` |

Alle Lauf-Skripte (`*_lauf.sh`, `test_run.sh`) binden `tools/lauf_lib.sh` ein: Godot startet dort immer als
`"${LAUF_GODOT[@]}"` (`timeout -k 10 <Laufzeit + 30 s> godot`), und ein `trap` beendet bei EXIT, INT und TERM
alle Kinder. Neue Lauf-Skripte machen es genauso, sonst bleiben bei einem Abbruch Godot-Prozesse zurück.
Dazu gehören auch `lauf_port` und `lauf_server_bereit` (siehe „Ports der Netztests“).

`tools/*_netz_test.tscn` sind nur einzelne Rechner eines Lauf-Skripts und zählen nicht als eigener
Test, ebenso Szenen, die sich über `netz_selbstlauf.gd` selbst ihr Lauf-Skript starten.

Ein Test sollte nicht in Echtzeit warten (`create_timer` mit Sekunden), sondern Zeit vorspulen oder
Methoden direkt aufrufen. Dauert er trotzdem länger als etwa eine Minute oder braucht er das Netz,
gehört er in den langen Lauf.

Steuerzeilen in den ersten 40 Zeilen der Testdatei (`.gd`, `.py` oder `.sh`, mit `#` oder `##`
davor), z. B. `## Testlauf: lang`:

| Zeile | Wirkung |
|---|---|
| `Testlauf: lang` | nur im langen Lauf |
| `Testlauf: standard` | (bei `*_lauf.sh`) schon im Standardlauf |
| `Testlauf: nie` | kein eigener Test; dahinter darf eine Begründung stehen |
| `Testlauf-Zeit: 600` | Zeitlimit in Sekunden (Standard 300, Lauf-Skripte 330) |
| `Testlauf-Argumente: 4` | zusätzliche Argumente (Szenen nach `--`, Lauf-Skripte nach PORT) |
| `Testlauf-Standard: --schnell` | Argumente nur im Standardlauf; der lange Lauf startet den Test zusätzlich ohne sie |
| `Testlauf-Teile: 4` | die Szene läuft in 4 Teilen parallel und bekommt `-- --teil K/4` |

Lauf-Skripte bekommen einen eigenen Ausgabeordner und nehmen sich einen eigenen Port, mehrere laufen also
gleichzeitig, auch aus mehreren Suiten auf einem Rechner. Zwei Suiten brauchen dafür verschiedene
Ausgabeordner (eigenes `$TMPDIR` oder `--aus ORDNER`), denn jede leert ihren beim Start.

## Ports der Netztests

`tools/lauf_lib.sh` und `tools/lauf_port.py` sorgen dafür, dass kein Lauf auf dem Server eines anderen landet:

- **Reservieren:** `lauf_port` (gleich nach `PORT=${2:-auto}`) sucht einen Port, dessen UDP (Spielserver)
  und dessen TCP + 1000 (Konto-Dienst) frei sind, und belegt so lange TCP auf demselben Port. Das gilt auf
  dem ganzen Rechner, unabhängig von `$TMPDIR`, und endet von selbst mit dem letzten Prozess des Laufs.
  Eine Portnummer als Argument ist ein Wunsch: Ist sie belegt, nimmt der Lauf eine andere und sagt es.
- **Auf den eigenen Server warten:** `lauf_server_bereit "$O/server.log" $!` direkt nach dem Start des
  Servers, statt `sleep`. Erst danach starten die Clients. Kommt der Server nicht hoch, endet der Lauf
  sofort mit `FEHLER` und dem Ende des Logs.
- **Wiederholen nur bei Portfehlern:** Konnte der Server (oder der Konto-Dienst, `lauf_konten_bereit`) seinen
  Port nicht öffnen, steht `PORTFEHLER` im Log und das Skript beginnt mit einem anderen Port von vorn. Nach
  5 Versuchen endet es mit 75, die Suite zeigt dann `PORTFEHLER` statt `ROT`. Jeder andere Fehler wird nie
  wiederholt.

Geprüft wird das in `tools/lauf_port_test.py` (ohne Godot).

Drei Fallen, die schon wackelige Tests gemacht haben:

- **Zufall immer mit fester Saat** (`rng.seed = …`), auch für Bot-Zielfehler. Ohne Saat traf in
  `schleuder_mongos_test` ab und zu nur 8 von 12 Bots, und der Test war rot.
- **Nie `ResourceLoader.load_threaded_request`**, auch nicht in Tests: Das bleibt in Godot 4.7.2 ab und zu
  für immer hängen, wenn die Skripte noch nicht im Cache liegen, und jedes `load()` derselben Szene wartet
  ewig mit. Das Spiel selbst lädt Minispiele deshalb im Hauptthread (`GameManager._begin_loading`).
- **Drei `physics_frame` sind nicht drei Bilder.** Nach einem Hänger holt Godot mehrere Physikschritte in einem Bild nach, `_process`
  lief dann noch gar nicht (in `battle_royale_test` zielte die Kamera noch in die alte Richtung). Wer beides braucht, wartet auf beides.

## Absturz oder Hänger im Log lesen

Beides tritt nur alle paar hundert Läufe auf. **Vor dem Wiederholen das Log wegkopieren** (`logs/<test>.log`): Der nächste
Lauf in denselben Ordner löscht es, und ohne die Adressen darin ist die Stelle nicht mehr zu finden.

**Absturz** („Program crashed with signal …“): Die Zeile „/root: The caller thread can't call … `propagate_notification()`“ davor
ist nicht die Ursache. Sie kommt von Godots Absturz-Melder und heißt nur: Es war nicht der Hauptthread. Welcher es war, sagen
die Adressen darunter (Godot 4.7.2, Linux, offizielles Programm; sie sind bei jedem Lauf gleich):

| Im Rückverfolgen steht | Es war |
|---|---|
| `4406195` | der Ton-Thread ohne Tonausgabe (`--headless`) |
| `3b19889` und darüber `48f7c18` oder `48f7c21`, dazu `4406195` | der bekannte Fehler godot#124217, den `core/audio_guard.gd` abfängt. Dann hat der Wächter eine Lücke |
| `3b19652`, dazu `4406195` | ein `VideoStreamPlayer` (Clip im Ladescreen) wurde gelöscht, während der Ton-Thread noch darin steckte: Er wurde nicht mit `guard_video` aus `core/audio_guard.gd` angemeldet |
| kein `4406195` | nicht der Ton: Physik (Jolt), Namensauflösung oder ein anderer Hilfsthread |

**Hänger**: Ein Test, der ohne Ausgabe stehen bleiben kann, startet `tools/haenger_melder.gd` (so `kosmetik_menue_test`). Steht der
Hauptthread 40 s, schreibt ein eigener Thread „HÄNGER“ ins Log: den Schritt, je Thread Zustand und Rechenzeit und die
Adressen auf dem Stapel des Hauptthreads. „S“ mit 0 Takten heißt, er wartet (Sperre, Verklemmung); „R“ mit rund
50 Takten, er dreht sich im Kreis. „LANGSAM ODER WARTET“ heißt, Bilder laufen, aber ein Schritt dauert über 200 s: Bei
wenigen Bildern war der Rechner überlastet, bei vielen wartet der Test auf etwas, das nicht kommt. Fehlt schon der erste Schritt, hing Godot vor dem Test, beim Starten oder Laden.
