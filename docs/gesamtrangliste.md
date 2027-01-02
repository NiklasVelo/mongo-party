# Gesamtrangliste

Eine zentrale Rangliste über alle Minispiele, zusätzlich zu den Rekorden ([framework.md](framework.md#rekorde)) und den eigenen
Listen selbst betriebener Server ([serverliste.md](serverliste.md)). Der Konto-Dienst führt und rechnet sie
(`account_service/src/mongo_konten/overall.py`), das Spiel zeigt sie nur an (`ui/overall_panel.gd`, Knopf „Gesamtrangliste …“ im
Hauptmenü und in der Lobby).

## Punkte

**In jedem Minispiel bis zu 10 Punkte für deinen besten Platz in einer Bestenliste und 1 Punkt pro Sieg, höchstens 5.**

- Bestenliste ist jede Liste, für die ein Minispiel Werte meldet (`report_record`, `report_board`), je Konto der beste Wert.
  Platz 1 gibt 10 Punkte, Platz 2 gibt 9 … Platz 10 gibt 1. Werte eines Teams zählen für jeden aus dem Team.
- Strecken, Besetzungen und Mutationen haben eigene Listen. Je Minispiel zählt nur die, in der man am besten steht.
- Ein Sieg ist Platz 1 in einer Runde, in der nicht alle Erster sind. Gespielte Runden geben nichts, sie stehen nur dabei.
- Gleichstand teilt den besseren Platz (1, 1, 3), in den Bestenlisten wie in der Rangliste.

Die Formel steht nur in `overall.py` (`LIST_PLACES`, `WIN_CAP`). Das Spiel bekommt beide Zahlen mit der Antwort. Nach einer
Änderung rechnet der Dienst beim nächsten Start alles neu.

## Zeiträume

Woche, Monat und gesamt, in deutscher Zeit (Europe/Berlin, wie der Shop): Die Woche beginnt Montag um 0 Uhr, der Monat am Ersten um
0 Uhr. Es zählt, wann die Runde zu Ende war (`finished_at`), auch wenn die Meldung nach einer Störung bis zu 7 Tage später ankommt.
Gespeichert bleiben der laufende und der vorige Zeitraum, dazu „gesamt“.

„Gesamt“ begann bei der Einführung mit dem, was schon gespeichert war: Rekordhalter, Bestenlisten und die Siege je Minispiel aus dem
Fortschritt der Konten (Migration 019). Woche und Monat begannen leer.

## Was zählt

- Nur Meldungen offizieller Server (`require_official`), auch private Runden auf unseren Servern. Eine Meldung mit `ranked: false` lässt die
  Rangliste aus; damit lassen sich später Runden mit Mods ausschließen.
- Jede Runde zählt je Konto einmal (Tabelle `results`), ein Wert ersetzt nur einen schlechteren: Nochmal melden ändert nichts.
- In der Liste stehen nur aktive Konten. Löschen entfernt alle Daten der Rangliste, Sperren blendet aus; die anderen rücken auf.
- „Fortschritt zurücksetzen“ ändert die Rangliste nicht.

## Falsche Einträge entfernen

Zu jedem Eintrag gehören Server-ID und Spielversion. `mongo-konten rangliste-entfernen SERVER [VERSION]` löscht alles, was dieser
Server (mit dieser Version) gemeldet hat; bessere Werte, die vorher galten, zählen dann wieder. Was vor der Einführung gespeichert wurde,
hat teils keinen Server.

## Schnittstelle

`GET /v1/overall?period=week|month|all`, öffentlich lesbar: die ersten 100 mit Punkten (`entries`), `total`, `ends_at`, `rules` und mit
gültiger Sitzung der eigene Stand (`me`, `place: null` = noch keine Punkte). Ältere Dienste antworten 404, das Fenster sagt es dann.

Prüfen: `account_service/tests/test_overall.py`, `tools/gesamtrangliste_test.tscn` (Bilder mit `-- --bilder ORDNER`).
