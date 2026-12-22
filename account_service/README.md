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
