#!/bin/bash
# Rekorde über das echte Netz prüfen: Testdienst (tools/konten_dev.sh), 1 offizieller Server und 2 Bots
# spielen zweimal dasselbe Minispiel, alle ohne Fenster. Dazwischen startet der Server neu. Die Rekorde
# liegen im Konto-Dienst (docs/framework.md, „Rekorde“). Dauert gut eine Minute.
# Aufruf (im Projektordner):
#   tools/highscore_lauf.sh AUSGABEORDNER [PORT [MINISPIEL SEKUNDEN UNSCHLAGBARER_WERT]]
# Beispiel für ein Spiel auf Zeit: tools/highscore_lauf.sh /tmp/rekorde 7990 kartrennen 160 1
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; GAME=${3:-tasten_duell}; SEC=${4:-50}; BEST=${5:-399}; fails=0
lauf_port
rm -f "${O:?}"/*.log
KPORT=$((PORT + 1000)); URL="http://127.0.0.1:$KPORT"; KDB="$O/konten.db"
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((SEC + 35)) "${GODOT:-godot}")
rm -f "$KDB" "$KDB"-* "$O/server.key"
MONGO_KONTEN_DB="$KDB" timeout -k 5 $((2 * SEC + 90)) "$(dirname "${BASH_SOURCE[0]}")/konten_dev.sh" "$KPORT" \
	> "$O/konten.log" 2>&1 &
lauf_konten_bereit "$O/konten.log" $!
(cd "$(dirname "${BASH_SOURCE[0]}")/../account_service" && MONGO_KONTEN_DB="$KDB" \
	uv run --quiet mongo-konten server-neu test "127.0.0.1:$PORT" "localhost:$PORT") | tail -1 > "$O/server.key"
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
records() { curl -fsS "$URL/v1/records"; }
match() { # NUMMER
	local pids=()
	"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame "$GAME" --mutation aus \
		--accounts-url "$URL" --server-key-file "$O/server.key" --allow-bots --autoquit $((SEC + 5)) \
		> "$O/server$1.log" 2>&1 & pids+=($!)
	lauf_server_bereit "$O/server$1.log" $!
	for i in 1 2; do
		"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready \
			--auto-start 2 --autoquit "$SEC" > "$O/bot$1$i.log" 2>&1 & pids+=($!)
	done
	wait "${pids[@]}"
}

match 1
check "Rekord steht im Dienst" 'records | grep -q "$GAME"'
check "Server meldet den Rekord" 'grep -q "Neuer Rekord" "$O/server1.log"'
check "Bot 1 erfährt davon" 'grep -q "Neuer Rekord" "$O/bot11.log"'
check "Bot 2 erfährt davon" 'grep -q "Neuer Rekord" "$O/bot12.log"'
# Unschlagbarer Rekord (Gast „Anna“, über die Schnittstelle offizieller Server), dann Neustart
curl -fsS -X POST "$URL/v1/server/records" -H "content-type: application/json" -H "X-Server-Key: $(cat "$O/server.key")" \
	-d '{"key":"'"$GAME"'","date":"2026-12-31","record":[{"players":[{"name":"Anna"}],"value":'"$BEST"'}]}' > "$O/anna.json"
match 2
check "zweite Partie gespielt" 'grep -q "Rundenergebnis" "$O/server2.log"'
check "Rekord übersteht den Neustart" 'records | grep -q Anna && ! grep -q "Neuer Rekord" "$O/server2.log" "$O/bot21.log" "$O/bot22.log"'
check "Bots kennen den alten Rekord" 'grep -q "Bisheriger Rekord: Anna" "$O/bot21.log" && grep -q "Bisheriger Rekord: Anna" "$O/bot22.log"'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]
