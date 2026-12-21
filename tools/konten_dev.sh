#!/bin/bash
# Konto-Dienst lokal im Testmodus starten (frische Temp-DB, Rate-Limits aus), für Entwicklung und Botläufe.
# Aufruf (im Projektordner): tools/konten_dev.sh [PORT]   (Standard 8790)
# Testkonto: Benutzername tester, Passwort testtest, Name Tester.
# Das Spiel spricht ihn mit --accounts-url http://127.0.0.1:PORT an (ab Etappe 3, docs/plan-konten.md).
set -euo pipefail
PORT="${1:-8790}"
cd "$(dirname "${BASH_SOURCE[0]}")/../account_service"
export MONGO_KONTEN_TEST=1 MONGO_KONTEN_SEED=1
exec uv run --quiet uvicorn mongo_konten.app:create_app --factory --host 127.0.0.1 --port "$PORT"
