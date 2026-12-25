#!/bin/bash
# Beitritt über die Server-ID über das echte Netz (docs/plan-konten.md, „Server-ID“), ohne Fenster: echter Konto-Dienst im
# Testmodus, ein fremder Server, der sich dort anmeldet, und einer, den der Dienst nicht kennt. Anna tritt über die Adresse bei,
# Bert über die Server-ID, Clara beim unbekannten Server ohne Konto. Danach zählt zentral nichts. Dauert eine knappe Minute.
# Aufruf (im Projektordner): tools/server_id_lauf.sh AUSGABEORDNER [PORT]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; fails=0
lauf_port
export no_proxy=127.0.0.1
rm -rf "${O:?}"/*.log "${O:?}"/konten.db*
KPORT=$((PORT + 1000)); URL="http://127.0.0.1:$KPORT"; KDB="$O/konten.db"; OPORT=$((10000 + PORT % 1900))
LAUF_GODOT=(timeout -k 10 120 "${GODOT:-godot}" --headless --max-fps 60 --path .)
MONGO_KONTEN_DB="$KDB" timeout -k 5 200 "$(dirname "${BASH_SOURCE[0]}")/konten_dev.sh" "$KPORT" > "$O/konten.log" 2>&1 &
konten=$!
lauf_konten_bereit "$O/konten.log" $!
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
warte() { # warte SEKUNDEN BEDINGUNG
	local ende=$((SECONDS + $1)); until eval "$2"; do [ $SECONDS -ge $ende ] && return 1; sleep 0.3; done
}
db() { python3 -c 'import sqlite3, sys; print(*sqlite3.connect(sys.argv[1]).execute(sys.argv[2]).fetchone())' "$KDB" "$1"; }
client() { # client NAME ARGUMENTE…
	local name=$1; shift
	"${LAUF_GODOT[@]}" -- --no-intro --accounts-url "$URL" --test-account "$name" --bot --auto-ready "$@" > "$O/$name.log" 2>&1 & pids+=($!)
}
pids=()
"${LAUF_GODOT[@]}" -- --server --port "$PORT" --accounts-url "$URL" --rounds 1 --quick --minigame tasten_duell --mode solo \
	> "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
"${LAUF_GODOT[@]}" -- --server --port "$OPORT" --bot > "$O/unbekannt.log" 2>&1 & pids+=($!) # --bot: ohne Konto-Dienst
HAUPT=$PORT; PORT=$OPORT # lauf_server_bereit wartet auf PORT
lauf_server_bereit "$O/unbekannt.log" $!
PORT=$HAUPT
check "der fremde Server meldet sich an" 'warte 40 "grep -q Server-ID \"$O/server.log\""'
ID=$(sed -n 's/.*Server-ID //p' "$O/server.log" | head -1)
client Bert --join-server "$ID" --auto-start 2
check "Bert kommt über die Server-ID mit Konto dazu" 'warte 40 "grep -q \"Beigetreten als .Bert [0-9]\" \"$O/Bert.log\""'
client Anna --join 127.0.0.1 --port "$PORT"
check "Anna kommt über die Adresse mit Konto dazu" 'warte 40 "grep -q \"Beigetreten als .Anna [0-9]\" \"$O/Anna.log\""'
check "beide Tickets hat genau dieser Server eingelöst" '[ "$(db "SELECT COUNT(*), COUNT(DISTINCT redeemed_by), MAX(s.official) FROM join_tickets t JOIN servers s ON s.id = t.server_id WHERE used_at IS NOT NULL AND s.public_id = '"'$ID'"'")" = "2 1 0" ]'
client Clara --join 127.0.0.1 --port "$OPORT"
check "Clara spielt beim unbekannten Server ohne Konto" 'warte 40 "grep -q \"Beigetreten als\" \"$O/Clara.log\"" && grep -q "beitreten ohne Konto" "$O/Clara.log"'
check "für sie gibt es kein Ticket" '[ "$(db "SELECT COUNT(*) FROM join_tickets")" = 2 ]'
check "eine Runde wurde gespielt" 'warte 60 "grep -q Rundenergebnis \"$O/server.log\""'
sleep 2
check "zentral zählt sie nichts" '[ "$(db "SELECT (SELECT COUNT(*) FROM results) + (SELECT COUNT(*) FROM records) + (SELECT COUNT(*) FROM coin_ledger)")" = 0 ]'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
for p in "${pids[@]}" "$konten"; do kill $(lauf_baum "$p") 2> /dev/null; done
wait 2> /dev/null
[ $fails = 0 ]
