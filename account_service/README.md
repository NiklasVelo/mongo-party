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
  `start_recover`). So kommen gleichzeitige Versuche nicht an der Bremse vorbei.
- **Obergrenze:** Höchstens `MONGO_KONTEN_HASHES` Rechnungen laufen zugleich (Standard: halb so viele wie Kerne, 1 bis 4). Höchstens 16 Anfragen mit
  Passwort sind in Arbeit, 8 je Anschluss; weitere bekommen sofort 503 `busy` (`hashing.py`). Die Grenzen gelten je Prozess, der Dienst läuft mit einem.

`tests/test_password_lock.py` prüft das alles, `tools/konten_last.py` misst es.

Private Runden (Migration 015, `rounds.py`): [`docs/private-runden.md`](../docs/private-runden.md). Der ältere Dienst läuft auf derselben
Datenbank weiter.

Migrationen 011 bis 013 (Verknüpfung mit anderen Anbietern, Herkunft der Freischaltungen, Server und Version der
Rekorde) ergänzen nur Tabellen und Spalten; der Python-Schritt `origins.backfill` trägt beim Start die Herkunft des
Altbestands ein. Ausrollen: vorher `mongo-konten sichern ~/mongo-konten/sicherung` mit dem **alten** Stand, dann den Dienst, dann Server
und Spiel. Zurück geht es mit `deploy.sh ALTER_STAND` auf derselben Datenbank: Der alte Dienst übersieht die neuen Tabellen und
Spalten. Solange Konten ohne Passwort existieren, nicht zurückgehen: Der alte Dienst öffnet dort das Pflichtfenster für den
Benutzernamen.
