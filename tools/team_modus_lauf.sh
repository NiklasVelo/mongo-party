#!/bin/bash
# Team-Modus über das echte Netz: 1 Server mit drei festen Teams und 5 Bots (2/2/1), alle ohne Fenster. Jeder Bot bekommt sein
# Team vom Server, vier Runden mit einem Solo- und zwei Team-Minispielen. In der zweiten Runde geht ein Bot und kommt zurück.
# Danach eine Partie mit zwei Teams und 4 Bots (2/2) in zwei Team-Minispielen: Die Teams im Spiel sind bei Server und Bots
# die aus der Lobby, und die Punkte landen beim richtigen Team.
# Testlauf-Zeit: 660
# Aufruf (im Projektordner): tools/team_modus_lauf.sh AUSGABEORDNER [PORT]
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:-auto}; MAX=300; fails=0
lauf_port
rm -f "${O:?}"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 4 --quick --team-match 3 \
	--modes tasten_duell,lampenfieber,sumo_ring,mongo_kueche --mutation aus --autoquit $MAX > "$O/server.log" 2>&1 &
server=$!
lauf_server_bereit "$O/server.log" $!
bot() { # bot NAME LOG
	"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "$1" --bot --auto-ready --auto-start 5 \
		--autoquit $((MAX - 5)) > "$O/$2.log" 2>&1 &
	pid=$!
}
wait_for() { # wait_for MUSTER [ANZAHL]
	local begin; begin=$(date +%s)
	until [ "$(grep -cE "$1" "$O/server.log")" -ge "${2:-1}" ] || [ $(($(date +%s) - begin)) -ge $MAX ]; do sleep 0.5; done
}
for i in 1 2 3 4 5; do bot "Bot$i" "bot$i"; done
wait_for "Runde 2/4"
kill "$pid" # Bot5
wait_for "Spieler hat das Spiel verlassen: Bot5"
bot Bot5 bot5b
wait_for "Endstand:"
sleep 1
kill "$server" 2>/dev/null
grep -E "Team-Modus|Runde [0-9]|Teamwertung|Endstand|Bot5" "$O/server.log"
check "drei Teams mit 2, 2 und 1 Bot" 'grep "Team-Modus: " "$O/server.log" | grep -q "Team Gold (.*, .*), Team Türkis (.*, .*), Team Violett (Bot[0-9])"'
check "vier Runden gewertet" '[ "$(grep -c "Teamwertung" "$O/server.log")" -eq 4 ]'
check "Bot5 ist zurück in seinem Team" 'team=$(grep "Team-Modus: " "$O/server.log" | grep -oE "Team [A-Za-zü]+ \([^)]*Bot5[^)]*\)" | sed "s/ (.*//"); [ -n "$team" ] && grep -q "Bot5 ist zurück in $team" "$O/server.log"'
check "unpassende Modi übersprungen (2/2/1 passt nicht)" '! grep -E "Runde [0-9]/4: (Sumo|Mongo-K)" "$O/server.log"'
check "Endstand nach Teams" 'grep -q "Endstand: Team" "$O/server.log"'
check "keine Auslosung" '! grep -q "Phase: TEAM_DRAW" "$O"/bot*.log'
check "keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O"/*.log'
lauf_kinder_beenden

echo "--- Teamrunden, 2 gegen 2"
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 2 --quick --team-match 2 \
	--modes sumo_ring,rocket_mongos --mutation aus --autoquit $MAX > "$O/server_team.log" 2>&1 &
server=$!
lauf_server_bereit "$O/server_team.log" $!
for i in 1 2 3 4; do
	"${LAUF_GODOT[@]}" --headless --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot --auto-ready --auto-start 4 \
		--autoquit $((MAX - 5)) > "$O/teambot$i.log" 2>&1 &
done
begin=$(date +%s)
until grep -q "Endstand:" "$O/server_team.log" || [ $(($(date +%s) - begin)) -ge $MAX ]; do sleep 0.5; done
sleep 1
kill "$server" 2>/dev/null
grep -E "Team-Modus|Runde [0-9]|Teams der Runde|Rundenergebnis|Teamwertung|Endstand" "$O/server_team.log"
check "Teamrunden: Teams und Punkte stimmen" 'python3 tools/team_modus_pruefen.py "$O/server_team.log" "$O"/teambot?.log'
check "Teamrunden: keine Skriptfehler" '! grep -q "SCRIPT ERROR" "$O/server_team.log" "$O"/teambot?.log'
[ $fails = 0 ]
