#!/bin/bash
# Ritterturnier über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen ein Turnier.
# Die Bots senken die Lanze selbst; jeder Ritt muss bei allen gleich ankommen (gleiche Zeilen
# „Ritterturnier: Ritt …“ wie beim Server), das Turnier muss einen Sieger haben und der steht im
# Rundenergebnis vorn. Dauert ein bis zwei Minuten.
# Aufruf (im Projektordner): tools/ritterturnier_lauf.sh AUSGABEORDNER [PORT [BOTS]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; MAX=200; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame ritterturnier --mode solo \
	--autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready \
		--auto-start "$BOTS" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.4
done
for t in $(seq 1 $MAX); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
rides() { grep -h "Ritterturnier: Ritt " "$1" | sed 's/^\[[^]]*\] //'; }
check "Runde mit $BOTS Spielern gespielt" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "Turnier hat einen Sieger" 'grep -q "ist Turniersieger" "$O/server.log"'
check "mindestens $((BOTS - 1)) Duelle" '[ "$(grep -c "Ritterturnier: .* besiegt " "$O/server.log")" -ge $((BOTS - 1)) ]'
check "Bots senken die Lanze und treffen" 'rides "$O/server.log" | grep -qE "(Treffer|Volltreffer|Streifschuss)"'
check "nicht jeder Ritt ohne Lanze" '[ "$(rides "$O/server.log" | grep -c "nicht gesenkt")" -lt "$(rides "$O/server.log" | wc -l)" ]'
for i in $(seq 1 "$BOTS"); do
	check "Bot$i sieht dieselben Ritte wie der Server" '[ -n "$(rides "$O/bot$i.log")" ] && [ "$(rides "$O/bot$i.log")" = "$(rides "$O/server.log")" ]'
done
champion=$(grep -h "ist Turniersieger" "$O/server.log" | sed 's/.*Ritterturnier: \(.*\) ist Turniersieger.*/\1/')
check "Sieger ($champion) auf Platz 1" 'grep Rundenergebnis "$O/server.log" | tail -1 | grep -qE "1\. $champion\b"'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
[ $fails = 0 ]
