#!/bin/bash
# Liga der Mongos über das echte Netz: 1 Server und BOTS Bots, alle ohne Fenster, spielen eine
# Runde. Alle müssen dieselben Niederlagen sehen wie der Server, es muss Kampf geben (Tode, zerstörte Bauwerke oder Schaden an Turm/Kern),
# jeder Bot wählt seinen Champion selbst, und die Runde muss mit allen im Ergebnis enden. Mit --moba-struct 0.25 dauert es gut eine Minute.
# Aufruf (im Projektordner): tools/liga_der_mongos_lauf.sh AUSGABEORDNER [PORT [BOTS [SEKUNDEN]]]
# Zusätzliche Argumente für den Server über EXTRA, z. B. EXTRA="--mode team".
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; BOTS=${3:-4}; MAX=${4:-200}; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame liga_der_mongos --moba-struct 0.25 --moba-time 90 \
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
deaths() { grep -c "Liga: .* wurde von .* besiegt" "$1"; }
check "Runde mit $BOTS Spielern gespielt (nach ${t} s)" '[ "$(grep Rundenergebnis "$O/server.log" | grep -o "Bot[0-9]*" | sort -u | wc -l)" = "$BOTS" ]'
# Kampf = ein Spieler besiegt, ein Bauwerk zerstört oder Schaden an Turm/Kern (die Statuszeile des Servers
# zeigt Turm-/Kern-Prozent; unter 100 % heißt: getroffen). Nur Zauber zu zählen reicht nicht, die wirken auch ins Leere.
damage() { grep "Liga der Mongos: .*Kern [0-9]* % : [0-9]* %" "$1" | grep -oE "(Kern|Turm) [0-9]+ % : [0-9]+ %" | grep -vcE "^[A-Za-z]+ 100 % : 100 %$"; }
check "es wurde gekämpft (Niederlagen: $(deaths "$O/server.log"), zerstörte Bauwerke: $(grep -c "zerstört (von" "$O/server.log"), Schadensmeldungen an Turm/Kern: $(damage "$O/server.log"))" \
	'[ "$(deaths "$O/server.log")" -ge 1 ] || grep -q "zerstört (von" "$O/server.log" || [ "$(damage "$O/server.log")" -ge 1 ]'
check "die Bots haben ihren Champion selbst gewählt ($(grep -o "Champion-Wahl beendet.*" "$O/server.log" | head -1))" \
	'grep -q "Champion-Wahl beendet, $BOTS selbst gewählt, 0 zufällig" "$O/server.log"'
check "Vasallen sind gelaufen" 'grep -qE "Vasallen [1-9]" "$O/server.log"'
check "die Bots haben Fähigkeiten eingesetzt ($(grep -oE "Zauber [0-9]+" "$O/server.log" | tail -1))" 'grep -oE "Zauber [0-9]+" "$O/server.log" | tail -1 | grep -qE "Zauber [1-9]"'
check "Runde hat einen Sieger oder ein Zeitende gemeldet" 'grep -qE "Liga der Mongos: (Sieger|Zeitende)" "$O/server.log"'
check "Runde endete mit einem Spielende, nicht am Zeitlimit des Frameworks" '! grep -q "Zeitlimit des Frameworks" "$O/server.log"'
for i in $(seq 1 "$BOTS"); do
	check "Bot$i sieht dieselben Niederlagen wie der Server ($(deaths "$O/bot$i.log") von $(deaths "$O/server.log"))" \
		'[ "$(deaths "$O/bot$i.log")" = "$(deaths "$O/server.log")" ]'
done
check "niemand verloren gegangen" "! sed '/Rundenergebnis/,\$d' \"\$O/server.log\" | grep -q 'hat das Spiel verlassen'"
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
[ $fails = 0 ]
