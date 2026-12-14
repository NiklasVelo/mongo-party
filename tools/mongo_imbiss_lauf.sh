#!/bin/bash
# Mongo-Imbiss über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine ganze
# Runde (2:15 Minuten Markt). Jeder Bot muss etwas tun und etwas verkaufen, und es müssen Ratten fliegen.
# Aufruf (im Projektordner): tools/mongo_imbiss_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-7996}; BOTS=${3:-3}; MAX=260; fails=0
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame mongo_imbiss \
	--records "$O/rekorde.json" --autoquit $MAX > "$O/server.log" 2>&1 &
server=$!
sleep 3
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
grep -o "Mongo-Imbiss: Endstand.*" "$O/server.log"
check "Runde startet" 'grep -q "Mongo-Imbiss" "$O/server.log"'
check "Runde endet regulär" 'grep -q "Rundenergebnis" "$O/server.log" && ! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
check "Runde dauert 2:15 bis 3:15 Minuten" '[ $took -ge 135 ] && [ $took -le 195 ]'
check "Endstand gemeldet" 'grep -q "Mongo-Imbiss: Endstand" "$O/server.log"'
check "mindestens einmal Ratten" 'grep -q "Mongo-Imbiss: Ratten von" "$O/server.log"'
check "jede Bude hat verkauft" '! grep -o "Mongo-Imbiss: Endstand.*" "$O/server.log" | grep -q "(0 verkauft"'
for i in $(seq 1 "$BOTS"); do
	check "Bot$i hat mindestens 5-mal etwas getan" '[ "$(grep -c "Mongo-Imbiss: Aktion" "$O/bot$i.log")" -ge 5 ]'
done
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]
