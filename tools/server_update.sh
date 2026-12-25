#!/usr/bin/env bash
# Hält den Mongo-Party-Server auf dem neuesten Release (Linux mit systemd, als root).
#
#   mongo-party-update              prüfen und bei neuerer Version aktualisieren
#   mongo-party-update --force      auch aktualisieren, wenn gerade gespielt wird
#   mongo-party-update --check      nur anzeigen, ob es eine neuere Version gibt
#   bash server_update.sh --install einmalig: Server-Dienst und automatische Prüfung
#                                   (alle 5 Minuten) einrichten; nach einer neuen Fassung
#                                   dieses Skripts noch einmal
#
# Installiert wird nur, was mit Joshs Schlüssel signiert ist und dessen SHA-256 stimmt.
# Startet der Server mit der neuen Version nicht, kommt die vorherige zurück.
# Dazu holt es die Vorschauvideos (GitHub-Release "vorschauvideos", eigenes signiertes Manifest)
# nach $DIR/vorschau, und der Dienst mongo-party-vorschau gibt sie per HTTP auf TCP-Port $PORT
# heraus (docs/release.md, „Vorschauvideos vom Server“).
set -euo pipefail

REPO="devjosh8/mongo-party"
DIR="${MONGO_PARTY_DIR:-/opt/mongo-party}"
SERVICE="${MONGO_PARTY_SERVICE:-mongo-party}"
PORT="${MONGO_PARTY_PORT:-7777}"
UNITS="/etc/systemd/system"
SELF="/usr/local/sbin/mongo-party-update"
EXE="MongoParty.x86_64"
# Vorschauvideos: Quelle (Pre-Release, der Launcher sieht es nie), Ablage und Dienst
PREVIEW_TAG="vorschauvideos"
PREVIEW_DIR="$DIR/vorschau"
PREVIEW_SERVICE="mongo-party-vorschau"
PREVIEW_SERVER="/usr/local/lib/mongo-party/vorschau_server.py"

PUBLIC_KEY="$(cat <<'KEY'
-----BEGIN PUBLIC KEY-----
MIIBojANBgkqhkiG9w0BAQEFAAOCAY8AMIIBigKCAYEA4yZKozjP0irTYF76sB8+
P+PH6O59DJI0GV02xgEcPkW6JxGH+MSsShBugGmITkurB8Fr+GxsvipYlWpQIIkx
Z26zj1k2k0BK+O7bKj9vX2RIkOTFXW0U/CqqD9SA9Ick6b6nnXEzhnnIS/0I3tdz
Z87awShxxtXWywMIhwbxOhlj4Kib6REutucnSf2wQV4rrAlQDynnfak9m2RohlBn
1SSY87ep073PfDUsVfwxEwmnkQROVJz5yRg/pwlrw7sU0s1P1GrgQL1qNbEQNVlg
92lzz597reAaTxCo0DLLxah7Ndc00sK+IPknjtoNsWN6zo/gRDsI7HRGPJRIgw+L
9gSY9+58z+LIh3SiDPlHqZKgtyVhAdsahex4+Cfng8DeXioq0Mib25oR+6LPNUtD
8YWkbW/G+IfBkQYfcSsSoyIHtngBpsPdTI2PkLFcQuOomaH2c2iZDEqqG1Q4O7pe
63lLoLoo93cJFYH6GK2dzq/PMFNFV4PW86j+81AZlzBbAgMBAAE=
-----END PUBLIC KEY-----
KEY
)"

die() { echo "FEHLER: $*" >&2; exit 1; }

FORCE=false; CHECK=false; INSTALL=false
case "${1:-}" in
	"") ;;
	--force) FORCE=true ;;
	--check) CHECK=true ;;
	--install) INSTALL=true ;;
	*) sed -n '2,15p' "${BASH_SOURCE[0]}"; exit 1 ;;
esac

for tool in curl openssl python3 flock systemctl; do
	command -v "$tool" >/dev/null || die "$tool fehlt (z. B. apt install curl openssl python3)."
