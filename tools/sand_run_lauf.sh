#!/bin/bash
# „Sand Run“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Runde (gut eine Minute).
# Am Ende muss auf allen Rechnern Feld für Feld derselbe Sand liegen und derselbe Sieger übrig sein.
# Aufruf (im Projektordner): tools/sand_run_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; MAX=150; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/sand_run_netz_test.tscn -- --server --port "$PORT" --rounds 1 --quick \
	--mode solo --minigame sand_run --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/sand_run_netz_test.tscn -- --no-intro --join --port "$PORT" --name "Bot$i" \
		--bot --auto-ready --auto-start "$BOTS" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.4
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
grep -h "Sand Run:\|Rundenergebnis\|^ENDE" "$O"/*.log
check "$BOTS Spieler im Ergebnis" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
check "jeder Rechner sieht das Ende" '[ "$(cat "$O"/*.log | grep -c "^ENDE")" = $((BOTS + 1)) ]'
check "überall derselbe Sand und derselbe Sieger" '[ "$(cat "$O"/*.log | grep "^ENDE" | sort -u | wc -l)" = 1 ]'
check "Sand ist weggebrochen" '! grep -q "rest=0/" "$O/server.log" && [ "$(grep -c "ist raus" "$O/server.log")" -ge $((BOTS - 1)) ]'
[ $fails = 0 ]
