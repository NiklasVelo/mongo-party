#!/bin/bash
# Viele Spieler über das echte Netz: 1 Server und BOTS Bots spielen eine Runde, alle ohne Fenster.
# Prüft, dass alle hereinkommen, die Runde mit allen im Ergebnis endet und nichts abstürzt.
# Aufruf (im Projektordner): tools/zwoelf_lauf.sh AUSGABEORDNER PORT MINISPIEL [BOTS [SEKUNDEN]]
# Zusätzliche Argumente für den Server über EXTRA, z. B. EXTRA="--mutation gleichzeitig".
# Testlauf-Argumente: mongo_fighters 12 400
# Testlauf-Zeit: 450
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:?Port fehlt}; GAME=${3:?Minispiel fehlt}; BOTS=${4:-12}; MAX=${5:-420}; fails=0
lauf_port
rm -f "$O"/*.log
check() { if eval "$2"; then echo "ok      $GAME: $1"; else echo "FEHLER  $GAME: $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame "$GAME" ${EXTRA:-} \
	--autoquit "$MAX" > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --max-fps 30 --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot \
		--auto-ready --auto-start "$BOTS" --autoquit "$MAX" > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.5
done
for t in $(seq 1 "$MAX"); do
	grep -q "Rundenergebnis" "$O/server.log" && break
	sleep 1
done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "$BOTS Spieler gestartet" 'grep -q "Runde 1/1.*($BOTS Spieler" "$O/server.log"'
check "alle $BOTS im Ergebnis (nach ${t} s)" '[ "$(grep "Rundenergebnis" "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "nicht am Zeitlimit abgebrochen" '! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
check "niemand verloren gegangen" "! sed '/Rundenergebnis/,\$d' \"\$O/server.log\" | grep -q 'hat das Spiel verlassen'"
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
[ $fails = 0 ]
