#!/bin/bash
# Battle Royale über das echte Netz: 1 Server und BOTS Bots spielen eine ganze Runde, alle ohne
# Fenster (bis zu 6,5 Minuten). Mit GEHT verlässt der letzte Bot so viele Sekunden nach seinem
# Start das Spiel.
# Aufruf (im Projektordner): tools/battle_royale_lauf.sh AUSGABEORDNER PORT BOTS [GEHT]
set -u
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:?Port fehlt}; BOTS=${3:?Anzahl Bots fehlt}; LEAVE=${4:-0}; MAX=450; fails=0
rm -f "$O"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
godot --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame battle_royale \
	--records "$O/rekorde.json" --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
sleep 4
for i in $(seq 1 "$BOTS"); do
	quit=$MAX; [ "$LEAVE" != 0 ] && [ "$i" = "$BOTS" ] && quit=$LEAVE
	start=""; [ "$i" = 1 ] && start="--auto-start $BOTS"
	godot --headless --max-fps 60 --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot \
		--auto-ready $start --autoquit "$quit" > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.5
done
for t in $(seq 1 $MAX); do
	grep -q "Rundenergebnis" "$O/server.log" && break
	sleep 1
done
sleep 4
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "Runde endet mit Ergebnis" 'grep -q "Rundenergebnis" "$O/server.log"'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
check "Karte überall gleich" '[ "$(grep -ho "Prüfsumme [0-9]*" "$O"/*.log | sort -u | wc -l)" = 1 ]'
check "Waffen aufgehoben" 'grep -qE "[1-9][0-9]* aufgehoben" "$O/server.log"'
[ "$BOTS" -gt 1 ] && check "Waffen benutzt, Schaden gemacht" 'grep -qE "[1-9][0-9]* Schaden" "$O/server.log"'
grep -h "Battle Royale: {\|raus nach\|Rundenergebnis\|abgelehnt" "$O/server.log"
[ $fails = 0 ]
