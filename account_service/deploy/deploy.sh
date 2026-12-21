#!/bin/bash
# Konto-Dienst auf dem Server ausrollen oder aktualisieren (als normaler Benutzer, ohne sudo).
#   account_service/deploy/deploy.sh [REF]      REF: Git-Stand, Standard origin/dev (ab Release 3.0.0: neuester Tag v*)
# Eigener, schlanker Checkout in ~/mongo-konten/app (nur account_service/, assets/kosmetik/, assets/emotes/
# und assets/battle_pass.json),
# getrennt vom Arbeitsordner. Reihenfolge beim Release: erst dieses Skript, dann das Spiel (docs/release.md).
set -euo pipefail
REF="${1:-origin/dev}"
REPO="${MONGO_KONTEN_REPO:-git@github.com:devjosh8/mongo-party.git}"
APP="$HOME/mongo-konten/app"
UNITS="$HOME/.config/systemd/user"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/$(id -u)}"

if [ ! -d "$APP/.git" ]; then
	git clone --filter=blob:none --no-checkout "$REPO" "$APP"
fi
# Bei jedem Lauf: Ältere Checkouts kannten assets/emotes/ noch nicht (Emotes sind seit Daten-Version 2 freischaltbar).
git -C "$APP" sparse-checkout set --no-cone /account_service/ /assets/kosmetik/ /assets/emotes/ /assets/battle_pass.json
git -C "$APP" fetch --quiet --force --tags origin  # --force: der Tag dev-experimental wandert
git -C "$APP" checkout --quiet --detach "$REF"
echo "Stand: $(git -C "$APP" log --oneline -1)"

cd "$APP/account_service"
uv sync --quiet --frozen --no-dev
mkdir -p "$HOME/.local/share/mongo-konten" "$HOME/mongo-konten/sicherung" "$HOME/.config/mongo-konten" "$UNITS"
chmod 700 "$HOME/.local/share/mongo-konten" "$HOME/mongo-konten/sicherung"
[ -f "$HOME/.config/mongo-konten/env" ] || { install -m 600 /dev/null "$HOME/.config/mongo-konten/env"; echo "# MONGO_KONTEN_OFFSITE=user@host:/pfad/" > "$HOME/.config/mongo-konten/env"; }

for unit in mongo-konten.service mongo-konten-backup.service mongo-konten-backup.timer; do
	install -m 644 "deploy/$unit" "$UNITS/$unit"
done
systemctl --user daemon-reload
systemctl --user enable --quiet mongo-konten.service mongo-konten-backup.timer
systemctl --user restart mongo-konten.service
systemctl --user start mongo-konten-backup.timer

for _ in $(seq 1 20); do
	if curl -fsS http://127.0.0.1:8791/v1/health >/dev/null 2>&1; then
		echo "Dienst läuft: $(curl -fsS http://127.0.0.1:8791/v1/health)"
		exit 0
	fi
	sleep 0.5
done
echo "Dienst antwortet nicht. journalctl --user -u mongo-konten -n 30" >&2
exit 1
