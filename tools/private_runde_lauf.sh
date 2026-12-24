#!/bin/bash
# Private Runden von Anfang bis Ende (docs/private-runden.md), ohne Fenster: echter Konto-Dienst im Testmodus, echter
# Rundenverwalter, echte Serverprozesse. Anna erstellt eine Runde, Bert kommt mit ihrem Code dazu, beide spielen eine
# Runde. Dazu: falscher Code, Beitritt ohne Code direkt auf den Port, zweite Runde daneben, leere Runde endet, Verwalter
# stirbt mit kill -9. Dauert gut zwei Minuten.
# Aufruf (im Projektordner): tools/private_runde_lauf.sh AUSGABEORDNER [PORT]
# Mit dem fertigen Spiel statt des Projekts, wie auf dem echten Server: SPIEL=/pfad/MongoParty.x86_64 davor (docs/private-runden.md)
# Testlauf-Zeit: 420
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; fails=0
lauf_port
export no_proxy=127.0.0.1
rm -rf "${O:?}"/*.log "${O:?}"/runden "${O:?}"/konten.db* "$O/server.key"
KPORT=$((PORT + 1000)); URL="http://127.0.0.1:$KPORT"; KDB="$O/konten.db"
# Ports der Runden: knapp unter 11900, damit sie nie auf dem Server eines anderen Laufs liegen (lauf_port.py ab 12000)
RPORT=$((10000 + PORT % 1900)); PORTS="$RPORT-$((RPORT + 3))"
G=${GODOT:-godot}
LAUF_GODOT=(timeout -k 10 200 "$G" --headless --path .); PROGRAMM="$G --path $PWD"
if [ -n "${SPIEL:-}" ]; then
	PROGRAMM=$(realpath "$SPIEL")
	LAUF_GODOT=(timeout -k 10 200 stdbuf -oL "$PROGRAMM" --headless) # sonst stünde der Code erst beim Beenden im Log
fi
MONGO_KONTEN_DB="$KDB" timeout -k 5 400 "$(dirname "${BASH_SOURCE[0]}")/konten_dev.sh" "$KPORT" > "$O/konten.log" 2>&1 &
lauf_konten_bereit "$O/konten.log" $!
(cd "$(dirname "${BASH_SOURCE[0]}")/../account_service" && MONGO_KONTEN_DB="$KDB" \
	uv run --quiet mongo-konten server-neu runden "127.0.0.1:$PORT") | tail -1 > "$O/server.key"
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
warte() { # warte SEKUNDEN BEDINGUNG
	local ende=$((SECONDS + $1)); until eval "$2"; do [ $SECONDS -ge $ende ] && return 1; sleep 0.3; done
}
db() { python3 -c 'import sqlite3, sys; print(*sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone())' "$KDB" "$1"; }
verwalter() {
	timeout -k 10 400 python3 -I tools/runden_verwalter.py --schluessel-datei "$O/server.key" --adresse 127.0.0.1 --ports "$PORTS" \
		--hoechstens 3 --dienst "$URL" --programm "$PROGRAMM" --daten "$O/runden" --leer 5 --spiel-argumente \
		"--rounds 1 --quick --minigame tasten_duell --mutation aus" >> "$O/verwalter.log" 2>&1 &
	VERWALTER=$!
}
client() { # client NAME ARGUMENTE…
	local name=$1; shift
	"${LAUF_GODOT[@]}" -- --no-intro --accounts-url "$URL" --test-account "$name" --bot "$@" > "$O/$name.log" 2>&1 &
}
code() { sed -n 's/^Private Runde erstellt, Code //p' "$O/$1.log" 2> /dev/null; }

client Vorher --create-round --autoquit 15; VORHER=$!
wait $VORHER
check "ohne Verwalter gibt es keine private Runde" '[ -z "$(code Vorher)" ] && [ "$(db "SELECT COUNT(*) FROM rounds")" = 0 ]'
verwalter
warte 20 'grep -q bereit "$O/verwalter.log"'; sleep 2
client Anna --create-round --auto-ready --auto-start 2 --autoquit 75; ANNA=$!
check "Anna bekommt einen Code" 'warte 40 "[ -n \"\$(code Anna)\" ]"'
check "Anna ist in ihrer Runde" 'warte 60 "grep -q \"Beigetreten als\" \"$O/Anna.log\""'
client Falsch --join-round BBBB-BBBB --autoquit 10
client Clara --create-round --autoquit 25
"${LAUF_GODOT[@]}" -- --no-intro --join 127.0.0.1 --port "$RPORT" --name Gast --bot --autoquit 15 > "$O/Gast.log" 2>&1 &
client Bert --join-round "$(code Anna)" --auto-ready --autoquit 65; BERT=$!
check "Bert kommt mit dem Code dazu" 'warte 60 "grep -q \"Beigetreten als\" \"$O/Bert.log\""'
check "zweite Runde läuft daneben" 'warte 60 "grep -q \"Beigetreten als\" \"$O/Clara.log\"" && [ "$(code Clara)" != "$(code Anna)" ]'
wait $ANNA $BERT
check "falscher Code führt nirgendwohin" '! grep -q "Beigetreten als" "$O/Falsch.log"'
check "ohne Code kommt niemand hinein" 'grep -q "verlangt ein Konto" "$O/Gast.log" && ! grep -q "Beigetreten als" "$O/Gast.log"'
check "leere Runden enden" 'warte 40 "[ \"\$(db \"SELECT COUNT(*) FROM rounds WHERE state != '"'ended'"'\")\" = 0 ]"'
# erst jetzt: Das fertige Spiel schreibt sein Log gepuffert, es steht erst nach dem Ende sicher in der Datei
check "eine Runde wurde gespielt" 'grep -q "Rundenergebnis" "$O"/runden/runde-*/server.log*'
check "sie zählt für Anna und Bert" '[ "$(db "SELECT COUNT(DISTINCT account_id) FROM results")" = 2 ]'
check "niemand ist abgestürzt" '! grep -Eq "\((crash|failed)" "$O/verwalter.log"'
client Dora --create-round --autoquit 60
check "Dora ist in ihrer Runde" 'warte 60 "grep -q \"Beigetreten als\" \"$O/Dora.log\""'
SERVER=$(cat "$O"/runden/runde-*/pid | head -1)
check "Doras Serverprozess läuft" '[ -n "$SERVER" ] && kill -0 $SERVER'
pkill -9 -P "$VERWALTER"
check "nach kill -9 bleibt kein Serverprozess" 'warte 10 "! kill -0 $SERVER 2> /dev/null"'
verwalter
check "nach dem Neustart gilt die Runde als beendet" 'warte 30 "[ \"\$(db \"SELECT reason FROM rounds ORDER BY created_at DESC LIMIT 1\")\" = lost ]"'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log "$O"/runden/runde-*/server.log*'
[ $fails = 0 ]