done
[ "$(uname -m)" = x86_64 ] || die "Das Spiel gibt es nur für x86_64."
$CHECK || [ -w "$(dirname "$DIR")" ] || [ -w "$DIR" ] || die "Bitte als root starten (sudo)."

# --- Einrichten --------------------------------------------------------------------
setup() {
	id mongoparty >/dev/null 2>&1 || useradd --system --no-create-home --shell /usr/sbin/nologin mongoparty
	install -m 755 "${BASH_SOURCE[0]}" "$SELF"
	# Ein vorhandener Dienst bleibt, wie er ist.
	if [ -e "$UNITS/$SERVICE.service" ]; then
		grep -qF "$DIR/$EXE" "$UNITS/$SERVICE.service" \
			|| die "$UNITS/$SERVICE.service gibt es schon, startet aber nicht $DIR/$EXE. Bitte anpassen."
	else
		cat > "$UNITS/$SERVICE.service" <<UNIT
[Unit]
Description=Mongo Party Server
Wants=network-online.target
After=network-online.target

[Service]
ExecStart=$DIR/$EXE --headless -- --server --port $PORT
Restart=on-failure
RestartSec=3
User=mongoparty
StateDirectory=mongo-party
Environment=HOME=/var/lib/mongo-party

[Install]
WantedBy=multi-user.target
UNIT
	fi
	# Paketzähler: daran erkennt das Skript, ob gerade jemand spielt.
	mkdir -p "$UNITS/$SERVICE.service.d"
	printf '[Service]\nIPAccounting=yes\n' > "$UNITS/$SERVICE.service.d/ipaccounting.conf"
	cat > "$UNITS/mongo-party-update.service" <<UNIT
[Unit]
Description=Mongo Party Server aktualisieren
Wants=network-online.target
After=network-online.target

[Service]
Type=oneshot
Environment=MONGO_PARTY_DIR=$DIR MONGO_PARTY_SERVICE=$SERVICE
ExecStart=$SELF
UNIT
	cat > "$UNITS/mongo-party-update.timer" <<UNIT
[Unit]
Description=Mongo Party: regelmäßig nach Updates suchen

[Timer]
OnBootSec=1min
OnUnitInactiveSec=5min

[Install]
WantedBy=timers.target
UNIT
	# Godot liest neben seinem Programm eine override.cfg: Nur dieser Server schreibt damit jede Zeile sofort ins Log (journalctl),
	# das Spiel der Spieler puffert weiter. Eine vorhandene Datei bleibt, wie sie ist. Wirkt ab dem nächsten Serverstart.
	mkdir -p "$DIR"
	[ -e "$DIR/override.cfg" ] || printf '[application]\nrun/flush_stdout_on_print=true\n' > "$DIR/override.cfg"
	setup_previews
	systemctl daemon-reload
}

