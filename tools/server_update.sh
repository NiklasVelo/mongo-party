#!/usr/bin/env bash
# Hält den Mongo-Party-Server auf dem neuesten Release (Linux mit systemd, als root).
#
#   mongo-party-update              prüfen und bei neuerer Version aktualisieren
#   mongo-party-update --force      auch aktualisieren, wenn gerade gespielt wird
#   mongo-party-update --check      nur anzeigen, ob es eine neuere Version gibt
#   bash server_update.sh --install einmalig: Server-Dienst und automatische Prüfung
#                                   (alle 5 Minuten) einrichten
#
# Installiert wird nur, was mit Joshs Schlüssel signiert ist und dessen SHA-256 stimmt.
# Startet der Server mit der neuen Version nicht, kommt die vorherige zurück.
set -euo pipefail

REPO="devjosh8/mongo-party"
DIR="${MONGO_PARTY_DIR:-/opt/mongo-party}"
SERVICE="${MONGO_PARTY_SERVICE:-mongo-party}"
PORT="${MONGO_PARTY_PORT:-7777}"
UNITS="/etc/systemd/system"
SELF="/usr/local/sbin/mongo-party-update"
EXE="MongoParty.x86_64"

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
	*) sed -n '2,11p' "${BASH_SOURCE[0]}"; exit 1 ;;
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
	systemctl daemon-reload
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

if $INSTALL; then
	[ "$(id -u)" = 0 ] || die "Bitte als root starten (sudo)."
	setup
	update
	systemctl enable --now "$SERVICE" mongo-party-update.timer
	echo "Fertig. Status: systemctl status $SERVICE   Update-Log: journalctl -u mongo-party-update"
else
	update
fi
