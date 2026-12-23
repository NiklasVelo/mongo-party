#!/bin/bash
# Mongo-Taktik über das echte Netz: 1 Server und BOTS Bots (Standard 3, also einer gegen die Wilden
# Mongos), alle ohne Fenster, spielen eine ganze Partie (drei Runden Einkaufen und Kampf). Jeder Bot
# muss in jeder Runde Helden aufs Brett stellen.
# Aufruf (im Projektordner): tools/mongo_taktik_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-3}; MAX=320; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame mongo_taktik \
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
echo "Partie nach $took s"
check "Partie startet" 'grep -q "Mongo-Taktik Runde 1" "$O/server.log"'
check "drei Runden gekämpft" '[ "$(grep -c "Mongo-Taktik Runde" "$O/server.log")" -eq 3 ]'
check "Partie endet regulär" 'grep -q "Rundenergebnis" "$O/server.log" && ! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
check "Endstand gemeldet" 'grep -q "Mongo-Taktik: Endstand" "$O/server.log"'
check "jeder Bot stellt Helden auf" '! grep "Mongo-Taktik Runde" "$O/server.log" | grep -q "(0 Helden)"'
check "Kämpfe enden vor dem Zeitlimit" '[ "$(grep -c "Mongo-Taktik Kampf: .*(2[5-9]\.[0-9] s)" "$O/server.log")" -le 1 ]'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]
