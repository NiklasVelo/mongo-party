#!/usr/bin/env bash
# Spieler auf dem eigenen Mongo-Party-Server verwalten (Linux mit systemd, als root). Der Server
# darf dabei laufen.
#
#   sudo bash server_spieler.sh liste                          alle Spieler mit UID
#   sudo bash server_spieler.sh zeige SPIELER                  Zähler und Freischaltungen
#   sudo bash server_spieler.sh stuecke                        alle Kosmetik-Kennungen
#   sudo bash server_spieler.sh freischalten SPIELER STÜCK…    Stücke freischalten
#   sudo bash server_spieler.sh umstellen NEU ALT              neuer Rechner: NEU bekommt den Stand von ALT
#   sudo bash server_spieler.sh loesen NEU                     „umstellen“ aufheben
#   sudo bash server_spieler.sh uebernahme TAGE                alten lokalen Fortschritt noch annehmen (0 = nie mehr)
#
# SPIELER, NEU und ALT: die UID, ihr Anfang (ab 4 Zeichen) oder der Name, wenn er eindeutig ist.
# Benutzt denselben Benutzer und Datenordner wie der Dienst (MONGO_PARTY_SERVICE, MONGO_PARTY_DIR).
set -euo pipefail

DIR="${MONGO_PARTY_DIR:-/opt/mongo-party}"
SERVICE="${MONGO_PARTY_SERVICE:-mongo-party}"
EXE="$DIR/MongoParty.x86_64"

die() { echo "FEHLER: $*" >&2; exit 1; }
[ $# -gt 0 ] || { sed -n '2,16p' "${BASH_SOURCE[0]}"; exit 1; }
[ "$(id -u)" = 0 ] || die "Bitte als root starten (sudo)."
[ -x "$EXE" ] || die "$EXE fehlt."
user="$(systemctl show "$SERVICE" -p User --value)"; user="${user:-root}"
home="$(systemctl show "$SERVICE" -p Environment --value | tr ' ' '\n' | sed -n 's/^HOME=//p' | tail -n 1)"
home="${home:-$(getent passwd "$user" | cut -d: -f6)}"
cd /
# Eigenes Log, damit das Log des laufenden Servers bleibt, wie es ist
log="$(runuser -u "$user" -- mktemp -d)"
trap 'rm -rf "$log"' EXIT
runuser -u "$user" -- env -i PATH="$PATH" LANG=C.UTF-8 HOME="$home" \
	"$EXE" --headless --no-header --log-file "$log/spieler.log" -- --admin "$@"
