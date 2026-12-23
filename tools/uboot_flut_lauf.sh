#!/bin/bash
# „Leck im U-Boot“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Partie.
# Alle Rechner müssen dieselben gefluteten Räume in derselben Reihenfolge und dasselbe Ende sehen,
# im Ergebnis stehen alle Bots. Den Druck erfährt jeder nur für den Raum, in dem er gerade steht. Dauert ein bis vier Minuten.
# Aufruf (im Projektordner): tools/uboot_flut_lauf.sh AUSGABEORDNER [PORT [BOTS]]
#   GODOT: Pfad zum Programm (Standard: godot)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-6}; MAX=320; fails=0
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --server --port "$PORT" --rounds 1 --quick \
	--minigame uboot_flut --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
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
check "mindestens eine Runde geflutet" 'grep -q "U-Boot-Flut Runde 1:" "$O/server.log"'
check "Spiel endet regulär" 'grep -q "U-Boot-Ende" "$O/server.log"'
want=$(grep -o "U-Boot-\(Flut\|Ende\) .*" "$O/server.log")
same=0
for i in $(seq 1 "$BOTS"); do [ "$(grep -o "U-Boot-\(Flut\|Ende\) .*" "$O/bot$i.log")" = "$want" ] && same=$((same + 1)); done
check "alle Bots sehen dieselben Räume und dasselbe Ende ($same von $BOTS)" '[ $same = "$BOTS" ]'
check "Bots lesen den Druck ab" '[ "$(grep -l "U-Boot-Druck Runde 1" "$O"/bot*.log | wc -l)" = "$BOTS" ]'
check "Druck kommt nur im eigenen Raum an" '! grep -q "U-Boot-Druck.*ABSEITS" "$O"/bot*.log'
echo "        $(grep -c "U-Boot-Ventil" "$O/server.log") Ventile gedreht"
echo "        $(grep -c "U-Boot-Flut" "$O/server.log") Runden; $(grep -o "U-Boot-Ende.*" "$O/server.log")"
[ $fails = 0 ]
