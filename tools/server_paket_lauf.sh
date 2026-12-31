#!/bin/bash
# Serverpaket zum Selbst-Hosten wirklich starten (docs/server-hosten.md), ohne Exportvorlagen: Spieldaten wie im Paket
# (tools/server_paket.sh --pack), darum das echte Startskript und die echte Vorlage; das Programm ersetzt ein Aufruf von Godot.
# Falsche Einstellungen brechen verständlich ab, gute kommen beim echten Konto-Dienst (Testmodus) an, zwei Gäste kommen herein, der
# dritte nicht, das Signal von Strg+C bzw. systemd beendet sauber. Passwort und Schlüssel stehen nirgends im Log. Gut zwei Minuten.
# Aufruf (im Projektordner): tools/server_paket_lauf.sh AUSGABEORDNER [PORT] [FERTIGE.pck]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; PCK=${3:-}; fails=0
lauf_port
export no_proxy=127.0.0.1
G=$(command -v "${GODOT:-godot}"); P="$O/Mein Sörver & Paket"
rm -rf "${O:?}"/*.log "${O:?}"/konten.db* "$P"; mkdir -p "$P"
KPORT=$((PORT + 1000)); URL="http://127.0.0.1:$KPORT"; export MONGO_KONTEN_DB="$O/konten.db"
LAUF_GODOT=(timeout -k 10 120 "$G" --headless --max-fps 60 --path .)
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
warte() { local ende=$((SECONDS + $1)); until eval "$2"; do [ $SECONDS -ge $ende ] && return 1; sleep 0.3; done; }
db() { python3 -c 'import sqlite3, sys; print(*sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone(), sep="|")' "$MONGO_KONTEN_DB" "$1"; }

if [ -z "$PCK" ]; then
	PCK="$O/server.pck"
	tools/server_paket.sh --pack "$PCK" > "$O/bauen.log" 2>&1 || { tail -n 20 "$O/bauen.log"; exit 1; }
fi
PCK=$(realpath "$PCK")
cp server_paket/server-settings.template.cfg server_paket/start-server.sh server_paket/override.cfg "$P/"
printf '#!/bin/bash\nexec "%s" --main-pack "%s" "$@"\n' "$G" "$PCK" > "$P/MongoParty-Server.x86_64"
starten() { timeout -k 20 150 bash "$P/start-server.sh" --lang de --accounts-url "$URL" "$@" > "$O/$NAME.log" 2>&1; }

timeout -k 5 300 tools/konten_dev.sh "$KPORT" > "$O/konten.log" 2>&1 &
konten=$!
lauf_konten_bereit "$O/konten.log" $!
(cd account_service && uv run --quiet mongo-konten serverliste an > /dev/null)
python3 - "$URL" "$P/server-key.txt" <<'PY' || exit 1
import json, sys, urllib.request
url, out = sys.argv[1:]
def call(path, body, token=""):
    head = {"Content-Type": "application/json", "Authorization": "Bearer " + token}
    return json.load(urllib.request.build_opener(urllib.request.ProxyHandler({})).open(urllib.request.Request(url + path, json.dumps(body).encode(), head)))
token = call("/v1/login", {"username": "tester", "password": "testtest", "device": "Lauf"})["session_token"]
open(out, "w").write(call("/v1/servers", {"title": "Alter Name", "access": "public"}, token)["key"] + "\n")
PY

# 1. Falsche Angaben
printf 'port = %s\naccess = passwort\npassword = Geheimkuchen1\nkey_file = server-key.txt\n' "$PORT" > "$P/server-settings.cfg"
NAME=falsch; starten; rc=$?
check "falsche Einstellung: startet nicht (Ergebnis $rc)" '[ $rc = 1 ] && ! grep -q "Server läuft" "$O/falsch.log"'
check "nennt die Zeile" 'grep -q "FEHLER: Zeile 2: access" "$O/falsch.log"'

# 2. Mit Schlüssel: Name, Zugang und Plätze gehen an den Dienst
printf 'port = %s\nname = Annas Paket\naccess = password\npassword = Geheimkuchen1\nmax_players = 2\nkey_file = server-key.txt\n' "$PORT" > "$P/server-settings.cfg"
NAME=mit_schluessel; starten & lauf=$!
lauf_server_bereit "$O/mit_schluessel.log" $lauf
check "der Dienst hat Name, Zugang und Plätze" 'warte 40 "[ \"\$(db \"SELECT title, access, max_players FROM hosted\")\" = \"Annas Paket|password|2\" ]"'
check "Einstellungsdatei und Schlüssel darf nur der Besitzer lesen" '[ "$(stat -c %a "$P/server-settings.cfg" "$P/server-key.txt" | sort -u)" = 600 ]'
kill -TERM "$(pgrep -P $lauf | head -1)"; wait $lauf; rc=$?
check "Signal beendet sauber (Ergebnis $rc)" '[ $rc = 0 ] && grep -q "wird beendet" "$O/mit_schluessel.log"'
check "und nimmt ihn aus der Liste" '[ "$(db "SELECT last_seen_at FROM servers WHERE id = (SELECT server_id FROM hosted)")" = 0 ]'
check "kein Programm bleibt übrig" '! pgrep -f -- "--main-pack $PCK" > /dev/null'

# Strg+C, während der Server noch startet, geht nicht verloren
begin=$SECONDS
NAME=gleich_beendet; starten & kurz=$! # wartet absichtlich nicht auf den Server
warte 10 'pgrep -f -- "--main-pack $PCK" > /dev/null'
kill -TERM "$(pgrep -P $kurz | head -1)"; wait $kurz; rc=$?
check "beim Start beendet: sauber, nicht erst abgeschossen ($rc, $((SECONDS - begin)) s)" '[ $rc = 0 ] && grep -q "wird beendet" "$O/gleich_beendet.log"'

# 3. Vorlage ohne Schlüssel, nur Port und Plätze geändert: zwei Gäste, der dritte nicht
sed "s/^port = .*/port = $PORT/; s/^max_players = .*/max_players = 2/" "$P/server-settings.template.cfg" > "$P/server-settings.cfg"
NAME=ohne_schluessel; starten --rounds 1 --quick --minigame tasten_duell --mode solo & lauf=$!
lauf_server_bereit "$O/ohne_schluessel.log" $lauf
pids=()
gast() { "${LAUF_GODOT[@]}" -- --no-intro --bot --name "$1" --join 127.0.0.1 --port "$PORT" --auto-ready --auto-start 2 > "$O/$1.log" 2>&1 & pids+=($!); }
gast Anna; gast Bert
check "Anna und Bert kommen herein" 'warte 60 "grep -q \"Beigetreten als\" \"$O/Anna.log\" && grep -q \"Beigetreten als\" \"$O/Bert.log\""'
gast Carl
check "Carl nicht: voll" 'warte 60 "grep -q \"Der Server ist voll (max. 2\" \"$O/Carl.log\""'
check "eine Runde läuft bis zum Ergebnis" 'warte 90 "grep -q Rundenergebnis \"$O/ohne_schluessel.log\""'
kill -TERM "$(pgrep -P $lauf | head -1)"; wait $lauf

check "Passwort und Schlüssel stehen in keinem Log" '! grep -q "Geheimkuchen1\|$(tail -c 30 "$P/server-key.txt")" "$O"/*.log'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
for p in "${pids[@]}" "$konten"; do kill $(lauf_baum "$p") 2> /dev/null; done
wait 2> /dev/null
[ $fails = 0 ]
