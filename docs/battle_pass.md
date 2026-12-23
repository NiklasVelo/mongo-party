# Battle Pass

Dauerhafter Pass ohne Saison und ohne Bezahlung: 40 Stufen, auf denen es Kosmetik, Emotes oder
Mongo-Münzen gibt. Danach geht es mit Bonusstufen weiter, die je 50 Münzen bringen. Mit den Münzen
kauft man im Shop (Reiter „Shop“, wechselndes Angebot des Tages).

| Was | Wo |
|---|---|
| Stufen, EP, Belohnungen (reine Daten, ohne Autoloads) | `core/battle_pass/battle_pass.gd` |
| Gespeichert (je Konto) | Konto-Dienst (`account_service/`), Fortschritt unter `pass`; der Spielserver meldet Runden über `core/account/account_reporter.gd` (`/v1/server/results`) |
| Zählen (Server) | `PlayerProfiles` (`core/player_profiles.gd`): Runde, Partie, Spielzeit der Runde |
| Anzeige (Client) | `CosmeticProgress.get_pass()`, Reiter „Battle Pass“ `ui/battle_pass_panel.gd` (Hauptmenü und Lobby, Reiterleiste `ui/hub_bar.gd`), Effekte und Abholen `ui/battle_pass_reveal.gd`, Münzen oben rechts `ui/coin_display.gd`, Hinweis nach der Runde `ui/battle_pass_banner.gd` |
| Test | `tools/battle_pass_test.tscn` |

## Erfahrung (EP)

Nur **offizielle** Server zählen, so wie bei den Erfolgen der Kosmetik ([`kosmetik.md`](kosmetik.md),
„Konto und Fortschritt“). Es zählen dieselben Runden und Partien wie dort (mindestens zwei gewertete
Spieler mit Konto, Gäste wie Testbots gar nicht).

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

`REWARDS` in `battle_pass.gd`: Stufe → Kennung einer Kosmetik oder eines Emotes oder Anzahl Münzen. Kopfsachen
und Bärte oft, Kleidung seltener (Anzüge und je zwei T-Shirts, Muskelshirts und Pullover in mittleren
Farben, [`kosmetik.md`](kosmetik.md#kleidung)), Autos zwei (Stufe 20 und 35), ein Flugzeug ganz am Ende
(Stufe 40). Der Seltenheitsgrad steht beim Stück selbst ([`kosmetik.md`](kosmetik.md#seltenheitsgrade)).

- Was im Pass steht, gibt es **nur** dort: `"source": "pass"` und
  `"unlock": {"type": "pass", "count": <Stufe>}` ([Quellen](kosmetik.md#quellen)). Ein Stück hat
  immer genau einen Weg, nie „Erfolg oder Pass“ (Vorgabe des Nutzers; im Zweifel der Pass).
- Wer ein Stück noch aus der Zeit hat, als es dafür einen Erfolg gab, behält es und bekommt auf der
  Stufe stattdessen 50 Münzen.
- Wird eine Münz-Stufe später zu einem Stück (wie bei den Oberteilen), bekommen alle, die sie schon
  erreicht haben, das Stück nachträglich (Freischalten über `pass` ≥ Stufe); ihre Münzen behalten sie.
- Soll die Stufe ihre Münzen für alle behalten, stehen sie unter `extra_coins` in `assets/battle_pass.json`
  (Stufe → Münzen zusätzlich zum Stück). So ist es auf Stufe 21: Emote „Jonglieren“ und 125 Münzen.

Neue Belohnung eintragen: Kennung unter `rewards` in `assets/battle_pass.json` setzen und im JSON `"source": "pass"` und `"type": "pass"` mit derselben
Stufe als `count`; `tools/battle_pass_test.tscn` prüft, dass beides zusammenpasst.

## Fenster

Immer acht Stufen nebeneinander; „Zurück“ und „Weiter“ rollen weich zur nächsten der fünf Seiten. Offen
ist zuerst die Seite mit der nächsten Stufe. Unter den Karten läuft die Leiste (`Track`) mit den EP.

**Hinweis nach dem Spiel:** Nach jeder gezählten Runde und Partie fährt oben links ein Feld herein
(`ui/battle_pass_banner.gd`): Die Leiste wächst um die gewonnenen EP, bei einer neuen Stufe leuchtet es auf
und zeigt die Belohnung. Bis man sie abholt, pulsiert der Reiter „Battle Pass“ in Menü und Lobby.

**Abholen:** Neue Stufen feiert das Fenster der Reihe nach: Leiste wächst langsam mit Funken bis zur
Marke, die Karte leuchtet auf, die Belohnung schwebt groß in der Mitte, ein Klick holt sie ab (bei
mehreren auch „Alle abholen“). Der Server hat sie da schon vergeben. Bis wohin abgeholt ist, merkt sich
nur der Rechner (`pass_claimed` in `user://kosmetik_konto_<Nummer>.json`); bis dahin zeigt der Spind
das Stück als gesperrt („Im Battle Pass abholen“), und die Münzen oben rechts zählen es nicht mit.

## Gegen Schummeln

- Fortschritt und Münzen liegen nur im Konto-Dienst; ändern dürfen ihn nur offizielle Server (mit
  Server-Schlüssel) und der Shop. Was der Client selbst speichert (`user://kosmetik_konto_<Nummer>.json`),
  ist nur ein Zwischenstand für die Anzeige und wird nie zurückgeschickt.
- Erreichte Stufen schickt der Server in der Liste `fresh` als `battle_pass:<Stufe>` mit; daraus
  macht der Client die Meldung.

Werkzeug: `mongo-konten fortschritt NUMMER` zeigt Stufe, EP und Münzen, `mongo-konten muenzen NUMMER +N` schreibt Münzen gut.
