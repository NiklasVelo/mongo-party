#!/bin/bash
# Mongo-Börse über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine ganze
# Runde (90 Sekunden Handel). Jeder Bot muss handeln, und es müssen Gerüchte kommen.
# Aufruf (im Projektordner): tools/mongo_boerse_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-3}; MAX=170; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame mongo_boerse \
	--autoquit $MAX > "$O/server.log" 2>&1 &
server=$!
lauf_server_bereit "$O/server.log" $!
pids=()
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready --auto-start "$BOTS" \
		--autoquit $((MAX - 5)) > "$O/bot$i.log" 2>&1 &
	pids+=($!)
done
begin=$(date +%s)
until grep -q "Rundenergebnis" "$O/server.log" 2>/dev/null || [ $(($(date +%s) - begin)) -ge $MAX ]; do sleep 1; done
took=$(($(date +%s) - begin))
sleep 2
kill "$server" "${pids[@]}" 2>/dev/null
wait 2>/dev/null
echo "Runde nach $took s"
check "Runde startet" 'grep -q "Mongo-Börse" "$O/server.log"'
check "Runde endet regulär" 'grep -q "Rundenergebnis" "$O/server.log" && ! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
check "Runde dauert 1,5 bis 2,5 Minuten" '[ $took -ge 90 ] && [ $took -le 150 ]'
check "Endstand gemeldet" 'grep -q "Mongo-Börse: Endstand" "$O/server.log"'
check "mindestens zehn Gerüchte" '[ "$(grep -c "Mongo-Börse: Gerücht" "$O/server.log")" -ge 10 ]'
for i in $(seq 1 "$BOTS"); do
	check "Bot$i hat mindestens 5-mal gehandelt" '[ "$(grep -c "Mongo-Börse: Handel" "$O/bot$i.log")" -ge 5 ]'
done
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]
