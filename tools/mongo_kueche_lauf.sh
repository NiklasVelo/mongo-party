#!/bin/bash
# „Mongo-Küche“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Partie
# (ab 4 Bots zwei Küchen als Teams). Die Bots holen Zutaten, schneiden, braten, richten an und
# servieren über den Server. Alle Rechner müssen am Ende dasselbe Ergebnis sehen, im Ergebnis stehen
# alle Bots, und es muss mindestens ein Gericht serviert worden sein. Dauert knapp drei Minuten.
# Aufruf (im Projektordner): tools/mongo_kueche_lauf.sh AUSGABEORDNER [PORT [BOTS]]
#   GODOT: Pfad zum Programm (Standard: godot)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; MAX=230; fails=0
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --server --port "$PORT" --rounds 1 --quick \
	--minigame mongo_kueche --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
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
want=$(grep -o "Küchen-Ende.*" "$O/server.log")
check "Server wertet die Küchen" '[ -n "$want" ]'
dishes=$(echo "$want" | grep -oE "Gerichte \[[0-9, ]*\]" | grep -oE "[0-9]+" | awk '{ s += $1 } END { print s + 0 }')
check "es wurde serviert ($dishes Gerichte)" '[ "${dishes:-0}" -ge 1 ]'
same=0
for i in $(seq 1 "$BOTS"); do [ "$(grep -o "Küchen-Ende.*" "$O/bot$i.log")" = "$want" ] && same=$((same + 1)); done
check "alle Bots sehen dasselbe Ergebnis ($same von $BOTS)" '[ $same = "$BOTS" ]'
echo "        $want"
[ $fails = 0 ]
