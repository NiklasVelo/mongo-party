# Battle Pass

Dauerhafter Pass ohne Saison und ohne Bezahlung: 40 Stufen, auf denen es Kosmetik oder
Mongo-Münzen gibt. Danach geht es mit Bonusstufen weiter, die je 50 Münzen bringen. Kaufen kann
man mit den Münzen noch nichts.

| Was | Wo |
|---|---|
| Stufen, EP, Belohnungen (reine Daten, ohne Autoloads) | `core/battle_pass/battle_pass.gd` |
| Gespeichert (Server, je Spieler-UID) | `user://spieler.json`, unter `cosmetics.pass` (`core/player_store.gd`) |
| Zählen (Server) | `PlayerProfiles` (`core/player_profiles.gd`): Runde, Partie, Spielzeit der Runde |
| Anzeige (Client) | `CosmeticProgress.get_pass()`, Fenster `ui/battle_pass_panel.gd` (Hauptmenü und Lobby, Knopf „Battle Pass“), Meldung `ui/unlock_toast.gd` |
| Test | `tools/battle_pass_test.tscn` |

## Erfahrung (EP)

Nur der Server zählt, so wie bei den Erfolgen der Kosmetik ([`kosmetik.md`](kosmetik.md),
„Spieler-ID“). Es zählen dieselben Runden und Partien wie dort (mindestens zwei gewertete
Spieler, nicht gegen sich selbst, Gäste ohne UID gar nicht).

| Wofür | EP |
|---|---|
| jede gezählte Runde | 10 |
| je Punkt aus der Runde | 1 |
| Rundensieg | 10 |
| je angefangene Minute Spielzeit der Runde (vom Server gemessen, höchstens 10) | 2 |
| Partie zu Ende gespielt | 25 |
| Partie gewonnen | 25 |

Stufe 1 kostet 100 EP, jede weitere 5 mehr (Stufe 40: 295, Bonusstufen ebenso). Der ganze Pass
sind 7900 EP, grob 400 bis 450 Runden.

## Belohnungen

`REWARDS` in `battle_pass.gd`: Stufe → Kennung einer Kosmetik oder Anzahl Münzen. Kopfsachen
und Bärte oft, Kleidung selten, Autos zwei (Stufe 20 und 35), ein Flugzeug ganz am Ende
(Stufe 40). Der Seltenheitsgrad steht beim Stück selbst ([`kosmetik.md`](kosmetik.md#seltenheitsgrade)).

- Die vier Wollmützen gibt es **nur** im Pass: `"unlock": {"type": "pass", "count": <Stufe>}`.
- Die übrigen Stücke haben weiter ihren eigenen Erfolg; der Pass ist ein zweiter Weg zu ihnen.
  Das Kosmetik-Fenster zeigt dann „… oder Battle Pass Stufe N“.
- Hat man das Stück schon, gibt die Stufe stattdessen 50 Münzen.

Neue Belohnung eintragen: Kennung in `REWARDS` setzen. Soll es das Stück nur im Pass geben,
im JSON `"type": "pass"` mit derselben Stufe als `count`; `tools/battle_pass_test.tscn` prüft,
dass beides zusammenpasst.

## Fenster

Immer acht Stufen nebeneinander, mit „Zurück“ und „Weiter“ blättert man durch die fünf Seiten; offen
ist zuerst die Seite mit der nächsten Stufe. Die Leiste unter den Karten (`Track`) wächst mit den EP.
Erreicht sie die Marke unter einer Karte, ist diese Stufe frei.

## Gegen Schummeln

- Fortschritt und Münzen liegen nur auf dem Server. Der Client bekommt seinen Stand geschickt
  und zeigt ihn an; was er selbst speichert (`user://kosmetik_server.json`), liest der Server nie.
- Die einmalige Übernahme alten lokalen Fortschritts bringt keine EP, Stufen oder Münzen mit.
- Erreichte Stufen schickt der Server in der Liste `fresh` als `battle_pass:<Stufe>` mit; daraus
  macht der Client die Meldung.

Werkzeug: `core/player_admin.gd` zeigt bei einem Spieler auch Stufe, EP und Münzen.
