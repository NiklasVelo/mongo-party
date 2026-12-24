#!/bin/bash
# Stichfest über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine ganze
# Partie (3 bis 7 Durchgänge, ausgewürfelt). Jeder Bot muss in jedem Durchgang ansagen, Karten spielen und das Ergebnis sehen.
# Aufruf (im Projektordner): tools/stichfest_lauf.sh AUSGABEORDNER [PORT [BOTS [MUTATION]]]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; MUTATION=${4:-aus}; MAX=600; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame stichfest --mutation "$MUTATION" \
	--autoquit $MAX > "$O/server.log" 2>&1 &
server=$!
lauf_server_bereit "$O/server.log" $!
pids=()
for i in $(seq 1 "$BOTS"); do
	# Wer zuerst da ist, leitet die Partie; jeder Bot darf sie also starten.
	"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready --auto-start "$BOTS" \
		--autoquit $((MAX - 5)) > "$O/bot$i.log" 2>&1 &
	pids+=($!)
done
begin=$(date +%s)
until grep -q "Rundenergebnis" "$O/server.log" 2>/dev/null || [ $(($(date +%s) - begin)) -ge $MAX ]; do sleep 1; done
took=$(($(date +%s) - begin))
sleep 2
kill "$server" "${pids[@]}" 2>/dev/null
wait 2>/dev/null
echo "Runde nach $took s"
plan=$(sed -n 's/.*Stichfest: Plan //p' "$O/server.log" | head -1); rounds=$(wc -w <<< "$plan")
echo "Plan: $plan"
check "Runde startet mit 3 bis 7 Durchgängen" '[ "$rounds" -ge 3 ] && [ "$rounds" -le 7 ]'
check "alle Durchgänge gespielt" 'grep -q "Stichfest: Durchgang $rounds vorbei" "$O/server.log"'
check "Runde endet regulär" 'grep -q "Rundenergebnis" "$O/server.log" && ! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
check "Stiche ausgewertet" '[ "$(grep -c "Stichfest: Stich an" "$O/server.log")" -ge 3 ]'
for i in $(seq 1 "$BOTS"); do
	check "Bot$i hat jeden Durchgang angesagt" '[ "$(grep -c "Stichfest: Ansage" "$O/bot$i.log")" = "$rounds" ]'
	check "Bot$i hat Karten gespielt" 'grep -q "Stichfest: Karte" "$O/bot$i.log"'
done
check "niemand verloren gegangen" '! grep -q "hat das Spiel verlassen" "$O/server.log"'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
[ $fails = 0 ]
