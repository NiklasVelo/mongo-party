#!/bin/bash
# „Schleuder-Mongos“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Partie.
# Die Bots zielen auf die Pokale ihrer Bahn und schießen alle Schüsse; der Server rechnet die Physik.
# Alle Rechner müssen am Ende denselben Punktestand sehen, im Ergebnis stehen alle Bots. Dauert ein paar Minuten (drei Level).
# Aufruf (im Projektordner): tools/schleuder_mongos_lauf.sh AUSGABEORDNER [PORT [BOTS [MUTATION]]]
#   MUTATION: z. B. mondschwerkraft; Standard „aus“ (keine)
#   GODOT: Pfad zum Programm (Standard: godot)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; MUTATION=${4:-aus}; MAX=330; fails=0
lauf_port
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --server --port "$PORT" --rounds 1 --quick \
	--minigame schleuder_mongos --mutation "$MUTATION" --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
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
shots=$(grep -c "Schleuder-Schuss" "$O/server.log")
check "es wurde geschossen ($shots Schüsse)" '[ "$shots" -ge "$BOTS" ]'
want=$(grep -o "Schleuder-Ende.*" "$O/server.log")
check "Server wertet aus" '[ -n "$want" ]'
scored=$(echo "$want" | grep -oE "=[0-9]+" | tr -d "=" | awk '$1 > 0' | wc -l)
check "die Bots treffen ($scored von $BOTS mit Punkten)" '[ "$scored" -ge $((BOTS - 1)) ]'
same=0
for i in $(seq 1 "$BOTS"); do [ "$(grep -o "Schleuder-Ende.*" "$O/bot$i.log")" = "$want" ] && same=$((same + 1)); done
check "alle Bots sehen denselben Punktestand ($same von $BOTS)" '[ $same = "$BOTS" ]'
lage=$(grep -o "Schleuder-Lage.*" "$O/server.log")
same=0
for i in $(seq 1 "$BOTS"); do [ "$(grep -o "Schleuder-Lage.*" "$O/bot$i.log")" = "$lage" ] && same=$((same + 1)); done
check "alle Bots sehen die Bauwerke wie der Server ($same von $BOTS)" '[ -n "$lage" ] && [ $same = "$BOTS" ]'
echo "        $shots Schüsse; $want"
[ $fails = 0 ]
