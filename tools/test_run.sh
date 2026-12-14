#!/bin/bash
# Automatischer Testlauf: 1 Server (headless), N Bots (headless), 1 sichtbarer Bot mit Screenshots.
# Aufruf (im Projektordner): tools/test_run.sh AUSGABEORDNER PORT MINISPIEL_ID ANZAHL_BOTS SEKUNDEN
# Zusätzliche Argumente für alle Instanzen über EXTRA, z. B.: EXTRA="--course 1" tools/test_run.sh ...
# Ergebnis: AUSGABEORDNER/{server,bot1..,josh}.log und AUSGABEORDNER/shots/shot_XXX.png (1/s).
# Fehler finden: grep -h "SCRIPT ERROR" -A3 AUSGABEORDNER/*.log
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
O=$1; P="--port $2"; M=$3; N=$4; T=$5
mkdir -p "$O"
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((T + 38)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server $P --rounds 1 --quick --minigame $M --records "$(realpath "$O")/rekorde.json" $EXTRA --autoquit $((T+8)) > "$O/server.log" 2>&1 & sleep 1.5
total=$((N+1))
for i in $(seq 1 $N); do a=""; [ $i = 1 ] && a="--auto-start $total"; "${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join $P --name Bot$i --bot --auto-ready $a $EXTRA --autoquit $((T+6)) > "$O/bot$i.log" 2>&1 & sleep 0.3; done
"${LAUF_GODOT[@]}" --path . --disable-vsync --max-fps 20 --resolution 960x540 -- --no-intro --join $P --name Josh --bot --auto-ready $EXTRA --screenshots "$O/shots" --autoquit $T > "$O/josh.log" 2>&1 &
wait
