#!/bin/bash
# Rocket Mongos über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine Runde
# (mit --rocket-time verkürzt). Es muss Ballkontakte (vom Server angenommen), Rempler und Boostfelder
# geben, alle Bots müssen dieselben Tore sehen wie der Server, und die Runde muss mit allen im Ergebnis
# und durch das Spiel selbst (nicht das Zeitlimit des Frameworks) enden.
# Immer ohne Mutation: Mit dem kleinen Flummi treffen die Bots den Ball viel seltener.
# Aufruf (im Projektordner): tools/rocket_mongos_lauf.sh AUSGABEORDNER [PORT [BOTS [SPIELZEIT [SEKUNDEN]]]]
# Zusätzliche Argumente für den Server über EXTRA, z. B. EXTRA="--mode team".
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; TIME=${4:-70}; MAX=${5:-200}; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame rocket_mongos --mutation aus --rocket-time "$TIME" \
	${EXTRA:-} --autoquit "$MAX" > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --max-fps 30 --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready \
		--auto-start "$BOTS" --autoquit "$MAX" > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.4
done
for t in $(seq 1 "$MAX"); do grep -q "Rundenergebnis" "$O/server.log" && break; sleep 1; done
sleep 2
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
goals() { grep -c "Rocket Mongos: Tor für" "$1"; }
last() { grep -oE "$1 [0-9]+" "$O/server.log" | tail -1 | grep -oE "[0-9]+$"; }
check "Runde mit $BOTS Spielern gespielt (nach ${t} s)" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
check "Ball wurde gespielt (Ballkontakte $(last Ballkontakte), abgelehnt $(last abgelehnt))" '[ "$(last Ballkontakte)" -ge 10 ]'
check "es wurde gerempelt (Rempler $(last Rempler))" '[ "$(last Rempler)" -ge 1 ]'
check "Boostfelder genommen ($(last Boostfelder))" '[ "$(last Boostfelder)" -ge 1 ]'
check "Runde endete mit Sieger oder Unentschieden ($(grep -oE "Rocket Mongos: (Sieger|Unentschieden).*" "$O/server.log" | tail -1))" \
	'grep -qE "Rocket Mongos: (Sieger|Unentschieden)" "$O/server.log"'
check "Runde endete durch das Spiel, nicht am Zeitlimit des Frameworks" '! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
for i in $(seq 1 "$BOTS"); do
	check "Bot$i sieht dieselben Tore wie der Server ($(goals "$O/bot$i.log") von $(goals "$O/server.log"))" \
		'[ "$(goals "$O/bot$i.log")" = "$(goals "$O/server.log")" ]'
done
check "niemand verloren gegangen" "! sed '/Rundenergebnis/,\$d' \"\$O/server.log\" | grep -q 'hat das Spiel verlassen'"
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
[ $fails = 0 ]
