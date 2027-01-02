#!/bin/bash
# Langsames Laden über das echte Netz: Ein Client steht beim Laden des Minispiels 12 s still (so lange braucht ein langsamer Rechner
# für eine große Karte) und muss danach trotzdem noch dabei sein. ENet trennt sonst nach 5 bis 30 s (NetworkManager.set_patient).
# Auch der Server steht 8 s: Die Clients dürfen ihn nicht für tot halten.
# Aufruf (im Projektordner): tools/langes_laden_lauf.sh AUSGABEORDNER [PORT]
# Testlauf: standard
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; MAX=100; fails=0
lauf_port
rm -f "$O"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}" --headless --path . res://tools/langes_laden_netz_test.tscn)
"${LAUF_GODOT[@]}" -- --server --port "$PORT" --rounds 1 --quick --minigame malerei --mode solo --laden 8 --autoquit $MAX > "$O/server.log" 2>&1 &
lauf_server_bereit "$O/server.log" $!
"${LAUF_GODOT[@]}" --max-fps 60 -- --no-intro --join --port "$PORT" --name Flink --bot --auto-ready --auto-start 2 --autoquit $MAX > "$O/flink.log" 2>&1 &
for _ in $(seq 1 30); do grep -q "beigetreten: Flink" "$O/server.log" && break; sleep 1; done # wer zuerst da ist, startet die Partie
"${LAUF_GODOT[@]}" --max-fps 60 -- --no-intro --join --port "$PORT" --name Lahm --bot --auto-ready --laden 12 --autoquit $MAX > "$O/lahm.log" 2>&1 &
for _ in $(seq 1 $MAX); do
	grep -q "Phase: PLAYING" "$O/lahm.log" && break
	grep -q "verlassen" "$O/server.log" && break
	sleep 1
done
sleep 12 # eine Zeitüberschreitung käme spätestens jetzt an, auch nach dem Ende der Geduld (GameManager.PATIENCE_AFTER)
check "Lahm stand beim Laden still" 'grep -q "WEITER" "$O/lahm.log"'
check "Server stand beim Laden still" 'grep -q "SERVER STEHT" "$O/server.log"'
check "niemand ist aus der Runde geflogen" '! grep -q "verlassen" "$O/server.log" && ! grep -q "Verbindung beendet" "$O/flink.log"'
check "Lahm spielt danach mit" 'grep -q "Phase: PLAYING" "$O/lahm.log" && ! grep -q "Verbindung beendet" "$O/lahm.log"'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
[ $fails = 0 ]
