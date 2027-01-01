# Konto-Dienst (Mongo Party)

Zentraler Dienst für Konten, Fortschritt, Battle Pass, Shop und Rekorde. Plan und Etappen:
[`docs/plan-konten.md`](../docs/plan-konten.md).

Godot ignoriert diesen Ordner (`.gdignore`), er landet nicht im Spiel-Export. Änderungen nur hier
lösen keinen Spiel-Build aus (`paths-ignore` in den Workflows).

```bash
cd account_service
uv run pytest                 # Tests
../tools/konten_dev.sh        # lokal im Testmodus starten (Temp-DB), Standard-Port 8790
```

Umgebung: `MONGO_KONTEN_DB` (Pfad zur SQLite-Datei, Standard `~/.local/share/mongo-konten/konten.db`),
`MONGO_KONTEN_TEST=1` (Temp-DB, Rate-Limits aus), `MONGO_KONTEN_ASSETS` (Standard: `assets/` im Repo),
`MONGO_KONTEN_NUMMER_LOGIN_BIS=JJJJ-MM-TT` (Ende der Übergangsfrist für den Login mit alter Kontonummer;
ungesetzt = Übergangsfrist ohne Ende), `MONGO_KONTEN_PEPPER_FILE` (geheimer HMAC-Schlüssel für die
Wiederherstellung per Code allein; Standard `konten.pepper` neben der DB, wird beim ersten Start mit Rechten 600
angelegt, gehört **nicht** in die Sicherung der DB, aber in eine eigene sichere Kopie).

Login mit Benutzername + Passwort, Wiederherstellungscode und Übernahme der Altkonten:
[`docs/konzepte/login-benutzername-passwort.md`](../docs/konzepte/login-benutzername-passwort.md). Migration
`008_benutzername.sql` + Python-Schritt `backfill.py` (läuft bei jedem Start nach den SQL-Migrationen,
idempotent; argon2 je Altkonto ≈ 50 ms, einmalig).

## Passwörter und Last

Ein Passwort zu prüfen oder zu hashen dauert mit Absicht (argon2id, 64 MB, je nach Rechner 50 bis 150 ms). Deshalb gilt:

- **Nie in einer Transaktion rechnen**, sonst stehen alle anderen Schreibzugriffe still. Ablauf: Konto lesen, rechnen, dann in der Transaktion
  prüfen, dass Konto, Sitzung und Hash noch dieselben sind (`accounts.unchanged`, `accounts.still_valid`).
- **Bremse:** Ein Versuch zählt schon vor dem Rechnen als Fehlversuch und wird bei richtigem Passwort zurückgenommen (`limits.start_login`,
  `start_recover`, `start_confirm`). So kommen gleichzeitige Versuche nicht an der Bremse vorbei.
- **Gestohlene Sitzung:** Auch Passwort ändern, neuer Wiederherstellungscode und Konto löschen zählen falsche Passwörter, alle drei zusammen je Sitzung und
  je Anschluss (`limits.start_confirm`): 5 frei, dann 2 s, 4 s … bis 15 Minuten. Nie je Konto: Sonst sperrte der Dieb den Besitzer aus. Der meldet sich
  neu an, hat einen frischen Zähler und wirft mit einem neuen Passwort alle anderen Sitzungen hinaus.
- **Obergrenze:** Höchstens `MONGO_KONTEN_HASHES` Rechnungen laufen zugleich (Standard: halb so viele wie Kerne, 1 bis 4). Höchstens 16 Anfragen mit
  Passwort sind in Arbeit, 8 je Anschluss; weitere bekommen sofort 503 `busy` (`hashing.py`). Die Grenzen gelten je Prozess, der Dienst läuft mit einem.

`tests/test_password_lock.py` und `tests/test_confirm_brake.py` prüfen das alles, `tools/konten_last.py` misst es.

## Herzschläge

Jeder Spieler auf einem Server meldet sich alle 3 s (`/v1/presence`), das sind fast alle Anfragen. Deshalb geht dieser Endpunkt einen eigenen Weg
(`beats.py`): Er läuft ohne Thread je Anfrage, ein einziger Thread schreibt alles, was in 20 ms zusammenkommt, in einer Transaktion und prüft dort auch
die Sitzungen. Beantwortet wird erst nach dem COMMIT. Fristen und Antworten sind dieselben wie vorher, ältere Spiele merken nichts. Nichts anderes in
diesen Endpunkt hängen, was eine Verbindung (`Conn`, `AuthDep`) oder Rechenzeit braucht. Gelungene Herzschläge stehen nicht im Zugriffslog.

`uvloop` und `httptools` nimmt uvicorn von selbst, sobald sie installiert sind (`uv sync` holt sie); ohne sie läuft der Dienst auch, nur langsamer.
`tools/konten_last.py --spieler 1200,2400` misst mit so vielen Spielern im echten Takt.

## Server-ID

Jedes Beitritts-Ticket gilt für genau einen Server, fremde Server melden sich selbst an und zählen zentral nie (`servers.py`, Migration 016):
[`docs/plan-konten.md`](../docs/plan-konten.md), „Server-ID“. Regeln: Ein neuer Endpunkt, über den ein Server etwas ändert, bekommt `OfficialDep` und
gehört in `test_foreign_server_counts_nothing` (der Test merkt, wenn er fehlt). `MONGO_KONTEN_ALTE_TICKETS_BIS=JJJJ-MM-TT` beendet die Übergangsfrist für
Spiele vor der Server-ID (ungesetzt = ohne Ende). Der ältere Dienst läuft auf derselben Datenbank weiter.

Serverliste und selbst betriebene Server (Migration 017, `hosting.py`, `reach.py`): [`docs/serverliste.md`](../docs/serverliste.md). Ab Werk aus. Der
ältere Dienst läuft auf derselben Datenbank weiter; selbst betriebene Server nehmen so lange niemanden auf (er prüft weder Passwort noch Sperren).

Gesamtrangliste (Migration 019, `overall.py`): [`docs/gesamtrangliste.md`](../docs/gesamtrangliste.md). Der ältere Dienst läuft auf derselben
Datenbank weiter; was er in der Zeit annimmt, fehlt danach in der Rangliste.

Private Runden (Migration 015, `rounds.py`): [`docs/private-runden.md`](../docs/private-runden.md). Der ältere Dienst läuft auf derselben
Datenbank weiter.

Migrationen 011 bis 013 (Verknüpfung mit anderen Anbietern, Herkunft der Freischaltungen, Server und Version der
Rekorde) ergänzen nur Tabellen und Spalten; der Python-Schritt `origins.backfill` trägt beim Start die Herkunft des
Altbestands ein. Ausrollen: vorher `mongo-konten sichern ~/mongo-konten/sicherung` mit dem **alten** Stand, dann den Dienst, dann Server
und Spiel. Zurück geht es mit `deploy.sh ALTER_STAND` auf derselben Datenbank: Der alte Dienst übersieht die neuen Tabellen und
Spalten. Solange Konten ohne Passwort existieren, nicht zurückgehen: Der alte Dienst öffnet dort das Pflichtfenster für den
Benutzernamen.
