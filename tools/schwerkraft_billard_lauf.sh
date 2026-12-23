#!/bin/bash
# „Schwerkraft-Billard“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Partie
# (90 s). Die Bots schießen über den Server, ihre Monde stoßen sich gegenseitig in die Sonne. Alle
# Rechner müssen am Ende denselben Punktestand sehen, im Ergebnis stehen alle Bots. Dauert gut 100 s.
# Aufruf (im Projektordner): tools/schwerkraft_billard_lauf.sh AUSGABEORDNER [PORT [BOTS]]
#   GODOT: Pfad zum Programm (Standard: godot)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; MAX=200; fails=0
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --server --port "$PORT" --rounds 1 --quick \
	--minigame schwerkraft_billard --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --no-intro --join --port "$PORT" --name "Bot$i" \
		--bot --auto-ready --auto-start "$BOTS" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.3
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "$BOTS Spieler im Ergebnis" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
shots=$(grep -c "in die Sonne" "$O/server.log")
check "Monde in der Sonne ($shots mal)" '[ "$shots" -ge 1 ]'
want=$(grep -o "Billard-Ende.*" "$O/server.log" | head -1)
check "Server wertet die Partie" '[ -n "$want" ]'
same=0
for i in $(seq 1 "$BOTS"); do [ "$(grep -o "Billard-Ende.*" "$O/bot$i.log" | head -1)" = "$want" ] && same=$((same + 1)); done
check "alle Bots sehen denselben Punktestand ($same von $BOTS)" '[ $same = "$BOTS" ]'
echo "        $want"
[ $fails = 0 ]