# Kleiner HTTP-Dienst für die Vorschauvideos: gibt nur die Dateien heraus, die im Manifest stehen,
# nur lesend (GET/HEAD), ohne Verzeichnisliste, als eigener Wegwerf-Benutzer ohne Schreibrechte.
setup_previews() {
	mkdir -p "$(dirname "$PREVIEW_SERVER")" "$PREVIEW_DIR"
	chmod 755 "$PREVIEW_DIR"
	cat > "$PREVIEW_SERVER.new" <<'VORSCHAU_SERVER'
"""Mongo Party: Vorschauvideos per HTTP (eingerichtet von server_update.sh, nur lesend).

Gibt /vorschau/vorschau.json und die darin genannten /vorschau/<name>.ogv aus --dir heraus,
sonst nichts: keine Verzeichnisliste, keine Pfade, nur GET und HEAD.
"""
import argparse
import json
import os
import re
import socket
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

PREFIX = "/vorschau/"
MANIFEST = "vorschau.json"
VIDEO = re.compile(r"[a-z0-9_]{1,48}(-[a-z0-9_]{1,48})?\.ogv")
MAX_CLIENTS = 32


class Server(ThreadingHTTPServer):
    daemon_threads = True
    request_queue_size = 16

    def __init__(self, folder, port, family):
        self.address_family = family
        self.folder = folder
        self.slots = threading.BoundedSemaphore(MAX_CLIENTS)
        self._allowed = (None, frozenset())
        super().__init__(("::" if family == socket.AF_INET6 else "0.0.0.0", port), Handler)

    def server_bind(self):
        if self.address_family == socket.AF_INET6:
            self.socket.setsockopt(socket.IPPROTO_IPV6, socket.IPV6_V6ONLY, 0)
        super().server_bind()

    def process_request(self, request, client_address):
        if not self.slots.acquire(blocking=False):
            self.shutdown_request(request)  # zu viele gleichzeitig: später noch einmal
            return
        super().process_request(request, client_address)

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            self.slots.release()

    def allowed(self):
        """Dateinamen aus dem Manifest (neu gelesen, wenn es sich ändert)."""
        path = os.path.join(self.folder, MANIFEST)
        try:
            stamp = os.stat(path).st_mtime_ns
        except OSError:
            return frozenset()
        if self._allowed[0] != stamp:
            try:
                with open(path, encoding="utf-8") as f:
                    data = json.loads(json.load(f)["data"])
                names = frozenset(v["file"] for v in data["videos"] if VIDEO.fullmatch(str(v["file"])))
            except (OSError, ValueError, KeyError, TypeError):
                names = frozenset()
            self._allowed = (stamp, names)
        return self._allowed[1]


class Handler(BaseHTTPRequestHandler):
    server_version = "MongoPartyVorschau"
    sys_version = ""
    timeout = 30

    def do_GET(self):
        self.serve(True)

    def do_HEAD(self):
        self.serve(False)

    def serve(self, body):
        path = self.path.split("?", 1)[0]
        name = path[len(PREFIX):] if path.startswith(PREFIX) else ""
        if name == MANIFEST:
            kind = "application/json"
        elif VIDEO.fullmatch(name) and name in self.server.allowed():
            kind = "video/ogg"
        else:
            self.send_error(404)
            return
        try:
            f = open(os.path.join(self.server.folder, name), "rb")
        except OSError:
            self.send_error(404)
            return
        with f:
            self.send_response(200)
            self.send_header("Content-Type", kind)
            self.send_header("Content-Length", str(os.fstat(f.fileno()).st_size))
            self.send_header("Cache-Control", "no-cache")
            self.send_header("X-Content-Type-Options", "nosniff")
            self.end_headers()
            if body:
                self.wfile.flush()
                self.connection.sendfile(f)

    def log_message(self, *args):
        pass  # kein Log je Anfrage


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--dir", required=True)
    parser.add_argument("--port", type=int, default=7777)
    args = parser.parse_args()
    try:
        server = Server(os.path.realpath(args.dir), args.port, socket.AF_INET6)
    except OSError:
        server = Server(os.path.realpath(args.dir), args.port, socket.AF_INET)  # ohne IPv6
    print("Vorschauvideos aus %s auf TCP-Port %d" % (server.folder, args.port), flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
VORSCHAU_SERVER
	install -m 644 "$PREVIEW_SERVER.new" "$PREVIEW_SERVER"
	rm -f "$PREVIEW_SERVER.new"
	cat > "$UNITS/$PREVIEW_SERVICE.service" <<UNIT
[Unit]
Description=Mongo Party Vorschauvideos (HTTP, nur lesend)
Wants=network-online.target
After=network-online.target

[Service]
ExecStart=$(command -v python3) -I $PREVIEW_SERVER --dir $PREVIEW_DIR --port $PORT
Restart=on-failure
RestartSec=3
DynamicUser=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
NoNewPrivileges=yes
CapabilityBoundingSet=
RestrictAddressFamilies=AF_INET AF_INET6
RestrictNamespaces=yes
LockPersonality=yes
SystemCallArchitectures=native
MemoryMax=256M
TasksMax=64

[Install]
WantedBy=multi-user.target
UNIT
}

# --- Hilfen ------------------------------------------------------------------------
newer() { # ist $1 neuer als $2?
	[ "$1" != "$2" ] && [ "$(printf '%s\n' "$1" "$2" | sort -V | tail -n 1)" = "$1" ]
}

packets() { # vom Dienst bisher empfangene Pakete, leer = unbekannt
	systemctl show "$SERVICE" -p IPIngressPackets --value 2>/dev/null | grep -E '^[0-9]{1,18}$' || true
}

# Jeder verbundene Spieler schickt mehrmals pro Sekunde Pakete, ein leerer Server bekommt
# praktisch keine.
in_use() {
	systemctl is-active --quiet "$SERVICE" || return 1
	local before after
	before="$(packets)"; sleep 10; after="$(packets)"
	if [ -z "$before" ] || [ -z "$after" ]; then
		echo "Hinweis: Nicht erkennbar, ob gerade gespielt wird (IPAccounting fehlt)."
		return 1
	fi
	[ $((after - before)) -gt 10 ]
}

# --- Neueste Version holen und prüfen --------------------------------------------------
TMP=""
trap '[ -z "$TMP" ] || rm -rf "$TMP"' EXIT
fetch() { # URL ZIEL MAX_BYTES
	curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 15 --max-time 900 \
		--max-filesize "$3" -o "$2" "$1" || die "Download fehlgeschlagen: $1"
}

update() {
	local version file size sha current
	if ! $CHECK; then
		mkdir -p "$DIR"
		exec 9>"$DIR/.update.lock"
		flock -n 9 || { echo "Ein Update läuft schon."; return 0; }
	fi
	TMP="$(mktemp -d)"
	fetch "https://github.com/$REPO/releases/latest/download/manifest.json" "$TMP/manifest.json" 262144
	python3 - "$TMP" <<'PY' || die "Das Manifest ist unlesbar."
import base64, json, sys
tmp = sys.argv[1]
with open(tmp + "/manifest.json", encoding="utf-8") as f:
    m = json.load(f)
with open(tmp + "/data", "wb") as f:
    f.write(m["data"].encode())
with open(tmp + "/sig", "wb") as f:
    f.write(base64.b64decode(m["signature"]))
PY
	printf '%s\n' "$PUBLIC_KEY" > "$TMP/key.pem"
	openssl dgst -sha256 -verify "$TMP/key.pem" -signature "$TMP/sig" "$TMP/data" >/dev/null 2>&1 \
		|| die "Die Signatur ist falsch. Es wird nichts installiert."
	# Ab hier sind die Angaben vertrauenswürdig; die Form wird trotzdem geprüft.
	python3 - "$TMP/data" > "$TMP/values" <<'PY' || die "Das Manifest passt nicht."
import json, re, sys
with open(sys.argv[1], encoding="utf-8") as f:
    m = json.load(f)
p = m["platforms"]["linux"]
values = [m["version"], p["file"], str(int(p["size"])), p["sha256"].lower()]
assert m["game"] == "mongo-party" and m["format"] == 2
for value, rule in zip(values, (r"\d+\.\d+\.\d+", r"[A-Za-z0-9][A-Za-z0-9._-]*\.zip", r"\d{1,10}", r"[0-9a-f]{64}")):
    assert re.fullmatch(rule, value)
print(*values)
PY
	read -r version file size sha < "$TMP/values"

	current="$(cat "$DIR/VERSION" 2>/dev/null || true)"
	[ -x "$DIR/$EXE" ] || current=""
	if [ -n "$current" ] && ! newer "$version" "$current"; then
		echo "Aktuell: $current"
		return 0
	fi
	echo "Neue Version: $version (installiert: ${current:-unbekannt})"
	! $CHECK || return 0
	if ! $FORCE && [ "$(cat "$DIR/.failed" 2>/dev/null || true)" = "$version" ]; then
		echo "Version $version startete beim letzten Versuch nicht und wird übersprungen (erzwingen: --force)."
		return 0
	fi
	if ! $FORCE && in_use; then
		echo "Es wird gerade gespielt, das Update wartet (erzwingen: --force)."
		return 0
	fi

	fetch "https://github.com/$REPO/releases/download/v$version/$file" "$TMP/game.zip" "$size"
	echo "$sha  $TMP/game.zip" | sha256sum -c --status || die "Die Prüfsumme stimmt nicht. Es wird nichts installiert."
	python3 - "$TMP/game.zip" "$EXE" "$DIR/$EXE.new" <<'PY' || die "Entpacken fehlgeschlagen."
import shutil, sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z, z.open(sys.argv[2]) as src, open(sys.argv[3], "wb") as dst:
    shutil.copyfileobj(src, dst)
PY
	chmod 755 "$DIR/$EXE.new"

	# Nach einem langen Download könnte inzwischen jemand spielen.
	if ! $FORCE && in_use; then
		rm -f "$DIR/$EXE.new"
		echo "Es wird gerade gespielt, das Update wartet (erzwingen: --force)."
		return 0
	fi
	rm -f "$DIR/$EXE.old"
	[ ! -e "$DIR/$EXE" ] || ln "$DIR/$EXE" "$DIR/$EXE.old"
	mv -f "$DIR/$EXE.new" "$DIR/$EXE"
	if systemctl restart "$SERVICE" && sleep 8 && systemctl is-active --quiet "$SERVICE"; then
		echo "$version" > "$DIR/VERSION"
		rm -f "$DIR/.failed"
		echo "Server läuft jetzt mit Version $version."
		return 0
	fi
	echo "$version" > "$DIR/.failed"
	[ -e "$DIR/$EXE.old" ] || die "Der Server startet nicht (journalctl -u $SERVICE)."
	mv -f "$DIR/$EXE.old" "$DIR/$EXE"
	systemctl reset-failed "$SERVICE" || true
	systemctl restart "$SERVICE" || true
	die "Version $version startet nicht, die vorherige läuft wieder (journalctl -u $SERVICE)."
}

# --- Vorschauvideos ---------------------------------------------------------------------
# Holt das signierte Manifest des Releases "vorschauvideos" und alle neuen oder geänderten Videos
# (SHA-256 geprüft) nach $PREVIEW_DIR. Erst wenn alle da sind, wird getauscht; was das Manifest nicht
# mehr nennt, kommt weg. Ein Fehler hier stört das Spiel-Update nicht.
sync_previews() {
	# Läuft in einer eigenen Subshell; der Temp-Ordner ist global, damit der trap ihn noch kennt.
	local status base name file size sha same=false fresh=0
	PREVIEW_TMP="$(mktemp -d)"
	trap 'rm -rf "${PREVIEW_TMP:-}"' EXIT
	local tmp="$PREVIEW_TMP"
	base="https://github.com/$REPO/releases/download/$PREVIEW_TAG"
	status="$(curl -sSL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 15 --max-time 120 \
		--max-filesize 262144 -o "$tmp/vorschau.json" -w '%{http_code}' "$base/vorschau.json" || true)"
	if [ "$status" = 404 ]; then
		echo "Vorschauvideos: noch keine veröffentlicht."
		return 0
	fi
	[ "$status" = 200 ] || die "Vorschauvideos: Manifest nicht erreichbar (HTTP ${status:-?})."
	python3 - "$tmp" <<'PY' || die "Vorschauvideos: Manifest unlesbar."
import base64, json, sys
tmp = sys.argv[1]
with open(tmp + "/vorschau.json", encoding="utf-8") as f:
    m = json.load(f)
with open(tmp + "/data", "wb") as f:
    f.write(m["data"].encode())
with open(tmp + "/sig", "wb") as f:
    f.write(base64.b64decode(m["signature"]))
PY
	printf '%s\n' "$PUBLIC_KEY" > "$tmp/key.pem"
	openssl dgst -sha256 -verify "$tmp/key.pem" -signature "$tmp/sig" "$tmp/data" >/dev/null 2>&1 \
		|| die "Vorschauvideos: Signatur falsch, nichts geändert."
	python3 - "$tmp/data" > "$tmp/list" <<'PY' || die "Vorschauvideos: Manifest passt nicht."
import json, re, sys
with open(sys.argv[1], encoding="utf-8") as f:
    m = json.load(f)
assert m["game"] == "mongo-party" and m["kind"] == "vorschauvideos" and m["format"] == 1
videos = m["videos"]
assert len(videos) <= 400 and sum(int(v["size"]) for v in videos) <= 4 * 1024 ** 3
for v in videos:
    values = [v["name"], v["file"], str(int(v["size"])), v["sha256"].lower()]
    assert re.fullmatch(r"[a-z0-9_]{1,48}(-[a-z0-9_]{1,48})?", values[0]) and values[1] == values[0] + ".ogv"
    assert re.fullmatch(r"\d{1,9}", values[2]) and 0 < int(values[2]) <= 64 * 1024 ** 2
    assert re.fullmatch(r"[0-9a-f]{64}", values[3])
    print(*values)
PY
	mkdir -p "$tmp/neu"
	# Gleiches Manifest wie beim letzten Mal: Dateien nur auf Vorhandensein und Größe prüfen (alle 5 Minuten)
	cmp -s "$tmp/vorschau.json" "$PREVIEW_DIR/vorschau.json" 2>/dev/null && same=true
	while read -r name file size sha; do
		if [ -f "$PREVIEW_DIR/$file" ]; then
			if $same && [ "$(stat -c %s "$PREVIEW_DIR/$file")" = "$size" ]; then
				continue
			fi
			echo "$sha  $PREVIEW_DIR/$file" | sha256sum -c --status && continue
		fi
		fresh=$((fresh + 1))
		curl -fsSL --proto '=https' --proto-redir '=https' --retry 2 --connect-timeout 15 --max-time 900 \
			--max-filesize "$size" -o "$tmp/neu/$file" "$base/$file" || die "Vorschauvideos: $file nicht geladen."
		echo "$sha  $tmp/neu/$file" | sha256sum -c --status || die "Vorschauvideos: Prüfsumme von $file falsch."
		echo "Vorschauvideos: $name neu ($((size / 1024)) KB)"
	done < "$tmp/list"
	if $same && [ "$fresh" = 0 ]; then
		echo "Vorschauvideos: aktuell."
		return 0
	fi
	# Alle da: einsetzen, Manifest zuletzt, dann Übriggebliebenes löschen
	chmod 644 "$tmp"/neu/* "$tmp/vorschau.json" 2>/dev/null || true
	find "$tmp/neu" -maxdepth 1 -name '*.ogv' -exec mv -f -t "$PREVIEW_DIR" {} +
	mv -f "$tmp/vorschau.json" "$PREVIEW_DIR/vorschau.json"
	for file in "$PREVIEW_DIR"/*.ogv; do
		[ -e "$file" ] || continue
		awk -v f="$(basename "$file")" '$2 == f { found = 1 } END { exit !found }' "$tmp/list" || rm -f "$file"
	done
	echo "Vorschauvideos: $(wc -l < "$tmp/list") Videos bereit."
}

if $INSTALL; then
	[ "$(id -u)" = 0 ] || die "Bitte als root starten (sudo)."
	setup
	update
	( sync_previews ) || echo "Vorschauvideos: nicht aktualisiert, nächster Versuch in 5 Minuten."
	systemctl enable --now "$SERVICE" mongo-party-update.timer "$PREVIEW_SERVICE"
	systemctl restart "$PREVIEW_SERVICE"
	echo "Fertig. Status: systemctl status $SERVICE   Update-Log: journalctl -u mongo-party-update"
else
	update
	$CHECK || ( sync_previews ) || echo "Vorschauvideos: nicht aktualisiert, nächster Versuch in 5 Minuten."
fi
