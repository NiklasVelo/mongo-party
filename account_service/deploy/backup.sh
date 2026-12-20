#!/bin/bash
# Sicherung der Konto-Datenbank: lokal 14 Stände, dazu (falls eingerichtet) Kopie weg von der Maschine.
# Ziel für die zweite Kopie in ~/.config/mongo-konten/env:
#   MONGO_KONTEN_OFFSITE="user@heimserver:/pfad/mongo-konten/"   (per rsync über SSH, Schlüssel ohne Passwort)
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
LOCAL="${MONGO_KONTEN_BACKUP_DIR:-$HOME/mongo-konten/sicherung}"
.venv/bin/mongo-konten sichern "$LOCAL" 14
if [ -n "${MONGO_KONTEN_OFFSITE:-}" ]; then
	rsync -a --delete -e "ssh -o BatchMode=yes -o ConnectTimeout=20" "$LOCAL/" "$MONGO_KONTEN_OFFSITE"
	echo "Kopie nach $MONGO_KONTEN_OFFSITE übertragen."
else
	echo "WARNUNG: MONGO_KONTEN_OFFSITE nicht gesetzt, Sicherung liegt nur auf dieser Maschine." >&2
fi
