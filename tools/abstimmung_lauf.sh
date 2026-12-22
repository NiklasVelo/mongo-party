#!/bin/bash
# Auslosung der Abstimmung über das echte Netz: Server und drei Clients ohne Fenster stimmen 2:1 ab. Mitten in der
# Auslosung geht einer, und eine Vierte kommt dazu. Alle müssen denselben Gewinner und denselben Weg des Lichts
# sehen, und es muss ohne Verzögerung weitergehen. Dauert etwa zehn Sekunden.
# Aufruf (im Projektordner): tools/abstimmung_lauf.sh AUSGABEORDNER [PORT]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-7995}
rm -f "$O"/*.log "$O/los"
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 90 "${GODOT:-godot}")
run() { exec "${LAUF_GODOT[@]}" --headless --max-fps 60 --path . res://tools/abstimmung_netz_test.tscn -- --port "$PORT" --signal "$O/los" "${@:2}" > "$O/$1.log" 2>&1; }
run server --server & pids=($!)
for _ in $(seq 100); do grep -qs "Minispiele geladen" "$O/server.log" && break; sleep 0.1; done
sleep 0.5
run anna --name Anna --card 0 & pids+=($!)
run ben --name Ben --card 0 --leave & pids+=($!)
run cem --name Cem --card 2 & pids+=($!)
run dora --name Dora --late & pids+=($!)
fails=0
for p in "${pids[@]}"; do wait "$p" || fails=1; done
for f in "$O"/*.log; do echo "== $(basename "$f" .log)"; grep -hE "^(ok|FEHLER|ENDE|AUSLOSUNG)|SCRIPT ERROR" "$f"; done
grep -q "SCRIPT ERROR" "$O"/*.log && fails=1
[ "$(cat "$O"/*.log | grep -c '^AUSLOSUNG')" = 5 ] || { echo "FEHLER: nicht alle haben die Auslosung gesehen"; fails=1; }
[ "$(cat "$O"/*.log | grep '^AUSLOSUNG' | sort -u | wc -l)" = 1 ] || { echo "FEHLER: verschiedene Auslosungen"; fails=1; }
[ $fails = 0 ] && echo "alles gut"
exit $fails
