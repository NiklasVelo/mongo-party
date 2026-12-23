#!/bin/bash
# Battle Royale über das echte Netz: 1 Server und BOTS Bots spielen eine ganze Runde, alle ohne
# Fenster (bis zu 6,5 Minuten). Mit GEHT verlässt der letzte Bot so viele Sekunden nach dem
# Rundenstart das Spiel (Absprung frühestens nach etwa 4 s, gelandet ist man nach 15 bis 35 s).
# Aufruf (im Projektordner): [TEAM=2] tools/battle_royale_lauf.sh AUSGABEORDNER PORT BOTS [GEHT]
# GEHT=boden: Es verlässt das Spiel, wer als Erster am Boden liegt (nur im Team).
# TEAM=2 oder TEAM=3 erzwingt Teams dieser Größe, sonst wird solo gespielt.
# Testlauf-Argumente: 4
set -u
. "$(dirname "${BASH_SOURCE[0]}")/lauf_lib.sh"
mkdir -p "${1:?Ausgabeordner fehlt}"
O=$(realpath "$1"); PORT=${2:?Port fehlt}; BOTS=${3:?Anzahl Bots fehlt}; LEAVE=${4:-0}; MAX=450; fails=0
lauf_port
TEAM=${TEAM:-0}; MODE="--mode solo"; [ "$TEAM" != 0 ] && MODE="--mode team --team-size $TEAM"
rm -f "$O"/*.log
check() { if eval "$2"; then echo "ok      $1"; else echo "FEHLER  $1"; fails=$((fails + 1)); fi; }
pids=()
# Jeder Godot-Aufruf mit Zeitgrenze (Laufzeit + 30 s), damit auch ein hängender Godot endet (lauf_lib.sh)
LAUF_GODOT=(timeout -k 10 $((MAX + 30)) "${GODOT:-godot}")
"${LAUF_GODOT[@]}" --headless --path . -- --server --port "$PORT" --rounds 1 --quick --minigame battle_royale $MODE \
	--autoquit $MAX > "$O/server.log" 2>&1 & pids+=($!)
lauf_server_bereit "$O/server.log" $!
for i in $(seq 1 "$BOTS"); do
	"${LAUF_GODOT[@]}" --headless --max-fps 60 --path . -- --no-intro --join --port "$PORT" --name "Bot$i" --bot \
		--auto-ready --auto-start "$BOTS" --autoquit $MAX > "$O/bot$i.log" 2>&1 & pids+=($!)
	sleep 0.5
done
started=0
for t in $(seq 1 $MAX); do
	grep -q "Rundenergebnis" "$O/server.log" && break
	[ $started = 0 ] && grep -q "Runde 1/1" "$O/server.log" && started=$t
	if [ "$LEAVE" = boden ]; then
		gone=$(grep -o "Bot[0-9]* am Boden nach" "$O/server.log" | head -1 | tr -dc 0-9)
		[ -n "$gone" ] && [ -z "${left:-}" ] && left=$gone && kill "${pids[$gone]}"
	elif [ "$LEAVE" != 0 ] && [ $started != 0 ] && [ $((t - started)) = "$LEAVE" ]; then
		kill "${pids[-1]}"
	fi
	sleep 1
done
sleep 4
kill "${pids[@]}" 2>/dev/null
wait 2>/dev/null
check "Runde endet mit Ergebnis" 'grep -q "Rundenergebnis" "$O/server.log"'
check "keine Skriptfehler" '! grep -qE "SCRIPT ERROR|USER ERROR|^ERROR: .*(rpc|RPC|Node not found)" "$O"/*.log'
check "Karte überall gleich" '[ "$(grep -ho "Prüfsumme [0-9]*" "$O"/*.log | sort -u | wc -l)" = 1 ]'
[ "$LEAVE" = boden ] && check "Bot${left:-?} ist am Boden gegangen" 'grep -q "verlassen: Bot${left:-?}" "$O/server.log"'
[ "$LEAVE" != 0 ] && [ "$LEAVE" != boden ] && check "Bot$BOTS ist mittendrin gegangen" 'grep -q "verlassen: Bot$BOTS" "$O/server.log" && ! grep -q "Bot$BOTS raus" "$O/server.log"'
check "Waffen aufgehoben" 'grep -qE "[1-9][0-9]* aufgehoben" "$O/server.log"'
[ "$BOTS" -gt 1 ] && check "Waffen benutzt, Schaden gemacht" 'grep -qE "[1-9][0-9]* Schaden" "$O/server.log"'
if [ "$TEAM" = 0 ]; then
	check "solo: niemand am Boden" 'grep -q "Runde 1/1.*Solo" "$O/server.log" && ! grep -q "am Boden" "$O/server.log"'
else
	check "Teams gebildet" '! grep -q "Runde 1/1.*Solo" "$O/server.log"'
	check "am Boden gewesen" 'grep -q "am Boden nach" "$O/server.log"'
fi
grep -h "Runde 1/1\|am Boden nach\|wiederbelebt\|verlassen\|Battle Royale: {\|raus nach\|Rundenergebnis\|abgelehnt" "$O/server.log"
[ $fails = 0 ]
