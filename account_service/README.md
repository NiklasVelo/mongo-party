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
`MONGO_KONTEN_TEST=1` (Temp-DB, Rate-Limits aus), `MONGO_KONTEN_ASSETS` (Standard: `assets/` im Repo).
