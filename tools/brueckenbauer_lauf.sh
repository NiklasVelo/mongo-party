#!/bin/bash
# „Brückenbauer“ über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Partie.
# Die Bots bauen über den Server, sägen bei den anderen und reparieren. Alle Rechner müssen am Ende
# dieselben Brücken und dasselbe Ergebnis sehen, im Ergebnis stehen alle Bots. Dauert gut zwei Minuten.
# Aufruf (im Projektordner): tools/brueckenbauer_lauf.sh AUSGABEORDNER [PORT [BOTS [MUTATION]]]
#   MUTATION: z. B. termiten; Standard „aus“ (keine), damit das Ergebnis vergleichbar bleibt
#   GODOT: Pfad zum Programm (Standard: godot)
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-7996}; BOTS=${3:-4}; MUTATION=${4:-aus}; MAX=200; fails=0
GODOT=${GODOT:-godot}
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --audio-driver Dummy --max-fps 60 --path . -- --server --port "$PORT" --rounds 1 --quick \
	--minigame brueckenbauer --mutation "$MUTATION" --records "$O/rekorde.json" --autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
sleep 3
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
check "es wurde gesägt" 'grep -q "Brücken-Säge" "$O/server.log"'
built=$(grep -o "Brücken-Ende.*" "$O/server.log" | grep -oE "/[0-9]+(,|$)" | tr -d "/," | awk '$1 >= 8' | wc -l)
check "alle Bots haben gebaut ($built von $BOTS mit mindestens 8 Teilen)" '[ "$built" = "$BOTS" ]'
want=$(grep -o "Brücken-Ende.*" "$O/server.log")
check "Server wertet die Brücken" '[ -n "$want" ]'
same=0
for i in $(seq 1 "$BOTS"); do [ "$(grep -o "Brücken-Ende.*" "$O/bot$i.log")" = "$want" ] && same=$((same + 1)); done
check "alle Bots sehen dieselben Brücken und dasselbe Ende ($same von $BOTS)" '[ $same = "$BOTS" ]'
echo "        $(grep -c "Brücken-Säge" "$O/server.log") Sägen; $want"
[ $fails = 0 ]
